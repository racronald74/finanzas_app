import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../../shared/constants/database_constants.dart';

/// Clase encargada de administrar la conexión con SQLite.
///
/// Implementa el patrón Singleton para mantener
/// una única instancia de la base de datos durante
/// toda la ejecución de la aplicación.
class DatabaseHelper {
  // Instancia única utilizada por la aplicación y las pruebas.
  static DatabaseHelper instance = DatabaseHelper._init();

  /// Referencia a la base de datos.
  static Database? _database;

  /// Constructor privado utilizado por el Singleton.
  DatabaseHelper._init();

  /// Constructor utilizado para configurar pruebas.
  ///
  /// Sustituye temporalmente la instancia principal por una
  /// que utiliza la base de datos proporcionada.
  DatabaseHelper.forTesting(Database database) {
    _database = database;

    // Permite que los servicios y repositorios utilicen esta instancia.
    instance = this;
  }

  /// Inicializa el esquema y las categorías en la base temporal.
  Future<void> initializeForTesting() async {
    // Obtiene la conexión temporal de SQLite.
    final db = await database;

    // Crea todas las tablas de la aplicación.
    await _createSchema(db);

    // Agrega la columna de Firebase en bases de datos de prueba.
    await _addColumnIfMissing(db, 'usuario', 'firebase_uid', 'TEXT');

    // Crea el índice único para los usuarios de prueba.
    await _createFirebaseUidIndex(db);

    // Garantiza que la columna exista también en bases de datos de prueba.
    await _addColumnIfMissing(
      db,
      'notificacion',
      'eliminada',
      'INTEGER NOT NULL DEFAULT 0',
    );

    // Inserta las categorías predeterminadas.
    await _seedSystemCategories(db);
  }

  /// Obtiene la instancia de la base de datos.
  ///
  /// Si aún no existe, la crea automáticamente.
  Future<Database> get database async {
    if (_database != null) return _database!;

    _database = await _initDB(DatabaseConstants.databaseName);

    return _database!;
  }

