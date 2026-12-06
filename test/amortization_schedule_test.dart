import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:finanzas_app/data/database/database_helper.dart';
import 'package:finanzas_app/data/models/debt_model.dart';
import 'package:finanzas_app/data/models/debt_payment_model.dart';
import 'package:finanzas_app/data/services/debt_service.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late DatabaseHelper databaseHelper;
  late DebtService service;

  setUp(() async {
    final database = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
    );
    databaseHelper = DatabaseHelper.forTesting(database);
    await databaseHelper.initializeForTesting();
    service = DebtService();
  });

  tearDown(() async {
    await databaseHelper.close();
  });

  /// Crea una deuda de prueba con sistema francés y doce cuotas.
  Future<int> createDebt() {
    return service.createDebt(
      const DebtModel(
        acreedor: 'Banco de prueba',
        montoTotal: 1200000,
        saldoPendiente: 1200000,
        tasaInteresEA: 24,
        plazo: 12,
        fechaInicio: '2026-01-31',
        recordatorio: false,
        estado: 'Activa',
        idUsuario: 1,
        fechaRegistro: '2026-01-31',
      ),
    );
  }

  group('Calendario de amortización persistido', () {
    test('genera y persiste una cuota por cada mes del plazo', () async {
      final debtId = await createDebt();
      final schedule = await service.getAmortizationSchedule(debtId);

      expect(schedule, hasLength(12));
      expect(schedule.first.numeroCuota, 1);
      expect(schedule.first.fechaVencimiento, '2026-02-28');
      expect(schedule.last.numeroCuota, 12);
      expect(schedule.last.saldoCapitalFinal, 0);
      expect(schedule.every((item) => item.estado == 'PENDIENTE'), isTrue);
    });

    test('un pago parcial actualiza la primera cuota sin eliminarla', () async {
      final debtId = await createDebt();

      await service.registerPayment(
        const DebtPaymentModel(
          monto: 10000,
          fecha: '2026-02-28',
          idDeuda: 1,
          fechaRegistro: '2026-02-28',
        ).copyWith(idDeuda: debtId),
      );

      final schedule = await service.getAmortizationSchedule(debtId);
      expect(schedule, hasLength(12));
      expect(schedule.first.estado, 'PARCIAL');
      expect(schedule.first.montoPagado, 10000);
    });

    test(
      'un abono extraordinario reemplaza solo las cuotas pendientes',
      () async {
        final debtId = await createDebt();
        final before = await service.getAmortizationSchedule(debtId);

        await service.registerExtraordinaryPayment(
          DebtPaymentModel(
            monto: 200000,
            fecha: '2026-02-15',
            idDeuda: debtId,
            fechaRegistro: '2026-02-15',
            opcionAbono: 'REDUCIR_PLAZO',
          ),
        );

        final after = await service.getAmortizationSchedule(debtId);
        expect(after, isNotEmpty);
        expect(after.length, lessThan(before.length));
        expect(after.first.fechaVencimiento, '2026-02-28');
      },
    );

    test(
      'recrea el calendario si una deuda existente no tiene cuotas',
      () async {
        final debtId = await createDebt();
        final db = await databaseHelper.database;
        await db.delete(
          'cuota_amortizacion',
          where: 'id_deuda = ?',
          whereArgs: [debtId],
        );

        final schedule = await service.getAmortizationSchedule(debtId);

        expect(schedule, isNotEmpty);
        expect(schedule.every((item) => item.estado == 'PENDIENTE'), isTrue);
      },
    );
  });
}
