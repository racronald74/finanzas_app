import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:finanzas_app/data/database/database_helper.dart';
import 'package:finanzas_app/data/repositories/obligation_repository.dart';

void main() {
  // Inicializa SQLite para ejecutar pruebas en memoria.
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late DatabaseHelper databaseHelper;
  late ObligationRepository obligationRepository;

  // Prepara una base de datos independiente para cada prueba.
  setUp(() async {
    final database = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
    );

    // Activa las claves foráneas.
    await database.execute('PRAGMA foreign_keys = ON');

    databaseHelper = DatabaseHelper.forTesting(database);
    await databaseHelper.initializeForTesting();

    obligationRepository = ObligationRepository();
  });

  // Cierra la conexión después de cada prueba.
  tearDown(() async {
    await databaseHelper.close();
  });

  // Crea un usuario de prueba.
  Future<int> createUser(String name, String email) async {
    final db = await databaseHelper.database;

    return db.insert('usuario', {
      'nombre': name,
      'correo': email,
      'contrasena': 'hash_de_prueba',
      'fecha_registro': '2026-11-30',
    });
  }

  test('Desactiva las recurrencias únicamente del usuario indicado', () async {
    // Arrange: crea dos usuarios independientes.
    final userA = await createUser('Usuario A', 'a@test.com');
    final userB = await createUser('Usuario B', 'b@test.com');

    final db = await databaseHelper.database;

    // Ambos usuarios tienen obligaciones con el mismo grupo.
    const recurrenceGroupId = 500;

    for (final userId in [userA, userB]) {
      await db.insert('obligacion', {
        'nombre': 'Pago recurrente',
        'monto': 100000.0,
        'fecha_vencimiento': '2026-12-05',
        'id_usuario': userId,
        'id_grupo_recurrencia': recurrenceGroupId,
        'recurrencia_activa': 1,
        'es_recurrente': 1,
      });
    }

    // Act: desactiva el grupo únicamente para el usuario A.
    await obligationRepository.deactivateRecurrenceGroup(
      idGrupoRecurrencia: recurrenceGroupId,
      idUsuario: userA,
    );

    // Assert: las obligaciones del usuario A quedan desactivadas.
    final obligationsA = await db.query(
      'obligacion',
      where: 'id_usuario = ?',
      whereArgs: [userA],
    );

    expect(obligationsA, hasLength(1));
    expect(obligationsA.first['recurrencia_activa'], 0);

    // Assert: las obligaciones del usuario B siguen activas.
    final obligationsB = await db.query(
      'obligacion',
      where: 'id_usuario = ?',
      whereArgs: [userB],
    );

    expect(obligationsB, hasLength(1));
    expect(obligationsB.first['recurrencia_activa'], 1);
  });
}
