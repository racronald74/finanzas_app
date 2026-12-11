import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/expense_provider.dart';
import '../../../providers/local_profile_provider.dart';
import '../../../providers/income_provider.dart';
import '../../../providers/budget_provider.dart';
import '../../../providers/goal_provider.dart';
import '../../../providers/obligation_provider.dart';
import '../../../providers/debt_provider.dart';

import '../../../features/dashboard/providers/dashboard_provider.dart';

import '../../../data/models/expense_model.dart';
import '../../../data/services/category_service.dart';

import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/app_background.dart';
import '../../../shared/widgets/search_filter_field.dart';
import '../../../shared/themes/app_colors.dart';
import '../../../shared/constants/category_iconsax.dart';

import '../widgets/expense_card.dart';
import '../widgets/expense_summary.dart';

import 'add_expense_screen.dart';

/// Pantalla principal del módulo de gastos.
///
/// Permite visualizar el resumen financiero, consultar y filtrar
/// gastos, buscar movimientos y registrar nuevos gastos.
class ExpensesScreen extends StatefulWidget {
  /// Acción ejecutada al pulsar el avatar.
  final VoidCallback? onAvatarPressed;

  /// Acción ejecutada al pulsar la campana.
  final VoidCallback? onNotificationPressed;

  const ExpensesScreen({
    super.key,
    this.onAvatarPressed,
    this.onNotificationPressed,
  });

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  /// Filtro seleccionado actualmente.
  String _filtroSeleccionado = 'Todos';

  /// Texto utilizado para buscar gastos.
  String _searchQuery = '';

  /// Controla el desplazamiento de la pantalla durante la búsqueda.
  final ScrollController _screenScrollController = ScrollController();

  /// Identifica la posición del campo de búsqueda.
  final GlobalKey _searchFieldKey = GlobalKey();

  /// Servicio para consultar las categorías registradas.
  final CategoryService _categoryService = CategoryService();

  /// Almacena las categorías de gastos relacionadas con sus iconos.
  Map<int, String> _categoryIconKeys = {};

  /// Detecta si está activo el tema de alto contraste.
  bool _isHighContrast(BuildContext context) {
    return Theme.of(context).colorScheme.primary == const Color(0xFF003B8E);
  }

