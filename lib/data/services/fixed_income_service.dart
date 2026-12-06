import '../models/fixed_income_config_model.dart';
import '../models/fixed_income_receipt_model.dart';
import '../repositories/fixed_income_repository.dart';

/// Servicio encargado de administrar la lógica de los ingresos fijos.
class FixedIncomeService {
  final FixedIncomeRepository _repository;

  FixedIncomeService({FixedIncomeRepository? repository})
    : _repository = repository ?? FixedIncomeRepository();

  /// Obtiene la configuración activa de un usuario.
  Future<FixedIncomeConfigModel?> getActiveConfig(int idUsuario) {
    return _repository.getActiveConfig(idUsuario);
  }

  /// Obtiene la próxima fecha de recepción programada.
  Future<DateTime?> getNextScheduledDate(
    FixedIncomeConfigModel config, {
    DateTime? desde,
  }) async {
    // Normaliza la fecha desde la que se realizará la consulta.
    final today = _dateOnly(desde ?? DateTime.now());

    // Respeta la fecha de inicio de la configuración.
    final fechaInicio = _dateOnly(DateTime.parse(config.fechaInicio));

    final start = today.isBefore(fechaInicio) ? fechaInicio : today;

    // No calcula fechas posteriores a la finalización de la configuración.
    if (config.fechaFin != null) {
      final fechaFin = _dateOnly(DateTime.parse(config.fechaFin!));

      if (start.isAfter(fechaFin)) return null;
    }

    // Todas las periodicidades tienen una fecha dentro de los siguientes
    // 40 días, por lo que este rango permite encontrar la próxima recepción.
    var end = start.add(const Duration(days: 40));

    // Limita la búsqueda a la fecha de finalización, si existe.
    if (config.fechaFin != null) {
      final fechaFin = _dateOnly(DateTime.parse(config.fechaFin!));

      if (fechaFin.isBefore(end)) {
        end = fechaFin;
      }
    }

    // Reutiliza el cálculo existente para respetar la periodicidad configurada.
    final dates = _calculateScheduledDates(config, start, end);

    // Devuelve la primera fecha disponible.
    return dates.isEmpty ? null : dates.first;
  }

  /// Consulta las fechas de recepción programadas dentro de un rango.
  ///
  /// Este método no crea registros en SQLite. Permite reutilizar
  /// el cálculo de periodicidad para generar proyecciones futuras.
  Future<List<DateTime>> getScheduledDates(
    FixedIncomeConfigModel config, {
    required DateTime desde,
    required DateTime hasta,
  }) async {
    // Normaliza las fechas para trabajar únicamente con días.
    var fechaInicio = _dateOnly(desde);
    var fechaFin = _dateOnly(hasta);

    // Evita consultas con rangos invertidos.
    if (fechaFin.isBefore(fechaInicio)) {
      return [];
    }

    // Valida la configuración antes de calcular las recepciones.
    _validateConfig(config);

    // Respeta la fecha de inicio de la configuración.
    final fechaInicioConfig = _dateOnly(DateTime.parse(config.fechaInicio));

    if (fechaInicio.isBefore(fechaInicioConfig)) {
      fechaInicio = fechaInicioConfig;
    }

    // Respeta la fecha de finalización, si está configurada.
    if (config.fechaFin != null) {
      final fechaFinConfig = _dateOnly(DateTime.parse(config.fechaFin!));

      if (fechaFin.isAfter(fechaFinConfig)) {
        fechaFin = fechaFinConfig;
      }
    }

    // Si el rango no contiene fechas válidas, devuelve una lista vacía.
    if (fechaFin.isBefore(fechaInicio)) {
      return [];
    }

    // Reutiliza el cálculo existente sin guardar recepciones.
    return _calculateScheduledDates(config, fechaInicio, fechaFin);
  }

