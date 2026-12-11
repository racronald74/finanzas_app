import 'package:sqflite/sqflite.dart';

import '../../../data/database/database_helper.dart';
import '../../../data/models/debt_model.dart';
import '../../../data/models/debt_payment_model.dart';
import '../../../data/models/amortization_installment_model.dart';
import '../../../data/models/expense_model.dart';
import '../../../data/repositories/amortization_schedule_repository.dart';
import '../../../data/repositories/debt_repository.dart';
import '../../../data/repositories/expense_repository.dart';
import 'debt_amortization_service.dart';
import '../models/debt_payment_preview_model.dart';
import '../../../data/services/notification_service.dart';

/// Servicio encargado de la lógica de negocio de las Deudas.
///
/// Coordina las operaciones entre los repositorios y aplica
/// las reglas de negocio definidas para el módulo.
class DebtService {
  /// Permite inyectar un servicio de notificaciones durante las pruebas.
  DebtService({NotificationService? notificationService})
    : _notificationService = notificationService ?? NotificationService();
  final DebtRepository _debtRepository = DebtRepository();
  final AmortizationScheduleRepository _scheduleRepository =
      AmortizationScheduleRepository();
  final ExpenseRepository _expenseRepository = ExpenseRepository();
  final DatabaseHelper _databaseHelper = DatabaseHelper.instance;

  // Servicio encargado de los cálculos de amortización.
  final DebtAmortizationService _amortizationService =
      DebtAmortizationService();

  // Servicio encargado de generar y administrar las notificaciones.
  final NotificationService _notificationService;

  // ---------------------------------------------------------------------------
  // DEUDAS
  // ---------------------------------------------------------------------------

  /// Registra una nueva deuda calculando sus condiciones financieras.
  Future<int> createDebt(DebtModel debt) async {
    // Valida los datos antes de realizar los cálculos.
    _validateDebt(debt);

    // Convierte la tasa efectiva anual a tasa mensual.
    final monthlyRate = _amortizationService.calculateMonthlyRate(
      debt.tasaInteresEA,
    );

    // Calcula la cuota mensual cuando existe un plazo definido.
    final cuotaMensual = debt.plazo != null
        ? _amortizationService.calculateMonthlyInstallment(
            principal: debt.montoTotal,
            monthlyRate: monthlyRate,
            termInMonths: debt.plazo!,
          )
        : null;

    // Inicializa el capital y el saldo pendiente con el monto total.
    final nuevaDeuda = debt.copyWith(
      saldoCapital: debt.montoTotal,
      capitalInicioPeriodo: debt.montoTotal,
      saldoPendiente: debt.montoTotal,
      cuotaMensual: cuotaMensual,
    );

    // Guarda la deuda y su calendario como una única operación atómica.
    final idDeuda = await _databaseHelper.transaction<int>((transaction) async {
      final id = await _debtRepository.insertDebt(
        nuevaDeuda,
        executor: transaction,
      );

      // Solo las deudas con plazo tienen cuotas programables.
      if (nuevaDeuda.plazo != null) {
        final installments = _buildInstallments(
          debt: nuevaDeuda.copyWith(idDeuda: id),
          firstInstallmentNumber: 1,
          firstDueDate: _monthlyAnniversary(
            _parseDateOnly(nuevaDeuda.fechaInicio),
            1,
          ),
          termInMonths: nuevaDeuda.plazo!,
        );
        await _scheduleRepository.insertInstallments(
          installments,
          executor: transaction,
        );
      }

      return id;
    });

    // Consulta la deuda registrada para obtener sus datos completos.
    final deudaCreada = await _debtRepository.getDebtById(idDeuda);

    if (deudaCreada != null &&
        deudaCreada.recordatorio &&
        deudaCreada.estado == 'Activa' &&
        deudaCreada.saldoPendiente > 0) {
      // Obtiene la fecha de inicio de la deuda.
      final startDate = _parseDateOnly(deudaCreada.fechaInicio);

      // Calcula el siguiente aniversario mensual.
      final today = _parseDateOnly(DateTime.now().toIso8601String());

      var monthOffset = 1;
      var anniversary = _monthlyAnniversary(startDate, monthOffset);

      // Busca el primer aniversario que todavía no haya pasado.
      while (anniversary.isBefore(today)) {
        monthOffset++;
        anniversary = _monthlyAnniversary(startDate, monthOffset);
      }

      // Construye el mensaje del recordatorio.
      final mensaje =
          'Hoy se cumple un mes más de tu deuda con '
          '${deudaCreada.acreedor}. '
          'Tu saldo pendiente actual es '
          '\$${deudaCreada.saldoPendiente.toStringAsFixed(2)}.';

      // Programa la alarma para el día del aniversario mensual.
      await _notificationService.programarRecordatorioDeuda(
        idUsuario: deudaCreada.idUsuario,
        idDeuda: deudaCreada.idDeuda!,
        mensaje: mensaje,
        fechaProgramada: anniversary,
      );
    }

    // Devuelve el identificador de la deuda creada.
    return idDeuda;
  }

  /// Obtiene las deudas de un usuario sin sincronizar recordatorios.
  /// Se utiliza cuando únicamente se necesitan los datos para la interfaz.
  Future<List<DebtModel>> getDebtsWithoutReminderSync(int idUsuario) async {
    return await _debtRepository.getDebtsByUser(idUsuario);
  }

  /// Obtiene las deudas de un usuario y sincroniza sus recordatorios.
  Future<List<DebtModel>> getDebtsByUser(int idUsuario) async {
    // Recupera las deudas sin ejecutar nuevamente la consulta.
    final debts = await getDebtsWithoutReminderSync(idUsuario);

    // Sincroniza los recordatorios correspondientes.
    await _generateMonthlyDebtNotifications(debts);

    return debts;
  }