  /// Construye un botón de filtro.
  Widget _buildFiltro(BuildContext context, String texto) {
    final bool highContrast = _isHighContrast(context);
    final bool seleccionado = _filtroSeleccionado == texto;

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: () {
          setState(() {
            _filtroSeleccionado = texto;
          });
        },
        style: OutlinedButton.styleFrom(
          backgroundColor: seleccionado
              ? (highContrast
                    ? const Color(0xFF003B8E)
                    : const Color(0xFFD9E4FF))
              : Colors.white,
          foregroundColor: seleccionado
              ? (highContrast ? Colors.white : const Color(0xFF4A4A4A))
              : Colors.black,
          padding: const EdgeInsets.symmetric(vertical: 10),
          side: BorderSide(
            color: highContrast
                ? Colors.black
                : (seleccionado
                      ? const Color(0xFFD9E4FF)
                      : const Color(0xFFD0D0D0)),
            width: highContrast ? 1.5 : 1,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (seleccionado) ...[
              const Icon(Icons.check, size: 18),
              const SizedBox(width: 6),
            ],
            Flexible(child: Text(texto, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();

    // Inicia la carga de información después del primer renderizado.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadCategoryIcons();

      if (!mounted) return;

      // Obtiene el perfil local del usuario.
      final localProfileProvider = Provider.of<LocalProfileProvider>(
        context,
        listen: false,
      );

      final usuario = localProfileProvider.currentUser;

      if (usuario == null || usuario.idUsuario == null) return;

      // Obtiene los providers necesarios.
      final incomeProvider = Provider.of<IncomeProvider>(
        context,
        listen: false,
      );

      final expenseProvider = Provider.of<ExpenseProvider>(
        context,
        listen: false,
      );

      // Carga los ingresos y gastos necesarios para el presupuesto.
      await incomeProvider.loadIncomeData(usuario.idUsuario!);
      await expenseProvider.loadExpenses(usuario.idUsuario!);

      if (!mounted) return;

      // Actualiza el presupuesto inicial.
      await _updateBudget();
    });
  }

  /// Actualiza el resumen del presupuesto para el período actual.
  ///
  /// Devuelve el ingreso fijo consultado para reutilizarlo
  /// posteriormente al actualizar el Dashboard.
  Future<double?> _updateBudget() async {
    // Obtiene los providers necesarios.
    final localProfileProvider = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    );

    final incomeProvider = Provider.of<IncomeProvider>(context, listen: false);

    final expenseProvider = Provider.of<ExpenseProvider>(
      context,
      listen: false,
    );

    final budgetProvider = Provider.of<BudgetProvider>(context, listen: false);

    final usuario = localProfileProvider.currentUser;

    if (usuario == null || usuario.idUsuario == null) return null;

    // Define el período actual.
    final now = DateTime.now();
    final currentPeriodStart = DateTime(now.year, now.month, 1);
    final currentPeriodEnd = DateTime(now.year, now.month + 1, 1);

    // Consulta los ingresos fijos confirmados del mes.
    final fixedIncome = await incomeProvider.getFixedIncomeTotalByPeriod(
      usuario.idUsuario!,
      currentPeriodStart.toIso8601String(),
      currentPeriodEnd.toIso8601String(),
    );

    // Calcula el saldo acumulado de períodos anteriores.
    final initialBalance = await budgetProvider.calculateInitialBalance(
      idUsuario: usuario.idUsuario!,
      currentPeriodStart: currentPeriodStart,
      registrationDate: DateTime.parse(usuario.fechaRegistro),
    );

    if (!mounted) return null;

    // Actualiza el presupuesto con los datos obtenidos.
    budgetProvider.updateBudget(
      initialBalance: initialBalance,
      fixedIncome: fixedIncome,
      additionalIncome: incomeProvider.currentMonthAdditionalIncome,
      totalExpenses: expenseProvider.totalExpenses,
      totalSavings: 0,
    );

    // Devuelve el ingreso fijo para evitar otra consulta.
    return fixedIncome;
  }

  /// Actualiza el resumen del Dashboard después de modificar los gastos.
  ///
  /// Recibe el ingreso fijo calculado por _updateBudget()
  /// para evitar consultar nuevamente el mismo período.
  Future<void> _refreshDashboard({required double fixedIncome}) async {
    // Obtiene los providers necesarios.
    final localProfileProvider = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    );

    final dashboardProvider = Provider.of<DashboardProvider>(
      context,
      listen: false,
    );

    final incomeProvider = Provider.of<IncomeProvider>(context, listen: false);

    final budgetProvider = Provider.of<BudgetProvider>(context, listen: false);

    final expenseProvider = Provider.of<ExpenseProvider>(
      context,
      listen: false,
    );

    final goalProvider = Provider.of<GoalProvider>(context, listen: false);

    final obligationProvider = Provider.of<ObligationProvider>(
      context,
      listen: false,
    );

    final debtProvider = Provider.of<DebtProvider>(context, listen: false);

    // Obtiene el perfil del usuario actual.
    final usuario = localProfileProvider.currentUser;

    if (usuario == null || usuario.idUsuario == null) return;
    if (!mounted) return;

    // Actualiza el resumen financiero del Dashboard.
    await dashboardProvider.loadDashboard(
      idUsuario: usuario.idUsuario!,
      registrationDate: DateTime.parse(usuario.fechaRegistro),
      fixedIncome: fixedIncome,
      budgetProvider: budgetProvider,
      incomeProvider: incomeProvider,
      expenseProvider: expenseProvider,
      goalProvider: goalProvider,
      obligationProvider: obligationProvider,
      debtProvider: debtProvider,
    );
  }

