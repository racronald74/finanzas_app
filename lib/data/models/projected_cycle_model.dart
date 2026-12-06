import 'projected_commitment_model.dart';

/// Representa un ciclo de pago dentro del flujo de caja proyectado.
///
/// El ciclo comprende desde una recepción programada de ingresos
/// hasta el día anterior a la siguiente recepción.
class ProjectedCycleModel {
  final DateTime startDate;
  final DateTime endDate;

  /// Dinero disponible real al momento de realizar la proyección.
  final double realBalance;

  /// Ingresos que se espera recibir durante el ciclo.
  final double expectedIncome;

  /// Compromisos pendientes asignados al ciclo.
  final double pendingCommitments;

  /// Lista de compromisos individuales asignados al ciclo.
  final List<ProjectedCommitmentModel> commitments;

  const ProjectedCycleModel({
    required this.startDate,
    required this.endDate,
    required this.realBalance,
    required this.expectedIncome,
    required this.pendingCommitments,
    this.commitments = const [],
  });

  /// Calcula el dinero disponible después de considerar
  /// los ingresos previstos y los compromisos pendientes.
  double get projectedAvailable {
    return realBalance + expectedIncome - pendingCommitments;
  }
}