  /// Genera los registros internos y programa los recordatorios
  /// mensuales de las deudas activas.
  Future<void> _generateMonthlyDebtNotifications(List<DebtModel> debts) async {
    // Obtiene la fecha actual sin considerar la hora.
    final today = _parseDateOnly(DateTime.now().toIso8601String());

    for (final debt in debts) {
      // Omite deudas sin identificador o sin recordatorio activo.
      if (debt.idDeuda == null || !debt.recordatorio) {
        continue;
      }

      // Solo procesa deudas activas con saldo pendiente.
      if (debt.estado != 'Activa' || debt.saldoPendiente <= 0) {
        continue;
      }

      // Obtiene la fecha de inicio de la deuda.
      final startDate = _parseDateOnly(debt.fechaInicio);

      // Omite deudas cuya fecha de inicio todavía no ha llegado.
      if (startDate.isAfter(today)) {
        continue;
      }

      // Busca el siguiente aniversario mensual.
      var monthOffset = 1;
      var anniversary = _monthlyAnniversary(startDate, monthOffset);

      // Avanza hasta encontrar el aniversario actual o futuro.
      while (anniversary.isBefore(today)) {
        monthOffset++;
        anniversary = _monthlyAnniversary(startDate, monthOffset);
      }

      // Construye el mensaje del recordatorio.
      final mensaje =
          'Hoy se cumple un mes más de tu deuda con ${debt.acreedor}. '
          'Tu saldo pendiente actual es '
          '\$${debt.saldoPendiente.toStringAsFixed(2)}.';

      // Identifica la fecha del evento.
      final fechaEvento = anniversary.toIso8601String();

      // Programa Android para el día del aniversario mensual.
      await _notificationService.programarRecordatorioDeuda(
        idUsuario: debt.idUsuario,
        idDeuda: debt.idDeuda!,
        mensaje: mensaje,
        fechaProgramada: anniversary,
      );

      // Genera el registro interno cuando llega el aniversario.
      if (anniversary.isAtSameMomentAs(today)) {
        await _notificationService.generarNotificacion(
          idUsuario: debt.idUsuario,
          tipo: 'deuda',
          mensaje: mensaje,
          idEventoOrigen: debt.idDeuda!,
          fechaEvento: fechaEvento,
          fechaProgramada: anniversary,
          mostrarEnAndroid: false,
        );
      }
    }
  }

  /// Obtiene el detalle de una deuda.
  Future<DebtModel?> getDebtById(int idDeuda) async {
    return await _debtRepository.getDebtById(idDeuda);
  }

  /// Actualiza una deuda existente y protege su historial de pagos.
  Future<int> updateDebt(DebtModel debt) async {
    // Valida los datos recibidos.
    _validateDebt(debt);

    // Verifica que la deuda tenga identificador.
    if (debt.idDeuda == null) {
      throw Exception('La deuda no tiene un identificador.');
    }

    // Ejecuta la actualización y el calendario en una transacción.
    final deudaActualizada = await _databaseHelper.transaction<DebtModel?>((
      transaction,
    ) async {
      // Consulta la deuda actual dentro de la transacción.
      final deudaAnterior = await _debtRepository.getDebtById(
        debt.idDeuda!,
        executor: transaction,
      );

      if (deudaAnterior == null) {
        throw Exception('La deuda no existe.');
      }

      // Consulta los pagos registrados de esta deuda.
      final pagos = await _debtRepository.getPaymentsByDebt(
        debt.idDeuda!,
        executor: transaction,
      );

      final tienePagos = pagos.isNotEmpty;

      // Detecta si se modificaron las condiciones financieras.
      final cambioMonto = debt.montoTotal != deudaAnterior.montoTotal;
      final cambioTasa = debt.tasaInteresEA != deudaAnterior.tasaInteresEA;
      final cambioPlazo = debt.plazo != deudaAnterior.plazo;
      final cambioFecha = debt.fechaInicio != deudaAnterior.fechaInicio;

      final cambioFinanciero =
          cambioMonto || cambioTasa || cambioPlazo || cambioFecha;

      // Si existen pagos, protege las condiciones financieras originales.
      if (tienePagos && cambioFinanciero) {
        throw Exception(
          'No puedes modificar el monto, la tasa de interés, '
          'el plazo ni la fecha de inicio porque esta deuda '
          'ya tiene pagos registrados.',
        );
      }

      late DebtModel nuevaDeuda;

      if (tienePagos) {
        // Con pagos registrados solo permite modificar datos informativos.
        // Conserva todos los valores financieros y el historial existente.
        nuevaDeuda = DebtModel(
          idDeuda: deudaAnterior.idDeuda,
          acreedor: debt.acreedor,
          montoTotal: deudaAnterior.montoTotal,
          saldoPendiente: deudaAnterior.saldoPendiente,
          saldoCapital: deudaAnterior.saldoCapital,
          capitalInicioPeriodo: deudaAnterior.capitalInicioPeriodo,
          interesesPendientes: deudaAnterior.interesesPendientes,
          fechaUltimoCalculoIntereses:
              deudaAnterior.fechaUltimoCalculoIntereses,
          tasaInteresEA: deudaAnterior.tasaInteresEA,
          cuotaMensual: deudaAnterior.cuotaMensual,
          plazo: deudaAnterior.plazo,
          fechaInicio: deudaAnterior.fechaInicio,
          recordatorio: debt.recordatorio,
          estado: deudaAnterior.estado,
          idUsuario: deudaAnterior.idUsuario,
          fechaRegistro: deudaAnterior.fechaRegistro,
        );
      } else if (cambioFinanciero) {
        // Recalcula la cuota con las nuevas condiciones financieras.
        final monthlyRate = _amortizationService.calculateMonthlyRate(
          debt.tasaInteresEA,
        );

        final nuevaCuota = debt.plazo != null
            ? _amortizationService.calculateMonthlyInstallment(
                principal: debt.montoTotal,
                monthlyRate: monthlyRate,
                termInMonths: debt.plazo!,
              )
            : null;

        // Reinicia los saldos porque todavía no existen pagos registrados.
        nuevaDeuda = DebtModel(
          idDeuda: deudaAnterior.idDeuda,
          acreedor: debt.acreedor,
          montoTotal: debt.montoTotal,
          saldoPendiente: debt.montoTotal,
          saldoCapital: debt.montoTotal,
          capitalInicioPeriodo: debt.montoTotal,
          interesesPendientes: 0,
          fechaUltimoCalculoIntereses: null,
          tasaInteresEA: debt.tasaInteresEA,
          cuotaMensual: nuevaCuota,
          plazo: debt.plazo,
          fechaInicio: debt.fechaInicio,
          recordatorio: debt.recordatorio,
          estado: deudaAnterior.estado,
          idUsuario: deudaAnterior.idUsuario,
          fechaRegistro: deudaAnterior.fechaRegistro,
        );

        // Elimina únicamente las cuotas pendientes anteriores.
        await _scheduleRepository.deleteOutstandingByDebt(
          debt.idDeuda!,
          executor: transaction,
        );

        // Genera el nuevo calendario si la deuda tiene plazo y está activa.
        if (nuevaDeuda.estado == 'Activa' &&
            nuevaDeuda.plazo != null &&
            nuevaDeuda.saldoCapital > 0) {
          final fechaInicio = _parseDateOnly(nuevaDeuda.fechaInicio);

          final nuevasCuotas = _buildInstallments(
            debt: nuevaDeuda,
            firstInstallmentNumber: 1,
            firstDueDate: _monthlyAnniversary(fechaInicio, 1),
            termInMonths: nuevaDeuda.plazo!,
          );

          await _scheduleRepository.insertInstallments(
            nuevasCuotas,
            executor: transaction,
          );
        }
      } else {
        // Si no cambian las condiciones financieras, conserva los saldos.
        nuevaDeuda = DebtModel(
          idDeuda: deudaAnterior.idDeuda,
          acreedor: debt.acreedor,
          montoTotal: deudaAnterior.montoTotal,
          saldoPendiente: deudaAnterior.saldoPendiente,
          saldoCapital: deudaAnterior.saldoCapital,
          capitalInicioPeriodo: deudaAnterior.capitalInicioPeriodo,
          interesesPendientes: deudaAnterior.interesesPendientes,
          fechaUltimoCalculoIntereses:
              deudaAnterior.fechaUltimoCalculoIntereses,
          tasaInteresEA: deudaAnterior.tasaInteresEA,
          cuotaMensual: deudaAnterior.cuotaMensual,
          plazo: deudaAnterior.plazo,
          fechaInicio: deudaAnterior.fechaInicio,
          recordatorio: debt.recordatorio,
          estado: deudaAnterior.estado,
          idUsuario: deudaAnterior.idUsuario,
          fechaRegistro: deudaAnterior.fechaRegistro,
        );
      }

      // Guarda la deuda con los datos financieros protegidos.
      final resultado = await _debtRepository.updateDebt(
        nuevaDeuda,
        executor: transaction,
      );

      return resultado > 0 ? nuevaDeuda : null;
    });

    // Sincroniza las notificaciones después de confirmar la transacción.
    if (deudaActualizada != null) {
      await _notificationService.eliminarNotificacionesPorEvento(
        idUsuario: deudaActualizada.idUsuario,
        tipo: 'deuda',
        idEventoOrigen: deudaActualizada.idDeuda!,
      );

      await _notificationService.cancelarRecordatorioDeuda(
        deudaActualizada.idDeuda!,
      );

      await _generateMonthlyDebtNotifications([deudaActualizada]);
    }

    // Devuelve el resultado de la actualización.
    return deudaActualizada == null ? 0 : 1;
  }

