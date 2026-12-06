import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:finanzas_app/data/database/database_helper.dart';
import 'package:finanzas_app/data/models/amortization_installment_model.dart';
import 'package:finanzas_app/data/repositories/amortization_schedule_repository.dart';

void main() {
  // Inicializa SQLite para las pruebas.
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late DatabaseHelper databaseHelper;
  late AmortizationScheduleRepository repository;

  late int debtId;
  late int secondDebtId;
  late int otherUserDebtId;

  setUp(() async {
    // Crea una base de datos temporal en memoria.
    final database = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
    );

    databaseHelper = DatabaseHelper.forTesting(database);
    await databaseHelper.initializeForTesting();

    repository = AmortizationScheduleRepository();

    // Inserta dos usuarios de prueba.
    final db = await databaseHelper.database;

    final userId = await db.insert('usuario', {
      'nombre': 'Usuario de prueba',
      'correo': 'usuario@test.com',
      'contrasena': '123456',
      'fecha_registro': '2026-01-01',
    });

    final otherUserId = await db.insert('usuario', {
      'nombre': 'Otro usuario',
      'correo': 'otro@test.com',
      'contrasena': '123456',
      'fecha_registro': '2026-01-01',
    });

    // Crea dos deudas para el primer usuario.
    debtId = await _insertDebt(db, userId);
    secondDebtId = await _insertDebt(db, userId);

    // Crea una deuda para el segundo usuario.
    otherUserDebtId = await _insertDebt(db, otherUserId);
  });

  tearDown(() async {
    // Cierra la base de datos temporal.
    await databaseHelper.close();
  });

  group('AmortizationScheduleRepository', () {
    test('incluye cuotas pendientes y parciales', () async {
      final db = await databaseHelper.database;

      await _insertInstallment(
        db,
        debtId: debtId,
        number: 1,
        date: '2026-02-28',
        status: 'PENDIENTE',
      );

      await _insertInstallment(
        db,
        debtId: debtId,
        number: 2,
        date: '2026-03-28',
        status: 'PARCIAL',
        paid: 50000,
      );

      final result = await repository.getOutstandingByUser(1);

      expect(result, hasLength(2));
      expect(
        result.map((item) => item.estado).toList(),
        containsAll(['PENDIENTE', 'PARCIAL']),
      );
    });

    test('excluye las cuotas pagadas', () async {
      final db = await databaseHelper.database;

      await _insertInstallment(
        db,
        debtId: debtId,
        number: 1,
        date: '2026-02-28',
        status: 'PAGADA',
        paid: 100000,
      );

      await _insertInstallment(
        db,
        debtId: debtId,
        number: 2,
        date: '2026-03-28',
        status: 'PENDIENTE',
      );

      final result = await repository.getOutstandingByUser(1);

      expect(result, hasLength(1));
      expect(result.first.estado, 'PENDIENTE');
    });

    test('excluye cuotas de deudas pagadas', () async {
      final db = await databaseHelper.database;

      await db.update(
        'deuda',
        {'estado': 'Pagada'},
        where: 'id_deuda = ?',
        whereArgs: [debtId],
      );

      await _insertInstallment(
        db,
        debtId: debtId,
        number: 1,
        date: '2026-02-28',
        status: 'PENDIENTE',
      );

      await _insertInstallment(
        db,
        debtId: secondDebtId,
        number: 1,
        date: '2026-03-28',
        status: 'PENDIENTE',
      );

      final result = await repository.getOutstandingByUser(1);

      expect(result, hasLength(1));
      expect(result.first.idDeuda, secondDebtId);
    });

    test('filtra las cuotas según el usuario', () async {
      final db = await databaseHelper.database;

      await _insertInstallment(
        db,
        debtId: debtId,
        number: 1,
        date: '2026-02-28',
        status: 'PENDIENTE',
      );

      await _insertInstallment(
        db,
        debtId: otherUserDebtId,
        number: 1,
        date: '2026-02-28',
        status: 'PENDIENTE',
      );

      final result = await repository.getOutstandingByUser(1);

      expect(result, hasLength(1));
      expect(result.first.idDeuda, debtId);
    });

    test('ordena por vencimiento y número de cuota', () async {
      final db = await databaseHelper.database;

      await _insertInstallment(
        db,
        debtId: debtId,
        number: 2,
        date: '2026-03-28',
        status: 'PENDIENTE',
      );

      await _insertInstallment(
        db,
        debtId: secondDebtId,
        number: 1,
        date: '2026-02-28',
        status: 'PENDIENTE',
      );

      await _insertInstallment(
        db,
        debtId: debtId,
        number: 1,
        date: '2026-02-28',
        status: 'PENDIENTE',
      );

      final result = await repository.getOutstandingByUser(1);

      expect(result, hasLength(3));
      expect(result.map((item) => item.fechaVencimiento).toList(), [
        '2026-02-28',
        '2026-02-28',
        '2026-03-28',
      ]);

      // Para fechas iguales, verifica el orden por número de cuota.
      expect(
        result
            .where((item) => item.fechaVencimiento == '2026-02-28')
            .map((item) => item.numeroCuota)
            .toList(),
        [1, 1],
      );
    });
  });
}

/// Inserta una deuda de prueba y devuelve su identificador.
Future<int> _insertDebt(Database db, int userId) async {
  return db.insert('deuda', {
    'acreedor': 'Banco de prueba',
    'monto_total': 1200000,
    'saldo_pendiente': 1200000,
    'saldo_capital': 1200000,
    'capital_inicio_periodo': 1200000,
    'intereses_pendientes': 0,
    'tasa_interes_ea': 24,
    'cuota_mensual': 120000,
    'plazo': 12,
    'fecha_inicio': '2026-01-31',
    'recordatorio': 0,
    'estado': 'Activa',
    'id_usuario': userId,
    'fecha_registro': '2026-01-31',
  });
}

/// Inserta una cuota de amortización para las pruebas.
Future<void> _insertInstallment(
  Database db, {
  required int debtId,
  required int number,
  required String date,
  required String status,
  double paid = 0,
}) async {
  await db.insert(
    'cuota_amortizacion',
    AmortizationInstallmentModel(
      idDeuda: debtId,
      numeroCuota: number,
      fechaVencimiento: date,
      capitalInicial: 100000,
      interesProgramado: 10000,
      abonoCapitalProgramado: 90000,
      valorCuota: 100000,
      saldoCapitalFinal: 0,
      montoPagado: paid,
      interesesPagados: 0,
      abonoCapitalPagado: 0,
      estado: status,
    ).toMap(),
  );
}
