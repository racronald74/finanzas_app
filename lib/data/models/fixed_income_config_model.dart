/// Modelo que representa la configuración de un ingreso fijo.
class FixedIncomeConfigModel {
  final int? idConfiguracion;
  final int idUsuario;
  final double monto;
  final String periodicidad;
  final String fechaInicio;
  final String? fechaFin;
  final String? fechaReferencia;
  final int? diaPago1;
  final int? diaPago2;
  final String estado;
  final String? fechaRegistro;

  FixedIncomeConfigModel({
    this.idConfiguracion,
    required this.idUsuario,
    required this.monto,
    required this.periodicidad,
    required this.fechaInicio,
    this.fechaFin,
    this.fechaReferencia,
    this.diaPago1,
    this.diaPago2,
    this.estado = 'ACTIVA',
    this.fechaRegistro,
  });

  /// Convierte el modelo a Map para almacenarlo en SQLite.
  Map<String, dynamic> toMap() {
    final map = {
      'id_configuracion': idConfiguracion,
      'id_usuario': idUsuario,
      'monto': monto,
      'periodicidad': periodicidad,
      'fecha_inicio': fechaInicio,
      'fecha_fin': fechaFin,
      'fecha_referencia': fechaReferencia,
      'dia_pago_1': diaPago1,
      'dia_pago_2': diaPago2,
      'estado': estado,
      'fecha_registro': fechaRegistro,
    };

    map.removeWhere((key, value) => value == null);

    return map;
  }

  /// Construye el modelo a partir de un registro SQLite.
  factory FixedIncomeConfigModel.fromMap(Map<String, dynamic> map) {
    return FixedIncomeConfigModel(
      idConfiguracion: map['id_configuracion'] as int?,
      idUsuario: map['id_usuario'] as int,
      monto: (map['monto'] as num).toDouble(),
      periodicidad: map['periodicidad'] as String,
      fechaInicio: map['fecha_inicio'] as String,
      fechaFin: map['fecha_fin'] as String?,
      fechaReferencia: map['fecha_referencia'] as String?,
      diaPago1: map['dia_pago_1'] as int?,
      diaPago2: map['dia_pago_2'] as int?,
      estado: map['estado'] as String? ?? 'ACTIVA',
      fechaRegistro: map['fecha_registro'] as String?,
    );
  }
}