  /// Elimina una deuda y cancela sus notificaciones pendientes.
  Future<int> deleteDebt(int idDeuda) async {
    // Consulta la deuda antes de eliminarla.
    final debt = await _debtRepository.getDebtById(idDeuda);

    // Verifica que la deuda exista.
    if (debt == null) {
      throw Exception('La deuda no existe.');
    }

    // Elimina el registro de la base de datos.
    final resultado = await _debtRepository.deleteDebt(idDeuda);

    // Cancela las notificaciones únicamente si se eliminó correctamente.
    if (resultado > 0) {
      // Elimina las notificaciones almacenadas en SQLite.
      await _notificationService.eliminarNotificacionesPorEvento(
        idUsuario: debt.idUsuario,
        tipo: 'deuda',
        idEventoOrigen: idDeuda,
      );

      // Cancela la alarma local programada para esta deuda.
      await _notificationService.cancelarRecordatorioDeuda(idDeuda);
    }

    // Devuelve el resultado de la eliminación.
    return resultado;
  }

  // ---------------------------------------------------------------------------
  // PAGOS
  // ---------------------------------------------------------------------------

  /// Simula la distribución de un pago ordinario sin registrar cambios.
  ///
  /// Utiliza las mismas reglas financieras de registerPayment:
  /// primero calcula los intereses vencidos y después distribuye
  /// el pago entre intereses y capital.
  Future<DebtPaymentPreviewModel> previewPayment(
    DebtPaymentModel payment,
  ) async {
    // Valida los datos básicos del pago.
    _validatePayment(payment);

    // Consulta la deuda sin modificarla.
    final debt = await _debtRepository.getDebtById(payment.idDeuda);

    if (debt == null) {
      throw Exception('La deuda no existe.');
    }

    if (debt.estado == 'Pagada') {
      throw Exception('La deuda ya se encuentra pagada.');
    }

    // Normaliza las fechas para comparar únicamente día, mes y año.
    final startDate = _parseDateOnly(debt.fechaInicio);
    final paymentDate = _parseDateOnly(payment.fecha);

    // Impide simular pagos anteriores al inicio de la deuda.
    if (paymentDate.isBefore(startDate)) {
      throw Exception(
        'La fecha del pago no puede ser anterior al inicio de la deuda.',
      );
    }

    // Obtiene la fecha del último cálculo de intereses.
    final lastCalculationDate = debt.fechaUltimoCalculoIntereses != null
        ? _parseDateOnly(debt.fechaUltimoCalculoIntereses!)
        : startDate;

    // Calcula los períodos mensuales vencidos.
    final elapsedPeriods = _calculateElapsedPeriods(
      startDate: startDate,
      lastCalculationDate: lastCalculationDate,
      paymentDate: paymentDate,
    );

    // Convierte la tasa efectiva anual a tasa mensual.
    final monthlyRate = _amortizationService.calculateMonthlyRate(
      debt.tasaInteresEA,
    );

    // Conserva los intereses pendientes existentes.
    var pendingInterest = debt.interesesPendientes;

    // Obtiene el capital de referencia del período.
    var referenceCapital = debt.capitalInicioPeriodo;

    // Busca el siguiente aniversario mensual pendiente.
    var monthOffset = 1;
    var nextPeriodDate = _monthlyAnniversary(startDate, monthOffset);

    while (!nextPeriodDate.isAfter(lastCalculationDate)) {
      monthOffset++;
      nextPeriodDate = _monthlyAnniversary(startDate, monthOffset);
    }

    // Calcula los intereses de los períodos vencidos.
    for (var i = 0; i < elapsedPeriods; i++) {
      final periodInterest = _amortizationService.calculatePeriodInterest(
        openingBalance: referenceCapital,
        monthlyRate: monthlyRate,
      );

      // Acumula los intereses redondeados a dos decimales.
      pendingInterest = _roundCurrency(
        pendingInterest + _roundCurrency(periodInterest),
      );

      // Los siguientes períodos utilizan el capital vigente.
      referenceCapital = debt.saldoCapital;

      monthOffset++;
      nextPeriodDate = _monthlyAnniversary(startDate, monthOffset);
    }

    // Calcula el saldo disponible incluyendo intereses.
    final availableBalance = _roundCurrency(
      debt.saldoCapital + pendingInterest,
    );

    // Normaliza el importe del pago.
    final paymentAmount = _roundCurrency(payment.monto);

    // Valida que el pago no supere el saldo actualizado.
    if (paymentAmount > availableBalance) {
      throw Exception('El pago no puede ser mayor al saldo pendiente.');
    }

    // Distribuye el pago primero entre intereses y después capital.
    final distribution = _distributePayment(
      paymentAmount: paymentAmount,
      pendingInterest: pendingInterest,
      capitalBalance: debt.saldoCapital,
    );

    final interestPayment = distribution['interesesPagados']!;
    final principalPayment = distribution['abonoCapital']!;

    // Calcula los intereses que permanecerán pendientes.
    final remainingInterest = _roundCurrency(pendingInterest - interestPayment);

    // Calcula el capital que permanecerá pendiente.
    final remainingCapital = _roundCurrency(
      debt.saldoCapital - principalPayment,
    );

    // Calcula el saldo total después del pago.
    final remainingBalance = _roundCurrency(
      remainingCapital + remainingInterest,
    );

    // Devuelve los resultados sin modificar la base de datos.
    return DebtPaymentPreviewModel(
      montoPago: paymentAmount,
      interesesPagados: interestPayment,
      abonoCapital: principalPayment,
      interesesRestantes: remainingInterest,
      capitalRestante: remainingCapital,
      saldoRestante: remainingBalance,
      pagoInferiorCuota:
          debt.cuotaMensual != null && paymentAmount < debt.cuotaMensual!,
    );
  }