  /// Actualiza el presupuesto y el Dashboard después de una operación.
  Future<void> _refreshFinancialData() async {
    // Calcula el presupuesto y obtiene el ingreso fijo.
    final fixedIncome = await _updateBudget();

    if (!mounted || fixedIncome == null) return;

    // Reutiliza el ingreso fijo al actualizar el Dashboard.
    await _refreshDashboard(fixedIncome: fixedIncome);
  }

  @override
  Widget build(BuildContext context) {
    final bool highContrast = _isHighContrast(context);

    // Detecta si el teclado está visible.
    final bool isKeyboardVisible = MediaQuery.of(context).viewInsets.bottom > 0;

    // Contenido superior: resumen, filtros y buscador.
    final Widget topSection = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Solo el resumen escucha los cambios del presupuesto.
        Consumer<BudgetProvider>(
          builder: (context, budgetProvider, child) {
            return ExpenseSummary(
              totalGastado: budgetProvider.summary.totalExpenses,
              disponible: budgetProvider.summary.availableBudget,
              usedPercentage: budgetProvider.summary.usedPercentage,
              availablePercentage: budgetProvider.summary.availablePercentage,
              totalIncome:
                  budgetProvider.summary.initialBalance +
                  budgetProvider.summary.totalIncome,
            );
          },
        ),

        const SizedBox(height: 10),

        // Filtros de gastos.
        Row(
          children: [
            Expanded(child: _buildFiltro(context, 'Todos')),
            const SizedBox(width: 8),
            Expanded(child: _buildFiltro(context, 'Hoy')),
            const SizedBox(width: 8),
            Expanded(child: _buildFiltro(context, 'Semana')),
            const SizedBox(width: 8),
            Expanded(child: _buildFiltro(context, 'Mes')),
          ],
        ),

        const SizedBox(height: 12),

        // Buscador reutilizable.
        SearchFilterField(
          key: _searchFieldKey,
          hintText: 'Buscar gasto por nombre o monto',
          onChanged: (value) {
            setState(() {
              _searchQuery = value;
            });
          },
          onFocusChanged: (hasFocus) {
            if (hasFocus) {
              _scrollToSearchField();
            }
          },
          onTap: _scrollToSearchField,
        ),
      ],
    );

    // Botón para registrar un nuevo gasto.
    final Widget registerButton = SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton.icon(
        onPressed: () async {
          // Abre la pantalla para registrar un gasto.
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AddExpenseScreen()),
          );

          if (!mounted) return;

          // ExpenseProvider ya actualizó la lista al guardar.
          // Solo es necesario actualizar el presupuesto y el Dashboard.
          await _refreshFinancialData();
        },
        icon: const Icon(Icons.add),
        label: const Text(
          'Registrar nuevo gasto',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: highContrast
              ? const Color(0xFF003B8E)
              : AppColors.primary,
          foregroundColor: Colors.white,
          elevation: highContrast ? 0 : 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: highContrast
                ? const BorderSide(color: Colors.black, width: 1)
                : BorderSide.none,
          ),
        ),
      ),
    );

    return Scaffold(
      backgroundColor: Colors.white,
      resizeToAvoidBottomInset: true,
      body: Column(
        children: [
          // Encabezado fijo de la aplicación.
          AppHeader(
            title: 'Gastos',
            showAvatar: true,
            showNotification: true,
            onAvatarPressed: widget.onAvatarPressed,
            onNotificationPressed: widget.onNotificationPressed,
          ),

          Expanded(
            child: AppBackground(
              child: isKeyboardVisible
                  // Distribución cuando el teclado está abierto.
                  ? SingleChildScrollView(
                      controller: _screenScrollController,
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          topSection,
                          _buildExpenseHistory(highContrast),
                          const SizedBox(height: 12),
                        ],
                      ),
                    )
                  // Distribución normal cuando el teclado está cerrado.
                  : Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          topSection,

                          // Solo el historial puede desplazarse.
                          Expanded(
                            child: SingleChildScrollView(
                              child: _buildExpenseHistory(highContrast),
                            ),
                          ),

                          const SizedBox(height: 12),

                          // Botón fijo en la parte inferior.
                          registerButton,
                        ],
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  /// Construye el historial escuchando únicamente la lista de gastos.
  ///
  /// Los cambios en otras propiedades de ExpenseProvider, como
  /// isLoading o errorMessage, no reconstruyen este componente.
  Widget _buildExpenseHistory(bool highContrast) {
    return Selector<ExpenseProvider, List<ExpenseModel>>(
      // Selecciona exclusivamente la lista de gastos.
      selector: (context, provider) => provider.expenses,

      builder: (context, gastos, child) {
        // Lista de gastos que se mostrará después de aplicar los filtros.
        List<ExpenseModel> gastosFiltrados = gastos;

        // Fecha actual.
        final ahora = DateTime.now();

        // Aplica el filtro seleccionado.
        switch (_filtroSeleccionado) {
          case 'Hoy':
            gastosFiltrados = gastos.where((gasto) {
              final fecha = DateTime.parse(gasto.fecha);

              return fecha.year == ahora.year &&
                  fecha.month == ahora.month &&
                  fecha.day == ahora.day;
            }).toList();
            break;

          case 'Semana':
            gastosFiltrados = gastos.where((gasto) {
              final fecha = DateTime.parse(gasto.fecha);

              return ahora.difference(fecha).inDays <= 7;
            }).toList();
            break;

          case 'Mes':
            gastosFiltrados = gastos.where((gasto) {
              final fecha = DateTime.parse(gasto.fecha);

              return fecha.year == ahora.year && fecha.month == ahora.month;
            }).toList();
            break;

          default:
            break;
        }

        // Aplica la búsqueda sobre los gastos previamente filtrados.
        if (_searchQuery.trim().isNotEmpty) {
          final query = _searchQuery.trim().toLowerCase();

          gastosFiltrados = gastosFiltrados.where((gasto) {
            // Busca por nombre.
            final nombre = gasto.nombre.toLowerCase();

            // Busca por descripción.
            final descripcion = gasto.descripcion.toLowerCase();

            // Busca por monto, admitiendo punto o coma decimal.
            final monto = gasto.monto.toString();
            final montoEntero = gasto.monto.toStringAsFixed(0);
            final montoBuscado = query.replaceAll(',', '.');

            return nombre.contains(query) ||
                descripcion.contains(query) ||
                monto.contains(montoBuscado) ||
                montoEntero.contains(query);
          }).toList();
        }

        // Contenido del historial de gastos.
        final Widget historyContent = gastosFiltrados.isEmpty
            ? SizedBox(
                width: double.infinity,
                child: Card(
                  color: Colors.white,
                  elevation: highContrast ? 0 : 1,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: highContrast
                        ? const BorderSide(color: Colors.black, width: 2)
                        : BorderSide.none,
                  ),
                  child: SingleChildScrollView(
                    // Permite desplazar el contenido si aumenta el tamaño del texto.
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // Icono representativo del estado vacío.
                        Icon(
                          Icons.receipt_long,
                          size: 60,
                          color: highContrast ? Colors.black : Colors.grey,
                        ),
                        const SizedBox(height: 16),

                        // Mensaje principal.
                        Text(
                          'No hay gastos registrados',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: highContrast ? Colors.black : null,
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Explicación del estado vacío.
                        Text(
                          'Registra tu primer gasto para comenzar a controlar tus finanzas.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: highContrast ? Colors.black : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : ListView.builder(
                // Permite utilizar el historial dentro de otro desplazamiento.
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.only(top: 10),
                itemCount: gastosFiltrados.length,
                itemBuilder: (context, index) {
                  final gasto = gastosFiltrados[index];

                  // Construye una tarjeta personalizada.
                  return ExpenseCard(
                    expense: gasto,

                    // Icono correspondiente a la categoría del gasto.
                    categoryIcon: CategoryIconsax.getIcon(
                      _categoryIconKeys[gasto.idCategoria],
                    ),

                    onEdit: () async {
                      // Abre la pantalla para editar el gasto.
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AddExpenseScreen(expense: gasto),
                        ),
                      );

                      if (!mounted) return;

                      // ExpenseProvider ya actualizó la lista al guardar.
                      // Solo es necesario actualizar el presupuesto y el Dashboard.
                      await _refreshFinancialData();
                    },

                    onDelete: () async {
                      // Obtiene los providers necesarios.
                      final localProfileProvider =
                          Provider.of<LocalProfileProvider>(
                            context,
                            listen: false,
                          );

                      final expenseProvider = Provider.of<ExpenseProvider>(
                        context,
                        listen: false,
                      );

                      final messenger = ScaffoldMessenger.of(context);
                      final usuario = localProfileProvider.currentUser;

                      if (usuario == null || usuario.idUsuario == null) {
                        return;
                      }

                      // Solicita confirmación antes de eliminar.
                      final confirmar = await showDialog<bool>(
                        context: context,
                        builder: (dialogContext) {
                          return AlertDialog(
                            backgroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: highContrast
                                  ? const BorderSide(
                                      color: Colors.black,
                                      width: 2,
                                    )
                                  : BorderSide.none,
                            ),
                            title: Text(
                              'Eliminar gasto',
                              style: TextStyle(
                                color: highContrast ? Colors.black : null,
                              ),
                            ),
                            content: Text(
                              '¿Está seguro de eliminar este gasto?',
                              style: TextStyle(
                                color: highContrast ? Colors.black : null,
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () {
                                  Navigator.pop(dialogContext, false);
                                },
                                child: const Text('Cancelar'),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: highContrast
                                      ? const Color(0xFF003B8E)
                                      : null,
                                  foregroundColor: highContrast
                                      ? Colors.white
                                      : null,
                                ),
                                onPressed: () {
                                  Navigator.pop(dialogContext, true);
                                },
                                child: const Text('Eliminar'),
                              ),
                            ],
                          );
                        },
                      );

                      if (confirmar != true) return;

                      // Elimina el gasto y actualiza la lista internamente.
                      await expenseProvider.deleteExpense(
                        gasto.idGasto!,
                        usuario.idUsuario!,
                      );

                      if (!mounted) return;

                      // Actualiza el presupuesto y el Dashboard.
                      await _refreshFinancialData();

                      if (!mounted) return;

                      // Informa el resultado de la operación.
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text('Gasto eliminado correctamente'),
                        ),
                      );
                    },
                  );
                },
              );

        // Devuelve el historial con su encabezado.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            Text(
              'Lista de gastos',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: highContrast ? Colors.black : null,
              ),
            ),
            historyContent,
          ],
        );
      },
    );
  }

  /// Desplaza automáticamente el buscador cuando aparece el teclado.
  void _scrollToSearchField() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;

      // Espera a que el teclado termine de aparecer.
      await Future.delayed(const Duration(milliseconds: 300));

      if (!mounted) return;

      // Obtiene el contexto actual del buscador.
      final searchContext = _searchFieldKey.currentContext;

      // Comprueba que el contexto siga disponible.
      if (searchContext == null || !searchContext.mounted) {
        return;
      }

      if (!_screenScrollController.hasClients) return;

      // Desplaza automáticamente el buscador hacia arriba.
      await Scrollable.ensureVisible(
        searchContext,
        alignment: 0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    });
  }

  /// Carga las categorías de gastos y sus respectivos iconos.
  Future<void> _loadCategoryIcons() async {
    final categories = await _categoryService.getCategoriesByType('GASTO');

    if (!mounted) return;

    setState(() {
      _categoryIconKeys = {
        for (final category in categories)
          if (category.idCategoria != null)
            category.idCategoria!: category.icono,
      };
    });
  }

  @override
  void dispose() {
    // Libera el controlador de desplazamiento.
    _screenScrollController.dispose();

    super.dispose();
  }
}