  /// Inicializa la base de datos.
  ///
  /// Crea las tablas necesarias y aplica las migraciones
  /// cuando cambia la versión del esquema.
  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return openDatabase(
      path,
      version: DatabaseConstants.databaseVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await _createSchema(db);
        await _seedSystemCategories(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        await _createSchema(db);
        await _migrateExistingColumns(db);

        // Actualiza las restricciones de eliminación de los abonos.
        if (oldVersion < 21) {
          await _migrateFixedIncomeAbonoDeleteRules(db);
        }

        await _seedSystemCategories(db);
      },
    );
  }

  Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS usuario (
        id_usuario INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT NOT NULL,
        correo TEXT NOT NULL UNIQUE,
        firebase_uid TEXT,
        contrasena TEXT NOT NULL,
        idioma TEXT DEFAULT 'es',
        tema TEXT DEFAULT 'claro',
        tamano_texto TEXT DEFAULT 'normal',
        alto_contraste INTEGER DEFAULT 0,
        ingreso_fijo_mensual REAL DEFAULT 0,
        fecha_registro TEXT NOT NULL,
        ultimo_acceso TEXT,
        notificaciones_activas INTEGER DEFAULT 1,
        notificaciones_metas INTEGER DEFAULT 1,
        notificaciones_deudas INTEGER DEFAULT 1,
        notificaciones_obligaciones INTEGER DEFAULT 1
      )
    ''');

    // Crea el historial del ingreso fijo mensual.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ingreso_fijo_historico (
        id_ingreso_fijo INTEGER PRIMARY KEY AUTOINCREMENT,
        id_usuario INTEGER NOT NULL,
        monto REAL NOT NULL CHECK (monto >= 0),
        fecha_inicio TEXT NOT NULL,
        FOREIGN KEY (id_usuario)
          REFERENCES usuario(id_usuario)
          ON DELETE CASCADE
      )
    ''');

    // Crea la tabla de categorías con su icono asociado.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS categoria (
        id_categoria INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT NOT NULL,
        tipo TEXT NOT NULL,
        es_sistema INTEGER NOT NULL DEFAULT 0,
        id_usuario INTEGER,
        icono TEXT NOT NULL DEFAULT 'category',
        FOREIGN KEY (id_usuario)
          REFERENCES usuario(id_usuario)
          ON DELETE CASCADE
      )
    ''');

    // Crea la tabla de ingresos.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ingreso (
        id_ingreso INTEGER PRIMARY KEY AUTOINCREMENT,
        monto REAL NOT NULL CHECK (monto > 0),
        fecha TEXT NOT NULL,
        fuente TEXT,
        descripcion TEXT,
        origen TEXT DEFAULT 'Manual',
        tipo TEXT DEFAULT 'ADICIONAL',
        id_categoria INTEGER,
        id_usuario INTEGER NOT NULL,
        fecha_registro TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (id_categoria)
          REFERENCES categoria(id_categoria)
          ON DELETE SET NULL,
        FOREIGN KEY (id_usuario)
          REFERENCES usuario(id_usuario)
          ON DELETE CASCADE
      )
    ''');

    // Crea las tablas correspondientes al nuevo módulo de ingresos fijos.
    await _createFixedIncomeTables(db);

    // Crea la tabla de gastos.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS gasto (
        id_gasto INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT NOT NULL,
        monto REAL NOT NULL CHECK (monto > 0),
        fecha TEXT NOT NULL,
        descripcion TEXT,
        origen TEXT NOT NULL DEFAULT 'MANUAL',
        id_usuario INTEGER NOT NULL,
        id_categoria INTEGER NOT NULL,
        id_pago INTEGER,
        fecha_registro TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (id_usuario)
          REFERENCES usuario(id_usuario)
          ON DELETE CASCADE,
        FOREIGN KEY (id_categoria)
          REFERENCES categoria(id_categoria),
        FOREIGN KEY (id_pago)
          REFERENCES pago(id_pago)
          ON DELETE SET NULL
      )
    ''');

    // Crea la tabla de metas.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS meta (
        id_meta INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT NOT NULL,
        monto_objetivo REAL NOT NULL CHECK (monto_objetivo > 0),
        monto_acumulado REAL NOT NULL DEFAULT 0 CHECK (monto_acumulado >= 0),
        fecha_limite TEXT NOT NULL,
        estado TEXT NOT NULL DEFAULT 'Activa',
        id_usuario INTEGER NOT NULL,
        fecha_registro TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        prioridad TEXT,
        recordatorio INTEGER DEFAULT 0,
        categoria TEXT,
        fecha_cumplimiento TEXT,
        FOREIGN KEY (id_usuario)
          REFERENCES usuario(id_usuario)
          ON DELETE CASCADE
      )
    ''');

    // Crea la tabla de aportes a metas.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS aporte (
        id_aporte INTEGER PRIMARY KEY AUTOINCREMENT,
        monto REAL NOT NULL CHECK (monto > 0),
        fecha TEXT NOT NULL,
        origen TEXT NOT NULL DEFAULT 'Manual',
        id_meta INTEGER NOT NULL,
        fecha_registro TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (id_meta)
          REFERENCES meta(id_meta)
          ON DELETE CASCADE
      )
    ''');

    // Crea la tabla de deudas.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS deuda (
        id_deuda INTEGER PRIMARY KEY AUTOINCREMENT,
        acreedor TEXT NOT NULL,
        monto_total REAL NOT NULL CHECK (monto_total > 0),
        saldo_pendiente REAL NOT NULL CHECK (saldo_pendiente >= 0),
        saldo_capital REAL NOT NULL DEFAULT 0 CHECK (saldo_capital >= 0),

        -- Capital existente al inicio del período mensual actual.
        capital_inicio_periodo REAL NOT NULL DEFAULT 0
          CHECK (capital_inicio_periodo >= 0),

        intereses_pendientes REAL NOT NULL DEFAULT 0
          CHECK (intereses_pendientes >= 0),
        fecha_ultimo_calculo_intereses TEXT,
        tasa_interes_ea REAL NOT NULL DEFAULT 0
          CHECK (tasa_interes_ea >= 0),
        tasa_interes REAL DEFAULT 0,
        cuota_mensual REAL,
        plazo INTEGER,
        fecha_inicio TEXT NOT NULL,
        recordatorio INTEGER DEFAULT 0,
        estado TEXT NOT NULL DEFAULT 'Activa',
        id_usuario INTEGER NOT NULL,
        fecha_registro TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (id_usuario)
          REFERENCES usuario(id_usuario)
          ON DELETE CASCADE
      )
    ''');

    // Crea la tabla de pagos de deudas.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS pago (
        id_pago INTEGER PRIMARY KEY AUTOINCREMENT,
        monto REAL NOT NULL CHECK (monto > 0),
        abono_capital REAL NOT NULL DEFAULT 0 CHECK (abono_capital >= 0),
        intereses_pagados REAL NOT NULL DEFAULT 0
          CHECK (intereses_pagados >= 0),
        tipo_pago TEXT NOT NULL DEFAULT 'ORDINARIO',
        opcion_abono TEXT,
        fecha TEXT NOT NULL,
        metodo_pago TEXT,
        descripcion TEXT,
        id_deuda INTEGER NOT NULL,
        fecha_registro TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (id_deuda)
          REFERENCES deuda(id_deuda)
          ON DELETE CASCADE
      )
    ''');

    // Conserva las cuotas programadas de cada deuda con su trazabilidad.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cuota_amortizacion (
        id_cuota_amortizacion INTEGER PRIMARY KEY AUTOINCREMENT,
        id_deuda INTEGER NOT NULL,
        numero_cuota INTEGER NOT NULL,
        fecha_vencimiento TEXT NOT NULL,
        capital_inicial REAL NOT NULL CHECK (capital_inicial >= 0),
        interes_programado REAL NOT NULL CHECK (interes_programado >= 0),
        abono_capital_programado REAL NOT NULL
          CHECK (abono_capital_programado >= 0),
        valor_cuota REAL NOT NULL CHECK (valor_cuota >= 0),
        saldo_capital_final REAL NOT NULL CHECK (saldo_capital_final >= 0),
        monto_pagado REAL NOT NULL DEFAULT 0 CHECK (monto_pagado >= 0),
        intereses_pagados REAL NOT NULL DEFAULT 0
          CHECK (intereses_pagados >= 0),
        abono_capital_pagado REAL NOT NULL DEFAULT 0
          CHECK (abono_capital_pagado >= 0),
        estado TEXT NOT NULL DEFAULT 'PENDIENTE',
        fecha_pago TEXT,
        FOREIGN KEY (id_deuda)
          REFERENCES deuda(id_deuda)
          ON DELETE CASCADE,
        UNIQUE (id_deuda, numero_cuota)
      )
    ''');

    // Crea la tabla de obligaciones recurrentes.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS obligacion (
        id_obligacion INTEGER PRIMARY KEY AUTOINCREMENT,
        id_grupo_recurrencia INTEGER,
        recurrencia_activa INTEGER DEFAULT 1,
        nombre TEXT NOT NULL,
        monto REAL NOT NULL CHECK (monto > 0),
        fecha_vencimiento TEXT NOT NULL,
        recordatorio INTEGER DEFAULT 0,
        estado TEXT NOT NULL DEFAULT 'Pendiente',
        es_recurrente INTEGER DEFAULT 0,
        dia_vencimiento INTEGER,
        id_usuario INTEGER NOT NULL,
        id_gasto_generado INTEGER,
        fecha_registro TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        frecuencia TEXT,
        categoria TEXT,
        id_categoria INTEGER,
        FOREIGN KEY (id_usuario)
          REFERENCES usuario(id_usuario)
          ON DELETE CASCADE,
        FOREIGN KEY (id_gasto_generado)
          REFERENCES gasto(id_gasto)
          ON DELETE SET NULL,
        FOREIGN KEY (id_categoria)
          REFERENCES categoria(id_categoria)
          ON DELETE RESTRICT
      )
    ''');

    // Crea la tabla de presupuestos.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS presupuesto (
        id_presupuesto INTEGER PRIMARY KEY AUTOINCREMENT,
        monto_limite REAL NOT NULL CHECK (monto_limite >= 0),
        fecha_inicio TEXT NOT NULL,
        fecha_fin TEXT NOT NULL,
        id_usuario INTEGER NOT NULL,
        id_categoria INTEGER NOT NULL,
        FOREIGN KEY (id_usuario)
          REFERENCES usuario(id_usuario)
          ON DELETE CASCADE,
        FOREIGN KEY (id_categoria)
          REFERENCES categoria(id_categoria)
          ON DELETE CASCADE
      )
    ''');

    // Crea la tabla de notificaciones.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS notificacion (
        id_notificacion INTEGER PRIMARY KEY AUTOINCREMENT,
        tipo TEXT NOT NULL,
        mensaje TEXT NOT NULL,
        fecha TEXT NOT NULL,
        leida INTEGER NOT NULL DEFAULT 0,
        id_usuario INTEGER NOT NULL,
        fecha_lectura TEXT,
        id_evento_origen INTEGER,
        fecha_evento TEXT,
        eliminada INTEGER NOT NULL DEFAULT 0,
        mostrada_en_app INTEGER NOT NULL DEFAULT 0,

        FOREIGN KEY (id_usuario)
        REFERENCES usuario(id_usuario)
        ON DELETE CASCADE
      )
    ''');

    // Crea índices para mejorar el rendimiento de las consultas.
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ingreso_usuario ON ingreso(id_usuario)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_gasto_usuario ON gasto(id_usuario)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_categoria_tipo ON categoria(tipo)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ingreso_fijo_usuario '
      'ON ingreso_fijo_historico(id_usuario)',
    );

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_cuota_amortizacion_deuda_vencimiento '
      'ON cuota_amortizacion(id_deuda, fecha_vencimiento)',
    );
  }

  /// Crea las tablas necesarias para administrar los ingresos fijos.
  Future<void> _createFixedIncomeTables(Database db) async {
    // Almacena la configuración y periodicidad del ingreso fijo.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ingreso_fijo_configuracion (
        id_configuracion INTEGER PRIMARY KEY AUTOINCREMENT,
        id_usuario INTEGER NOT NULL,
        monto REAL NOT NULL CHECK (monto > 0),

        periodicidad TEXT NOT NULL CHECK (
          periodicidad IN (
            'SEMANAL',
            'QUINCENAL_CALENDARIO',
            'QUINCENAL_14_DIAS',
            'MENSUAL'
          )
        ),

        fecha_inicio TEXT NOT NULL,
        fecha_fin TEXT,
        fecha_referencia TEXT,

        dia_pago_1 INTEGER CHECK (
          dia_pago_1 IS NULL OR dia_pago_1 BETWEEN 1 AND 31
        ),

        dia_pago_2 INTEGER CHECK (
          dia_pago_2 IS NULL OR dia_pago_2 BETWEEN 1 AND 31
        ),

        estado TEXT NOT NULL DEFAULT 'ACTIVA'
          CHECK (estado IN ('ACTIVA', 'INACTIVA')),

        fecha_registro TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,

        -- Valida las fechas y los días según la periodicidad seleccionada.
CHECK (
  fecha_referencia IS NOT NULL
  AND dia_pago_1 IS NULL
  AND (
    (
      periodicidad = 'QUINCENAL_CALENDARIO'
      AND dia_pago_2 IS NOT NULL
    )
    OR
    (
      periodicidad IN (
        'SEMANAL',
        'QUINCENAL_14_DIAS',
        'MENSUAL'
      )
      AND dia_pago_2 IS NULL
    )
  )
),

        FOREIGN KEY (id_usuario)
          REFERENCES usuario(id_usuario)
          ON DELETE CASCADE
      )
    ''');

    // Evita que un usuario tenga dos configuraciones activas simultáneamente.
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_ingreso_fijo_config_activa
      ON ingreso_fijo_configuracion(id_usuario)
      WHERE estado = 'ACTIVA'
    ''');

    // Facilita las consultas de configuraciones por usuario.
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_ingreso_fijo_config_usuario
      ON ingreso_fijo_configuracion(id_usuario)
    ''');

    // Almacena cada pago programado y su estado de recepción.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ingreso_fijo_recepcion (
        id_recepcion INTEGER PRIMARY KEY AUTOINCREMENT,
        id_configuracion INTEGER NOT NULL,

        fecha_programada_original TEXT NOT NULL,
        fecha_programada TEXT NOT NULL,

        monto_esperado REAL NOT NULL CHECK (monto_esperado > 0),

        estado TEXT NOT NULL DEFAULT 'PENDIENTE'
          CHECK (
            estado IN (
              'PENDIENTE',
              'PARCIAL',
              'RECIBIDO',
              'CANCELADA'
            )
          ),

        fecha_generacion TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        fecha_cancelacion TEXT,

        UNIQUE (id_configuracion, fecha_programada_original),

        FOREIGN KEY (id_configuracion)
          REFERENCES ingreso_fijo_configuracion(id_configuracion)
          ON DELETE CASCADE
      )
    ''');

    // Facilita la búsqueda de pagos pertenecientes a una configuración.
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_ingreso_fijo_recepcion_config
      ON ingreso_fijo_recepcion(id_configuracion)
    ''');

    // Facilita la consulta de pagos pendientes según su fecha programada.
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_ingreso_fijo_recepcion_estado_fecha
      ON ingreso_fijo_recepcion(estado, fecha_programada)
    ''');

    // Registra cada recepción de dinero asociada a un pago fijo.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ingreso_fijo_abono (
        id_abono INTEGER PRIMARY KEY AUTOINCREMENT,
        id_recepcion INTEGER NOT NULL,

        monto_total_recibido REAL NOT NULL
          CHECK (monto_total_recibido > 0),

        monto_aplicado REAL NOT NULL
          CHECK (monto_aplicado > 0),

        monto_excedente REAL NOT NULL DEFAULT 0
          CHECK (monto_excedente >= 0),

        fecha_recepcion TEXT NOT NULL,
        fecha_registro TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,

        id_ingreso_fijo INTEGER NOT NULL,
        id_ingreso_adicional INTEGER,

        CHECK (monto_total_recibido >= monto_aplicado),

        FOREIGN KEY (id_recepcion)
          REFERENCES ingreso_fijo_recepcion(id_recepcion)
          ON DELETE RESTRICT,

        FOREIGN KEY (id_ingreso_fijo)
          REFERENCES ingreso(id_ingreso)
          ON DELETE RESTRICT,

        FOREIGN KEY (id_ingreso_adicional)
          REFERENCES ingreso(id_ingreso)
          ON DELETE RESTRICT
      )
    ''');

    // Facilita la consulta de abonos correspondientes a cada recepción.
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_ingreso_fijo_abono_recepcion
      ON ingreso_fijo_abono(id_recepcion)
    ''');
  }

  /// Crea un índice único para evitar UID de Firebase duplicados.
  Future<void> _createFirebaseUidIndex(Database db) async {
    await db.execute('''
    CREATE UNIQUE INDEX IF NOT EXISTS idx_usuario_firebase_uid
    ON usuario(firebase_uid)
    WHERE firebase_uid IS NOT NULL
  ''');
  }

  /// Aplica migraciones para agregar nuevas columnas
  /// a tablas existentes sin perder datos.
  Future<void> _migrateExistingColumns(Database db) async {
    // Agrega el icono a las categorías existentes sin perder sus datos.
    await _addColumnIfMissing(
      db,
      'categoria',
      'icono',
      "TEXT NOT NULL DEFAULT 'category'",
    );
    await _addColumnIfMissing(db, 'usuario', 'idioma', "TEXT DEFAULT 'es'");
    await _addColumnIfMissing(db, 'usuario', 'tema', "TEXT DEFAULT 'claro'");
    await _addColumnIfMissing(
      db,
      'usuario',
      'tamano_texto',
      "TEXT DEFAULT 'normal'",
    );
    await _addColumnIfMissing(
      db,
      'usuario',
      'alto_contraste',
      'INTEGER DEFAULT 0',
    );
    await _addColumnIfMissing(db, 'usuario', 'ultimo_acceso', 'TEXT');
    await _addColumnIfMissing(
      db,
      'usuario',
      'notificaciones_activas',
      'INTEGER DEFAULT 1',
    );

    // Agrega las preferencias individuales de notificaciones.
    await _addColumnIfMissing(
      db,
      'usuario',
      'notificaciones_metas',
      'INTEGER DEFAULT 1',
    );

    await _addColumnIfMissing(
      db,
      'usuario',
      'notificaciones_deudas',
      'INTEGER DEFAULT 1',
    );

    await _addColumnIfMissing(
      db,
      'usuario',
      'notificaciones_obligaciones',
      'INTEGER DEFAULT 1',
    );
    // Agrega el identificador del evento que originó la notificación.
    await _addColumnIfMissing(
      db,
      'notificacion',
      'id_evento_origen',
      'INTEGER',
    );

    // Agrega la fecha del evento que originó la notificación.
    await _addColumnIfMissing(db, 'notificacion', 'fecha_evento', 'TEXT');

    // Identifica las notificaciones eliminadas manualmente.
    await _addColumnIfMissing(
      db,
      'notificacion',
      'eliminada',
      'INTEGER NOT NULL DEFAULT 0',
    );

    // Identifica las notificaciones ya presentadas dentro de la aplicación.
    await _addColumnIfMissing(
      db,
      'notificacion',
      'mostrada_en_app',
      'INTEGER NOT NULL DEFAULT 0',
    );

    // Conserva un único registro por usuario, evento y fecha del recordatorio.
    await _eliminarDuplicadosNotificaciones(db);
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_notificacion_evento_unico
      ON notificacion(id_usuario, tipo, id_evento_origen, fecha_evento)
      WHERE id_evento_origen IS NOT NULL AND fecha_evento IS NOT NULL
    ''');

    await _addColumnIfMissing(db, 'ingreso', 'fuente', 'TEXT');
    await _addColumnIfMissing(db, 'ingreso', 'origen', "TEXT DEFAULT 'Manual'");
    await _addColumnIfMissing(db, 'ingreso', 'fecha_registro', 'TEXT');

    await db.execute(
      "UPDATE ingreso SET fecha_registro = COALESCE(fecha_registro, datetime('now'))",
    );

    await _addColumnIfMissing(db, 'obligacion', 'id_categoria', 'INTEGER');

    // Agrega el identificador para agrupar obligaciones recurrentes.
    await _addColumnIfMissing(
      db,
      'obligacion',
      'id_grupo_recurrencia',
      'INTEGER',
    );

    // Indica si una obligación recurrente continúa activa.
    await _addColumnIfMissing(
      db,
      'obligacion',
      'recurrencia_activa',
      'INTEGER DEFAULT 1',
    );

    await db.execute('''
      UPDATE obligacion
      SET id_categoria = (
        SELECT id_categoria
        FROM categoria
        WHERE categoria.nombre = obligacion.categoria
          AND categoria.tipo = 'GASTO'
          AND categoria.id_usuario IS NULL
        LIMIT 1
      )
      WHERE id_categoria IS NULL
        AND categoria IS NOT NULL
    ''');

    // Crea el historial del ingreso fijo para bases existentes.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ingreso_fijo_historico (
        id_ingreso_fijo INTEGER PRIMARY KEY AUTOINCREMENT,
        id_usuario INTEGER NOT NULL,
        monto REAL NOT NULL CHECK (monto >= 0),
        fecha_inicio TEXT NOT NULL,
        FOREIGN KEY (id_usuario)
          REFERENCES usuario(id_usuario)
          ON DELETE CASCADE
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ingreso_fijo_usuario '
      'ON ingreso_fijo_historico(id_usuario)',
    );

    // Agrega los campos financieros de las deudas.
    await _addColumnIfMissing(
      db,
      'deuda',
      'saldo_capital',
      'REAL NOT NULL DEFAULT 0',
    );

    await _addColumnIfMissing(
      db,
      'deuda',
      'tasa_interes_ea',
      'REAL NOT NULL DEFAULT 0',
    );

    await _addColumnIfMissing(db, 'deuda', 'cuota_mensual', 'REAL');

    // Inicializa el capital pendiente con el saldo anterior.
    await db.execute('''
      UPDATE deuda
      SET saldo_capital = saldo_pendiente
      WHERE saldo_capital = 0
        AND saldo_pendiente > 0
    ''');

    // Crea el calendario para bases actualizadas. Las deudas existentes se
    // mantienen intactas; el servicio genera su calendario al consultarlas.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cuota_amortizacion (
        id_cuota_amortizacion INTEGER PRIMARY KEY AUTOINCREMENT,
        id_deuda INTEGER NOT NULL,
        numero_cuota INTEGER NOT NULL,
        fecha_vencimiento TEXT NOT NULL,
        capital_inicial REAL NOT NULL CHECK (capital_inicial >= 0),
        interes_programado REAL NOT NULL CHECK (interes_programado >= 0),
        abono_capital_programado REAL NOT NULL
          CHECK (abono_capital_programado >= 0),
        valor_cuota REAL NOT NULL CHECK (valor_cuota >= 0),
        saldo_capital_final REAL NOT NULL CHECK (saldo_capital_final >= 0),
        monto_pagado REAL NOT NULL DEFAULT 0 CHECK (monto_pagado >= 0),
        intereses_pagados REAL NOT NULL DEFAULT 0
          CHECK (intereses_pagados >= 0),
        abono_capital_pagado REAL NOT NULL DEFAULT 0
          CHECK (abono_capital_pagado >= 0),
        estado TEXT NOT NULL DEFAULT 'PENDIENTE',
        fecha_pago TEXT,
        FOREIGN KEY (id_deuda)
          REFERENCES deuda(id_deuda)
          ON DELETE CASCADE,
        UNIQUE (id_deuda, numero_cuota)
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_cuota_amortizacion_deuda_vencimiento '
      'ON cuota_amortizacion(id_deuda, fecha_vencimiento)',
    );

    // Agrega los campos financieros de los pagos.
    await _addColumnIfMissing(
      db,
      'pago',
      'abono_capital',
      'REAL NOT NULL DEFAULT 0',
    );

    await _addColumnIfMissing(
      db,
      'pago',
      'intereses_pagados',
      'REAL NOT NULL DEFAULT 0',
    );

    await _addColumnIfMissing(
      db,
      'pago',
      'tipo_pago',
      "TEXT NOT NULL DEFAULT 'ORDINARIO'",
    );

    await _addColumnIfMissing(db, 'pago', 'opcion_abono', 'TEXT');

    // Agrega los intereses pendientes a las deudas existentes.
    await _addColumnIfMissing(
      db,
      'deuda',
      'intereses_pendientes',
      'REAL NOT NULL DEFAULT 0',
    );

    // Agrega la fecha del último cálculo de intereses.
    await _addColumnIfMissing(
      db,
      'deuda',
      'fecha_ultimo_calculo_intereses',
      'TEXT',
    );

    // Agrega el capital de referencia del período mensual actual.
    await _addColumnIfMissing(
      db,
      'deuda',
      'capital_inicio_periodo',
      'REAL NOT NULL DEFAULT 0',
    );

    // Inicializa el capital de referencia de las deudas existentes.
    // Solo modifica registros que aún no tienen ese valor.
    await db.execute('''
      UPDATE deuda
      SET capital_inicio_periodo = saldo_capital
      WHERE capital_inicio_periodo = 0
        AND saldo_capital > 0
    ''');

    // Agrega el identificador de Firebase a los usuarios existentes.
    await _addColumnIfMissing(db, 'usuario', 'firebase_uid', 'TEXT');

    // Garantiza que no existan UID de Firebase duplicados.
    await _createFirebaseUidIndex(db);
  }

  /// Elimina duplicados antiguos antes de crear el índice único.
  Future<void> _eliminarDuplicadosNotificaciones(Database db) async {
    await db.execute('''
      DELETE FROM notificacion
      WHERE id_notificacion NOT IN (
        SELECT MIN(id_notificacion)
        FROM notificacion
        WHERE id_evento_origen IS NOT NULL AND fecha_evento IS NOT NULL
        GROUP BY id_usuario, tipo, id_evento_origen, fecha_evento
      )
      AND id_evento_origen IS NOT NULL
      AND fecha_evento IS NOT NULL
    ''');
  }

  /// Verifica si una columna existe en una tabla y la agrega si falta.
  Future<void> _addColumnIfMissing(
    Database db,
    String table,
    String column,
    String definition,
  ) async {
    final columns = await db.rawQuery('PRAGMA table_info($table)');
    final exists = columns.any((row) => row['name'] == column);

    if (!exists) {
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    }
  }

  /// Inserta las categorías predeterminadas y asigna sus iconos.
  ///
  /// Si la categoría ya existe, actualiza únicamente su icono.
  /// Las categorías personalizadas no se modifican.
  Future<void> _seedSystemCategories(Database db) async {
    const categories = [
      // Categorías de ingresos.
      ('Salario', 'INGRESO', 'payments'),
      ('Negocio', 'INGRESO', 'store'),
      ('Freelance', 'INGRESO', 'work'),
      ('Otros', 'INGRESO', 'category'),

      // Categorías de gastos.
      ('Alimentacion', 'GASTO', 'restaurant'),
      ('Transporte', 'GASTO', 'directions_car'),
      ('Salud', 'GASTO', 'health'),
      ('Educacion', 'GASTO', 'school'),
      ('Vivienda', 'GASTO', 'home'),
      ('Entretenimiento', 'GASTO', 'movie'),
      ('Servicios publicos', 'GASTO', 'electrical_services'),
      ('Internet', 'GASTO', 'wifi'),
      ('Telefonia movil', 'GASTO', 'smartphone'),
      ('Arriendo', 'GASTO', 'apartment'),
      ('Administracion', 'GASTO', 'business'),
      ('Tarjeta de credito', 'GASTO', 'credit_card'),
      ('Credito de vivienda', 'GASTO', 'home_work'),
      ('Credito de vehiculo', 'GASTO', 'directions_car'),
      ('Suscripciones', 'GASTO', 'subscriptions'),
      ('Pago de deuda', 'GASTO', 'payments'),
      ('Otros', 'GASTO', 'category'),

      // Categorías de metas.
      ('Fondo de emergencia', 'META', 'savings'),
      ('Viaje', 'META', 'flight'),
      ('Vivienda', 'META', 'home'),
      ('Vehiculo', 'META', 'directions_car'),
      ('Educacion', 'META', 'school'),
      ('Tecnologia', 'META', 'devices'),
      ('Otros', 'META', 'category'),

      // Categorías de obligaciones.
      ('Servicios publicos', 'OBLIGACION', 'electrical_services'),
      ('Internet', 'OBLIGACION', 'wifi'),
      ('Telefonia movil', 'OBLIGACION', 'smartphone'),
      ('Arriendo', 'OBLIGACION', 'apartment'),
      ('Administracion', 'OBLIGACION', 'business'),
      ('Tarjeta de credito', 'OBLIGACION', 'credit_card'),
      ('Credito de vivienda', 'OBLIGACION', 'home_work'),
      ('Credito de vehiculo', 'OBLIGACION', 'directions_car'),
      ('Suscripciones', 'OBLIGACION', 'subscriptions'),
      ('Otros', 'OBLIGACION', 'category'),
    ];

    // Verifica e inserta o actualiza cada categoría predeterminada.
    for (final category in categories) {
      final exists = await db.query(
        'categoria',
        where: '''
          nombre = ?
          AND tipo = ?
          AND id_usuario IS NULL
          AND es_sistema = 1
        ''',
        whereArgs: [category.$1, category.$2],
        limit: 1,
      );

      if (exists.isEmpty) {
        // Inserta la categoría con su icono correspondiente.
        await db.insert('categoria', {
          'nombre': category.$1,
          'tipo': category.$2,
          'es_sistema': 1,
          'icono': category.$3,
        });
      } else {
        // Actualiza el icono de las categorías existentes.
        await db.update(
          'categoria',
          {'icono': category.$3},
          where: '''
            nombre = ?
            AND tipo = ?
            AND id_usuario IS NULL
            AND es_sistema = 1
          ''',
          whereArgs: [category.$1, category.$2],
        );
      }
    }
  }

  /// Cierra la conexión con la base de datos.
  Future<void> close() async {
    final db = await instance.database;
    await db.close();
    _database = null;
  }

  /// Ejecuta varias operaciones dentro de una transacción SQLite.
  ///
  /// Si alguna operación falla, SQLite revierte todos los cambios.
  Future<T> transaction<T>(Future<T> Function(Transaction txn) action) async {
    final Database db = await database;

    return await db.transaction(action);
  }

  /// Elimina todos los datos asociados a un usuario.
  ///
  /// La operación se ejecuta en una única transacción para garantizar
  /// que, si ocurre un error, SQLite revierta todas las eliminaciones.
  ///
  /// Las categorías predeterminadas del sistema se conservan.
  Future<void> deleteUserData(int idUsuario) async {
    await transaction((txn) async {
      // Elimina primero los abonos porque tienen restricciones RESTRICT
      // sobre las recepciones y los ingresos asociados.
      await txn.rawDelete(
        '''
        DELETE FROM ingreso_fijo_abono
        WHERE id_recepcion IN (
          SELECT r.id_recepcion
          FROM ingreso_fijo_recepcion r
          INNER JOIN ingreso_fijo_configuracion c
            ON c.id_configuracion = r.id_configuracion
          WHERE c.id_usuario = ?
        )
      ''',
        [idUsuario],
      );

      // Elimina las recepciones y configuraciones de ingresos fijos.
      await txn.delete(
        'ingreso_fijo_recepcion',
        where: '''
          id_configuracion IN (
            SELECT id_configuracion
            FROM ingreso_fijo_configuracion
            WHERE id_usuario = ?
          )
        ''',
        whereArgs: [idUsuario],
      );

      await txn.delete(
        'ingreso_fijo_configuracion',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );

      // Elimina las obligaciones antes de sus gastos y categorías.
      await txn.delete(
        'obligacion',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );

      // Elimina los presupuestos asociados al usuario.
      await txn.delete(
        'presupuesto',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );

      // Elimina los gastos antes de eliminar sus categorías.
      await txn.delete(
        'gasto',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );

      // Elimina los ingresos del usuario.
      await txn.delete(
        'ingreso',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );

      // Elimina el historial de ingresos fijos.
      await txn.delete(
        'ingreso_fijo_historico',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );

      // Elimina los registros dependientes de las metas.
      await txn.rawDelete(
        '''
        DELETE FROM aporte
        WHERE id_meta IN (
          SELECT id_meta
          FROM meta
          WHERE id_usuario = ?
        )
      ''',
        [idUsuario],
      );

      await txn.delete('meta', where: 'id_usuario = ?', whereArgs: [idUsuario]);

      // Elimina los pagos y las cuotas antes de eliminar las deudas.
      await txn.rawDelete(
        '''
        DELETE FROM pago
        WHERE id_deuda IN (
          SELECT id_deuda
          FROM deuda
          WHERE id_usuario = ?
        )
      ''',
        [idUsuario],
      );

      await txn.rawDelete(
        '''
        DELETE FROM cuota_amortizacion
        WHERE id_deuda IN (
          SELECT id_deuda
          FROM deuda
          WHERE id_usuario = ?
        )
      ''',
        [idUsuario],
      );

      await txn.delete(
        'deuda',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );

      // Elimina las notificaciones almacenadas en SQLite.
      await txn.delete(
        'notificacion',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );

      // Elimina únicamente las categorías personalizadas del usuario.
      // Las categorías del sistema tienen id_usuario IS NULL.
      await txn.delete(
        'categoria',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );

      // Finalmente, elimina el perfil.
      await txn.delete(
        'usuario',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );
    });
  }

  /// Reconstruye la tabla de abonos para proteger sus relaciones.
  Future<void> _migrateFixedIncomeAbonoDeleteRules(Database db) async {
    // Crea una tabla temporal con las nuevas restricciones.
    await db.execute('''
      CREATE TABLE ingreso_fijo_abono_nueva (
        id_abono INTEGER PRIMARY KEY AUTOINCREMENT,
        id_recepcion INTEGER NOT NULL,

        monto_total_recibido REAL NOT NULL
          CHECK (monto_total_recibido > 0),

        monto_aplicado REAL NOT NULL
          CHECK (monto_aplicado > 0),

        monto_excedente REAL NOT NULL DEFAULT 0
          CHECK (monto_excedente >= 0),

        fecha_recepcion TEXT NOT NULL,
        fecha_registro TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,

        id_ingreso_fijo INTEGER NOT NULL,
        id_ingreso_adicional INTEGER,

        CHECK (monto_total_recibido >= monto_aplicado),

        FOREIGN KEY (id_recepcion)
          REFERENCES ingreso_fijo_recepcion(id_recepcion)
          ON DELETE RESTRICT,

        FOREIGN KEY (id_ingreso_fijo)
          REFERENCES ingreso(id_ingreso)
          ON DELETE RESTRICT,

        FOREIGN KEY (id_ingreso_adicional)
          REFERENCES ingreso(id_ingreso)
          ON DELETE RESTRICT
      )
    ''');

    // Copia los registros existentes a la nueva estructura.
    await db.execute('''
      INSERT INTO ingreso_fijo_abono_nueva (
        id_abono,
        id_recepcion,
        monto_total_recibido,
        monto_aplicado,
        monto_excedente,
        fecha_recepcion,
        fecha_registro,
        id_ingreso_fijo,
        id_ingreso_adicional
      )
      SELECT
        id_abono,
        id_recepcion,
        monto_total_recibido,
        monto_aplicado,
        monto_excedente,
        fecha_recepcion,
        fecha_registro,
        id_ingreso_fijo,
        id_ingreso_adicional
      FROM ingreso_fijo_abono
    ''');

    // Sustituye la tabla anterior por la nueva.
    await db.execute('DROP TABLE ingreso_fijo_abono');

    await db.execute('''
      ALTER TABLE ingreso_fijo_abono_nueva
      RENAME TO ingreso_fijo_abono
    ''');

    // Recupera el índice de consultas por recepción.
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_ingreso_fijo_abono_recepcion
      ON ingreso_fijo_abono(id_recepcion)
    ''');
  }
}
