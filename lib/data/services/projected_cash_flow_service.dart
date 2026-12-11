import '../models/projected_cycle_model.dart';
import '../models/fixed_income_config_model.dart';
import '../models/fixed_income_receipt_model.dart';
import '../repositories/fixed_income_repository.dart';
import '../repositories/income_repository.dart';
import '../repositories/expense_repository.dart';
import 'fixed_income_service.dart';

import '../models/obligation_model.dart';
import '../repositories/obligation_repository.dart';
import '../models/projected_commitment_model.dart';

import '../repositories/amortization_schedule_repository.dart';
import 'package:finanzas_app/data/models/debt_model.dart';
import 'package:finanzas_app/data/repositories/debt_repository.dart';

/// Servicio encargado de generar los ciclos del flujo de caja proyectado.
class ProjectedCashFlowService {
  final FixedIncomeRepository _fixedIncomeRepository;
  final IncomeRepository _incomeRepository;
  final ExpenseRepository _expenseRepository;

  final ObligationRepository _obligationRepository;
  final AmortizationScheduleRepository _amortizationRepository;
  // Repositorio encargado de consultar los datos de las deudas.
  final DebtRepository _debtRepository;

  // Servicio encargado de calcular las fechas de ingresos fijos.
  late final FixedIncomeService _fixedIncomeService;

  // Constructor con repositorios inyectables para facilitar las pruebas.
  ProjectedCashFlowService({
    FixedIncomeRepository? fixedIncomeRepository,
    IncomeRepository? incomeRepository,
    ExpenseRepository? expenseRepository,
    ObligationRepository? obligationRepository,
    AmortizationScheduleRepository? amortizationRepository,
    DebtRepository? debtRepository,
  }) : _fixedIncomeRepository =
           fixedIncomeRepository ?? FixedIncomeRepository(),
       _incomeRepository = incomeRepository ?? IncomeRepository(),
       _expenseRepository = expenseRepository ?? ExpenseRepository(),
       _obligationRepository = obligationRepository ?? ObligationRepository(),
       _amortizationRepository =
           amortizationRepository ?? AmortizationScheduleRepository(),
       _debtRepository = debtRepository ?? DebtRepository() {
    // Inicializa el servicio de ingresos fijos con el repositorio correspondiente.
    _fixedIncomeService = FixedIncomeService(
      repository: _fixedIncomeRepository,
    );
  }

