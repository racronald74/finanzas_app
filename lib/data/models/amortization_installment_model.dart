/// Representa una cuota programada del calendario de amortización.
///
/// Los importes programados son una fotografía de las condiciones de la deuda
/// cuando se generó el calendario. Los importes pagados permiten conservar la
/// trazabilidad de pagos parciales sin alterar esa fotografía.
class AmortizationInstallmentModel {
  final int? idCuotaAmortizacion;
  final int idDeuda;
  final int numeroCuota;
  final String fechaVencimiento;
  final double capitalInicial;
  final double interesProgramado;
  final double abonoCapitalProgramado;
  final double valorCuota;
  final double saldoCapitalFinal;
  final double montoPagado;
  final double interesesPagados;
  final double abonoCapitalPagado;
  final String estado;
  final String? fechaPago;

  /// Construye una cuota persistida del calendario de amortización.
  const AmortizationInstallmentModel({
    this.idCuotaAmortizacion,
    required this.idDeuda,
    required this.numeroCuota,
    required this.fechaVencimiento,
    required this.capitalInicial,
    required this.interesProgramado,
    required this.abonoCapitalProgramado,
    required this.valorCuota,
    required this.saldoCapitalFinal,
    this.montoPagado = 0,
    this.interesesPagados = 0,
    this.abonoCapitalPagado = 0,
    this.estado = 'PENDIENTE',
    this.fechaPago,
  });

  /// Convierte la cuota a un mapa compatible con SQLite.
  Map<String, dynamic> toMap() => {
    'id_cuota_amortizacion': idCuotaAmortizacion,
    'id_deuda': idDeuda,
    'numero_cuota': numeroCuota,
    'fecha_vencimiento': fechaVencimiento,
    'capital_inicial': capitalInicial,
    'interes_programado': interesProgramado,
    'abono_capital_programado': abonoCapitalProgramado,
    'valor_cuota': valorCuota,
    'saldo_capital_final': saldoCapitalFinal,
    'monto_pagado': montoPagado,
    'intereses_pagados': interesesPagados,
    'abono_capital_pagado': abonoCapitalPagado,
    'estado': estado,
    'fecha_pago': fechaPago,
  };

  /// Crea una cuota a partir de un registro de SQLite.
  factory AmortizationInstallmentModel.fromMap(Map<String, dynamic> map) {
    return AmortizationInstallmentModel(
      idCuotaAmortizacion: map['id_cuota_amortizacion'] as int?,
      idDeuda: map['id_deuda'] as int,
      numeroCuota: map['numero_cuota'] as int,
      fechaVencimiento: map['fecha_vencimiento'] as String,
      capitalInicial: (map['capital_inicial'] as num).toDouble(),
      interesProgramado: (map['interes_programado'] as num).toDouble(),
      abonoCapitalProgramado: (map['abono_capital_programado'] as num)
          .toDouble(),
      valorCuota: (map['valor_cuota'] as num).toDouble(),
      saldoCapitalFinal: (map['saldo_capital_final'] as num).toDouble(),
      montoPagado: (map['monto_pagado'] as num?)?.toDouble() ?? 0,
      interesesPagados: (map['intereses_pagados'] as num?)?.toDouble() ?? 0,
      abonoCapitalPagado:
          (map['abono_capital_pagado'] as num?)?.toDouble() ?? 0,
      estado: map['estado'] as String? ?? 'PENDIENTE',
      fechaPago: map['fecha_pago'] as String?,
    );
  }

  /// Crea una copia de la cuota con los cambios indicados.
  AmortizationInstallmentModel copyWith({
    double? montoPagado,
    double? interesesPagados,
    double? abonoCapitalPagado,
    String? estado,
    String? fechaPago,
  }) {
    return AmortizationInstallmentModel(
      idCuotaAmortizacion: idCuotaAmortizacion,
      idDeuda: idDeuda,
      numeroCuota: numeroCuota,
      fechaVencimiento: fechaVencimiento,
      capitalInicial: capitalInicial,
      interesProgramado: interesProgramado,
      abonoCapitalProgramado: abonoCapitalProgramado,
      valorCuota: valorCuota,
      saldoCapitalFinal: saldoCapitalFinal,
      montoPagado: montoPagado ?? this.montoPagado,
      interesesPagados: interesesPagados ?? this.interesesPagados,
      abonoCapitalPagado: abonoCapitalPagado ?? this.abonoCapitalPagado,
      estado: estado ?? this.estado,
      fechaPago: fechaPago ?? this.fechaPago,
    );
  }
}