  /// Crea una nueva configuración de ingreso fijo después de validar sus datos.
  Future<int> createConfig(FixedIncomeConfigModel config) async {
    // Valida el monto y las reglas de periodicidad.
    _validateConfig(config);

    // Guarda la configuración en la base de datos.
    return _repository.insertConfig(config);
  }

  /// Actualiza una configuración existente después de validar sus datos.
  Future<int> updateConfig(FixedIncomeConfigModel config) async {
    // Verifica que se esté modificando una configuración existente.
    if (config.idConfiguracion == null) {
      throw ArgumentError('La configuración no tiene identificador.');
    }

    // Valida el monto y las reglas de periodicidad.
    _validateConfig(config);

    // Conserva los datos históricos mediante la actualización parcial.
    final result = await _repository.updateConfig(config);

    if (result == 0) {
      throw Exception('No se pudo actualizar la configuración.');
    }

    return result;
  }

  /// Desactiva una configuración sin eliminar su historial.
  Future<int> deactivateConfig({
    required int idConfiguracion,
    required int idUsuario,
    DateTime? fechaFin,
  }) async {
    return _repository.deactivateConfig(
      idConfiguracion: idConfiguracion,
      idUsuario: idUsuario,
      fechaFin: _formatDate(fechaFin ?? DateTime.now()),
    );
  }

  /// Cancela una recepción pendiente o parcial.
  Future<int> cancelReceipt({
    required int idRecepcion,
    required int idUsuario,
    DateTime? fechaCancelacion,
  }) async {
    // Utiliza la fecha actual si no se proporciona otra.
    final fecha = fechaCancelacion ?? DateTime.now();

    return _repository.cancelReceipt(
      idRecepcion: idRecepcion,
      idUsuario: idUsuario,
      fechaCancelacion: _formatDate(fecha),
    );
  }

  /// Obtiene las recepciones registradas para un usuario.
  Future<List<FixedIncomeReceiptModel>> getReceiptsByUser(int idUsuario) {
    return _repository.getReceiptsByUser(idUsuario);
  }

  /// Obtiene las recepciones pendientes de un usuario.
  Future<List<FixedIncomeReceiptModel>> getPendingReceipts(int idUsuario) {
    return _repository.getReceiptsByStatus(
      idUsuario: idUsuario,
      estado: 'PENDIENTE',
    );
  }

  /// Obtiene las recepciones parciales de un usuario.
  Future<List<FixedIncomeReceiptModel>> getPartialReceipts(int idUsuario) {
    return _repository.getReceiptsByStatus(
      idUsuario: idUsuario,
      estado: 'PARCIAL',
    );
  }

  /// Genera las recepciones cuya fecha programada ya llegó.
  ///
  /// Este método permite recuperar las recepciones vencidas
  /// cuando el usuario abre la aplicación después de varios días.
  /// Las fechas originales existentes no se vuelven a generar.
  Future<int> generateDueReceipts(int idUsuario, {DateTime? hasta}) async {
    final config = await _repository.getActiveConfig(idUsuario);

    if (config == null) return 0;

    _validateConfig(config);

    if (config.idConfiguracion == null) {
      throw Exception('La configuración no tiene un identificador.');
    }

    final fechaActual = _dateOnly(hasta ?? DateTime.now());
    final fechaInicio = _dateOnly(DateTime.parse(config.fechaInicio));

    // No genera recepciones anteriores al inicio de la configuración.
    if (fechaActual.isBefore(fechaInicio)) return 0;

    final fechaFin = config.fechaFin == null
        ? null
        : _dateOnly(DateTime.parse(config.fechaFin!));

    final fechaLimite = fechaFin != null && fechaFin.isBefore(fechaActual)
        ? fechaFin
        : fechaActual;

    if (fechaLimite.isBefore(fechaInicio)) return 0;

    // Consulta las recepciones existentes para evitar duplicados.
    final existingReceipts = await _repository.getReceiptsByConfig(
      config.idConfiguracion!,
    );

    final existingDates = existingReceipts
        .map((receipt) => receipt.fechaProgramadaOriginal)
        .toSet();

    final scheduledDates = _calculateScheduledDates(
      config,
      fechaInicio,
      fechaLimite,
    );

    int generatedCount = 0;

    for (final date in scheduledDates) {
      final formattedDate = _formatDate(date);

      if (existingDates.contains(formattedDate)) continue;

      final receipt = FixedIncomeReceiptModel(
        idConfiguracion: config.idConfiguracion!,
        fechaProgramadaOriginal: formattedDate,
        fechaProgramada: formattedDate,
        montoEsperado: config.monto,
        estado: 'PENDIENTE',
      );

      // Intenta registrar la recepción y obtiene el resultado de la inserción.
      final insertedId = await _repository.insertReceipt(receipt);

      // Solo cuenta las recepciones que SQLite insertó realmente.
      if (insertedId != -1) {
        existingDates.add(formattedDate);
        generatedCount++;
      }
    }

    return generatedCount;
  }

