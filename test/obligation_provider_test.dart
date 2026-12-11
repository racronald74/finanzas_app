import 'package:flutter_test/flutter_test.dart';

import 'package:finanzas_app/providers/obligation_provider.dart';

import 'package:finanzas_app/data/models/obligation_model.dart';
import 'package:finanzas_app/data/models/projected_cycle_model.dart';

import 'package:finanzas_app/data/services/obligation_service.dart';
import 'package:finanzas_app/data/services/projected_cash_flow_service.dart';

/// Servicio simulado para las pruebas del Provider.
class FakeObligationService extends ObligationService {
  List<ObligationModel> obligations = [];

  @override
  Future<List<ObligationModel>> getObligationsByUser(int idUsuario) async {
    return obligations;
  }
}

/// Servicio simulado para calcular ciclos proyectados.
class FakeProjectedCashFlowService extends ProjectedCashFlowService {
  List<ProjectedCycleModel> cycles = [];

  int? lastUserId;

  @override
  Future<List<ProjectedCycleModel>> getProjectedCycles({
    required int idUsuario,
    DateTime? referenceDate,
    int numberOfCycles = 6,
  }) async {
    lastUserId = idUsuario;
    return cycles;
  }
}

void main() {
  late FakeObligationService obligationService;
  late FakeProjectedCashFlowService projectedCashFlowService;
  late ObligationProvider provider;

  const idUsuario = 1;

  /// Construye una obligación para las pruebas.
  ObligationModel createObligation({
    required String nombre,
    required double monto,
    required String estado,
  }) {
    return ObligationModel(
      idObligacion: 1,
      nombre: nombre,
      monto: monto,
      idCategoria: 1,
      fechaVencimiento: '2026-12-15',
      recordatorio: false,
      estado: estado,
      esRecurrente: false,
      diaVencimiento: null,
      idUsuario: idUsuario,
      idGastoGenerado: null,
      fechaRegistro: '2026-12-01',
      frecuencia: null,
    );
  }

  /// Construye un ciclo proyectado para las pruebas.
  ProjectedCycleModel createCycle({
    double realBalance = 1000000,
    double expectedIncome = 0,
    double pendingCommitments = 0,
    DateTime? startDate,
    DateTime? endDate,
  }) {
    final today = DateTime.now();

    return ProjectedCycleModel(
      startDate: startDate ?? today.subtract(const Duration(days: 5)),
      endDate: endDate ?? today.add(const Duration(days: 5)),
      realBalance: realBalance,
      expectedIncome: expectedIncome,
      pendingCommitments: pendingCommitments,
    );
  }

  setUp(() {
    obligationService = FakeObligationService();
    projectedCashFlowService = FakeProjectedCashFlowService();

    // Inyecta los servicios simulados en el Provider.
    provider = ObligationProvider(
      obligationService: obligationService,
      projectedCashFlowService: projectedCashFlowService,
    );
  });

  group('ObligationProvider', () {
    test('Carga correctamente los ciclos proyectados', () async {
      projectedCashFlowService.cycles = [
        createCycle(pendingCommitments: 300000),
      ];

      await provider.loadProjectedCycles(idUsuario);

      expect(provider.projectedCycles.length, 1);
      expect(provider.projectedCycles.first.pendingCommitments, 300000);
      expect(projectedCashFlowService.lastUserId, idUsuario);
      expect(provider.isLoadingProjectedCycles, false);
    });

    test('Conserva el total de obligaciones pendientes', () async {
      obligationService.obligations = [
        createObligation(
          nombre: 'Internet',
          monto: 100000,
          estado: ObligationService.estadoPendiente,
        ),
        createObligation(
          nombre: 'Arriendo',
          monto: 800000,
          estado: ObligationService.estadoPagada,
        ),
      ];

      projectedCashFlowService.cycles = [
        createCycle(pendingCommitments: 100000),
      ];

      await provider.loadObligations(idUsuario);
      await provider.loadProjectedCycles(idUsuario);

      // El ciclo contiene una obligación pendiente y una pagada.
      expect(provider.pendingObligations.length, 1);
      expect(provider.paidObligations.length, 1);
      expect(provider.totalPending, 100000);
      expect(provider.totalCommitted, 100000);
    });

    test(
      'Incluye obligaciones y cuotas de deuda en el total comprometido',
      () async {
        obligationService.obligations = [
          createObligation(
            nombre: 'Internet',
            monto: 100000,
            estado: ObligationService.estadoPendiente,
          ),
        ];

        // El ciclo actual contiene una obligación y una cuota de deuda.
        projectedCashFlowService.cycles = [
          createCycle(pendingCommitments: 400000),
        ];

        await provider.loadObligations(idUsuario);
        await provider.loadProjectedCycles(idUsuario);

        // El total debe coincidir con los compromisos del ciclo actual.
        expect(provider.totalCommitted, 400000);
      },
    );

    test('No incluye compromisos correspondientes a ciclos futuros', () async {
      final today = DateTime.now();

      // Se coloca primero el ciclo futuro para comprobar
      // que el Provider identifica el ciclo por sus fechas.
      projectedCashFlowService.cycles = [
        createCycle(
          pendingCommitments: 900000,
          startDate: today.add(const Duration(days: 6)),
          endDate: today.add(const Duration(days: 35)),
        ),
        createCycle(pendingCommitments: 400000),
      ];

      await provider.loadProjectedCycles(idUsuario);

      expect(provider.totalCommitted, 400000);
    });

    test(
      'Devuelve cero cuando no existe un ciclo para la fecha actual',
      () async {
        final today = DateTime.now();

        projectedCashFlowService.cycles = [
          createCycle(
            pendingCommitments: 900000,
            startDate: today.add(const Duration(days: 10)),
            endDate: today.add(const Duration(days: 40)),
          ),
        ];

        await provider.loadProjectedCycles(idUsuario);

        expect(provider.totalCommitted, 0);
      },
    );

    test('Limpia las obligaciones y los ciclos proyectados', () async {
      obligationService.obligations = [
        createObligation(
          nombre: 'Internet',
          monto: 100000,
          estado: ObligationService.estadoPendiente,
        ),
      ];

      projectedCashFlowService.cycles = [
        createCycle(pendingCommitments: 100000),
      ];

      await provider.loadObligations(idUsuario);
      await provider.loadProjectedCycles(idUsuario);

      provider.clearData();

      expect(provider.obligations, isEmpty);
      expect(provider.projectedCycles, isEmpty);
      expect(provider.isLoading, false);
      expect(provider.isLoadingProjectedCycles, false);
      expect(provider.errorMessage, isEmpty);
    });
  });
}
