import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

// Provider encargado de administrar el perfil local.
import '../../../providers/local_profile_provider.dart';
import '../../../providers/debt_provider.dart';
import '../../../data/models/debt_model.dart';
import '../../../shared/widgets/app_background.dart';
import '../../../shared/widgets/app_header.dart';
import '../widgets/debt_card.dart';
import '../widgets/debt_summary_card.dart';
import 'create_debt_screen.dart';

import 'debt_detail_screen.dart';
import 'register_debt_payment_screen.dart';

// Providers necesarios para actualizar el resumen financiero.
import '../../../features/dashboard/providers/dashboard_provider.dart';
import '../../../providers/income_provider.dart';
import '../../../providers/expense_provider.dart';
import '../../../providers/budget_provider.dart';
import '../../../providers/goal_provider.dart';
import '../../../providers/obligation_provider.dart';

/// Pantalla principal del módulo Deudas.
class DebtsScreen extends StatefulWidget {
  final VoidCallback? onAvatarPressed;
  final VoidCallback? onNotificationPressed;

  const DebtsScreen({
    super.key,
    this.onAvatarPressed,
    this.onNotificationPressed,
  });

  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen> {
  /// Filtro seleccionado actualmente.
  String _selectedFilter = 'Todas';

  /// Filtros disponibles.
  static const List<String> _filters = [
    'Todas',
    'Activas',
    'Vencidas',
    'Pagadas',
  ];

  /// Detecta si está activo el alto contraste.
  bool _isHighContrast(BuildContext context) {
    return Theme.of(context).colorScheme.primary == const Color(0xFF003B8E);
  }

  @override
  void initState() {
    super.initState();

    // Carga las deudas después de construir la pantalla.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDebts();
    });
  }

  /// Carga las deudas asociadas al perfil local.
  Future<void> _loadDebts() async {
    // Obtiene el perfil local y el Provider de deudas.
    final localProfileProvider = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    );

    final debtProvider = Provider.of<DebtProvider>(context, listen: false);

    // Recupera el identificador del perfil local.
    final user = localProfileProvider.currentUser;

    if (user == null) return;

    // Carga únicamente las deudas del perfil actual.
    await debtProvider.loadDebts(user.idUsuario!);
  }

  /// Actualiza el resumen financiero del Dashboard.
  Future<void> _refreshDashboard() async {
    // Obtiene los proveedores antes de iniciar operaciones asíncronas.
    final localProfileProvider = context.read<LocalProfileProvider>();
    final dashboardProvider = context.read<DashboardProvider>();
    final incomeProvider = context.read<IncomeProvider>();
    final expenseProvider = context.read<ExpenseProvider>();
    final budgetProvider = context.read<BudgetProvider>();
    final goalProvider = context.read<GoalProvider>();
    final obligationProvider = context.read<ObligationProvider>();
    final debtProvider = context.read<DebtProvider>();

    // Obtiene el perfil del usuario actual.
    final usuario = localProfileProvider.currentUser;

    if (usuario == null || usuario.idUsuario == null) return;

    final now = DateTime.now();

    // Consulta los ingresos fijos del período actual.
    final fixedIncome = await incomeProvider.getFixedIncomeTotalByPeriod(
      usuario.idUsuario!,
      DateTime(now.year, now.month, 1).toIso8601String(),
      DateTime(now.year, now.month + 1, 1).toIso8601String(),
    );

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

  /// Calcula la fecha de vencimiento sumando el plazo a la fecha inicial.
  DateTime? _calculateDueDate(DebtModel debt) {
    final DateTime? startDate = DateTime.tryParse(debt.fechaInicio);

    if (startDate == null || debt.plazo == null) {
      return null;
    }

    final DateTime targetMonth = DateTime(
      startDate.year,
      startDate.month + debt.plazo!,
      1,
    );

    final int lastDay = DateTime(
      targetMonth.year,
      targetMonth.month + 1,
      0,
    ).day;

    final int day = startDate.day > lastDay ? lastDay : startDate.day;

    return DateTime(targetMonth.year, targetMonth.month, day);
  }

  /// Comprueba si una deuda tiene vencido su plazo.
  bool _isOverdue(DebtModel debt) {
    if (debt.estado == 'Pagada' || debt.saldoPendiente <= 0) {
      return false;
    }

    final DateTime? dueDate = _calculateDueDate(debt);

    if (dueDate == null) return false;

    final DateTime today = DateTime.now();

    final DateTime currentDate = DateTime(today.year, today.month, today.day);

    return currentDate.isAfter(dueDate);
  }

  /// Devuelve las deudas correspondientes al filtro seleccionado.
  List<DebtModel> _filterDebts(List<DebtModel> debts) {
    switch (_selectedFilter) {
      case 'Activas':
        return debts.where((debt) {
          return debt.saldoPendiente > 0 && !_isOverdue(debt);
        }).toList();

      case 'Vencidas':
        return debts.where(_isOverdue).toList();

      case 'Pagadas':
        return debts.where((debt) {
          return debt.estado == 'Pagada' || debt.saldoPendiente <= 0;
        }).toList();

      case 'Todas':
      default:
        return debts;
    }
  }

  /// Cambia el filtro seleccionado.
  void _selectFilter(String filter) {
    setState(() {
      _selectedFilter = filter;
    });
  }

  /// Construye cada botón de filtro.
  Widget _buildFilterButton(String filter) {
    final bool isSelected = _selectedFilter == filter;
    final bool highContrast = _isHighContrast(context);

    return GestureDetector(
      onTap: () => _selectFilter(filter),
      child: Container(
        width: 76,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? Theme.of(context).colorScheme.primary
              : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: highContrast
              ? Border.all(color: Colors.black, width: 1.5)
              : null,
        ),
        child: Text(
          filter,
          maxLines: 1,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isSelected
                ? Colors.white
                : highContrast
                ? Colors.black
                : Colors.black87,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final debtProvider = Provider.of<DebtProvider>(context);
    final debts = _filterDebts(debtProvider.debts);
    final bool highContrast = _isHighContrast(context);

    return Scaffold(
      body: Column(
        children: [
          // Encabezado de la aplicación.
          AppHeader(
            title: 'Deudas',
            showAvatar: true,
            showNotification: true,
            onAvatarPressed: widget.onAvatarPressed,
            onNotificationPressed: widget.onNotificationPressed,
          ),

          Expanded(
            child: AppBackground(
              child: Column(
                children: [
                  // Tarjeta de resumen.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: DebtSummaryCard(debts: debtProvider.debts),
                  ),

                  const SizedBox(height: 8),

                  // Filtros adaptativos.
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _filters
                            .map(
                              (filter) => Padding(
                                padding: const EdgeInsets.only(right: 7),
                                child: _buildFilterButton(filter),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ),

                  const SizedBox(height: 8),

                  // Listado o estado vacío.
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      child: _buildContent(
                        debtProvider: debtProvider,
                        debts: debts,
                      ),
                    ),
                  ),

                  // Botón fijo para crear una deuda.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          final result = await Navigator.of(context).push<bool>(
                            MaterialPageRoute(
                              builder: (_) => const CreateDebtScreen(),
                            ),
                          );

                          // Actualiza el Dashboard si se registró una deuda.
                          if (result == true && mounted) {
                            await _loadDebts();
                            await _refreshDashboard();
                          }
                        },
                        icon: const Icon(Icons.add),
                        label: const Text(
                          'Crear deuda',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Theme.of(
                            context,
                          ).colorScheme.primary,
                          foregroundColor: Colors.white,
                          elevation: highContrast ? 0 : 2,
                          side: highContrast
                              ? const BorderSide(
                                  color: Colors.black,
                                  width: 1.5,
                                )
                              : BorderSide.none,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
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
    );
  }

  /// Construye el contenido dependiendo del estado del Provider.
  Widget _buildContent({
    required DebtProvider debtProvider,
    required List<DebtModel> debts,
  }) {
    final bool highContrast = _isHighContrast(context);

    if (debtProvider.isLoading && debtProvider.debts.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (debtProvider.errorMessage != null && debtProvider.debts.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
        child: Column(
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.redAccent),
            const SizedBox(height: 12),
            Text(
              debtProvider.errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(color: highContrast ? Colors.black : null),
            ),
            const SizedBox(height: 12),
            TextButton(onPressed: _loadDebts, child: const Text('Reintentar')),
          ],
        ),
      );
    }

    if (debts.isEmpty) {
      return _buildEmptyState();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Listado de deudas (${debts.length})',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: highContrast ? Colors.black : null,
          ),
        ),
        const SizedBox(height: 10),

        ...debts.map(
          (debt) => DebtCard(
            debt: debt,

            // Abre el detalle de la deuda seleccionada.
            onDetail: () async {
              final result = await Navigator.of(context).push<bool>(
                MaterialPageRoute(builder: (_) => DebtDetailScreen(debt: debt)),
              );

              // Actualiza la información si hubo cambios en la deuda.
              if (result == true && mounted) {
                await _loadDebts();
                await _refreshDashboard();
              }
            },

            // Abre el formulario para registrar un pago.
            onPay: () async {
              final bool? registered = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => RegisterDebtPaymentScreen(debt: debt),
                ),
              );

              // Actualiza las deudas y el resumen después del pago.
              if (registered == true && mounted) {
                await _loadDebts();
                await _refreshDashboard();
              }
            },
          ),
        ),
      ],
    );
  }

  /// Estado vacío cuando no existen deudas.
  Widget _buildEmptyState() {
    final bool highContrast = _isHighContrast(context);

    return Card(
      color: Colors.white,
      elevation: highContrast ? 0 : 1,
      margin: const EdgeInsets.only(top: 8, bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: highContrast
            ? const BorderSide(color: Colors.black, width: 2)
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Icono representativo.
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: highContrast ? Colors.white : const Color(0xFFE3F2FD),
                shape: BoxShape.circle,
                border: highContrast
                    ? Border.all(color: Colors.black, width: 1.5)
                    : null,
              ),
              child: Icon(
                Icons.account_balance_wallet_outlined,
                size: 32,
                color: highContrast ? Colors.black : const Color(0xFF2196F3),
              ),
            ),

            const SizedBox(height: 12),

            Text(
              'No tienes deudas registradas',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: highContrast ? Colors.black : const Color(0xFF171717),
              ),
            ),

            const SizedBox(height: 8),

            Text(
              'Registra tus deudas para llevar un mejor '
              'control de tus pagos y saldos pendientes.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.35,
                color: highContrast ? Colors.black : const Color(0xFF777777),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
