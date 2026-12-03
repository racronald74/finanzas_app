/// Modelo que representa un abono de un ingreso fijo.
class FixedIncomePaymentModel {
  final int? idAbono;
  final int idRecepcion;
  final double montoTotalRecibido;
  final double montoAplicado;
  final double montoExcedente;
  final String fechaRecepcion;
  final String? fechaRegistro;
  final int idIngresoFijo;
  final int? idIngresoAdicional;

  FixedIncomePaymentModel({
    this.idAbono,
    required this.idRecepcion,
    required this.montoTotalRecibido,
    required this.montoAplicado,
    this.montoExcedente = 0,
    required this.fechaRecepcion,
    this.fechaRegistro,
    required this.idIngresoFijo,
    this.idIngresoAdicional,
  });

  /// Convierte el modelo a Map para almacenarlo en SQLite.
  Map<String, dynamic> toMap() {
    final map = {
      'id_abono': idAbono,
      'id_recepcion': idRecepcion,
      'monto_total_recibido': montoTotalRecibido,
      'monto_aplicado': montoAplicado,
      'monto_excedente': montoExcedente,
      'fecha_recepcion': fechaRecepcion,
      'fecha_registro': fechaRegistro,
      'id_ingreso_fijo': idIngresoFijo,
      'id_ingreso_adicional': idIngresoAdicional,
    };

    map.removeWhere((key, value) => value == null);

    return map;
  }

  /// Construye el modelo a partir de un registro SQLite.
  factory FixedIncomePaymentModel.fromMap(Map<String, dynamic> map) {
    return FixedIncomePaymentModel(
      idAbono: map['id_abono'] as int?,
      idRecepcion: map['id_recepcion'] as int,
      montoTotalRecibido: (map['monto_total_recibido'] as num).toDouble(),
      montoAplicado: (map['monto_aplicado'] as num).toDouble(),
      montoExcedente: (map['monto_excedente'] as num).toDouble(),
      fechaRecepcion: map['fecha_recepcion'] as String,
      fechaRegistro: map['fecha_registro'] as String?,
      idIngresoFijo: map['id_ingreso_fijo'] as int,
      idIngresoAdicional: map['id_ingreso_adicional'] as int?,
    );
  }
}