  /// Genera los ciclos actuales y futuros del usuario.
  ///
  /// Por defecto genera seis ciclos: el actual y los cinco siguientes.
  Future<List<ProjectedCycleModel>> getProjectedCycles({
    required int idUsuario,
    DateTime? referenceDate,
    int numberOfCycles = 6,
  }) async {
    if (numberOfCycles <= 0) return [];

    final today = _dateOnly(referenceDate ?? DateTime.now());

    // Consulta la configuración activa del usuario.
    final config = await _fixedIncomeRepository.getActiveConfig(idUsuario);

    if (config == null || config.idConfiguracion == null) {
      return [];
    }

    // Calcula el saldo real con los movimientos registrados.
    final realBalance = await _getRealBalance(idUsuario, today);

    // Consulta fechas suficientes para encontrar el ciclo actual
    // y los siguientes ciclos.
    final originalDates = await _fixedIncomeService.getScheduledDates(
      config,
      desde: today.subtract(const Duration(days: 400)),
      hasta: today.add(const Duration(days: 400)),
    );

    if (originalDates.isEmpty) return [];

    // Consulta las recepciones existentes de la configuración.
    final receipts = await _fixedIncomeRepository.getReceiptsByConfig(
      config.idConfiguracion!,
    );

    // Relaciona cada recepción con su fecha programada original.
    final receiptsByOriginalDate = <String, FixedIncomeReceiptModel>{};

    for (final receipt in receipts) {
      receiptsByOriginalDate[receipt.fechaProgramadaOriginal] = receipt;
    }

    // Agrupa los ingresos previstos por fecha efectiva.
    // Esto evita generar ciclos duplicados si dos recepciones
    // terminan programadas para el mismo día.
    final incomeByDate = <DateTime, double>{};

    for (final originalDate in originalDates) {
      final originalDateKey = _formatDate(originalDate);
      final receipt = receiptsByOriginalDate[originalDateKey];

      // La recepción cancelada conserva su fecha como límite del ciclo,
      // pero no genera ingresos previstos.
      if (receipt != null && receipt.estado == 'CANCELADA') {
        incomeByDate[_dateOnly(originalDate)] = 0;
        continue;
      }

      // Si existe una recepción, utiliza su fecha efectiva.
      // De lo contrario, conserva la fecha calculada originalmente.
      final effectiveDate = receipt == null
          ? _dateOnly(originalDate)
          : _dateOnly(DateTime.parse(receipt.fechaProgramada));

      // Respeta los límites de la configuración.
      final configStart = _dateOnly(DateTime.parse(config.fechaInicio));

      if (effectiveDate.isBefore(configStart)) {
        continue;
      }

      if (config.fechaFin != null) {
        final configEnd = _dateOnly(DateTime.parse(config.fechaFin!));

        if (effectiveDate.isAfter(configEnd)) {
          continue;
        }
      }

      // Calcula el monto que todavía se espera recibir.
      final expectedIncome = await _getExpectedIncome(config, receipt);

      incomeByDate[effectiveDate] =
          (incomeByDate[effectiveDate] ?? 0) + expectedIncome;
    }

    // Ordena las fechas efectivas de recepción.
    final cycleDates = incomeByDate.keys.toList()
      ..sort((a, b) => a.compareTo(b));

    if (cycleDates.isEmpty) return [];

    // Copia las fechas de recepción para utilizarlas como límites de los ciclos.
    final boundaries = List<DateTime>.from(cycleDates);

    // Busca la última recepción que ocurrió en la fecha actual o antes.
    int startIndex = boundaries.lastIndexWhere((date) => !date.isAfter(today));

    // Si todavía no existe una recepción anterior, crea un ciclo previo.
    // Este ciclo comienza hoy y termina el día anterior al primer ingreso fijo.
    if (startIndex < 0) {
      boundaries.insert(0, today);
      startIndex = 0;
    }

    if (config.fechaFin != null) {
      final configEnd = _dateOnly(DateTime.parse(config.fechaFin!));
      final terminalDate = configEnd.add(const Duration(days: 1));

      if (boundaries.last.isBefore(terminalDate)) {
        boundaries.add(terminalDate);
      }
    }

    // Se requiere una fecha posterior para determinar el final
    // de cada ciclo.
    final availableCycles = boundaries.length - startIndex - 1;

    if (availableCycles <= 0) return [];

    final cyclesToGenerate = availableCycles < numberOfCycles
        ? availableCycles
        : numberOfCycles;

    final cycles = <ProjectedCycleModel>[];

    for (int i = 0; i < cyclesToGenerate; i++) {
      final startDate = boundaries[startIndex + i];

      // El ciclo termina el día anterior a la siguiente recepción.
      final endDate = boundaries[startIndex + i + 1].subtract(
        const Duration(days: 1),
      );

      cycles.add(
        ProjectedCycleModel(
          startDate: startDate,
          endDate: endDate,
          realBalance: realBalance,
          expectedIncome: incomeByDate[startDate] ?? 0,
          pendingCommitments: 0,
        ),
      );
    }

    // Incorpora las obligaciones pendientes a los ciclos generados.
    return await _includePendingObligations(
      idUsuario: idUsuario,
      today: today,
      cycles: cycles,
    );
  }