  /// Calcula las fechas de recepción según la periodicidad configurada.
  List<DateTime> _calculateScheduledDates(
    FixedIncomeConfigModel config,
    DateTime start,
    DateTime end,
  ) {
    // La fecha seleccionada representa la primera recepción programada.
    final referenceDate = _dateOnly(DateTime.parse(config.fechaReferencia!));

    switch (config.periodicidad) {
      case 'SEMANAL':
        return _calculateIntervalDates(config.fechaReferencia!, start, end, 7);

      case 'QUINCENAL_14_DIAS':
        return _calculateIntervalDates(config.fechaReferencia!, start, end, 14);

      case 'QUINCENAL_CALENDARIO':
        return _calculateCalendarBiweeklyDates(
          referenceDate,
          config.diaPago2!,
          start,
          end,
        );

      case 'MENSUAL':
        return _calculateMonthlyDates(referenceDate, start, end);

      default:
        throw ArgumentError('Periodicidad no válida.');
    }
  }

  /// Calcula fechas que se repiten cada determinada cantidad de días.
  List<DateTime> _calculateIntervalDates(
    String referenceDate,
    DateTime start,
    DateTime end,
    int interval,
  ) {
    final reference = _dateOnly(DateTime.parse(referenceDate));
    final dates = <DateTime>[];

    var current = reference;

    // Avanza hasta encontrar la primera fecha igual o posterior al inicio.
    if (current.isBefore(start)) {
      final difference = start.difference(current).inDays;
      final intervalsToSkip = (difference / interval).ceil();

      current = current.add(Duration(days: intervalsToSkip * interval));
    }

    while (!current.isAfter(end)) {
      dates.add(current);
      current = current.add(Duration(days: interval));
    }

    return dates;
  }

  /// Calcula las dos fechas de recepción de cada mes.
  /// La primera fecha se obtiene de fechaReferencia y la segunda
  /// corresponde al segundo día configurado.
  List<DateTime> _calculateCalendarBiweeklyDates(
    DateTime referenceDate,
    int secondDay,
    DateTime start,
    DateTime end,
  ) {
    final dates = <DateTime>[];

    // Nunca se generan recepciones anteriores a la primera fecha.
    final effectiveStart = start.isAfter(referenceDate) ? start : referenceDate;

    var month = DateTime(effectiveStart.year, effectiveStart.month, 1);

    while (!month.isAfter(DateTime(end.year, end.month, 1))) {
      // Primera fecha: conserva el día de fechaReferencia.
      final firstDate = _dateForMonth(
        month.year,
        month.month,
        referenceDate.day,
      );

      // Segunda fecha: utiliza el día configurado por el usuario.
      final secondDate = _dateForMonth(month.year, month.month, secondDay);

      final monthDates = [firstDate, secondDate]..sort();

      for (final date in monthDates) {
        if (date.isBefore(effectiveStart) || date.isAfter(end)) {
          continue;
        }

        // Evita duplicados cuando las fechas coinciden al final del mes.
        if (dates.isEmpty || dates.last != date) {
          dates.add(date);
        }
      }

      month = DateTime(month.year, month.month + 1, 1);
    }

    return dates;
  }

