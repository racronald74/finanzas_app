import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:finanzas_app/data/database/database_helper.dart';
import 'package:finanzas_app/data/services/backup_service.dart';

void main() {
  // Inicializa SQLite para ejecutar pruebas en memoria.
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late DatabaseHelper databaseHelper;
  late BackupService backupService;

  // Prepara una base de datos independiente para cada prueba.
  setUp(() async {
    final database = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
    );

    // Activa las claves foráneas en la base de datos de prueba.
    await database.execute('PRAGMA foreign_keys = ON');

    databaseHelper = DatabaseHelper.forTesting(database);
    await databaseHelper.initializeForTesting();

    // Inyecta la base de datos temporal en el servicio.
    backupService = BackupService(databaseHelper: databaseHelper);
  });

  // Cierra la conexión después de cada prueba.
  tearDown(() async {
    await databaseHelper.close();
  });

  // Crea un usuario de prueba con los campos obligatorios.
  Future<int> createUser(String name, String email) async {
    final db = await databaseHelper.database;

    return db.insert('usuario', {
      'nombre': name,
      'correo': email,
      'contrasena': 'hash_de_prueba',
      'fecha_registro': '2026-11-30',
    });
  }

  // Registra un ingreso para un usuario determinado.
  Future<void> createIncome({
    required int userId,
    required double amount,
    required String source,
  }) async {
    final db = await databaseHelper.database;

    await db.insert('ingreso', {
      'monto': amount,
      'fecha': '2026-11-30',
      'fuente': source,
      'descripcion': 'Ingreso de prueba',
      'origen': 'Manual',
      'tipo': 'ADICIONAL',
      'id_categoria': null,
      'id_usuario': userId,
    });
  }

  // Construye un respaldo válido con secciones vacías por defecto.
  Map<String, dynamic> createBackupData({
    List<Map<String, dynamic>>? categories,
    List<Map<String, dynamic>>? categoryReferences,
    List<Map<String, dynamic>>? incomes,
  }) {
    return {
      'metadata': {
        'format_version': 1,
        'created_at': '2026-11-30T12:00:00.000Z',
      },
      'user_preferences': {
        'idioma': 'es',
        'tema': 'oscuro',
        'tamano_texto': 'normal',
        'alto_contraste': 0,
        'notificaciones_activas': 1,
        'notificaciones_metas': 1,
        'notificaciones_deudas': 1,
        'notificaciones_obligaciones': 1,
      },
      'categories': categories ?? [],
      'category_references': categoryReferences ?? [],
      'incomes': incomes ?? [],
      'expenses': [],
      'fixed_income_history': [],
      'goals': [],
      'contributions': [],
      'debts': [],
      'payments': [],
      'obligations': [],
      'budgets': [],
      'notifications': [],
    };
  }

  group('BackupService - restauración', () {
    test('Reemplaza los datos del usuario seleccionado '
        'sin modificar los de otro usuario', () async {
      // Arrange: crea dos usuarios independientes.
      final userA = await createUser('Usuario A', 'a@test.com');
      final userB = await createUser('Usuario B', 'b@test.com');

      // Registra datos iniciales para ambos usuarios.
      await createIncome(
        userId: userA,
        amount: 100000,
        source: 'Ingreso anterior A',
      );

      await createIncome(
        userId: userB,
        amount: 200000,
        source: 'Ingreso original B',
      );

      // Prepara el respaldo que reemplazará los datos del usuario A.
      final backupData = createBackupData(
        incomes: [
          {
            'id_ingreso': 900,
            'monto': 500000,
            'fecha': '2026-11-20',
            'fuente': 'Ingreso restaurado A',
            'descripcion': 'Dato recuperado',
            'origen': 'Manual',
            'tipo': 'ADICIONAL',
            'id_categoria': null,
            'id_usuario': 900,
          },
        ],
      );

      // Act: restaura el respaldo únicamente para el usuario A.
      await backupService.restoreUserData(
        idUsuario: userA,
        backupData: backupData,
      );

      final db = await databaseHelper.database;

      // Assert: el ingreso anterior del usuario A fue reemplazado.
      final incomesA = await db.query(
        'ingreso',
        where: 'id_usuario = ?',
        whereArgs: [userA],
      );

      expect(incomesA.length, 1);
      expect(incomesA.first['monto'], 500000);
      expect(incomesA.first['fuente'], 'Ingreso restaurado A');

      // Assert: el ingreso del usuario B permanece intacto.
      final incomesB = await db.query(
        'ingreso',
        where: 'id_usuario = ?',
        whereArgs: [userB],
      );

      expect(incomesB.length, 1);
      expect(incomesB.first['monto'], 200000);
      expect(incomesB.first['fuente'], 'Ingreso original B');
    });

    test(
      'Restaura configuraciones, recepciones y abonos de ingresos fijos',
      () async {
        // Arrange: crea el usuario que recibirá el respaldo.
        final userId = await createUser(
          'Usuario Ingresos Fijos',
          'ingresosfijos@test.com',
        );

        // Prepara un respaldo con dos ingresos relacionados con un abono.
        final backupData = createBackupData(
          incomes: [
            {
              'id_ingreso': 9001,
              'monto': 1000000.0,
              'fecha': '2026-11-30',
              'fuente': 'Salario',
              'descripcion': 'Ingreso fijo',
              'origen': 'Manual',
              'tipo': 'FIJO',
              'id_categoria': null,
              'id_usuario': 900,
            },
            {
              'id_ingreso': 9002,
              'monto': 200000.0,
              'fecha': '2026-11-30',
              'fuente': 'Ingreso adicional',
              'descripcion': 'Excedente recibido',
              'origen': 'Manual',
              'tipo': 'ADICIONAL',
              'id_categoria': null,
              'id_usuario': 900,
            },
          ],
        );

        // Agrega una configuración mensual de ingreso fijo.
        backupData['fixed_income_configurations'] = [
          {
            'id_configuracion': 9100,
            'id_usuario': 900,
            'monto': 1000000.0,
            'periodicidad': 'MENSUAL',
            'fecha_inicio': '2026-11-01',
            'fecha_fin': null,
            'fecha_referencia': '2026-11-30',
            'dia_pago_1': null,
            'dia_pago_2': null,
            'estado': 'ACTIVA',
            'fecha_registro': '2026-11-01',
          },
        ];

        // Agrega una recepción asociada a la configuración.
        backupData['fixed_income_receipts'] = [
          {
            'id_recepcion': 9200,
            'id_configuracion': 9100,
            'fecha_programada_original': '2026-11-30',
            'fecha_programada': '2026-11-30',
            'monto_esperado': 1000000.0,
            'estado': 'RECIBIDO',
            'fecha_generacion': '2026-11-01',
            'fecha_cancelacion': null,
          },
        ];

        // Agrega un abono relacionado con la recepción y los dos ingresos.
        backupData['fixed_income_payments'] = [
          {
            'id_abono': 9300,
            'id_recepcion': 9200,
            'monto_total_recibido': 1200000.0,
            'monto_aplicado': 1000000.0,
            'monto_excedente': 200000.0,
            'fecha_recepcion': '2026-11-30',
            'fecha_registro': '2026-11-30',
            'id_ingreso_fijo': 9001,
            'id_ingreso_adicional': 9002,
          },
        ];

        // Act: restaura el respaldo.
        await backupService.restoreUserData(
          idUsuario: userId,
          backupData: backupData,
        );

        final db = await databaseHelper.database;

        // Consulta la configuración restaurada.
        final configurations = await db.query(
          'ingreso_fijo_configuracion',
          where: 'id_usuario = ?',
          whereArgs: [userId],
        );

        expect(configurations.length, 1);
        expect(configurations.first['monto'], 1000000.0);

        // Consulta la recepción restaurada.
        final receipts = await db.query('ingreso_fijo_recepcion');

        expect(receipts.length, 1);
        expect(
          receipts.first['id_configuracion'],
          configurations.first['id_configuracion'],
        );

        // Consulta el abono restaurado.
        final payments = await db.query('ingreso_fijo_abono');

        expect(payments.length, 1);
        expect(payments.first['id_recepcion'], receipts.first['id_recepcion']);

        // Comprueba que las referencias a los ingresos sean correctas.
        final restoredIncomes = await db.query(
          'ingreso',
          where: 'id_usuario = ?',
          whereArgs: [userId],
        );

        expect(restoredIncomes.length, 2);

        final restoredIncomeIds = restoredIncomes
            .map((income) => income['id_ingreso'])
            .toSet();

        expect(restoredIncomeIds, contains(payments.first['id_ingreso_fijo']));

        expect(
          restoredIncomeIds,
          contains(payments.first['id_ingreso_adicional']),
        );

        // Comprueba que los identificadores originales fueron reemplazados.
        expect(configurations.first['id_configuracion'], isNot(9100));
        expect(receipts.first['id_recepcion'], isNot(9200));
        expect(payments.first['id_abono'], isNot(9300));
      },
    );

    test(
      'Acepta respaldos antiguos sin las secciones de ingresos fijos',
      () async {
        // Arrange: crea el usuario que recibirá el respaldo.
        final userId = await createUser(
          'Usuario Respaldo Antiguo',
          'antiguo@test.com',
        );

        // Crea un respaldo sin las tres secciones nuevas.
        final backupData = createBackupData();

        // Act: restaura el respaldo antiguo.
        await backupService.restoreUserData(
          idUsuario: userId,
          backupData: backupData,
        );

        final db = await databaseHelper.database;

        // Assert: la restauración termina sin generar errores.
        expect(
          await db.query(
            'ingreso_fijo_configuracion',
            where: 'id_usuario = ?',
            whereArgs: [userId],
          ),
          isEmpty,
        );

        expect(await db.query('ingreso_fijo_recepcion'), isEmpty);

        expect(await db.query('ingreso_fijo_abono'), isEmpty);
      },
    );

    test('Conserva las categorías del sistema '
        'y restaura las categorías personalizadas', () async {
      // Arrange: crea el usuario que recibirá el respaldo.
      final userId = await createUser(
        'Usuario Categorías',
        'categorias@test.com',
      );

      final db = await databaseHelper.database;

      // Obtiene una categoría del sistema existente.
      final systemCategories = await db.query(
        'categoria',
        where: 'nombre = ? AND tipo = ? AND id_usuario IS NULL',
        whereArgs: ['Salario', 'INGRESO'],
        limit: 1,
      );

      expect(systemCategories, isNotEmpty);

      final systemCategoryId = systemCategories.first['id_categoria'] as int;

      // Define una categoría personalizada incluida en el respaldo.
      final backupData = createBackupData(
        categories: [
          {
            'id_categoria': 900,
            'nombre': 'Ventas personales',
            'tipo': 'INGRESO',
            'es_sistema': 0,
            'id_usuario': 900,
          },
        ],
        categoryReferences: [
          {
            'id_categoria': 900,
            'nombre': 'Ventas personales',
            'tipo': 'INGRESO',
            'es_sistema': 0,
            'id_usuario': 900,
          },
          {
            'id_categoria': systemCategoryId,
            'nombre': 'Salario',
            'tipo': 'INGRESO',
            'es_sistema': 1,
            'id_usuario': null,
          },
        ],
        incomes: [
          {
            'id_ingreso': 901,
            'monto': 300000,
            'fecha': '2026-11-20',
            'fuente': 'Venta',
            'descripcion': 'Ingreso personalizado',
            'origen': 'Manual',
            'tipo': 'ADICIONAL',
            'id_categoria': 900,
            'id_usuario': 900,
          },
          {
            'id_ingreso': 902,
            'monto': 700000,
            'fecha': '2026-11-21',
            'fuente': 'Salario',
            'descripcion': 'Ingreso del sistema',
            'origen': 'Manual',
            'tipo': 'ADICIONAL',
            'id_categoria': systemCategoryId,
            'id_usuario': 900,
          },
        ],
      );

      // Act: restaura las categorías y sus ingresos.
      await backupService.restoreUserData(
        idUsuario: userId,
        backupData: backupData,
      );

      // Assert: la categoría personalizada pertenece al usuario.
      final customCategories = await db.query(
        'categoria',
        where: 'id_usuario = ?',
        whereArgs: [userId],
      );

      expect(customCategories.length, 1);
      expect(customCategories.first['nombre'], 'Ventas personales');

      // Assert: la categoría del sistema sigue existiendo.
      final preservedSystemCategory = await db.query(
        'categoria',
        where: 'nombre = ? AND tipo = ? AND id_usuario IS NULL',
        whereArgs: ['Salario', 'INGRESO'],
      );

      expect(preservedSystemCategory.length, 1);

      // Assert: los ingresos conservan sus categorías correspondientes.
      final restoredIncomes = await db.query(
        'ingreso',
        where: 'id_usuario = ?',
        whereArgs: [userId],
      );

      expect(restoredIncomes.length, 2);

      final restoredCategoryIds = restoredIncomes
          .map((income) => income['id_categoria'])
          .toSet();

      expect(restoredCategoryIds, contains(systemCategoryId));
      expect(restoredCategoryIds, isNot(contains(900)));
    });

    test(
      'Revierte los cambios cuando una categoría del respaldo no existe',
      () async {
        // Arrange: crea un usuario con información existente.
        final userId = await createUser(
          'Usuario Rollback',
          'rollback@test.com',
        );

        await createIncome(
          userId: userId,
          amount: 150000,
          source: 'Ingreso que debe conservarse',
        );

        // Prepara un respaldo con una referencia de sistema inexistente.
        final invalidBackup = createBackupData(
          categoryReferences: [
            {
              'id_categoria': 999,
              'nombre': 'Categoría inexistente',
              'tipo': 'INGRESO',
              'es_sistema': 1,
              'id_usuario': null,
            },
          ],
        );

        // Act y Assert: la restauración debe producir un error.
        await expectLater(
          backupService.restoreUserData(
            idUsuario: userId,
            backupData: invalidBackup,
          ),
          throwsA(isA<Exception>()),
        );

        final db = await databaseHelper.database;

        // Comprueba que el ingreso anterior continúa existiendo.
        final incomes = await db.query(
          'ingreso',
          where: 'id_usuario = ?',
          whereArgs: [userId],
        );

        expect(incomes.length, 1);
        expect(incomes.first['monto'], 150000);
        expect(incomes.first['fuente'], 'Ingreso que debe conservarse');
      },
    );

    test(
      'Restaura correctamente los grupos de obligaciones recurrentes',
      () async {
        // Arrange: crea el usuario que recibirá el respaldo.
        final userId = await createUser(
          'Usuario Recurrencias',
          'recurrencias@test.com',
        );

        // Simula una serie recurrente con tres obligaciones.
        // El ID 900 identifica la obligación original y su grupo.
        final backupData = createBackupData();

        backupData['obligations'] = [
          {
            'id_obligacion': 900,
            'id_grupo_recurrencia': 900,
            'nombre': 'Pago de arriendo',
            'monto': 800000.0,
            'fecha_vencimiento': '2026-01-05',
            'recordatorio': 1,
            'estado': 'Pendiente',
            'es_recurrente': 1,
            'dia_vencimiento': 5,
            'id_usuario': 900,
            'id_gasto_generado': null,
            'fecha_registro': '2026-01-01',
            'frecuencia': 'Mensual',
            'categoria': null,
            'id_categoria': null,
            'recurrencia_activa': 1,
          },
          {
            'id_obligacion': 901,
            'id_grupo_recurrencia': 900,
            'nombre': 'Pago de arriendo',
            'monto': 800000.0,
            'fecha_vencimiento': '2026-02-05',
            'recordatorio': 1,
            'estado': 'Pendiente',
            'es_recurrente': 1,
            'dia_vencimiento': 5,
            'id_usuario': 900,
            'id_gasto_generado': null,
            'fecha_registro': '2026-02-01',
            'frecuencia': 'Mensual',
            'categoria': null,
            'id_categoria': null,
            'recurrencia_activa': 1,
          },
          {
            'id_obligacion': 902,
            'id_grupo_recurrencia': 900,
            'nombre': 'Pago de arriendo',
            'monto': 800000.0,
            'fecha_vencimiento': '2026-03-05',
            'recordatorio': 1,
            'estado': 'Pendiente',
            'es_recurrente': 1,
            'dia_vencimiento': 5,
            'id_usuario': 900,
            'id_gasto_generado': null,
            'fecha_registro': '2026-03-01',
            'frecuencia': 'Mensual',
            'categoria': null,
            'id_categoria': null,
            'recurrencia_activa': 1,
          },
        ];

        // Act: restaura la serie de obligaciones.
        await backupService.restoreUserData(
          idUsuario: userId,
          backupData: backupData,
        );

        final db = await databaseHelper.database;

        // Consulta las obligaciones restauradas del usuario.
        final obligations = await db.query(
          'obligacion',
          where: 'id_usuario = ?',
          whereArgs: [userId],
          orderBy: 'fecha_vencimiento ASC',
        );

        // Assert: se restauraron las tres obligaciones.
        expect(obligations.length, 3);

        // Obtiene el nuevo ID de la obligación original.
        final newOriginalId = obligations.first['id_obligacion'];

        // Comprueba que todas pertenecen al nuevo grupo.
        for (final obligation in obligations) {
          expect(obligation['id_grupo_recurrencia'], newOriginalId);
        }

        // Comprueba que el grupo ya no utiliza el ID original del respaldo.
        expect(newOriginalId, isNot(900));
      },
    );

    test(
      'Exporta los datos de ingresos fijos únicamente del usuario solicitado',
      () async {
        // Arrange: crea dos usuarios para comprobar el aislamiento de datos.
        final userId = await createUser(
          'Usuario Principal',
          'principal@test.com',
        );

        final otherUserId = await createUser('Otro Usuario', 'otro@test.com');

        final db = await databaseHelper.database;

        // Crea una configuración de ingreso fijo para el usuario principal.
        final configurationId = await db.insert('ingreso_fijo_configuracion', {
          'id_usuario': userId,
          'monto': 1000000.0,
          'periodicidad': 'MENSUAL',
          'fecha_inicio': '2026-11-01',
          'fecha_referencia': '2026-11-30',
          'estado': 'ACTIVA',
        });

        // Crea otra configuración para el segundo usuario.
        final otherConfigurationId = await db
            .insert('ingreso_fijo_configuracion', {
              'id_usuario': otherUserId,
              'monto': 2000000.0,
              'periodicidad': 'MENSUAL',
              'fecha_inicio': '2026-11-01',
              'fecha_referencia': '2026-11-30',
              'estado': 'ACTIVA',
            });

        // Registra una recepción para cada configuración.
        final receiptId = await db.insert('ingreso_fijo_recepcion', {
          'id_configuracion': configurationId,
          'fecha_programada_original': '2026-11-30',
          'fecha_programada': '2026-11-30',
          'monto_esperado': 1000000.0,
          'estado': 'PENDIENTE',
        });

        await db.insert('ingreso_fijo_recepcion', {
          'id_configuracion': otherConfigurationId,
          'fecha_programada_original': '2026-11-30',
          'fecha_programada': '2026-11-30',
          'monto_esperado': 2000000.0,
          'estado': 'PENDIENTE',
        });

        // Crea el ingreso necesario para registrar el abono.
        await createIncome(userId: userId, amount: 1000000, source: 'Salario');

        // Recupera el identificador del ingreso creado.
        final incomes = await db.query(
          'ingreso',
          columns: ['id_ingreso'],
          where: 'id_usuario = ?',
          whereArgs: [userId],
        );

        final incomeId = (incomes.first['id_ingreso'] as num).toInt();

        // Registra el abono asociado a la recepción del usuario principal.
        await db.insert('ingreso_fijo_abono', {
          'id_recepcion': receiptId,
          'monto_total_recibido': 1000000.0,
          'monto_aplicado': 1000000.0,
          'monto_excedente': 0.0,
          'fecha_recepcion': '2026-11-30',
          'id_ingreso_fijo': incomeId,
          'id_ingreso_adicional': null,
        });

        // Act: recopila los datos del usuario principal.
        final backupData = await backupService.collectUserData(userId);

        // Assert: comprueba que solo se exporten sus configuraciones.
        final configurations =
            backupData['fixed_income_configurations'] as List;

        expect(configurations.length, 1);
        expect(configurations.first['id_usuario'], userId);

        // Comprueba que solo se exporten sus recepciones.
        final receipts = backupData['fixed_income_receipts'] as List;

        expect(receipts.length, 1);
        expect(receipts.first['id_recepcion'], receiptId);

        // Comprueba que solo se exporten sus abonos.
        final payments = backupData['fixed_income_payments'] as List;

        expect(payments.length, 1);
        expect(payments.first['id_recepcion'], receiptId);

        // Comprueba que el abono conserve la referencia al ingreso.
        expect(payments.first['id_ingreso_fijo'], incomeId);
      },
    );
  });
}
