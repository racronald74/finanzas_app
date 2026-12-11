import 'package:finanzas_app/shared/themes/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../shared/widgets/app_background.dart';
import '../../../data/models/income_model.dart';
import '../../../providers/local_profile_provider.dart';
import '../../../providers/income_provider.dart';
import 'add_income_screen.dart';
import 'package:intl/intl.dart';
import '../../../providers/expense_provider.dart';
import '../../../providers/budget_provider.dart';
import '../widgets/income_header.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';

import '../../../data/models/budget_summary.dart';
import '../../../data/services/period_service.dart';

/// Pantalla que muestra los ingresos del usuario y permite agregar, editar o eliminar ingresos adicionales.
import '../../../providers/fixed_income_provider.dart';
import 'fixed_income_screen.dart';

import '../../../data/services/category_service.dart';
import '../../../shared/constants/category_iconsax.dart';
import '../../../features/dashboard/providers/dashboard_provider.dart';

import '../../../providers/goal_provider.dart';
import '../../../providers/obligation_provider.dart';
import '../../../providers/debt_provider.dart';

// Pantalla que muestra los ingresos del usuario y permite agregar, editar o eliminar ingresos adicionales.
class IncomesScreen extends StatefulWidget {
  /// Acción ejecutada al pulsar el avatar.
  final VoidCallback? onAvatarPressed;

  const IncomesScreen({super.key, this.onAvatarPressed});

  @override
  State<IncomesScreen> createState() => _IncomesScreenState();
}

class _IncomesScreenState extends State<IncomesScreen> {
  // Controla la carga inicial del historial sin depender del estado global del provider.
  bool _isLoadingIncomes = true;

  /// Detecta si está activo el tema de alto contraste.
  bool _isHighContrast(BuildContext context) {
    return Theme.of(context).colorScheme.primary == const Color(0xFF003B8E);
  }

  /// Formatea valores monetarios con separador de miles
  /// y coloca el símbolo de moneda antes del valor.
  String _formatCurrency(double value) {
    final formatted = NumberFormat('#,##0', 'es_CO').format(value);

    return '\$$formatted';
  }

  // Servicio utilizado para consultar las categorías.
  final CategoryService _categoryService = CategoryService();

  // Relaciona el identificador de la categoría con su clave de icono.
  Map<int, String> _categoryIconKeys = {};

  /// Mes y año actualmente seleccionados.
  DateTime _selectedPeriod = DateTime.now();

  // Almacena los ingresos fijos y adicionales del período seleccionado.
  List<IncomeModel> _selectedPeriodIncomes = [];

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadCategoryIcons();

      // Muestra el indicador únicamente durante la carga inicial del historial.
      await _loadIncomeData(showHistoryLoading: true);

