/// Modelo que representa una recepción programada de ingreso fijo.
class FixedIncomeReceiptModel {
  final int? idRecepcion;
  final int idConfiguracion;
  final String fechaProgramadaOriginal;
  final String fechaProgramada;
  final double montoEsperado;
  final String estado;
  final String? fechaGeneracion;
  final String? fechaCancelacion;

  FixedIncomeReceiptModel({
    this.idRecepcion,
    required this.idConfiguracion,
    required this.fechaProgramadaOriginal,
    required this.fechaProgramada,
    required this.montoEsperado,
    this.estado = 'PENDIENTE',
    this.fechaGeneracion,
    this.fechaCancelacion,
  });

  /// Convierte el modelo a Map para almacenarlo en SQLite.
  Map<String, dynamic> toMap() {
    final map = {
      'id_recepcion': idRecepcion,
      'id_configuracion': idConfiguracion,
      'fecha_programada_original': fechaProgramadaOriginal,
      'fecha_programada': fechaProgramada,
      'monto_esperado': montoEsperado,
      'estado': estado,
      'fecha_generacion': fechaGeneracion,
      'fecha_cancelacion': fechaCancelacion,
    };

    map.removeWhere((key, value) => value == null);

    return map;
  }

  /// Construye el modelo a partir de un registro SQLite.
  factory FixedIncomeReceiptModel.fromMap(Map<String, dynamic> map) {
    return FixedIncomeReceiptModel(
      idRecepcion: map['id_recepcion'] as int?,
      idConfiguracion: map['id_configuracion'] as int,
      fechaProgramadaOriginal: map['fecha_programada_original'] as String,
      fechaProgramada: map['fecha_programada'] as String,
      montoEsperado: (map['monto_esperado'] as num).toDouble(),
      estado: map['estado'] as String? ?? 'PENDIENTE',
      fechaGeneracion: map['fecha_generacion'] as String?,
      fechaCancelacion: map['fecha_cancelacion'] as String?,
    );
  }
}
