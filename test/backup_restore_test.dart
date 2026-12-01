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
  });
}