  /// Registra un pago ordinario sobre una deuda.
  ///
  /// El proceso se realiza dentro de una única transacción:
  /// 1. Calcula los intereses de los períodos vencidos.
  /// 2. Distribuye el pago entre intereses y capital.
  /// 3. Registra el pago con su distribución financiera.
  /// 4. Actualiza los saldos y el estado de la deuda.
  /// 5. Genera el gasto automático correspondiente.
  /// 6. Cancela los recordatorios si la deuda queda pagada.
  Future<int> registerPayment(DebtPaymentModel payment) async {
    // Valida los datos básicos del pago.
    _validatePayment(payment);

    // Ejecuta todas las operaciones financieras dentro de una transacción.
    final paymentId = await _databaseHelper.transaction<int>((
      transaction,
    ) async {
      // Consulta la deuda dentro de la transacción.
      final debt = await _debtRepository.getDebtById(
        payment.idDeuda,
        executor: transaction,
      );

      if (debt == null) {
        throw Exception('La deuda no existe.');
      }

      if (debt.estado == 'Pagada') {
        throw Exception('La deuda ya se encuentra pagada.');
      }

      // Normaliza las fechas para comparar únicamente día, mes y año.
      final startDate = _parseDateOnly(debt.fechaInicio);
      final paymentDate = _parseDateOnly(payment.fecha);

      // No permite pagos anteriores al inicio de la deuda.
      if (paymentDate.isBefore(startDate)) {
        throw Exception(
          'La fecha del pago no puede ser anterior al inicio de la deuda.',
        );
      }

      // Obtiene la fecha del último cálculo de intereses.
      final lastCalculationDate = debt.fechaUltimoCalculoIntereses != null
          ? _parseDateOnly(debt.fechaUltimoCalculoIntereses!)
          : startDate;

      // Calcula los períodos mensuales que ya finalizaron.
      final elapsedPeriods = _calculateElapsedPeriods(
        startDate: startDate,
        lastCalculationDate: lastCalculationDate,
        paymentDate: paymentDate,
      );

      // Obtiene la tasa mensual equivalente a la tasa E.A.
      final monthlyRate = _amortizationService.calculateMonthlyRate(
        debt.tasaInteresEA,
      );

      // Conserva los intereses pendientes anteriores.
      var pendingInterest = debt.interesesPendientes;

      // El primer período utiliza el capital guardado como referencia.
      var referenceCapital = debt.capitalInicioPeriodo;

      // Conserva la última fecha hasta la que se calcularon intereses.
      var updatedCalculationDate = debt.fechaUltimoCalculoIntereses;

      // Busca el primer aniversario posterior al último cálculo.
      var monthOffset = 1;
      var nextPeriodDate = _monthlyAnniversary(startDate, monthOffset);

      while (!nextPeriodDate.isAfter(lastCalculationDate)) {
        monthOffset++;
        nextPeriodDate = _monthlyAnniversary(startDate, monthOffset);
      }

      // Calcula los intereses de cada período mensual vencido.
      for (var i = 0; i < elapsedPeriods; i++) {
        // Calcula intereses sobre el capital de referencia del período.
        final periodInterest = _amortizationService.calculatePeriodInterest(
          openingBalance: referenceCapital,
          monthlyRate: monthlyRate,
        );

        // Redondea los intereses generados a dos decimales.
        final roundedInterest = _roundCurrency(periodInterest);

        // Acumula los intereses sin capitalizarlos.
        pendingInterest = _roundCurrency(pendingInterest + roundedInterest);

        // Actualiza la fecha del último período calculado.
        updatedCalculationDate = _formatDate(nextPeriodDate);

        // Para los períodos siguientes utiliza el capital vigente.
        referenceCapital = debt.saldoCapital;

        // Avanza al siguiente aniversario mensual.
        monthOffset++;
        nextPeriodDate = _monthlyAnniversary(startDate, monthOffset);
      }

      // Calcula el saldo total después de generar intereses.
      final availableBalance = _roundCurrency(
        debt.saldoCapital + pendingInterest,
      );

      // Normaliza el importe del pago a dos decimales.
      final paymentAmount = _roundCurrency(payment.monto);

      // Impide realizar pagos superiores al saldo actualizado.
      if (paymentAmount > availableBalance) {
        throw Exception('El pago no puede ser mayor al saldo pendiente.');
      }

      // Distribuye el pago primero entre intereses y después entre capital.
      final distribution = _distributePayment(
        paymentAmount: paymentAmount,
        pendingInterest: pendingInterest,
        capitalBalance: debt.saldoCapital,
      );

      final interestPayment = distribution['interesesPagados']!;
      final principalPayment = distribution['abonoCapital']!;

      // Actualiza los intereses pendientes.
      final updatedPendingInterest = _roundCurrency(
        pendingInterest - interestPayment,
      );

      // Actualiza el capital pendiente.
      final updatedCapital = _roundCurrency(
        debt.saldoCapital - principalPayment,
      );

      // Calcula el nuevo saldo total.
      final updatedBalance = _roundCurrency(
        updatedCapital + updatedPendingInterest,
      );

      // Si se generaron nuevos períodos, el capital vigente antes
      // del pago será la referencia del período mensual actual.
      final updatedReferenceCapital = elapsedPeriods > 0
          ? debt.saldoCapital
          : debt.capitalInicioPeriodo;

      // La deuda queda pagada cuando capital e intereses llegan a cero.
      final newStatus = updatedBalance == 0 ? 'Pagada' : 'Activa';

      // Construye el registro con la distribución real del pago.
      final registeredPayment = payment.copyWith(
        monto: paymentAmount,
        abonoCapital: principalPayment,
        interesesPagados: interestPayment,
      );

      // Registra el pago dentro de la transacción.
      final paymentId = await _debtRepository.insertPayment(
        registeredPayment,
        executor: transaction,
      );

      // Actualiza los saldos y las fechas de cálculo de la deuda.
      final updatedDebt = debt.copyWith(
        saldoCapital: updatedCapital,
        interesesPendientes: updatedPendingInterest,
        saldoPendiente: updatedBalance,
        capitalInicioPeriodo: updatedReferenceCapital,
        fechaUltimoCalculoIntereses: updatedCalculationDate,
        estado: newStatus,
      );

      await _debtRepository.updateDebt(updatedDebt, executor: transaction);

      // Refleja la distribución registrada en las cuotas pendientes más
      // antiguas. Así un pago parcial conserva su saldo programado.
      await _applyOrdinaryPaymentToSchedule(
        debtId: debt.idDeuda!,
        paymentDate: payment.fecha,
        paymentAmount: paymentAmount,
        interestPayment: interestPayment,
        principalPayment: principalPayment,
        transaction: transaction,
      );

      // Busca la categoría de sistema "Pago de deuda".
      final categoryId = await _getDebtPaymentCategoryId(transaction);

      // Genera el gasto por el importe total del pago.
      final expense = ExpenseModel(
        nombre: 'Pago de deuda',
        monto: paymentAmount,
        fecha: payment.fecha,
        descripcion: payment.descripcion ?? '',
        idCategoria: categoryId,
        idUsuario: debt.idUsuario,
        origen: 'DEUDA',
        fechaRegistro: payment.fechaRegistro,
      );

      await _expenseRepository.insertExpense(expense, executor: transaction);

      return paymentId;
    });

    // Consulta la deuda después de confirmar la transacción.
    final deudaActualizada = await _debtRepository.getDebtById(payment.idDeuda);

    // Cancela las notificaciones si la deuda quedó completamente pagada.
    if (deudaActualizada != null && deudaActualizada.estado == 'Pagada') {
      // Elimina las notificaciones almacenadas en SQLite.
      await _notificationService.eliminarNotificacionesPorEvento(
        idUsuario: deudaActualizada.idUsuario,
        tipo: 'deuda',
        idEventoOrigen: payment.idDeuda,
      );

      // Cancela la alarma local programada para esta deuda.
      await _notificationService.cancelarRecordatorioDeuda(payment.idDeuda);
    }

    return paymentId;
  }

