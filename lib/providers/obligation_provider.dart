import 'package:flutter/material.dart';

import '../data/models/obligation_model.dart';
import '../data/services/obligation_service.dart';

// Modelo que representa cada ciclo del flujo de caja proyectado.
import '../data/models/projected_cycle_model.dart';

// Servicio encargado de calcular los ciclos proyectados.
import '../data/services/projected_cash_flow_service.dart';

/// Provider encargado de administrar el estado
/// del módulo Obligaciones.
///
/// Es el intermediario entre la interfaz y el
/// servicio de Obligaciones.
class ObligationProvider extends ChangeNotifier {
  /// Servicio del módulo Obligaciones.
  final ObligationService _obligationService;

  /// Servicio encargado de calcular el flujo de caja proyectado.
  final ProjectedCashFlowService _projectedCashFlowService;

  /// Permite inyectar servicios simulados durante las pruebas.
  /// Si no se proporcionan, utiliza los servicios reales.
  ObligationProvider({
    ObligationService? obligationService,
    ProjectedCashFlowService? projectedCashFlowService,
  }) : _obligationService = obligationService ?? ObligationService(),
       _projectedCashFlowService =
           projectedCashFlowService ?? ProjectedCashFlowService();

  /// Lista de obligaciones del usuario.
  List<ObligationModel> _obligations = [];

  /// Indica si existe una operación en ejecución.
  bool _isLoading = false;

  /// Mensaje de error para mostrar en pantalla.
  String _errorMessage = '';

  /// Lista de ciclos del flujo de caja proyectado.
  List<ProjectedCycleModel> _projectedCycles = [];

  /// Indica si se están calculando los ciclos proyectados.
  bool _isLoadingProjectedCycles = false;

  /// Lectura pública de las obligaciones.
  List<ObligationModel> get obligations => _obligations;

  /// Estado de carga.
  bool get isLoading => _isLoading;

  /// Último mensaje de error.
  String get errorMessage => _errorMessage;

  /// Consulta pública de los ciclos proyectados.
  List<ProjectedCycleModel> get projectedCycles => _projectedCycles;

  /// Estado de carga del flujo proyectado.
  bool get isLoadingProjectedCycles => _isLoadingProjectedCycles;

  /// Registrar una nueva obligación.
  Future<bool> createObligation(ObligationModel obligation) async {
    _isLoading = true;
    _errorMessage = '';
    notifyListeners();

    try {
      await _obligationService.createObligation(obligation);

      await loadObligations(obligation.idUsuario);

      _isLoading = false;
      notifyListeners();

      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _isLoading = false;
      notifyListeners();

      return false;
    }
  }

  /// Obtener las obligaciones del usuario.
  Future<void> loadObligations(int idUsuario) async {
    _obligations = await _obligationService.getObligationsByUser(idUsuario);

    notifyListeners();
  }

  /// Consulta los ciclos del flujo de caja proyectado del usuario.
  Future<void> loadProjectedCycles(int idUsuario) async {
    // Activa el indicador de carga.
    _isLoadingProjectedCycles = true;
    _errorMessage = '';
    notifyListeners();

    try {
      // Solicita al servicio los ciclos proyectados.
      _projectedCycles = await _projectedCashFlowService.getProjectedCycles(
        idUsuario: idUsuario,
      );
    } catch (e) {
      // Conserva el mensaje si ocurre un error durante la consulta.
      _errorMessage = e.toString();
    } finally {
      // Finaliza la carga y actualiza los widgets suscritos.
      _isLoadingProjectedCycles = false;
      notifyListeners();
    }
  }

  /// Obtiene una obligación específica mediante su identificador.
  ///
  /// Delega la consulta al servicio y devuelve el modelo encontrado.
  Future<ObligationModel?> getObligationById(int idObligacion) async {
    try {
      return await _obligationService.getObligationById(idObligacion);
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();

      return null;
    }
  }

  /// Actualizar una obligación existente.
  Future<bool> updateObligation(ObligationModel obligation) async {
    try {
      await _obligationService.updateObligation(obligation);

      await loadObligations(obligation.idUsuario);

      return true;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();

      return false;
    }
  }

  /// Eliminar una obligación.
  Future<void> deleteObligation(int idObligacion, int idUsuario) async {
    await _obligationService.deleteObligation(idObligacion);

    await loadObligations(idUsuario);
  }

  /// Obligaciones pendientes.
  List<ObligationModel> get pendingObligations {
    return _obligations
        .where(
          (obligation) =>
              obligation.estado == ObligationService.estadoPendiente,
        )
        .toList();
  }

  /// Obligaciones pagadas.
  List<ObligationModel> get paidObligations {
    return _obligations
        .where(
          (obligation) => obligation.estado == ObligationService.estadoPagada,
        )
        .toList();
  }

  /// Total de obligaciones pendientes.
  double get totalPending {
    double total = 0;

    for (final obligation in pendingObligations) {
      total += obligation.monto;
    }

    return total;
  }

  /// Obtiene el ciclo proyectado que contiene la fecha actual.
  ProjectedCycleModel? get currentProjectedCycle {
    // Compara únicamente las fechas, sin considerar las horas.
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    for (final cycle in _projectedCycles) {
      final startDate = DateTime(
        cycle.startDate.year,
        cycle.startDate.month,
        cycle.startDate.day,
      );

      final endDate = DateTime(
        cycle.endDate.year,
        cycle.endDate.month,
        cycle.endDate.day,
      );

      // Comprueba si la fecha actual pertenece al ciclo.
      if (!today.isBefore(startDate) && !today.isAfter(endDate)) {
        return cycle;
      }
    }

    return null;
  }

  /// Total comprometido correspondiente al ciclo actual.
  ///
  /// Incluye obligaciones y cuotas de deuda pendientes,
  /// según el cálculo realizado por ProjectedCashFlowService.
  double get totalCommitted {
    return currentProjectedCycle?.pendingCommitments ?? 0;
  }

  /// Total de obligaciones pagadas.
  double get totalPaid {
    double total = 0;

    for (final obligation in paidObligations) {
      total += obligation.monto;
    }

    return total;
  }

  /// Marca una obligación como pagada y actualiza el estado del módulo.
  ///
  /// El servicio genera el gasto y actualiza la obligación
  /// dentro de una transacción SQLite.
  Future<bool> markAsPaid(ObligationModel obligation) async {
    _isLoading = true;
    _errorMessage = '';
    notifyListeners();

    try {
      // Registra el pago y genera el gasto asociado.
      await _obligationService.markAsPaid(obligation);

      // Actualiza el listado de obligaciones.
      await loadObligations(obligation.idUsuario);

      // Recalcula los ciclos después de retirar el compromiso pagado.
      await loadProjectedCycles(obligation.idUsuario);

      _isLoading = false;
      notifyListeners();

      return true;
    } catch (e) {
      // Conserva el error para informar a la interfaz.
      _errorMessage = e.toString();
      _isLoading = false;
      notifyListeners();

      return false;
    }
  }

  /// Limpia las obligaciones y los ciclos proyectados.
  void clearData() {
    _obligations = [];
    _projectedCycles = [];
    _isLoading = false;
    _isLoadingProjectedCycles = false;
    _errorMessage = '';

    notifyListeners();
  }
}