  /// Incorpora las obligaciones pendientes y las recurrencias futuras
  /// a los ciclos proyectados, sin modificar registros en SQLite.
  Future<List<ProjectedCycleModel>> _includePendingObligations({
    required int idUsuario,
    required DateTime today,
    required List<ProjectedCycleModel> cycles,
  }) async {
    if (cycles.isEmpty) return cycles;

    // Consulta directamente las obligaciones sin materializar recurrencias.
    final obligations = await _obligationRepository.getObligationsByUser(
      idUsuario,
    );

    // Consulta las cuotas pendientes de las deudas del usuario.
    final installments = await _amortizationRepository.getOutstandingByUser(
      idUsuario,
    );

    // Consultar las deudas para relacionar cada cuota con su acreedor.
    final debts = installments.isEmpty
        ? <DebtModel>[]
        : await _debtRepository.getDebtsByUser(idUsuario);

    // Crear una relación entre el identificador de la deuda y su acreedor.
    final debtNames = <int, String>{
      for (final debt in debts)
        if (debt.idDeuda != null) debt.idDeuda!: debt.acreedor,
    };

    // Almacena los compromisos individuales de cada ciclo.
    final commitmentsByCycle = List.generate(
      cycles.length,
      (_) => <ProjectedCommitmentModel>[],
    );

    // Asigna un compromiso al ciclo correspondiente.
    void assignCommitment({
      required int sourceId,
      required String sourceType,
      required String description,
      required double amount,
      required DateTime dueDate,
    }) {
      int cycleIndex = -1;

      // Las obligaciones vencidas se asignan al primer ciclo disponible.
      if (dueDate.isBefore(today)) {
        cycleIndex = 0;
      } else {
        for (int i = 0; i < cycles.length; i++) {
          final cycle = cycles[i];

          if (!dueDate.isBefore(cycle.startDate) &&
              !dueDate.isAfter(cycle.endDate)) {
            cycleIndex = i;
            break;
          }
        }
      }

      if (cycleIndex < 0) return;

      final cycle = cycles[cycleIndex];

      // Conserva el detalle del compromiso dentro de su ciclo.
      commitmentsByCycle[cycleIndex].add(
        ProjectedCommitmentModel(
          sourceId: sourceId,
          sourceType: sourceType,
          description: description,
          amount: amount,
          dueDate: dueDate,
          cycleId: _formatDate(cycle.startDate),
        ),
      );
    }

    // Incorpora las obligaciones pendientes registradas.
    for (final obligation in obligations) {
      if (obligation.estado != 'Pendiente') continue;

      final dueDate = DateTime.tryParse(obligation.fechaVencimiento);
      if (dueDate == null) continue;

      assignCommitment(
        sourceId: obligation.idObligacion ?? 0,
        sourceType: 'OBLIGACION',
        description: obligation.nombre,
        amount: obligation.monto,
        dueDate: _dateOnly(dueDate),
      );
    }

    // Evita incorporar dos veces una misma cuota.
    final includedInstallmentIds = <int>{};

    // Incorpora las cuotas pendientes del calendario de amortización.
    for (final installment in installments) {
      final installmentId = installment.idCuotaAmortizacion;

      // Las cuotas persistidas deben tener un identificador.
      if (installmentId == null) continue;

      if (!includedInstallmentIds.add(installmentId)) continue;

      // Calcula el valor que todavía falta pagar.
      final pendingAmount = installment.valorCuota - installment.montoPagado;

      // Omite cuotas que no tengan saldo pendiente.
      if (pendingAmount <= 0) continue;

      final dueDate = DateTime.tryParse(installment.fechaVencimiento);

      if (dueDate == null) continue;

      // Obtiene el nombre del acreedor asociado a la cuota.
      final creditorName = debtNames[installment.idDeuda];

      // Utiliza el nombre del acreedor o el identificador como respaldo.
      final description = creditorName != null && creditorName.trim().isNotEmpty
          ? 'Cuota ${installment.numeroCuota} - ${creditorName.trim()}'
          : 'Cuota ${installment.numeroCuota} - Deuda ${installment.idDeuda}';

      // Agrega la cuota como compromiso del ciclo correspondiente.
      assignCommitment(
        sourceId: installmentId,
        sourceType: 'CUOTA_DEUDA',
        description: description,
        amount: pendingAmount,
        dueDate: _dateOnly(dueDate),
      );
    }

    // Agrupa las obligaciones recurrentes por serie.
    final recurringGroups = <String, List<ObligationModel>>{};

    for (final obligation in obligations) {
      if (!obligation.esRecurrente || !obligation.recurrenciaActiva) {
        continue;
      }

      final groupId = obligation.idGrupoRecurrencia ?? obligation.idObligacion;

      if (groupId == null) continue;

      recurringGroups.putIfAbsent(groupId.toString(), () => []).add(obligation);
    }

    // Calcula virtualmente las siguientes ocurrencias de cada recurrencia.
    for (final group in recurringGroups.values) {
      group.sort((a, b) {
        return DateTime.parse(
          a.fechaVencimiento,
        ).compareTo(DateTime.parse(b.fechaVencimiento));
      });

      final latestObligation = group.last;
      final latestDate = DateTime.parse(latestObligation.fechaVencimiento);

      final frecuencia = latestObligation.frecuencia;
      final diaVencimiento = latestObligation.diaVencimiento;

      if (frecuencia == null || diaVencimiento == null) continue;

      DateTime? nextDate = _calculateProjectedRecurrenceDate(
        latestDate,
        frecuencia,
        diaVencimiento,
      );

      if (nextDate == null) continue;

      // Omite períodos anteriores a hoy que no estén materializados.
      while (nextDate != null && nextDate.isBefore(today)) {
        nextDate = _calculateProjectedRecurrenceDate(
          nextDate,
          frecuencia,
          diaVencimiento,
        );
      }

      final lastCycleDate = cycles.last.endDate;

      // Agrega las ocurrencias futuras sin guardarlas en SQLite.
      while (nextDate != null && !nextDate.isAfter(lastCycleDate)) {
        assignCommitment(
          sourceId: latestObligation.idObligacion ?? 0,
          sourceType: 'OBLIGACION',
          description: latestObligation.nombre,
          amount: latestObligation.monto,
          dueDate: nextDate,
        );

        nextDate = _calculateProjectedRecurrenceDate(
          nextDate,
          frecuencia,
          diaVencimiento,
        );
      }
    }

    // Almacena los ciclos con sus compromisos y saldos actualizados.
    final projectedCycles = <ProjectedCycleModel>[];

    // El primer ciclo comienza con el saldo real calculado hasta hoy.
    double availableBalance = cycles.first.realBalance;

    for (int index = 0; index < cycles.length; index++) {
      final cycle = cycles[index];
      final commitments = commitmentsByCycle[index];

      // Calcula el total de compromisos asignados al ciclo.
      final totalCommitments = commitments.fold<double>(
        0,
        (total, commitment) => total + commitment.amount,
      );

      // Construye el ciclo utilizando el saldo trasladado del período anterior.
      final projectedCycle = ProjectedCycleModel(
        startDate: cycle.startDate,
        endDate: cycle.endDate,
        realBalance: availableBalance,
        expectedIncome: cycle.expectedIncome,
        pendingCommitments: totalCommitments,
        commitments: commitments,
      );

      projectedCycles.add(projectedCycle);

      // El disponible de este ciclo será el saldo inicial del siguiente.
      availableBalance = projectedCycle.projectedAvailable;
    }

    return projectedCycles;
  }