  /// Obtiene el historial de pagos de una deuda.
  Future<List<DebtPaymentModel>> getPaymentsByDebt(int idDeuda) async {
    return await _debtRepository.getPaymentsByDebt(idDeuda);
  }

  /// Obtiene el calendario persistido de una deuda en orden de vencimiento.
  Future<List<AmortizationInstallmentModel>> getAmortizationSchedule(
    int idDeuda,
  ) async {
    var schedule = await _scheduleRepository.getByDebt(idDeuda);
    if (schedule.isNotEmpty) return schedule;

    // Las bases anteriores a la versión 24 no tenían cuotas individuales.
    // Genera un plan futuro sin inventar movimientos históricos inexistentes.
    await _createFutureScheduleForExistingDebt(idDeuda);
    schedule = await _scheduleRepository.getByDebt(idDeuda);
    return schedule;
  }

  /// Registra un abono extraordinario directamente al capital.
  ///
  /// Primero calcula los intereses de los períodos vencidos.
  /// Después aplica el abono y recalcula el plazo o la cuota.
  Future<int> registerExtraordinaryPayment(DebtPaymentModel payment) async {
    _validatePayment(payment);

    // Valida la opción de amortización seleccionada.
    if (!['REDUCIR_PLAZO', 'REDUCIR_CUOTA'].contains(payment.opcionAbono)) {
      throw Exception('La opción del abono extraordinario no es válida.');
    }

    // Ejecuta las operaciones financieras dentro de una transacción.
    final paymentId = await _databaseHelper.transaction<int>((
      transaction,
    ) async {
      // Consulta la deuda dentro de la transacción.
      final debt = await _debtRepository.getDebtById(
        payment.idDeuda,
        executor: transaction,
      );

      if (debt == null) {
        throw Exception('La deuda no existe.');
      }

      if (debt.estado == 'Pagada') {
        throw Exception('La deuda ya se encuentra pagada.');
      }

      // Normaliza las fechas para comparar únicamente el día.
      final startDate = _parseDateOnly(debt.fechaInicio);
      final paymentDate = _parseDateOnly(payment.fecha);

      if (paymentDate.isBefore(startDate)) {
        throw Exception(
          'La fecha del abono no puede ser anterior al inicio de la deuda.',
        );
      }

      // Redondea el importe del abono a dos decimales.
      final paymentAmount = _roundCurrency(payment.monto);

      // El abono no puede superar el capital pendiente.
      if (paymentAmount > debt.saldoCapital) {
        throw Exception('El abono no puede ser mayor al capital pendiente.');
      }

      // Obtiene la fecha del último cálculo de intereses.
      final lastCalculationDate = debt.fechaUltimoCalculoIntereses != null
          ? _parseDateOnly(debt.fechaUltimoCalculoIntereses!)
          : startDate;

      // Calcula los períodos mensuales vencidos.
      final elapsedPeriods = _calculateElapsedPeriods(
        startDate: startDate,
        lastCalculationDate: lastCalculationDate,
        paymentDate: paymentDate,
      );

      // Obtiene la tasa mensual equivalente.
      final monthlyRate = _amortizationService.calculateMonthlyRate(
        debt.tasaInteresEA,
      );

      // Conserva los intereses pendientes anteriores.
      var pendingInterest = debt.interesesPendientes;

      // Utiliza el capital de referencia del período actual.
      var referenceCapital = debt.capitalInicioPeriodo;

      // Conserva la fecha del último cálculo.
      var updatedCalculationDate = debt.fechaUltimoCalculoIntereses;

      // Busca el siguiente aniversario mensual pendiente.
      var monthOffset = 1;
      var nextPeriodDate = _monthlyAnniversary(startDate, monthOffset);

      while (!nextPeriodDate.isAfter(lastCalculationDate)) {
        monthOffset++;
        nextPeriodDate = _monthlyAnniversary(startDate, monthOffset);
      }

      // Calcula los intereses de los períodos que ya finalizaron.
      for (var i = 0; i < elapsedPeriods; i++) {
        final periodInterest = _amortizationService.calculatePeriodInterest(
          openingBalance: referenceCapital,
          monthlyRate: monthlyRate,
        );

        // Acumula los intereses sin capitalizarlos.
        pendingInterest = _roundCurrency(
          pendingInterest + _roundCurrency(periodInterest),
        );

        // Actualiza la fecha del último período calculado.
        updatedCalculationDate = _formatDate(nextPeriodDate);

        // Los períodos siguientes utilizan el capital vigente.
        referenceCapital = debt.saldoCapital;

        monthOffset++;
        nextPeriodDate = _monthlyAnniversary(startDate, monthOffset);
      }

      // Valida el abono contra el capital disponible.
      final paymentAmountRounded = paymentAmount;

      // Aplica el abono directamente al capital.
      final updatedCapital = _roundCurrency(
        debt.saldoCapital - paymentAmountRounded,
      );

      // Conserva los intereses pendientes sin modificarlos.
      final updatedBalance = _roundCurrency(updatedCapital + pendingInterest);

      // Calcula los períodos transcurridos desde el inicio.
      final totalElapsedPeriods = _calculateElapsedPeriods(
        startDate: startDate,
        lastCalculationDate: startDate,
        paymentDate: paymentDate,
      );

      // Calcula los meses restantes del plazo.
      final remainingTerm = debt.plazo != null
          ? debt.plazo! - totalElapsedPeriods
          : null;

      var updatedTerm = debt.plazo;
      var updatedInstallment = debt.cuotaMensual;

      // Recalcula las condiciones de amortización.
      if (updatedCapital > 0) {
        if (payment.opcionAbono == 'REDUCIR_PLAZO') {
          // Mantiene la cuota y reduce el número de períodos.
          if (debt.cuotaMensual == null || debt.plazo == null) {
            throw Exception(
              'La deuda no tiene condiciones de amortización definidas.',
            );
          }

          if (remainingTerm == null || remainingTerm <= 0) {
            throw Exception(
              'No existen cuotas pendientes para reducir el plazo.',
            );
          }

          final newRemainingTerm = _amortizationService.calculateReducedTerm(
            principal: updatedCapital,
            monthlyRate: monthlyRate,
            installment: debt.cuotaMensual!,
          );

          updatedTerm = totalElapsedPeriods + newRemainingTerm;
        } else {
          // Mantiene el plazo final y reduce el valor de la cuota.
          if (debt.plazo == null ||
              remainingTerm == null ||
              remainingTerm <= 0) {
            throw Exception(
              'No existen cuotas pendientes para recalcular la cuota.',
            );
          }

          updatedInstallment = _amortizationService.calculateReducedInstallment(
            principal: updatedCapital,
            monthlyRate: monthlyRate,
            remainingTermInMonths: remainingTerm,
          );
        }
      }

      // Determina el capital de referencia del período actual.
      //
      // Si ya terminó un período, o el abono se realiza exactamente
      // en la fecha de referencia, el nuevo capital inicia el período.
      //
      // Si el abono ocurre a mitad del período, se conserva el capital
      // anterior para no modificar los intereses de ese período.
      final updatedReferenceCapital =
          elapsedPeriods > 0 || !paymentDate.isAfter(lastCalculationDate)
          ? updatedCapital
          : debt.capitalInicioPeriodo;

      // La deuda queda pagada cuando el capital llega a cero.
      final newStatus = updatedCapital == 0 ? 'Pagada' : 'Activa';

      // Construye el movimiento extraordinario.
      final registeredPayment = payment.copyWith(
        monto: paymentAmountRounded,
        abonoCapital: paymentAmountRounded,
        interesesPagados: 0,
        tipoPago: 'EXTRAORDINARIO',
      );

      // Registra el movimiento dentro de la transacción.
      final paymentId = await _debtRepository.insertPayment(
        registeredPayment,
        executor: transaction,
      );

      // Actualiza la deuda con los nuevos valores financieros.
      final updatedDebt = debt.copyWith(
        saldoCapital: updatedCapital,
        capitalInicioPeriodo: updatedReferenceCapital,
        interesesPendientes: pendingInterest,
        saldoPendiente: updatedBalance,
        fechaUltimoCalculoIntereses: updatedCalculationDate,
        plazo: updatedTerm,
        cuotaMensual: updatedInstallment,
        estado: newStatus,
      );

      await _debtRepository.updateDebt(updatedDebt, executor: transaction);

      // Un abono extraordinario modifica plazo o cuota. Conserva las cuotas
      // ya pagadas y reemplaza las pendientes por el nuevo plan financiero.
      await _regenerateOutstandingSchedule(
        debt: updatedDebt,
        paymentDate: paymentDate,
        transaction: transaction,
      );

      // Obtiene la categoría utilizada para los gastos de deuda.
      final categoryId = await _getDebtPaymentCategoryId(transaction);

      // Registra el gasto por el importe total del abono.
      final expense = ExpenseModel(
        nombre: 'Abono extraordinario a deuda',
        monto: paymentAmountRounded,
        fecha: payment.fecha,
        descripcion: payment.descripcion ?? '',
        idCategoria: categoryId,
        idUsuario: debt.idUsuario,
        origen: 'DEUDA',
        fechaRegistro: payment.fechaRegistro,
      );

      // Registra el gasto dentro de la transacción.
      await _expenseRepository.insertExpense(expense, executor: transaction);

      return paymentId;
    });

    // Consulta la deuda después de confirmar la transacción.
    final deudaActualizada = await _debtRepository.getDebtById(payment.idDeuda);

    // Cancela las notificaciones si la deuda quedó completamente pagada.
    if (deudaActualizada != null && deudaActualizada.estado == 'Pagada') {
      // Elimina las notificaciones almacenadas en SQLite.
      await _notificationService.eliminarNotificacionesPorEvento(
        idUsuario: deudaActualizada.idUsuario,
        tipo: 'deuda',
        idEventoOrigen: payment.idDeuda,
      );

      // Cancela la alarma local programada para esta deuda.
      await _notificationService.cancelarRecordatorioDeuda(payment.idDeuda);
    }

    // Devuelve el identificador del abono registrado.
    return paymentId;
  }