      await _loadBudgetForSelectedPeriod();
      await _loadPreviousPeriodBalance();
    });
  }

  /// Obtiene el texto correspondiente al período actual.
  String _getCurrentPeriodText() {
    final selected = _selectedPeriod;
    final current = DateTime.now();

    const monthNames = [
      'Enero',
      'Febrero',
      'Marzo',
      'Abril',
      'Mayo',
      'Junio',
      'Julio',
      'Agosto',
      'Septiembre',
      'Octubre',
      'Noviembre',
      'Diciembre',
    ];

    final monthName = monthNames[selected.month - 1];

    final isCurrentPeriod =
        selected.year == current.year && selected.month == current.month;

    return isCurrentPeriod
        ? 'Mes actual - $monthName ${selected.year}'
        : '$monthName ${selected.year}';
  }

  /// Abre el selector para cambiar el mes y año.
  Future<void> _selectPeriod() async {
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _selectedPeriod,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: 'Seleccionar período',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
      builder: (context, child) {
        if (!_isHighContrast(context)) return child!;

        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
              primary: const Color(0xFF003B8E),
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: Colors.black,
            ),
          ),
          child: child!,
        );
      },
    );

    if (selectedDate == null) return;

    setState(() {
      _selectedPeriod = DateTime(selectedDate.year, selectedDate.month);
    });

    // Carga los movimientos del nuevo período.
    await _loadIncomesForSelectedPeriod(showLoading: true);

    // Carga el presupuesto correspondiente al nuevo período.
    await _loadBudgetForSelectedPeriod();

    // Carga el saldo con el que terminó el período anterior
    await _loadPreviousPeriodBalance();
  }

  /// Devuelve los ingresos adicionales correspondientes
  /// al mes y año actualmente seleccionados.
  List<IncomeModel> _getFilteredIncomes(List<IncomeModel> incomes) {
    return incomes.where((income) {
      final incomeDate = DateTime.parse(income.fecha);

      return incomeDate.year == _selectedPeriod.year &&
          incomeDate.month == _selectedPeriod.month;
    }).toList();
  }

  /// Carga la información de ingresos, gastos y actualiza
  /// el presupuesto del usuario autenticado.
  Future<void> _loadIncomeData({bool showHistoryLoading = false}) async {
    // Obtiene el usuario autenticado.
    // Obtiene el perfil local de la aplicación.
    final localProfileProvider = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    );

    final user = localProfileProvider.currentUser;

    if (user == null || user.idUsuario == null) return;
    // Obtiene los providers antes de cualquier operación asíncrona.
    final incomeProvider = Provider.of<IncomeProvider>(context, listen: false);
    final expenseProvider = Provider.of<ExpenseProvider>(
      context,
      listen: false,
    );

    // Carga la configuración y las recepciones de ingreso fijo.
    final fixedIncomeProvider = Provider.of<FixedIncomeProvider>(
      context,
      listen: false,
    );

    // Carga la configuración y los ingresos fijos y adicionales.
    // El listener actualizará el historial cuando termine esta operación.
    await incomeProvider.loadIncomeData(user.idUsuario!);

    // Carga los gastos.
    await expenseProvider.loadExpenses(user.idUsuario!);

    await fixedIncomeProvider.loadData(user.idUsuario!);

    // Actualiza el historial después de cargar los datos de los providers.
    await _loadIncomesForSelectedPeriod(showLoading: showHistoryLoading);

    // Verifica que la pantalla siga activa.
    if (!mounted) return;

    // Actualiza el presupuesto.
    await _refreshBudget();
  }

  /// Carga los ingresos del período seleccionado.
  /// Permite mostrar el indicador únicamente cuando es necesario.
  Future<void> _loadIncomesForSelectedPeriod({bool showLoading = false}) async {
    // Obtiene el perfil local de la aplicación.
    final localProfileProvider = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    );

    final user = localProfileProvider.currentUser;

    if (user == null || user.idUsuario == null) return;

    final incomeProvider = Provider.of<IncomeProvider>(context, listen: false);

    // Muestra el indicador solamente cuando se solicita.
    if (showLoading && mounted) {
      setState(() {
        _isLoadingIncomes = true;
      });
    }

    // Define el rango de fechas del período seleccionado.
    final periodStart = DateTime(
      _selectedPeriod.year,
      _selectedPeriod.month,
      1,
    );

    final periodEnd = DateTime(
      _selectedPeriod.year,
      _selectedPeriod.month + 1,
      1,
    );

    // Recupera los ingresos del período.
    final incomes = await incomeProvider.loadIncomesByPeriod(
      user.idUsuario!,
      periodStart.toIso8601String(),
      periodEnd.toIso8601String(),
    );

    if (!mounted) return;

    // Actualiza el historial sin mostrar una carga innecesaria.
    setState(() {
      _selectedPeriodIncomes = incomes;
      _isLoadingIncomes = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final fixedIncomeProvider = Provider.of<FixedIncomeProvider>(context);

    // Obtiene los ingresos fijos y adicionales del período seleccionado.
    final filteredIncomes = _getFilteredIncomes(_selectedPeriodIncomes);

    final currentDate = DateTime.now();

    final isCurrentPeriod =
        _selectedPeriod.year == currentDate.year &&
        _selectedPeriod.month == currentDate.month;

    // Obtiene el monto esperado de la configuración de ingreso fijo activa.
    final fixedIncome = fixedIncomeProvider.activeConfig?.monto ?? 0;

    // Obtiene la próxima fecha programada de recepción.
    final nextScheduledDate = fixedIncomeProvider.nextScheduledDate;

    // Formatea la fecha para mostrarla en la tarjeta.
    final nextScheduledDateText = nextScheduledDate == null
        ? 'Sin próxima recepción programada'
        : 'Próxima recepción: ${DateFormat('dd/MM/yyyy', 'es_CO').format(nextScheduledDate)}';

    final bool highContrast = _isHighContrast(context);
    final Color textColor = highContrast ? Colors.black : Colors.black87;
    final Color primaryColor = highContrast
        ? const Color(0xFF003B8E)
        : AppColors.primary;

    return Scaffold(
      // Evita que el teclado reduzca el espacio de la pantalla principal.
      resizeToAvoidBottomInset: false,
      body: AppBackground(
        child: Column(
          children: [
            IncomeHeader(
              periodText: _getCurrentPeriodText(),
              onCalendarPressed: _selectPeriod,
              onAvatarPressed: widget.onAvatarPressed,
            ),

            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Tarjeta de ingreso fijo.
                    Card(
                      color: Colors.white,
                      elevation: highContrast ? 0 : 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: highContrast
                            ? const BorderSide(color: Colors.black, width: 2)
                            : BorderSide.none,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                // Icono representativo del ingreso fijo.
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: primaryColor.withValues(alpha: 0.10),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(
                                    Icons.account_balance_wallet_outlined,
                                    size: 28,
                                    color: primaryColor,
                                  ),
                                ),

                                const SizedBox(width: 12),

                                // Título y próxima fecha de recepción.
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Ingreso fijo',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                          color: textColor,
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Text(
                                        nextScheduledDateText,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: highContrast
                                              ? Colors.black
                                              : Colors.grey[600],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                // Separador vertical entre la información y el monto.
                                Container(
                                  height: 55,
                                  width: 1,
                                  color: Colors.grey.shade300,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                ),

                                // Monto del ingreso fijo.
                                Flexible(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      const Text(
                                        'Monto',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey,
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          _formatCurrency(fixedIncome),
                                          style: TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.bold,
                                            color: primaryColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 16),

                            // Botón para configurar o administrar el ingreso fijo.
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                onPressed: _openFixedIncome,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: primaryColor,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.edit_outlined, size: 18),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        fixedIncomeProvider.activeConfig == null
                                            ? 'Configurar ingreso fijo'
                                            : 'Administrar ingreso fijo',
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    const Icon(
                                      Icons.arrow_forward_ios,
                                      size: 14,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Tarjeta de total disponible.
                    Card(
                      color: Colors.white,
                      elevation: highContrast ? 0 : 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: highContrast
                            ? const BorderSide(color: Colors.black, width: 2)
                            : BorderSide.none,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 16,
                        ),
                        child: Row(
                          children: [
                            // Información del saldo disponible.
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Total disponible',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: textColor,
                                    ),
                                  ),
                                  const SizedBox(height: 7),
                                  // Escucha únicamente los cambios del presupuesto disponible.
                                  Consumer<BudgetProvider>(
                                    builder: (context, budgetProvider, child) {
                                      // Obtiene el saldo correspondiente al período seleccionado.
                                      final availableBudget = isCurrentPeriod
                                          ? budgetProvider
                                                .summary
                                                .availableBudget
                                          : _selectedPeriodBudget
                                                    ?.availableBudget ??
                                                0;

                                      return FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          _formatCurrency(availableBudget),
                                          style: TextStyle(
                                            fontSize: 25,
                                            fontWeight: FontWeight.bold,
                                            color: highContrast
                                                ? const Color(0xFF003B8E)
                                                : Colors.green.shade700,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    isCurrentPeriod
                                        ? 'Este mes + saldos anteriores'
                                        : 'Saldo del período seleccionado',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: highContrast
                                          ? Colors.black
                                          : Colors.grey[600],
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(width: 12),

                            // Ilustración decorativa de monedas.
                            Container(
                              width: 70,
                              height: 70,
                              decoration: BoxDecoration(
                                color: highContrast
                                    ? Colors.white
                                    : Colors.green.shade50,
                                shape: BoxShape.circle,
                              ),
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Positioned(
                                    right: 12,
                                    top: 12,
                                    child: Icon(
                                      Icons.monetization_on,
                                      size: 28,
                                      color: highContrast
                                          ? const Color(0xFF003B8E)
                                          : Colors.amber.shade600,
                                    ),
                                  ),
                                  Positioned(
                                    left: 10,
                                    bottom: 10,
                                    child: Icon(
                                      Icons.monetization_on,
                                      size: 38,
                                      color: highContrast
                                          ? const Color(0xFF003B8E)
                                          : Colors.green.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 8),

                    // Saldo con el que terminó el período anterior.
                    if (_selectedPeriodPreviousBalance?.hasPreviousPeriod ==
                        true) ...[
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: highContrast
                              ? Colors.white
                              : Colors.blue.shade50,
                          border: highContrast
                              ? Border.all(color: Colors.black, width: 1.5)
                              : null,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info,
                              size: 18,
                              color: highContrast
                                  ? const Color(0xFF003B8E)
                                  : Colors.blue.shade600,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Saldo anterior: ${NumberFormat.currency(locale: 'es_CO', symbol: '\$', decimalDigits: 0).format(_selectedPeriodPreviousBalance!.amount)}. Corresponde al cierre del mes anterior.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: highContrast
                                      ? Colors.black
                                      : Colors.blue.shade700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // Historial de ingresos adicionales.
                    Text(
                      'Historial de ingresos',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w500,
                        color: textColor,
                      ),
                    ),

                    const SizedBox(height: 8),

                    // Solo el historial de ingresos tendrá desplazamiento.
                    Expanded(
                      child: _isLoadingIncomes
                          ? const Center(child: CircularProgressIndicator())
                          : filteredIncomes.isEmpty
                          ? SizedBox(
                              width: double.infinity,
                              child: Card(
                                color: Colors.white,
                                elevation: highContrast ? 0 : null,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: highContrast
                                      ? const BorderSide(
                                          color: Colors.black,
                                          width: 2,
                                        )
                                      : BorderSide.none,
                                ),
                                child: SingleChildScrollView(
                                  // Permite desplazar el contenido si el texto aumenta.
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      // Icono representativo del estado vacío.
                                      Icon(
                                        Icons.receipt_long,
                                        size: 60,
                                        color: highContrast
                                            ? Colors.black
                                            : Colors.grey,
                                      ),

                                      const SizedBox(height: 16),

                                      // Mensaje principal.
                                      Text(
                                        'No hay ingresos registrados',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                          color: textColor,
                                        ),
                                      ),

                                      const SizedBox(height: 8),

                                      // Explicación del estado vacío.
                                      Text(
                                        'Registra tu primer ingreso para comenzar a controlar tus finanzas.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: highContrast
                                              ? Colors.black
                                              : Colors.grey,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: EdgeInsets.zero,
                              itemCount: filteredIncomes.length,
                              itemBuilder: (context, index) {
                                // Muestra cada movimiento del período seleccionado.
                                return _incomeTile(filteredIncomes[index]);
                              },
                            ),
                    ),
                    const SizedBox(height: 12),

                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const AddIncomeScreen(),
                            ),
                          );

                          if (!mounted) return;

                          // Actualiza el historial con los movimientos registrados.
                          await _loadIncomesForSelectedPeriod();

                          // Actualiza el presupuesto y el Dashboard.
                          await _refreshBudget();
                          await _refreshDashboard();
                        },
                        icon: const Icon(Icons.add),
                        label: const Text(
                          'Registrar nuevo ingreso',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          elevation: highContrast ? 0 : 2,
                          side: highContrast
                              ? const BorderSide(color: Colors.black, width: 1)
                              : BorderSide.none,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(String fecha) {
    final date = DateTime.parse(fecha);

    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }

  Widget _incomeTile(IncomeModel income) {
    final bool highContrast = _isHighContrast(context);
    final Color textColor = highContrast ? Colors.black : Colors.black87;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: Colors.white,
      elevation: highContrast ? 0 : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: highContrast
            ? const BorderSide(color: Colors.black, width: 2)
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: highContrast
                  ? Colors.white
                  : const Color.fromARGB(255, 199, 223, 222),
              child: Icon(
                CategoryIconsax.getIcon(_categoryIconKeys[income.idCategoria]),
                size: 30,
                color: highContrast ? const Color(0xFF003B8E) : Colors.green,
              ),
            ),

            const SizedBox(width: 16),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    income.fuente ?? 'Sin categoría',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: textColor,
                    ),
                  ),

                  const SizedBox(height: 4),

                  Text(
                    income.descripcion.trim().isEmpty
                        ? 'Sin descripción'
                        : income.descripcion,
                    style: TextStyle(
                      fontStyle: income.descripcion.trim().isEmpty
                          ? FontStyle.italic
                          : FontStyle.normal,
                      color: highContrast
                          ? Colors.black
                          : (income.descripcion.trim().isEmpty
                                ? Colors.grey
                                : Colors.black87),
                    ),
                  ),

                  const SizedBox(height: 4),

                  Text(
                    _formatDate(income.fecha),
                    style: TextStyle(
                      color: highContrast ? Colors.black : Colors.grey,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 12),

            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _formatCurrency(income.monto),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),

                const SizedBox(height: 12),

                // Los movimientos adicionales pueden editarse y eliminarse.
                // Los movimientos fijos generados por el sistema son históricos.
                if (income.tipo == 'ADICIONAL')
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        constraints: const BoxConstraints(),
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          Iconsax.edit,
                          size: 28,
                          color: highContrast ? const Color(0xFF003B8E) : null,
                        ),
                        onPressed: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  AddIncomeScreen(initialIncome: income),
                            ),
                          );

                          if (!mounted) return;

                          // Actualiza el historial después de editar el ingreso.
                          await _loadIncomesForSelectedPeriod();

                          // Actualiza el presupuesto y el Dashboard con los datos ya recargados.
                          await _refreshBudget();
                          await _refreshDashboard();
                        },
                      ),
                      IconButton(
                        constraints: const BoxConstraints(),
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          Iconsax.trash,
                          size: 28,
                          color: highContrast ? Colors.black : Colors.red,
                        ),
                        onPressed: () => _confirmDelete(income),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(IncomeModel income) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final bool highContrast = _isHighContrast(context);

        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: highContrast
                ? const BorderSide(color: Colors.black, width: 2)
                : BorderSide.none,
          ),
          title: Text(
            'Eliminar ingreso',
            style: TextStyle(color: highContrast ? Colors.black : null),
          ),
          content: Text(
            'Esta accion no se puede deshacer.',
            style: TextStyle(color: highContrast ? Colors.black : null),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: highContrast ? const Color(0xFF003B8E) : null,
                foregroundColor: highContrast ? Colors.white : null,
              ),
              child: const Text('Eliminar'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;
    if (!mounted) return;

    final incomeProvider = Provider.of<IncomeProvider>(context, listen: false);

    final success = await incomeProvider.deleteIncome(income);

    if (!mounted) return;

    if (success) {
      // Actualiza el historial sin reemplazarlo por un indicador de carga.
      await _loadIncomesForSelectedPeriod();

      // Actualiza el presupuesto y el Dashboard.
      await _refreshBudget();
      await _refreshDashboard();
    }

    _showMessage(success ? 'Ingreso eliminado' : 'No fue posible eliminar');
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Actualiza el presupuesto del período actual utilizando
  /// únicamente los ingresos fijos realmente recibidos.
  Future<void> _refreshBudget() async {
    // Obtiene el perfil local de la aplicación.
    final localProfileProvider = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    );

    final user = localProfileProvider.currentUser;

    if (user == null || user.idUsuario == null) return;
    final incomeProvider = Provider.of<IncomeProvider>(context, listen: false);

    final expenseProvider = Provider.of<ExpenseProvider>(
      context,
      listen: false,
    );

    final budgetProvider = Provider.of<BudgetProvider>(context, listen: false);

    // Obtiene el primer día del mes actual.
    final now = DateTime.now();
    final periodStart = DateTime(now.year, now.month, 1);
    final periodEnd = DateTime(now.year, now.month + 1, 1);

    // Consulta los ingresos fijos confirmados del mes.
    final fixedIncome = await incomeProvider.getFixedIncomeTotalByPeriod(
      user.idUsuario!,
      periodStart.toIso8601String(),
      periodEnd.toIso8601String(),
    );

    // Calcula el saldo acumulado de períodos anteriores.
    final initialBalance = await budgetProvider.calculateInitialBalance(
      idUsuario: user.idUsuario!,
      currentPeriodStart: periodStart,
      registrationDate: DateTime.parse(user.fechaRegistro),
    );

    if (!mounted) return;

    // Actualiza el presupuesto con los ingresos realmente recibidos.
    budgetProvider.updateBudget(
      initialBalance: initialBalance,
      fixedIncome: fixedIncome,
      additionalIncome: incomeProvider.currentMonthAdditionalIncome,
      totalExpenses: expenseProvider.totalExpenses,
      totalSavings: 0,
    );
  }

  /// Presupuesto calculado para el período histórico seleccionado.
  BudgetSummary? _selectedPeriodBudget;

  /// Saldo con el que terminó el período anterior
  /// al período actualmente seleccionado.
  PreviousPeriodBalance? _selectedPeriodPreviousBalance;

  /// Calcula el presupuesto correspondiente al período seleccionado.
  ///
  /// Para el período actual se utiliza el resumen normal del provider.
  /// Para períodos anteriores se calcula el resumen específico del mes.
  Future<void> _loadBudgetForSelectedPeriod() async {
    // Obtiene el perfil local de la aplicación.
    final localProfileProvider = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    );

    final user = localProfileProvider.currentUser;

    if (user == null || user.idUsuario == null) return;
    final incomeProvider = Provider.of<IncomeProvider>(context, listen: false);
    final expenseProvider = Provider.of<ExpenseProvider>(
      context,
      listen: false,
    );
    final budgetProvider = Provider.of<BudgetProvider>(context, listen: false);

    final now = DateTime.now();

    final isCurrentPeriod =
        _selectedPeriod.year == now.year && _selectedPeriod.month == now.month;

    // El período actual ya es calculado por el presupuesto normal.
    if (isCurrentPeriod) {
      if (!mounted) return;

      setState(() {
        _selectedPeriodBudget = null;
      });

      return;
    }

    final periodStart = DateTime(
      _selectedPeriod.year,
      _selectedPeriod.month,
      1,
    );

    final periodEnd = DateTime(
      _selectedPeriod.year,
      _selectedPeriod.month + 1,
      1,
    );

    // Obtiene los ingresos del período seleccionado.
    final incomes = await incomeProvider.loadIncomesByPeriod(
      user.idUsuario!,
      periodStart.toIso8601String(),
      periodEnd.toIso8601String(),
    );

    double additionalIncome = 0;

    for (final income in incomes) {
      if (income.tipo == 'ADICIONAL') {
        additionalIncome += income.monto;
      }
    }

    // Obtiene los gastos del período seleccionado.
    final expenses = await expenseProvider.loadExpensesByPeriod(
      user.idUsuario!,
      periodStart.toIso8601String(),
      periodEnd.toIso8601String(),
    );

    double totalExpenses = 0;

    for (final expense in expenses) {
      totalExpenses += expense.monto;
    }

    // Obtiene el total de ingresos fijos realmente recibidos.
    final fixedIncome = await incomeProvider.getFixedIncomeTotalByPeriod(
      user.idUsuario!,
      periodStart.toIso8601String(),
      periodEnd.toIso8601String(),
    );

    final budget = await budgetProvider.calculateBudgetForPeriod(
      idUsuario: user.idUsuario!,
      periodStart: periodStart,
      fixedIncome: fixedIncome,
      additionalIncome: additionalIncome,
      totalExpenses: totalExpenses,
      registrationDate: DateTime.parse(user.fechaRegistro),
    );

    if (!mounted) return;

    setState(() {
      _selectedPeriodBudget = budget;
    });
  }

  /// Carga el saldo con el que terminó el período anterior
  /// al período actualmente seleccionado.
  Future<void> _loadPreviousPeriodBalance() async {
    // Obtiene el perfil local de la aplicación.
    final localProfileProvider = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    );

    final budgetProvider = Provider.of<BudgetProvider>(context, listen: false);

    final user = localProfileProvider.currentUser;

    if (user == null) return;

    final previousBalance = await budgetProvider.getPreviousPeriodBalance(
      idUsuario: user.idUsuario!,
      selectedPeriodStart: DateTime(
        _selectedPeriod.year,
        _selectedPeriod.month,
        1,
      ),
      registrationDate: DateTime.parse(user.fechaRegistro),
    );

    if (!mounted) return;

    setState(() {
      _selectedPeriodPreviousBalance = previousBalance;
    });
  }

  /// Abre la pantalla de administración de ingresos fijos.
  Future<void> _openFixedIncome() async {
    // Obtiene el perfil local de la aplicación.
    final localProfileProvider = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    );

    final user = localProfileProvider.currentUser;

    if (user == null || user.idUsuario == null) return;

    final fixedIncomeProvider = Provider.of<FixedIncomeProvider>(
      context,
      listen: false,
    );

    // Actualiza la configuración antes de abrir la pantalla.
    await fixedIncomeProvider.loadData(user.idUsuario!);

    if (!mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const FixedIncomeScreen()),
    );

    if (!mounted) return;

    // Actualiza la información de ingresos y el presupuesto.
    await _loadIncomeData();

    // Actualiza el resumen financiero del Dashboard.
    await _refreshDashboard();
  }

  @override
  void dispose() {
    super.dispose();
  }

  /// Carga las categorías de ingresos y sus respectivos iconos.
  Future<void> _loadCategoryIcons() async {
    final categories = await _categoryService.getCategoriesByType('INGRESO');

    if (!mounted) return;

    setState(() {
      _categoryIconKeys = {
        for (final category in categories)
          if (category.idCategoria != null)
            category.idCategoria!: category.icono,
      };
    });
  }

  /// Actualiza el resumen del Dashboard después de modificar ingresos.
  Future<void> _refreshDashboard() async {
    final profileProvider = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    );

    final user = profileProvider.currentUser;

    if (user == null || user.idUsuario == null) return;

    final dashboardProvider = Provider.of<DashboardProvider>(
      context,
      listen: false,
    );

    // Obtiene los providers necesarios para consolidar el resumen.
    await dashboardProvider.loadDashboard(
      idUsuario: user.idUsuario!,
      registrationDate: DateTime.parse(user.fechaRegistro),
      fixedIncome: user.ingresoFijoMensual,
      budgetProvider: Provider.of<BudgetProvider>(context, listen: false),
      incomeProvider: Provider.of<IncomeProvider>(context, listen: false),
      expenseProvider: Provider.of<ExpenseProvider>(context, listen: false),
      goalProvider: Provider.of<GoalProvider>(context, listen: false),
      obligationProvider: Provider.of<ObligationProvider>(
        context,
        listen: false,
      ),
      debtProvider: Provider.of<DebtProvider>(context, listen: false),
    );
  }
}