  /// Calcula la siguiente fecha de una obligación recurrente.
  ///
  /// Ajusta el día al último día del mes cuando sea necesario.
  DateTime? _calculateProjectedRecurrenceDate(
    DateTime currentDate,
    String frecuencia,
    int diaVencimiento,
  ) {
    int monthsToAdd;

    switch (frecuencia) {
      case 'Mensual':
        monthsToAdd = 1;
        break;
      case 'Trimestral':
        monthsToAdd = 3;
        break;
      case 'Semestral':
        monthsToAdd = 6;
        break;
      case 'Anual':
        monthsToAdd = 12;
        break;
      default:
        return null;
    }

    final targetMonth = DateTime(
      currentDate.year,
      currentDate.month + monthsToAdd,
      1,
    );

    // Evita fechas inválidas como el día 31 en meses más cortos.
    final lastDayOfMonth = DateTime(
      targetMonth.year,
      targetMonth.month + 1,
      0,
    ).day;

    final day = diaVencimiento > lastDayOfMonth
        ? lastDayOfMonth
        : diaVencimiento;

    return DateTime(targetMonth.year, targetMonth.month, day);
  }

  /// Calcula el saldo real mediante los ingresos y gastos registrados.
  Future<double> _getRealBalance(int idUsuario, DateTime referenceDate) async {
    // Consulta los movimientos financieros del usuario.
    final incomes = await _incomeRepository.getIncomesByUser(idUsuario);
    final expenses = await _expenseRepository.getExpensesByUser(idUsuario);

    double totalIncomes = 0;
    double totalExpenses = 0;

    // Calcula los ingresos recibidos hasta la fecha de referencia.
    // Se comparan únicamente las fechas, ignorando las horas.
    for (final income in incomes) {
      final incomeDate = _dateOnly(DateTime.parse(income.fecha));

      if (!incomeDate.isAfter(referenceDate)) {
        totalIncomes += income.monto;
      }
    }

    // Calcula los gastos realizados hasta la fecha de referencia.
    // Se comparan únicamente las fechas, ignorando las horas.
    for (final expense in expenses) {
      final expenseDate = _dateOnly(DateTime.parse(expense.fecha));

      if (!expenseDate.isAfter(referenceDate)) {
        totalExpenses += expense.monto;
      }
    }

    return totalIncomes - totalExpenses;
  }

  /// Calcula cuánto ingreso fijo queda pendiente de recibir.
  Future<double> _getExpectedIncome(
    FixedIncomeConfigModel config,
    FixedIncomeReceiptModel? receipt,
  ) async {
    // Si no existe una recepción materializada, utiliza el monto
    // configurado para esa fecha programada.
    if (receipt == null) {
      return config.monto;
    }

    // Una recepción completada ya está contabilizada como ingreso real.
    if (receipt.estado == 'RECIBIDO') {
      return 0;
    }

    // Una recepción pendiente conserva el monto esperado completo.
    if (receipt.estado == 'PENDIENTE') {
      return receipt.montoEsperado;
    }

    // Si la recepción es parcial, descuenta los abonos realizados.
    if (receipt.estado == 'PARCIAL') {
      final payments = await _fixedIncomeRepository.getPaymentsByReceipt(
        receipt.idRecepcion!,
      );

      final totalApplied = payments.fold<double>(
        0,
        (total, payment) => total + payment.montoAplicado,
      );

      final pendingAmount = receipt.montoEsperado - totalApplied;

      return pendingAmount > 0 ? pendingAmount : 0;
    }

    return 0;
  }

  /// Normaliza una fecha para trabajar únicamente con día, mes y año.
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