  // ---------------------------------------------------------------------------
  // CALENDARIO DE AMORTIZACIÓN
  // ---------------------------------------------------------------------------

  /// Construye cuotas francesas a partir de las condiciones vigentes.
  ///
  /// La última cuota absorbe cualquier diferencia de redondeo para que el
  /// saldo final del calendario sea exactamente cero.
  List<AmortizationInstallmentModel> _buildInstallments({
    required DebtModel debt,
    required int firstInstallmentNumber,
    required DateTime firstDueDate,
    required int termInMonths,
  }) {
    if (debt.idDeuda == null || termInMonths <= 0) return [];

    final monthlyRate = _amortizationService.calculateMonthlyRate(
      debt.tasaInteresEA,
    );
    final fixedInstallment = _roundCurrency(
      debt.cuotaMensual ??
          _amortizationService.calculateMonthlyInstallment(
            principal: debt.saldoCapital,
            monthlyRate: monthlyRate,
            termInMonths: termInMonths,
          ),
    );
    final originalStartDate = _parseDateOnly(debt.fechaInicio);
    var remainingCapital = _roundCurrency(debt.saldoCapital);
    final installments = <AmortizationInstallmentModel>[];

    for (var index = 0; index < termInMonths; index++) {
      final isLastInstallment = index == termInMonths - 1;
      final openingCapital = remainingCapital;
      final scheduledInterest = _roundCurrency(openingCapital * monthlyRate);
      final scheduledPrincipal = isLastInstallment
          ? openingCapital
          : _roundCurrency(
              fixedInstallment - scheduledInterest,
            ).clamp(0, openingCapital).toDouble();
      final installmentAmount = _roundCurrency(
        scheduledInterest + scheduledPrincipal,
      );
      remainingCapital = _roundCurrency(openingCapital - scheduledPrincipal);

      // Conserva el día original de la deuda para meses con distinta duración.
      final monthsFromStart =
          _monthsBetween(originalStartDate, firstDueDate) + index;
      final dueDate = _monthlyAnniversary(originalStartDate, monthsFromStart);

      installments.add(
        AmortizationInstallmentModel(
          idDeuda: debt.idDeuda!,
          numeroCuota: firstInstallmentNumber + index,
          fechaVencimiento: _formatDate(dueDate),
          capitalInicial: openingCapital,
          interesProgramado: scheduledInterest,
          abonoCapitalProgramado: scheduledPrincipal,
          valorCuota: installmentAmount,
          saldoCapitalFinal: remainingCapital,
        ),
      );
    }

    return installments;
  }

