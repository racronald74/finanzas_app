import 'package:flutter_test/flutter_test.dart';

import 'package:finanzas_app/data/models/fixed_income_config_model.dart';
import 'package:finanzas_app/data/services/fixed_income_service.dart';

void main() {
  late FixedIncomeService service;

  // Construye configuraciones para las diferentes periodicidades.
  FixedIncomeConfigModel createConfig({
    String periodicidad = 'SEMANAL',
    String fechaInicio = '2026-01-01',
    String fechaReferencia = '2026-01-05',
    String? fechaFin,
    int? diaPago2,
  }) {
    return FixedIncomeConfigModel(
      idConfiguracion: 1,
      idUsuario: 1,
      monto: 1000000,
      periodicidad: periodicidad,
      fechaInicio: fechaInicio,
      fechaFin: fechaFin,
      fechaReferencia: fechaReferencia,
      diaPago1: null,
      diaPago2: diaPago2,
    );
  }

  setUp(() {
    service = FixedIncomeService();
  });

  group('FixedIncomeService - Fechas programadas', () {
    test('Calcula correctamente las fechas semanales', () async {
      final config = createConfig();

      final dates = await service.getScheduledDates(
        config,
        desde: DateTime(2026, 1, 1),
        hasta: DateTime(2026, 1, 20),
      );

      expect(dates, [
        DateTime(2026, 1, 5),
        DateTime(2026, 1, 12),
        DateTime(2026, 1, 19),
      ]);
    });

    test('Calcula correctamente las fechas cada 14 días', () async {
      final config = createConfig(periodicidad: 'QUINCENAL_14_DIAS');

      final dates = await service.getScheduledDates(
        config,
        desde: DateTime(2026, 1, 1),
        hasta: DateTime(2026, 2, 2),
      );

      expect(dates, [
        DateTime(2026, 1, 5),
        DateTime(2026, 1, 19),
        DateTime(2026, 2, 2),
      ]);
    });

    test('Calcula las dos recepciones mensuales por calendario', () async {
      final config = createConfig(
        periodicidad: 'QUINCENAL_CALENDARIO',
        fechaReferencia: '2026-01-05',
        diaPago2: 20,
      );

      final dates = await service.getScheduledDates(
        config,
        desde: DateTime(2026, 1, 1),
        hasta: DateTime(2026, 3, 20),
      );

      expect(dates, [
        DateTime(2026, 1, 5),
        DateTime(2026, 1, 20),
        DateTime(2026, 2, 5),
        DateTime(2026, 2, 20),
        DateTime(2026, 3, 5),
        DateTime(2026, 3, 20),
      ]);
    });

    test('Ajusta la recepción mensual al último día del mes', () async {
      final config = createConfig(
        periodicidad: 'MENSUAL',
        fechaReferencia: '2026-01-31',
      );

      final dates = await service.getScheduledDates(
        config,
        desde: DateTime(2026, 1, 1),
        hasta: DateTime(2026, 3, 31),
      );

      expect(dates, [
        DateTime(2026, 1, 31),
        DateTime(2026, 2, 28),
        DateTime(2026, 3, 31),
      ]);
    });

    test('Respeta la fecha de finalización de la configuración', () async {
      final config = createConfig(
        periodicidad: 'MENSUAL',
        fechaFin: '2026-02-05',
      );

      final dates = await service.getScheduledDates(
        config,
        desde: DateTime(2026, 1, 1),
        hasta: DateTime(2026, 3, 31),
      );

      expect(dates, [DateTime(2026, 1, 5), DateTime(2026, 2, 5)]);
    });

    test('No calcula fechas anteriores a la primera recepción', () async {
      final config = createConfig();

      final dates = await service.getScheduledDates(
        config,
        desde: DateTime(2026, 1, 1),
        hasta: DateTime(2026, 1, 4),
      );

      expect(dates, isEmpty);
    });

    test('Devuelve una lista vacía cuando el rango está invertido', () async {
      final config = createConfig();

      final dates = await service.getScheduledDates(
        config,
        desde: DateTime(2026, 1, 20),
        hasta: DateTime(2026, 1, 1),
      );

      expect(dates, isEmpty);
    });
  });
}