  /// Calcula las recepciones mensuales conservando el día
  /// de la primera fecha seleccionada.
  List<DateTime> _calculateMonthlyDates(
    DateTime referenceDate,
    DateTime start,
    DateTime end,
  ) {
    final dates = <DateTime>[];

    // Evita generar recepciones anteriores al inicio o referencia.
    final effectiveStart = start.isAfter(referenceDate) ? start : referenceDate;

    var month = DateTime(effectiveStart.year, effectiveStart.month, 1);

    while (!month.isAfter(DateTime(end.year, end.month, 1))) {
      final date = _dateForMonth(month.year, month.month, referenceDate.day);

      if (!date.isBefore(effectiveStart) && !date.isAfter(end)) {
        dates.add(date);
      }

      month = DateTime(month.year, month.month + 1, 1);
    }

    return dates;
  }

  /// Construye una fecha válida para un mes y un día configurado.
  ///
  /// Si el día supera la cantidad de días del mes, utiliza el último.
  DateTime _dateForMonth(int year, int month, int configuredDay) {
    final lastDay = DateTime(year, month + 1, 0).day;
    final validDay = configuredDay > lastDay ? lastDay : configuredDay;

    return DateTime(year, month, validDay);
  }

  /// Valida los datos y las reglas de periodicidad de la configuración.
  void _validateConfig(FixedIncomeConfigModel config) {
    if (config.idUsuario <= 0) {
      throw ArgumentError('El usuario no es válido.');
    }

    if (config.monto <= 0) {
      throw ArgumentError('El monto debe ser mayor que cero.');
    }

    final start = _dateOnly(DateTime.parse(config.fechaInicio));

    if (config.fechaFin != null) {
      final end = _dateOnly(DateTime.parse(config.fechaFin!));

      if (end.isBefore(start)) {
        throw ArgumentError(
          'La fecha de finalización no puede ser anterior al inicio.',
        );
      }
    }

    // Todas las periodicidades requieren una primera fecha de recepción.
    if (config.fechaReferencia == null) {
      throw ArgumentError('Debe seleccionar la primera fecha de recepción.');
    }

    final referenceDate = _dateOnly(DateTime.parse(config.fechaReferencia!));

    // La primera recepción no puede ser anterior al inicio.
    if (referenceDate.isBefore(start)) {
      throw ArgumentError(
        'La primera fecha de recepción no puede ser anterior al inicio.',
      );
    }

    // La primera recepción no puede superar la fecha de finalización.
    if (config.fechaFin != null) {
      final end = _dateOnly(DateTime.parse(config.fechaFin!));

      if (referenceDate.isAfter(end)) {
        throw ArgumentError(
          'La primera fecha de recepción no puede superar la fecha de finalización.',
        );
      }
    }

    switch (config.periodicidad) {
      case 'SEMANAL':
      case 'QUINCENAL_14_DIAS':
      case 'MENSUAL':
        if (config.diaPago1 != null || config.diaPago2 != null) {
          throw ArgumentError(
            'Esta periodicidad no requiere días de pago adicionales.',
          );
        }
        break;

      case 'QUINCENAL_CALENDARIO':
        if (config.diaPago1 != null ||
            !_isValidDay(config.diaPago2) ||
            config.diaPago2 == referenceDate.day) {
          throw ArgumentError(
            'La periodicidad quincenal requiere un segundo día diferente.',
          );
        }
        break;

      default:
        throw ArgumentError('Periodicidad no válida.');
    }
  }

  /// Verifica que el día esté dentro del rango permitido.
  bool _isValidDay(int? day) {
    return day != null && day >= 1 && day <= 31;
  }

  /// Elimina la parte horaria de una fecha.
  DateTime _dateOnly(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  /// Convierte una fecha al formato YYYY-MM-DD.
  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');

    return '$year-$month-$day';
  }
}