  /// Aplica un pago ordinario a las cuotas pendientes más antiguas.
  Future<void> _applyOrdinaryPaymentToSchedule({
    required int debtId,
    required String paymentDate,
    required double paymentAmount,
    required double interestPayment,
    required double principalPayment,
    required DatabaseExecutor transaction,
  }) async {
    final outstanding = await _scheduleRepository.getOutstandingByDebt(
      debtId,
      executor: transaction,
    );
    var remainingAmount = paymentAmount;
    var remainingInterest = interestPayment;

    for (final installment in outstanding) {
      if (remainingAmount <= 0) break;

      final pendingInstallment = _roundCurrency(
        installment.valorCuota - installment.montoPagado,
      );
      if (pendingInstallment <= 0) continue;

      final appliedAmount = remainingAmount < pendingInstallment
          ? remainingAmount
          : pendingInstallment;
      final appliedInterest = remainingInterest < appliedAmount
          ? remainingInterest
          : appliedAmount;
      final appliedPrincipal = _roundCurrency(appliedAmount - appliedInterest);
      final newAmount = _roundCurrency(installment.montoPagado + appliedAmount);
      final isPaid = newAmount >= installment.valorCuota;

      await _scheduleRepository.updateInstallment(
        installment.copyWith(
          montoPagado: newAmount,
          interesesPagados: _roundCurrency(
            installment.interesesPagados + appliedInterest,
          ),
          abonoCapitalPagado: _roundCurrency(
            installment.abonoCapitalPagado + appliedPrincipal,
          ),
          estado: isPaid ? 'PAGADA' : 'PARCIAL',
          fechaPago: paymentDate,
        ),
        executor: transaction,
      );

      remainingAmount = _roundCurrency(remainingAmount - appliedAmount);
      remainingInterest = _roundCurrency(remainingInterest - appliedInterest);
    }
  }

  /// Reemplaza las cuotas no pagadas cuando un abono cambia las condiciones.
  Future<void> _regenerateOutstandingSchedule({
    required DebtModel debt,
    required DateTime paymentDate,
    required DatabaseExecutor transaction,
  }) async {
    final outstanding = await _scheduleRepository.getOutstandingByDebt(
      debt.idDeuda!,
      executor: transaction,
    );
    if (outstanding.isEmpty) return;

    await _scheduleRepository.deleteOutstandingByDebt(
      debt.idDeuda!,
      executor: transaction,
    );
    if (debt.estado == 'Pagada' || debt.plazo == null) return;

    final firstNumber = outstanding.first.numeroCuota;
    final remainingTerm = debt.plazo! - firstNumber + 1;
    if (remainingTerm <= 0) return;

    final startDate = _parseDateOnly(debt.fechaInicio);
    var monthsFromStart = 1;
    var nextDueDate = _monthlyAnniversary(startDate, monthsFromStart);
    while (nextDueDate.isBefore(paymentDate)) {
      monthsFromStart++;
      nextDueDate = _monthlyAnniversary(startDate, monthsFromStart);
    }

    await _scheduleRepository.insertInstallments(
      _buildInstallments(
        debt: debt,
        firstInstallmentNumber: firstNumber,
        firstDueDate: nextDueDate,
        termInMonths: remainingTerm,
      ),
      executor: transaction,
    );
  }

  /// Genera el calendario futuro de una deuda creada antes de esta versión.
  Future<void> _createFutureScheduleForExistingDebt(int idDeuda) async {
    await _databaseHelper.transaction<void>((transaction) async {
      final existing = await _scheduleRepository.getOutstandingByDebt(
        idDeuda,
        executor: transaction,
      );
      if (existing.isNotEmpty) return;

      final debt = await _debtRepository.getDebtById(
        idDeuda,
        executor: transaction,
      );
      if (debt == null ||
          debt.estado == 'Pagada' ||
          debt.plazo == null ||
          debt.saldoCapital <= 0) {
        return;
      }

      final startDate = _parseDateOnly(debt.fechaInicio);
      final today = _parseDateOnly(DateTime.now().toIso8601String());
      var monthsFromStart = 1;
      var nextDueDate = _monthlyAnniversary(startDate, monthsFromStart);
      while (!nextDueDate.isAfter(today)) {
        monthsFromStart++;
        nextDueDate = _monthlyAnniversary(startDate, monthsFromStart);
      }

      final elapsedMonths = monthsFromStart - 1;
      final remainingTerm = debt.plazo! - elapsedMonths;
      if (remainingTerm <= 0) return;

      await _scheduleRepository.insertInstallments(
        _buildInstallments(
          debt: debt,
          firstInstallmentNumber: elapsedMonths + 1,
          firstDueDate: nextDueDate,
          termInMonths: remainingTerm,
        ),
        executor: transaction,
      );
    });
  }

