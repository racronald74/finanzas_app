import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import '../database/database_helper.dart';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Servicio encargado de gestionar las copias de seguridad.
class BackupService {
  // Permite inyectar una base de datos de prueba o utilizar la habitual.
  final DatabaseHelper _databaseHelper;

  // Utiliza la base de datos habitual si no se proporciona otra.
  BackupService({DatabaseHelper? databaseHelper})
    : _databaseHelper = databaseHelper ?? DatabaseHelper.instance;

  // Algoritmo de cifrado AES con clave de 256 bits.
  final AesGcm _cipher = AesGcm.with256bits();

  // Algoritmo para derivar una clave desde una contraseña.
  final Pbkdf2 _keyDerivation = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 210000,
    bits: 256,
  );

  /// Recopila los datos financieros y las preferencias del usuario.
  Future<Map<String, dynamic>> collectUserData(int idUsuario) async {
    final db = await _databaseHelper.database;

    // Consulta únicamente las preferencias permitidas.
    final users = await db.query(
      'usuario',
      columns: [
        'id_usuario',
        'idioma',
        'tema',
        'tamano_texto',
        'alto_contraste',
        'notificaciones_activas',
        'notificaciones_metas',
        'notificaciones_deudas',
        'notificaciones_obligaciones',
      ],
      where: 'id_usuario = ?',
      whereArgs: [idUsuario],
      limit: 1,
    );

    // Comprueba que el usuario exista.
    if (users.isEmpty) {
      throw Exception('No se encontró el usuario solicitado.');
    }

    // Consulta las categorías personalizadas.
    final categories = await db.query(
      'categoria',
      where: 'id_usuario = ?',
      whereArgs: [idUsuario],
    );

    // Consulta las categorías utilizadas por los registros del usuario.
    // Incluye categorías del sistema y personalizadas para reconstruir
    // correctamente sus relaciones al restaurar en otro dispositivo.
    final categoryReferences = await db.rawQuery(
      '''
      SELECT DISTINCT
        c.id_categoria,
        c.nombre,
        c.tipo,
        c.es_sistema,
        c.id_usuario
      FROM categoria c
      WHERE c.id_categoria IN (
        SELECT id_categoria FROM ingreso
        WHERE id_usuario = ? AND id_categoria IS NOT NULL

        UNION

        SELECT id_categoria FROM gasto
        WHERE id_usuario = ? AND id_categoria IS NOT NULL

        UNION

        SELECT id_categoria FROM obligacion
        WHERE id_usuario = ? AND id_categoria IS NOT NULL

        UNION

        SELECT id_categoria FROM presupuesto
        WHERE id_usuario = ? AND id_categoria IS NOT NULL
      )
      ''',
      [idUsuario, idUsuario, idUsuario, idUsuario],
    );

    // Consulta los ingresos del usuario.
    final incomes = await db.query(
      'ingreso',
      where: 'id_usuario = ?',
      whereArgs: [idUsuario],
    );

    // Consulta los gastos del usuario.
    final expenses = await db.query(
      'gasto',
      where: 'id_usuario = ?',
      whereArgs: [idUsuario],
    );

    // Consulta el historial de ingresos fijos.
    final fixedIncomeHistory = await db.query(
      'ingreso_fijo_historico',
      where: 'id_usuario = ?',
      whereArgs: [idUsuario],
    );

    // Consulta las configuraciones de ingresos fijos del usuario.
    final fixedIncomeConfigurations = await db.query(
      'ingreso_fijo_configuracion',
      where: 'id_usuario = ?',
      whereArgs: [idUsuario],
    );

    // Consulta las recepciones asociadas a las configuraciones del usuario.
    final fixedIncomeReceipts = await db.rawQuery(
      '''
      SELECT r.*
      FROM ingreso_fijo_recepcion r
      INNER JOIN ingreso_fijo_configuracion c
        ON r.id_configuracion = c.id_configuracion
      WHERE c.id_usuario = ?
      ''',
      [idUsuario],
    );

    // Consulta los abonos asociados a las recepciones del usuario.
    final fixedIncomePayments = await db.rawQuery(
      '''
      SELECT a.*
      FROM ingreso_fijo_abono a
      INNER JOIN ingreso_fijo_recepcion r
        ON a.id_recepcion = r.id_recepcion
      INNER JOIN ingreso_fijo_configuracion c
        ON r.id_configuracion = c.id_configuracion
      WHERE c.id_usuario = ?
      ''',
      [idUsuario],
    );

    // Consulta las metas del usuario.
    final goals = await db.query(
      'meta',
      where: 'id_usuario = ?',
      whereArgs: [idUsuario],
    );

    // Consulta los aportes de las metas del usuario.
    final contributions = await db.rawQuery(
      '''
      SELECT a.*
      FROM aporte a
      INNER JOIN meta m ON a.id_meta = m.id_meta
      WHERE m.id_usuario = ?
      ''',
      [idUsuario],
    );

    // Consulta las deudas del usuario.
    final debts = await db.query(
      'deuda',
      where: 'id_usuario = ?',
      whereArgs: [idUsuario],
    );

    // Consulta los pagos de las deudas del usuario.
    final payments = await db.rawQuery(
      '''
      SELECT p.*
      FROM pago p
      INNER JOIN deuda d ON p.id_deuda = d.id_deuda
      WHERE d.id_usuario = ?
      ''',
      [idUsuario],
    );

    // Consulta las obligaciones del usuario.
    final obligations = await db.query(
      'obligacion',
      where: 'id_usuario = ?',
      whereArgs: [idUsuario],
    );

    // Consulta los presupuestos del usuario.
    final budgets = await db.query(
      'presupuesto',
      where: 'id_usuario = ?',
      whereArgs: [idUsuario],
    );

    // Consulta todas las notificaciones, incluso las eliminadas.
    final notifications = await db.query(
      'notificacion',
      where: 'id_usuario = ?',
      whereArgs: [idUsuario],
    );

    // Organiza los datos recopilados.
    return {
      'metadata': {
        // Conserva los metadatos del respaldo.
        'format_version': 1,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      },
      'user_preferences': users.first,
      'categories': categories,

      // Guarda las referencias de categorías del respaldo original.
      'category_references': categoryReferences,

      'incomes': incomes,
      'expenses': expenses,
      'fixed_income_history': fixedIncomeHistory,
      'fixed_income_configurations': fixedIncomeConfigurations,
      'fixed_income_receipts': fixedIncomeReceipts,
      'fixed_income_payments': fixedIncomePayments,
      'goals': goals,
      'contributions': contributions,
      'debts': debts,
      'payments': payments,
      'obligations': obligations,
      'budgets': budgets,
      'notifications': notifications,
    };
  }

  /// Deriva una clave de cifrado de 256 bits desde una contraseña.
  Future<SecretKey> _deriveEncryptionKey(
    String password,
    List<int> salt,
  ) async {
    return _keyDerivation.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
  }

  /// Cifra un conjunto de datos sin depender de SQLite.
  ///
  /// Este método permite reutilizar y probar el cifrado
  /// de forma independiente de la recopilación de información.
  Future<String> encryptBackupData({
    required Map<String, dynamic> data,
    required String password,
  }) async {
    // Comprueba que se haya proporcionado una contraseña.
    if (password.isEmpty) {
      throw ArgumentError('La contraseña del respaldo es obligatoria.');
    }

    // Convierte los datos a una cadena JSON.
    final jsonData = jsonEncode(data);

    // Genera una sal y un nonce aleatorios.
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final nonce = List<int>.generate(12, (_) => random.nextInt(256));

    // Deriva la clave de cifrado desde la contraseña.
    final secretKey = await _deriveEncryptionKey(password, salt);

    // Cifra el contenido mediante AES-256-GCM.
    final secretBox = await _cipher.encrypt(
      utf8.encode(jsonData),
      secretKey: secretKey,
      nonce: nonce,
    );

    // Construye el documento del respaldo cifrado.
    final backupDocument = {
      'format_version': 1,
      'algorithm': 'AES-256-GCM',
      'kdf': 'PBKDF2-HMAC-SHA256',
      'iterations': 210000,
      'salt': base64Encode(salt),
      'nonce': base64Encode(secretBox.nonce),
      'cipher_text': base64Encode(secretBox.cipherText),
      'mac': base64Encode(secretBox.mac.bytes),
    };

    // Devuelve el documento como JSON.
    return jsonEncode(backupDocument);
  }

  /// Recopila los datos del usuario y genera su respaldo cifrado.
  Future<String> createEncryptedBackup({
    required int idUsuario,
    required String password,
  }) async {
    // Obtiene la información del usuario desde SQLite.
    final userData = await collectUserData(idUsuario);

    // Delega el cifrado al método independiente.
    return encryptBackupData(data: userData, password: password);
  }

  /// Genera el respaldo cifrado y permite seleccionar
  /// dónde guardar el archivo en el dispositivo.
  ///
  /// Devuelve la ruta del archivo guardado o null
  /// si el usuario cancela la operación.
  Future<String?> exportBackup({
    required int idUsuario,
    required String password,
  }) async {
    // Genera el contenido cifrado del respaldo.
    final encryptedBackup = await createEncryptedBackup(
      idUsuario: idUsuario,
      password: password,
    );

    // Convierte el contenido cifrado a bytes.
    final backupBytes = Uint8List.fromList(utf8.encode(encryptedBackup));

    // Genera un nombre de archivo con fecha y hora.
    final now = DateTime.now();

    final timestamp =
        '${now.year}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}'
        '${now.second.toString().padLeft(2, '0')}';

    final fileName = 'finanzasapp_backup_$timestamp.finbackup';

    // Abre el selector para que el usuario elija
    // la ubicación donde desea guardar el respaldo.
    final selectedPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Guardar copia de seguridad',
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: ['finbackup'],
      bytes: backupBytes,
    );

    // Si el usuario cancela, no se considera una exportación.
    if (selectedPath == null) {
      return null;
    }

    // Devuelve la ubicación proporcionada por el selector.
    return selectedPath;
  }

  /// Descifra un documento de respaldo y recupera sus datos.
  ///
  /// Si la contraseña es incorrecta o el archivo fue alterado,
  /// la verificación de autenticidad de AES-GCM fallará.
  Future<Map<String, dynamic>> decryptBackup({
    required String backupContent,
    required String password,
  }) async {
    if (password.isEmpty) {
      throw ArgumentError('La contraseña del respaldo es obligatoria.');
    }

    // Interpreta el documento JSON del respaldo.
    final document = jsonDecode(backupContent) as Map<String, dynamic>;

    // Comprueba que el formato sea compatible.
    if (document['format_version'] != 1 ||
        document['algorithm'] != 'AES-256-GCM' ||
        document['kdf'] != 'PBKDF2-HMAC-SHA256' ||
        document['iterations'] != 210000) {
      throw FormatException('El formato del respaldo no es compatible.');
    }

    // Recupera los parámetros de cifrado.
    final salt = base64Decode(document['salt'] as String);
    final nonce = base64Decode(document['nonce'] as String);
    final cipherText = base64Decode(document['cipher_text'] as String);
    final macBytes = base64Decode(document['mac'] as String);

    // Deriva nuevamente la clave con la contraseña proporcionada.
    final secretKey = await _deriveEncryptionKey(password, salt);

    // Reconstruye el bloque cifrado.
    final secretBox = SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes));

    // Descifra y verifica la autenticidad del contenido.
    final decryptedBytes = await _cipher.decrypt(
      secretBox,
      secretKey: secretKey,
    );

    // Convierte el contenido recuperado desde UTF-8 y JSON.
    final decodedData =
        jsonDecode(utf8.decode(decryptedBytes)) as Map<String, dynamic>;

    return decodedData;
  }

  /// Comprueba que los datos descifrados tengan la estructura esperada.
  void validateBackupData(Map<String, dynamic> data) {
    // Comprueba que exista la información de metadatos.
    final metadata = data['metadata'];

    if (metadata is! Map<String, dynamic> || metadata['format_version'] != 1) {
      throw const FormatException('Los metadatos del respaldo no son válidos.');
    }

    // Comprueba que existan las preferencias del usuario.
    if (data['user_preferences'] is! Map<String, dynamic>) {
      throw const FormatException(
        'Las preferencias del usuario no son válidas.',
      );
    }

    // Secciones que deben existir en todos los respaldos.
    const requiredLists = [
      'categories',
      'category_references',
      'incomes',
      'expenses',
      'fixed_income_history',
      'goals',
      'contributions',
      'debts',
      'payments',
      'obligations',
      'budgets',
      'notifications',
    ];

    // Secciones incorporadas para los ingresos fijos.
    // Son opcionales para permitir restaurar respaldos antiguos.
    const optionalLists = [
      'fixed_income_configurations',
      'fixed_income_receipts',
      'fixed_income_payments',
    ];

    // Comprueba que las secciones requeridas existan y sean listas.
    for (final section in requiredLists) {
      if (data[section] is! List) {
        throw FormatException(
          'La sección "$section" no existe o tiene un formato incorrecto.',
        );
      }
    }

    // Comprueba las secciones opcionales cuando están presentes.
    for (final section in optionalLists) {
      if (data.containsKey(section) && data[section] is! List) {
        throw FormatException(
          'La sección "$section" tiene un formato incorrecto.',
        );
      }
    }

    // Combina las secciones obligatorias y las opcionales presentes.
    final allLists = [
      ...requiredLists,
      ...optionalLists.where((section) => data.containsKey(section)),
    ];

    // Comprueba que los registros de cada sección sean mapas.
    for (final section in allLists) {
      final records = data[section] as List;

      for (final record in records) {
        if (record is! Map<String, dynamic>) {
          throw FormatException(
            'Se encontró un registro inválido en "$section".',
          );
        }
      }
    }
  }

  /// Permite seleccionar y leer un archivo de respaldo.
  ///
  /// Devuelve el contenido JSON del archivo o null si se cancela.
  Future<String?> selectBackupFile() async {
    // Abre el selector de archivos y solicita el contenido en memoria.
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: 'Seleccionar copia de seguridad',
      type: FileType.custom,
      allowedExtensions: ['finbackup'],
      withData: true,
    );

    // Si el usuario cancela la selección, termina la operación.
    if (result == null || result.files.isEmpty) {
      return null;
    }

    // Recupera los bytes del archivo seleccionado.
    final fileBytes = result.files.single.bytes;

    if (fileBytes == null || fileBytes.isEmpty) {
      throw Exception('No fue posible leer el archivo seleccionado.');
    }

    // Convierte los bytes a texto.
    final content = utf8.decode(fileBytes);

    // Comprueba que el archivo tenga una estructura JSON válida.
    final decoded = jsonDecode(content);

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('El archivo no tiene un formato válido.');
    }

    // Comprueba que corresponda al formato de FinanzasApp.
    if (decoded['format_version'] != 1 ||
        decoded['algorithm'] != 'AES-256-GCM' ||
        decoded['kdf'] != 'PBKDF2-HMAC-SHA256' ||
        decoded['iterations'] != 210000 ||
        decoded['salt'] is! String ||
        decoded['nonce'] is! String ||
        decoded['cipher_text'] is! String ||
        decoded['mac'] is! String) {
      throw const FormatException(
        'El archivo no corresponde a un respaldo compatible de FinanzasApp.',
      );
    }

    // Devuelve el contenido para su posterior descifrado.
    return content;
  }

  /// Restaura los datos de un usuario mediante una transacción SQLite.
  ///
  /// Reemplaza únicamente la información del usuario autenticado.
  /// Si ocurre algún error, SQLite revierte todos los cambios.
  Future<void> restoreUserData({
    required int idUsuario,
    required Map<String, dynamic> backupData,
  }) async {
    // Comprueba que el respaldo tenga la estructura esperada.
    validateBackupData(backupData);

    // Obtiene la conexión con SQLite.
    final db = await _databaseHelper.database;

    // Ejecuta toda la restauración dentro de una única transacción.
    await db.transaction((txn) async {
      // Comprueba que el usuario autenticado todavía exista.
      final users = await txn.query(
        'usuario',
        columns: ['id_usuario'],
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
        limit: 1,
      );

      if (users.isEmpty) {
        throw Exception('No se encontró el usuario que recibirá el respaldo.');
      }

      // Elimina primero los registros dependientes para respetar
      // las restricciones de claves foráneas.
      // Elimina primero los abonos de ingresos fijos.
      // Estos registros tienen referencias restrictivas a los ingresos.
      await txn.delete(
        'ingreso_fijo_abono',
        where: '''
          id_recepcion IN (
            SELECT r.id_recepcion
            FROM ingreso_fijo_recepcion r
            INNER JOIN ingreso_fijo_configuracion c
              ON r.id_configuracion = c.id_configuracion
            WHERE c.id_usuario = ?
          )
        ''',
        whereArgs: [idUsuario],
      );

      // Elimina las recepciones de ingresos fijos del usuario.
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

      // Elimina las configuraciones de ingresos fijos del usuario.
      await txn.delete(
        'ingreso_fijo_configuracion',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );
      await txn.delete(
        'notificacion',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );
      await txn.delete(
        'presupuesto',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );
      await txn.delete(
        'obligacion',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );
      await txn.delete(
        'gasto',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );
      await txn.delete(
        'ingreso',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );
      await txn.delete(
        'ingreso_fijo_historico',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );

      // Los aportes dependen de las metas y los pagos de las deudas.
      await txn.delete(
        'aporte',
        where: 'id_meta IN (SELECT id_meta FROM meta WHERE id_usuario = ?)',
        whereArgs: [idUsuario],
      );
      await txn.delete(
        'pago',
        where: 'id_deuda IN (SELECT id_deuda FROM deuda WHERE id_usuario = ?)',
        whereArgs: [idUsuario],
      );

      await txn.delete('meta', where: 'id_usuario = ?', whereArgs: [idUsuario]);
      await txn.delete(
        'deuda',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );

      // Elimina únicamente las categorías personalizadas del usuario.
      // Las categorías del sistema permanecen intactas.
      await txn.delete(
        'categoria',
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );

      // Crea mapas para relacionar los identificadores originales
      // del respaldo con los nuevos identificadores de SQLite.
      final categoryIds = <int, int>{};
      // Relaciona los IDs originales de las configuraciones
      // de ingresos fijos con los nuevos IDs de SQLite.
      final fixedIncomeConfigurationIds = <int, int>{};

      // Relaciona los IDs originales de las recepciones
      // con los nuevos identificadores generados.
      final fixedIncomeReceiptIds = <int, int>{};

      // Relaciona los IDs originales de los ingresos
      // con los nuevos identificadores generados.
      final incomeIds = <int, int>{};
      final expenseIds = <int, int>{};
      final goalIds = <int, int>{};
      final debtIds = <int, int>{};
      final paymentIds = <int, int>{};
      // Relaciona los IDs originales de las obligaciones con los nuevos IDs.
      final obligationIds = <int, int>{};

      // Conserva temporalmente los grupos de recurrencia por reconstruir.
      final pendingRecurrenceGroups = <Map<String, dynamic>>[];

      // Recupera las referencias de categorías del respaldo.
      final categoryReferences = (backupData['category_references'] as List)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();

      // Relaciona las categorías del sistema con las que ya existen
      // en el dispositivo de destino.
      for (final category in categoryReferences) {
        final originalId = (category['id_categoria'] as num).toInt();

        if ((category['es_sistema'] as num?)?.toInt() == 1 ||
            category['id_usuario'] == null) {
          final existing = await txn.query(
            'categoria',
            columns: ['id_categoria'],
            where: 'nombre = ? AND tipo = ? AND id_usuario IS NULL',
            whereArgs: [category['nombre'], category['tipo']],
            limit: 1,
          );

          if (existing.isEmpty) {
            throw Exception(
              'No se encontró una categoría del sistema necesaria '
              'para restaurar el respaldo: ${category['nombre']}.',
            );
          }

          categoryIds[originalId] = (existing.first['id_categoria'] as num)
              .toInt();
        }
      }

      // Inserta las categorías personalizadas y registra sus nuevos IDs.
      final categories = (backupData['categories'] as List).map(
        (item) => Map<String, dynamic>.from(item as Map),
      );

      for (final category in categories) {
        final originalId = (category['id_categoria'] as num).toInt();

        final newId = await txn.insert('categoria', {
          'nombre': category['nombre'],
          'tipo': category['tipo'],
          'es_sistema': 0,
          'id_usuario': idUsuario,
        });

        categoryIds[originalId] = newId;
      }

      // Comprueba que todas las categorías referenciadas puedan resolverse.
      for (final category in categoryReferences) {
        final originalId = (category['id_categoria'] as num).toInt();

        if (!categoryIds.containsKey(originalId)) {
          throw Exception(
            'No fue posible identificar la categoría '
            '${category['nombre']} del respaldo.',
          );
        }
      }

      // Obtiene las configuraciones de ingresos fijos del respaldo.
      // Si el respaldo es antiguo, utiliza una lista vacía.
      final fixedIncomeConfigurations =
          (backupData['fixed_income_configurations'] as List? ?? []);

      // Restaura las configuraciones y registra sus nuevos identificadores.
      for (final item in fixedIncomeConfigurations) {
        final record = Map<String, dynamic>.from(item as Map);

        // Conserva el identificador original para reconstruir las relaciones.
        final originalId = (record.remove('id_configuracion') as num).toInt();

        // Asocia la configuración al perfil local actual.
        record['id_usuario'] = idUsuario;

        // Inserta la configuración y registra el nuevo identificador.
        fixedIncomeConfigurationIds[originalId] = await txn.insert(
          'ingreso_fijo_configuracion',
          record,
        );
      }

      // Obtiene las recepciones de ingresos fijos del respaldo.
      // Si el respaldo es antiguo, utiliza una lista vacía.
      final fixedIncomeReceipts =
          (backupData['fixed_income_receipts'] as List? ?? []);

      // Restaura las recepciones y reconstruye su relación
      // con las configuraciones de ingresos fijos.
      for (final item in fixedIncomeReceipts) {
        final record = Map<String, dynamic>.from(item as Map);

        // Conserva el identificador original de la recepción.
        final originalId = (record.remove('id_recepcion') as num).toInt();

        // Asigna el nuevo identificador de configuración.
        record['id_configuracion'] = _requireMappedId(
          record['id_configuracion'],
          fixedIncomeConfigurationIds,
        );

        // Inserta la recepción y registra su nuevo identificador.
        fixedIncomeReceiptIds[originalId] = await txn.insert(
          'ingreso_fijo_recepcion',
          record,
        );
      }

      // Restaura los ingresos y registra sus nuevos identificadores.
      for (final item in backupData['incomes'] as List) {
        final record = Map<String, dynamic>.from(item as Map);

        // Conserva el identificador original del respaldo.
        final originalId = (record.remove('id_ingreso') as num).toInt();

        final oldCategoryId = record['id_categoria'];

        record['id_usuario'] = idUsuario;
        record['id_categoria'] = oldCategoryId == null
            ? null
            : _requireMappedId(oldCategoryId, categoryIds);

        // Inserta el ingreso y conserva la relación entre identificadores.
        incomeIds[originalId] = await txn.insert('ingreso', record);
      }

      // Obtiene los abonos de ingresos fijos del respaldo.
      // Si el respaldo es antiguo, utiliza una lista vacía.
      final fixedIncomePayments =
          (backupData['fixed_income_payments'] as List? ?? []);

      // Restaura los abonos reconstruyendo sus relaciones.
      for (final item in fixedIncomePayments) {
        final record = Map<String, dynamic>.from(item as Map);

        // Elimina el identificador original del abono.
        record.remove('id_abono');

        // Reconstruye la relación con la recepción restaurada.
        record['id_recepcion'] = _requireMappedId(
          record['id_recepcion'],
          fixedIncomeReceiptIds,
        );

        // Reconstruye la relación con el ingreso fijo.
        record['id_ingreso_fijo'] = _requireMappedId(
          record['id_ingreso_fijo'],
          incomeIds,
        );

        // Reconstruye la relación con el ingreso adicional, si existe.
        final oldAdditionalIncomeId = record['id_ingreso_adicional'];

        record['id_ingreso_adicional'] = oldAdditionalIncomeId == null
            ? null
            : _requireMappedId(oldAdditionalIncomeId, incomeIds);

        // Inserta el abono restaurado.
        await txn.insert('ingreso_fijo_abono', record);
      }

      // Restaura las metas y registra sus nuevos identificadores.
      for (final item in backupData['goals'] as List) {
        final record = Map<String, dynamic>.from(item as Map);
        final originalId = (record.remove('id_meta') as num).toInt();

        record['id_usuario'] = idUsuario;
        goalIds[originalId] = await txn.insert('meta', record);
      }

      // Restaura las deudas y registra sus nuevos identificadores.
      for (final item in backupData['debts'] as List) {
        final record = Map<String, dynamic>.from(item as Map);
        final originalId = (record.remove('id_deuda') as num).toInt();

        record['id_usuario'] = idUsuario;
        debtIds[originalId] = await txn.insert('deuda', record);
      }

      // Restaura los gastos sin asignar todavía su pago relacionado.
      // La relación se reconstruye después de insertar los pagos.
      final pendingExpensePayments = <Map<String, dynamic>>[];

      for (final item in backupData['expenses'] as List) {
        final record = Map<String, dynamic>.from(item as Map);
        final originalId = (record.remove('id_gasto') as num).toInt();
        final oldPaymentId = record.remove('id_pago');
        final oldCategoryId = record['id_categoria'];

        record['id_usuario'] = idUsuario;
        record['id_categoria'] = _requireMappedId(oldCategoryId, categoryIds);
        record['id_pago'] = null;

        final newId = await txn.insert('gasto', record);
        expenseIds[originalId] = newId;

        // Guarda la relación original para reconstruirla más adelante.
        if (oldPaymentId != null) {
          pendingExpensePayments.add({
            'id_gasto': newId,
            'id_pago_original': oldPaymentId,
          });
        }
      }

      // Restaura las obligaciones y registra sus nuevos identificadores.
      final pendingObligationExpenses = <Map<String, dynamic>>[];

      for (final item in backupData['obligations'] as List) {
        final record = Map<String, dynamic>.from(item as Map);

        // Conserva los identificadores originales para reconstruir relaciones.
        final originalId = (record.remove('id_obligacion') as num).toInt();
        final oldExpenseId = record.remove('id_gasto_generado');
        final oldGroupId = record.remove('id_grupo_recurrencia');
        final oldCategoryId = record['id_categoria'];

        // Asigna los datos al usuario que recibe la restauración.
        record['id_usuario'] = idUsuario;
        record['id_categoria'] = oldCategoryId == null
            ? null
            : _requireMappedId(oldCategoryId, categoryIds);

        // Evita conservar temporalmente el identificador del grupo anterior.
        record['id_grupo_recurrencia'] = null;
        record['id_gasto_generado'] = null;

        // Inserta la obligación y obtiene su nuevo identificador.
        final newId = await txn.insert('obligacion', record);

        // Relaciona el ID original con el nuevo ID generado por SQLite.
        obligationIds[originalId] = newId;

        // Guarda las relaciones pendientes con gastos y recurrencias.
        if (oldExpenseId != null) {
          pendingObligationExpenses.add({
            'id_obligacion': newId,
            'id_gasto_original': oldExpenseId,
          });
        }

        if (oldGroupId != null) {
          pendingRecurrenceGroups.add({
            'id_obligacion': newId,
            'id_grupo_original': oldGroupId,
          });
        }
      }

      // Reconstruye los grupos utilizando los nuevos identificadores.
      for (final relation in pendingRecurrenceGroups) {
        final newGroupId = _requireMappedId(
          relation['id_grupo_original'],
          obligationIds,
        );

        await txn.update(
          'obligacion',
          {'id_grupo_recurrencia': newGroupId},
          where: 'id_obligacion = ?',
          whereArgs: [relation['id_obligacion']],
        );
      }

      // Restaura los presupuestos con sus categorías correspondientes.
      for (final item in backupData['budgets'] as List) {
        final record = Map<String, dynamic>.from(item as Map);
        record.remove('id_presupuesto');

        record['id_usuario'] = idUsuario;
        record['id_categoria'] = _requireMappedId(
          record['id_categoria'],
          categoryIds,
        );

        await txn.insert('presupuesto', record);
      }

      // Restaura el historial de ingresos fijos.
      for (final item in backupData['fixed_income_history'] as List) {
        final record = Map<String, dynamic>.from(item as Map);
        record.remove('id_ingreso_fijo');

        record['id_usuario'] = idUsuario;
        await txn.insert('ingreso_fijo_historico', record);
      }

      // Restaura los aportes vinculándolos con las nuevas metas.
      for (final item in backupData['contributions'] as List) {
        final record = Map<String, dynamic>.from(item as Map);
        record.remove('id_aporte');

        record['id_meta'] = _requireMappedId(record['id_meta'], goalIds);

        await txn.insert('aporte', record);
      }

      // Restaura los pagos vinculándolos con las nuevas deudas.
      for (final item in backupData['payments'] as List) {
        final record = Map<String, dynamic>.from(item as Map);
        final originalId = (record.remove('id_pago') as num).toInt();

        record['id_deuda'] = _requireMappedId(record['id_deuda'], debtIds);

        paymentIds[originalId] = await txn.insert('pago', record);
      }

      // Reconstruye las relaciones entre gastos y pagos.
      for (final relation in pendingExpensePayments) {
        final newPaymentId = _requireMappedId(
          relation['id_pago_original'],
          paymentIds,
        );

        await txn.update(
          'gasto',
          {'id_pago': newPaymentId},
          where: 'id_gasto = ?',
          whereArgs: [relation['id_gasto']],
        );
      }

      // Reconstruye las relaciones entre obligaciones y gastos.
      for (final relation in pendingObligationExpenses) {
        final newExpenseId = _requireMappedId(
          relation['id_gasto_original'],
          expenseIds,
        );

        await txn.update(
          'obligacion',
          {'id_gasto_generado': newExpenseId},
          where: 'id_obligacion = ?',
          whereArgs: [relation['id_obligacion']],
        );
      }

      // Restaura las notificaciones sin referencias a IDs antiguos.
      for (final item in backupData['notifications'] as List) {
        final record = Map<String, dynamic>.from(item as Map);
        record.remove('id_notificacion');

        record['id_usuario'] = idUsuario;
        record['id_evento_origen'] = null;

        await txn.insert('notificacion', record);
      }

      // Actualiza exclusivamente las preferencias permitidas.
      // No modifica el correo, nombre, contraseña ni fecha de registro.
      final preferences = Map<String, dynamic>.from(
        backupData['user_preferences'] as Map,
      );

      const allowedPreferences = [
        'idioma',
        'tema',
        'tamano_texto',
        'alto_contraste',
        'notificaciones_activas',
        'notificaciones_metas',
        'notificaciones_deudas',
        'notificaciones_obligaciones',
      ];

      final preferenceValues = <String, dynamic>{};

      for (final field in allowedPreferences) {
        if (preferences.containsKey(field)) {
          preferenceValues[field] = preferences[field];
        }
      }

      if (preferenceValues.isNotEmpty) {
        await txn.update(
          'usuario',
          preferenceValues,
          where: 'id_usuario = ?',
          whereArgs: [idUsuario],
        );
      }
    });
  }

  /// Obtiene el nuevo identificador asociado a un ID del respaldo.
  ///
  /// Si no existe la relación, interrumpe la restauración para
  /// evitar guardar registros con referencias incorrectas.
  int _requireMappedId(dynamic originalId, Map<int, int> idMap) {
    if (originalId == null) {
      throw const FormatException(
        'El respaldo contiene una referencia obligatoria vacía.',
      );
    }

    final oldId = (originalId as num).toInt();
    final newId = idMap[oldId];

    if (newId == null) {
      throw FormatException(
        'No fue posible reconstruir la relación del registro $oldId.',
      );
    }

    return newId;
  }
}
