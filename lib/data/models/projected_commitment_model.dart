/// Representa un compromiso financiero dentro del flujo de caja proyectado.
///
/// Puede corresponder a una obligación o a una cuota de deuda.
class ProjectedCommitmentModel {
  /// Identificador del registro que origina el compromiso.
  final int sourceId;

  /// Tipo de origen: OBLIGACION o DEUDA.
  final String sourceType;

  /// Nombre o descripción del compromiso.
  final String description;

  /// Valor que debe reservarse para el compromiso.
  final double amount;

  /// Fecha en la que se espera realizar el pago.
  final DateTime dueDate;

  /// Identificador del ciclo al que pertenece el compromiso.
  final String cycleId;

  const ProjectedCommitmentModel({
    required this.sourceId,
    required this.sourceType,
    required this.description,
    required this.amount,
    required this.dueDate,
    required this.cycleId,
  });
}