  // ---------------------------------------------------------------------------
  // VALIDACIONES
  // ---------------------------------------------------------------------------

  /// Valida los datos principales de una deuda.
  void _validateDebt(DebtModel debt) {
    if (debt.acreedor.trim().isEmpty) {
      throw Exception('El acreedor es obligatorio.');
    }

    if (debt.montoTotal <= 0) {
      throw Exception('El monto total debe ser mayor a cero.');
    }

    if (debt.saldoPendiente < 0) {
      throw Exception('El saldo pendiente no puede ser negativo.');
    }

    // Valida que la tasa efectiva anual no sea negativa.
    if (debt.tasaInteresEA < 0) {
      throw Exception('La tasa de interés E.A. no puede ser negativa.');
    }

    if (debt.plazo != null && debt.plazo! <= 0) {
      throw Exception('El plazo debe ser mayor a cero.');
    }

    if (debt.idUsuario <= 0) {
      throw Exception('El usuario de la deuda no es válido.');
    }
  }

  /// Valida los datos de un pago.
  void _validatePayment(DebtPaymentModel payment) {
    if (payment.monto <= 0) {
      throw Exception('El monto del pago debe ser mayor a cero.');
    }

    if (payment.idDeuda <= 0) {
      throw Exception('La deuda asociada no es válida.');
    }
  }

  // ---------------------------------------------------------------------------
  // CATEGORÍA DEL GASTO AUTOMÁTICO
  // ---------------------------------------------------------------------------

  /// Obtiene el ID de la categoría de sistema utilizada
  /// para los gastos generados por pagos de deuda.
  Future<int> _getDebtPaymentCategoryId(DatabaseExecutor transaction) async {
    final result = await transaction.query(
      'categoria',
      columns: ['id_categoria'],
      where: 'nombre = ? AND tipo = ? AND es_sistema = 1',
      whereArgs: ['Pago de deuda', 'GASTO'],
      limit: 1,
    );

    if (result.isEmpty) {
      throw Exception('No existe la categoría de sistema "Pago de deuda".');
    }

    return result.first['id_categoria'] as int;
  }

  // ---------------------------------------------------------------------------
  // CÁLCULO DE PERÍODOS E INTERESES
  // ---------------------------------------------------------------------------

  /// Calcula los períodos mensuales vencidos desde la fecha
  /// del último cálculo hasta la fecha del pago.
  ///
  /// Cada período conserva como referencia el día original
  /// de inicio de la deuda.
  int _calculateElapsedPeriods({
    required DateTime startDate,
    required DateTime lastCalculationDate,
    required DateTime paymentDate,
  }) {
    // No calcula intereses antes del inicio de la deuda.
    if (paymentDate.isBefore(startDate)) {
      return 0;
    }

    var periods = 0;
    var monthOffset = 1;

    // Obtiene el siguiente aniversario mensual desde el inicio.
    var nextPeriodDate = _monthlyAnniversary(startDate, monthOffset);

    // Omite los períodos que ya fueron calculados.
    while (!nextPeriodDate.isAfter(lastCalculationDate)) {
      monthOffset++;
      nextPeriodDate = _monthlyAnniversary(startDate, monthOffset);
    }

    // Cuenta los períodos que ya finalizaron a la fecha del pago.
    while (!nextPeriodDate.isAfter(paymentDate)) {
      periods++;
      monthOffset++;

      nextPeriodDate = _monthlyAnniversary(startDate, monthOffset);
    }

    return periods;
  }

  /// Calcula un aniversario mensual desde la fecha original.
  ///
  /// Si el día original no existe en el mes de destino,
  /// utiliza el último día disponible de ese mes.
  DateTime _monthlyAnniversary(DateTime startDate, int monthsToAdd) {
    // Obtiene el mes de destino.
    final targetMonth = DateTime(
      startDate.year,
      startDate.month + monthsToAdd,
      1,
    );

    // Determina el último día del mes de destino.
    final lastDay = DateTime(targetMonth.year, targetMonth.month + 1, 0).day;

    // Conserva el día original o utiliza el último día disponible.
    final day = startDate.day > lastDay ? lastDay : startDate.day;

    return DateTime(targetMonth.year, targetMonth.month, day);
  }

  /// Calcula la distancia mensual entre dos fechas normalizadas.
  int _monthsBetween(DateTime startDate, DateTime endDate) {
    return (endDate.year - startDate.year) * 12 +
        endDate.month -
        startDate.month;
  }

  /// Distribuye un pago ordinario entre intereses pendientes
  /// y capital.
  ///
  /// Primero cubre los intereses y luego reduce el capital.
  Map<String, double> _distributePayment({
    required double paymentAmount,
    required double pendingInterest,
    required double capitalBalance,
  }) {
    // El pago no puede destinar a intereses más de lo pendiente.
    final interestPayment = paymentAmount >= pendingInterest
        ? pendingInterest
        : paymentAmount;

    // Calcula el importe disponible después de pagar intereses.
    final remainingPayment = paymentAmount - interestPayment;

    // El abono a capital no puede superar el capital pendiente.
    final principalPayment = remainingPayment >= capitalBalance
        ? capitalBalance
        : remainingPayment;

    // Redondea los importes registrados a dos decimales.
    final roundedInterest = _roundCurrency(interestPayment);
    final roundedPrincipal = _roundCurrency(principalPayment);

    return {
      'interesesPagados': roundedInterest,
      'abonoCapital': roundedPrincipal,
    };
  }

  // ---------------------------------------------------------------------------
  // UTILIDADES
  // ---------------------------------------------------------------------------

  /// Redondea un importe monetario a dos decimales.
  double _roundCurrency(double amount) {
    return double.parse(amount.toStringAsFixed(2));
  }

  /// Convierte una fecha ISO en una fecha sin componente de hora.
  DateTime _parseDateOnly(String date) {
    final parsedDate = DateTime.parse(date);

    return DateTime(parsedDate.year, parsedDate.month, parsedDate.day);
  }

  /// Convierte una fecha al formato ISO YYYY-MM-DD.
  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');

    return '$year-$month-$day';
  }
}
