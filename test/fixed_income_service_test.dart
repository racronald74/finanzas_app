import 'package:flutter_test/flutter_test.dart';

import 'package:finanzas_app/data/models/fixed_income_config_model.dart';
import 'package:finanzas_app/data/models/fixed_income_receipt_model.dart';
import 'package:finanzas_app/data/repositories/fixed_income_repository.dart';
import 'package:finanzas_app/data/services/fixed_income_service.dart';

// Repositorio simulado para ejecutar pruebas sin utilizar SQLite.
class FakeFixedIncomeRepository extends FixedIncomeRepository {
  FixedIncomeConfigModel? activeConfig;

  final List<FixedIncomeReceiptModel> receipts = [];

  // Permite simular fechas cuya inserción es ignorada por SQLite.
  final Set<String> ignoredDates = {};

  int insertCalls = 0;

  @override
  Future<FixedIncomeConfigModel?> getActiveConfig(int idUsuario) async {
    return activeConfig;
  }

  // Simula el registro de una configuración sin utilizar SQLite.
  @override
  Future<int> insertConfig(FixedIncomeConfigModel config) async {
    return 1;
  }

  @override
  Future<List<FixedIncomeReceiptModel>> getReceiptsByConfig(
    int idConfiguracion,
  ) async {
    return receipts
        .where((receipt) => receipt.idConfiguracion == idConfiguracion)
        .toList();
  }

  @override
  Future<int> insertReceipt(FixedIncomeReceiptModel receipt) async {
    insertCalls++;

    // Simula una inserción ignorada por duplicidad.
    if (ignoredDates.contains(receipt.fechaProgramadaOriginal)) {
      return -1;
    }

    // Evita insertar fechas que ya existen.
    final alreadyExists = receipts.any(
      (existing) =>
          existing.idConfiguracion == receipt.idConfiguracion &&
          existing.fechaProgramadaOriginal == receipt.fechaProgramadaOriginal,
    );

    if (alreadyExists) return -1;

    receipts.add(receipt);

    // Devuelve un identificador simulado.
    return receipts.length;
  }
}

void main() {
  late FakeFixedIncomeRepository repository;
  late FixedIncomeService service;

  // Configuración inicial para las pruebas.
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
      monto: 100000,
      periodicidad: periodicidad,
      fechaInicio: fechaInicio,
      fechaFin: fechaFin,
      fechaReferencia: fechaReferencia,
      diaPago1: null,
      diaPago2: diaPago2,
    );
  }

  setUp(() {
    repository = FakeFixedIncomeRepository();
    service = FixedIncomeService(repository: repository);
  });

  group('FixedIncomeService - Generación de recepciones', () {
    test('Genera correctamente las recepciones semanales', () async {
      repository.activeConfig = createConfig();

      final generated = await service.generateDueReceipts(
        1,
        hasta: DateTime(2026, 1, 20),
      );

      expect(generated, 3);

      expect(
        repository.receipts.map((receipt) => receipt.fechaProgramadaOriginal),
        ['2026-01-05', '2026-01-12', '2026-01-19'],
      );
    });

    test('Genera correctamente las recepciones mensuales', () async {
      repository.activeConfig = createConfig(
        periodicidad: 'MENSUAL',
        fechaReferencia: '2026-01-31',
      );

      final generated = await service.generateDueReceipts(
        1,
        hasta: DateTime(2026, 3, 31),
      );

      expect(generated, 3);

      expect(
        repository.receipts.map((receipt) => receipt.fechaProgramadaOriginal),
        ['2026-01-31', '2026-02-28', '2026-03-31'],
      );
    });

    test('Genera recepciones cada 14 días', () async {
      repository.activeConfig = createConfig(
        periodicidad: 'QUINCENAL_14_DIAS',
        fechaReferencia: '2026-01-05',
      );

      final generated = await service.generateDueReceipts(
        1,
        hasta: DateTime(2026, 2, 2),
      );

      expect(generated, 3);

      expect(
        repository.receipts.map((receipt) => receipt.fechaProgramadaOriginal),
        ['2026-01-05', '2026-01-19', '2026-02-02'],
      );
    });

    test('Genera dos recepciones por mes según días calendario', () async {
      repository.activeConfig = createConfig(
        periodicidad: 'QUINCENAL_CALENDARIO',
        fechaReferencia: '2026-01-05',
        diaPago2: 20,
      );

      final generated = await service.generateDueReceipts(
        1,
        hasta: DateTime(2026, 3, 20),
      );

      expect(generated, 6);

      expect(
        repository.receipts.map((receipt) => receipt.fechaProgramadaOriginal),
        [
          '2026-01-05',
          '2026-01-20',
          '2026-02-05',
          '2026-02-20',
          '2026-03-05',
          '2026-03-20',
        ],
      );
    });

    test('Ajusta el segundo día al último día del mes', () async {
      repository.activeConfig = createConfig(
        periodicidad: 'QUINCENAL_CALENDARIO',
        fechaReferencia: '2026-01-15',
        diaPago2: 31,
      );

      final generated = await service.generateDueReceipts(
        1,
        hasta: DateTime(2026, 2, 28),
      );

      expect(generated, 4);

      expect(
        repository.receipts.map((receipt) => receipt.fechaProgramadaOriginal),
        ['2026-01-15', '2026-01-31', '2026-02-15', '2026-02-28'],
      );
    });

    test(
      'No duplica recepciones cuando los días coinciden en febrero',
      () async {
        repository.activeConfig = createConfig(
          periodicidad: 'QUINCENAL_CALENDARIO',
          fechaReferencia: '2026-01-30',
          diaPago2: 31,
        );

        final generated = await service.generateDueReceipts(
          1,
          hasta: DateTime(2026, 3, 31),
        );

        expect(generated, 5);

        expect(
          repository.receipts.map((receipt) => receipt.fechaProgramadaOriginal),
          [
            '2026-01-30',
            '2026-01-31',
            '2026-02-28',
            '2026-03-30',
            '2026-03-31',
          ],
        );
      },
    );

    test('No genera recepciones que ya existen', () async {
      repository.activeConfig = createConfig();

      // Registra previamente una recepción.
      repository.receipts.add(
        FixedIncomeReceiptModel(
          idConfiguracion: 1,
          fechaProgramadaOriginal: '2026-01-05',
          fechaProgramada: '2026-01-05',
          montoEsperado: 100000,
        ),
      );

      final generated = await service.generateDueReceipts(
        1,
        hasta: DateTime(2026, 1, 12),
      );

      expect(generated, 1);
      expect(repository.receipts.length, 2);
    });

    test('No cuenta las inserciones ignoradas', () async {
      repository.activeConfig = createConfig();

      // Simula que SQLite ignora la inserción por duplicidad.
      repository.ignoredDates.add('2026-01-05');

      final generated = await service.generateDueReceipts(
        1,
        hasta: DateTime(2026, 1, 5),
      );

      expect(generated, 0);
      expect(repository.insertCalls, 1);
      expect(repository.receipts, isEmpty);
    });
  });

  group('FixedIncomeService - Validación de fechas', () {
    test('Rechaza una fecha de referencia anterior al inicio', () async {
      final config = createConfig(
        fechaInicio: '2026-01-10',
        fechaReferencia: '2026-01-09',
      );

      await expectLater(service.createConfig(config), throwsArgumentError);
    });

    test('Rechaza una fecha de referencia posterior al final', () async {
      final config = createConfig(
        fechaInicio: '2026-01-01',
        fechaReferencia: '2026-01-11',
        fechaFin: '2026-01-10',
      );

      await expectLater(service.createConfig(config), throwsArgumentError);
    });
  });
}
