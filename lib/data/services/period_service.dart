import '../repositories/expense_repository.dart';
import '../repositories/income_repository.dart';
import '../../shared/utils/period_utils.dart';

/// Resultado del cálculo del saldo anterior.
///
/// Permite distinguir entre un saldo real de $0
/// y la ausencia de un período financiero anterior.
class PreviousPeriodBalance {
  final double amount;
  final bool hasPreviousPeriod;

  const PreviousPeriodBalance({
    required this.amount,
    required this.hasPreviousPeriod,
  });
}

/// Servicio encargado de calcular los valores financieros
/// relacionados con los períodos mensuales.
class PeriodService {
  /// Repositorio de ingresos.
  final IncomeRepository _incomeRepository = IncomeRepository();

  /// Repositorio de gastos.
  final ExpenseRepository _expenseRepository = ExpenseRepository();

  /// Calcula el saldo acumulado antes del período consultado.
  ///
  /// Incluye todos los ingresos fijos y adicionales recibidos,
  /// así como todos los gastos registrados antes del período.
  /// No utiliza la fecha de instalación como límite financiero.
  Future<double> calculateInitialBalance({
    required int idUsuario,
    required DateTime currentPeriodStart,
    required DateTime registrationDate,
  }) async {
    // Convierte el inicio del período al formato ISO de SQLite.
    final fechaLimite =
        '${currentPeriodStart.year.toString().padLeft(4, '0')}-'
        '${currentPeriodStart.month.toString().padLeft(2, '0')}-'
        '${currentPeriodStart.day.toString().padLeft(2, '0')}';

    // Obtiene el total de ingresos anteriores al período.
    final totalIncome = await _incomeRepository.getIncomeTotalBeforeDate(
      idUsuario,
      fechaLimite,
    );

    // Obtiene el total de gastos anteriores al período.
    final totalExpenses = await _expenseRepository.getExpenseTotalBeforeDate(
      idUsuario,
      fechaLimite,
    );

    // Calcula el saldo acumulado.
    return totalIncome - totalExpenses;
  }

  /// Calcula el saldo con el que terminó el período anterior.
  ///
  /// Si no existe un período financiero anterior al período seleccionado,
  /// devuelve hasPreviousPeriod = false.
  Future<PreviousPeriodBalance> calculatePreviousPeriodBalance({
    required int idUsuario,
    required DateTime selectedPeriodStart,
    required DateTime registrationDate,
  }) async {
    final firstPeriodStart = PeriodUtils.startOfMonth(registrationDate);

    // Si el período seleccionado es el primer período financiero
    // del usuario, no existe un período anterior.
    if (!selectedPeriodStart.isAfter(firstPeriodStart)) {
      return const PreviousPeriodBalance(amount: 0, hasPreviousPeriod: false);
    }

    // Calcula el saldo acumulado hasta el inicio del período seleccionado.
    final amount = await calculateInitialBalance(
      idUsuario: idUsuario,
      currentPeriodStart: selectedPeriodStart,
      registrationDate: registrationDate,
    );

    return PreviousPeriodBalance(amount: amount, hasPreviousPeriod: true);
  }
}
