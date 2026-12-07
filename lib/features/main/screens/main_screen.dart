import 'package:flutter/material.dart';

import '../../dashboard/screens/dashboard_screen.dart';
import '../../expense/screens/expenses_screen.dart';
import '../../income/screens/incomes_screen.dart';
import 'more_screen.dart';
import '../../../shared/widgets/app_drawer.dart';
import '../../goal/screens/goals_screen.dart';
import '../../obligaciones/screens/obligations_screen.dart';
import '../../debt/screens/debts_screen.dart';

import 'package:provider/provider.dart';

import '../../../providers/local_profile_provider.dart';
import '../../../providers/expense_provider.dart';
import '../../../providers/income_provider.dart';
import '../../../providers/budget_provider.dart';
// Provider de ingresos fijos.
import '../../../providers/fixed_income_provider.dart';

// Provider de notificaciones.
import '../../../providers/notification_provider.dart';
import '../../reportes/screens/reports_screen.dart';
import '../../notificaciones/screens/notifications_screen.dart';
import '../../notificaciones/screens/notification_settings_screen.dart';

// Provider del Dashboard.
import '../../dashboard/providers/dashboard_provider.dart';

// Providers utilizados para consolidar los datos financieros.
import '../../../providers/goal_provider.dart';
import '../../../providers/obligation_provider.dart';
import '../../../providers/debt_provider.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

/// Información de cada pestaña del BottomNavigationBar.
///
/// Permite definir el título, tipo de encabezado y comportamiento
/// de cada módulo desde un único lugar.
class MainTab {
  final Widget screen;
  final String title;
  final bool isDashboard;
  final bool showFab;

  const MainTab({
    required this.screen,
    required this.title,
    this.isDashboard = false,
    this.showFab = false,
  });
}

class _MainScreenState extends State<MainScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  /// Abre el Drawer principal de la aplicación.
  void _openDrawer() {
    _scaffoldKey.currentState?.openDrawer();
  }

  /// Recarga los ingresos y actualiza el presupuesto después de restaurar un backup.
  Future<void> _refreshIncomes() async {
    // Obtiene el perfil local de la aplicación.
    final localProfileProvider = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    );

    final usuario = localProfileProvider.currentUser;

    // Verifica que exista un usuario autenticado.
    if (usuario == null) return;

    final incomeProvider = Provider.of<IncomeProvider>(context, listen: false);
    final expenseProvider = Provider.of<ExpenseProvider>(
      context,
      listen: false,
    );
    final budgetProvider = Provider.of<BudgetProvider>(context, listen: false);

    // Obtiene el proveedor de ingresos fijos.
    final fixedIncomeProvider = Provider.of<FixedIncomeProvider>(
      context,
      listen: false,
    );

    // Recarga los ingresos y sus datos asociados.
    await incomeProvider.loadIncomes(usuario.idUsuario!);
    await incomeProvider.loadIncomeData(usuario.idUsuario!);

    // Recarga la configuración y las recepciones de ingresos fijos.
    await fixedIncomeProvider.loadData(usuario.idUsuario!);

    // Recarga los gastos registrados.
    await expenseProvider.loadExpenses(usuario.idUsuario!);

    // Calcula el saldo inicial del período actual.
    final now = DateTime.now();
    final currentPeriodStart = DateTime(now.year, now.month, 1);

    // Define el final del período actual.
    final currentPeriodEnd = DateTime(now.year, now.month + 1, 1);

    // Consulta los ingresos fijos realmente confirmados.
    final fixedIncome = await incomeProvider.getFixedIncomeTotalByPeriod(
      usuario.idUsuario!,
      currentPeriodStart.toIso8601String(),
      currentPeriodEnd.toIso8601String(),
    );

    final initialBalance = await budgetProvider.calculateInitialBalance(
      idUsuario: usuario.idUsuario!,
      currentPeriodStart: currentPeriodStart,
      registrationDate: DateTime.parse(usuario.fechaRegistro),
    );

    if (!mounted) return;

    // Actualiza el resumen financiero compartido por Ingresos y Gastos.
    budgetProvider.updateBudget(
      initialBalance: initialBalance,
      // Utiliza únicamente los ingresos fijos recibidos.
      fixedIncome: fixedIncome,
      additionalIncome: incomeProvider.currentMonthAdditionalIncome,
      totalExpenses: expenseProvider.totalExpenses,
      totalSavings: 0,
    );

    // Actualiza el Dashboard con la información recargada.
    await _refreshDashboard();
  }

  /// Actualiza el resumen del presupuesto para el período actual.
  Future<void> _refreshExpenses() async {
    // Obtiene el perfil local de la aplicación.
    final localProfileProvider = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    );

    final usuario = localProfileProvider.currentUser;

    if (usuario == null) return;

    final incomeProvider = Provider.of<IncomeProvider>(context, listen: false);

    final expenseProvider = Provider.of<ExpenseProvider>(
      context,
      listen: false,
    );

    final budgetProvider = Provider.of<BudgetProvider>(context, listen: false);

    await incomeProvider.loadIncomeData(usuario.idUsuario!);
    await expenseProvider.loadExpenses(usuario.idUsuario!);

    final now = DateTime.now();

    final currentPeriodStart = DateTime(now.year, now.month, 1);

    // Define el final del período actual.
    final currentPeriodEnd = DateTime(now.year, now.month + 1, 1);

    // Consulta los ingresos fijos realmente confirmados.
    final fixedIncome = await incomeProvider.getFixedIncomeTotalByPeriod(
      usuario.idUsuario!,
      currentPeriodStart.toIso8601String(),
      currentPeriodEnd.toIso8601String(),
    );

    final initialBalance = await budgetProvider.calculateInitialBalance(
      idUsuario: usuario.idUsuario!,
      currentPeriodStart: currentPeriodStart,
      registrationDate: DateTime.parse(usuario.fechaRegistro),
    );

    if (!mounted) return;

    budgetProvider.updateBudget(
      initialBalance: initialBalance,
      // Utiliza únicamente los ingresos fijos recibidos.
      fixedIncome: fixedIncome,
      additionalIncome: incomeProvider.currentMonthAdditionalIncome,
      totalExpenses: expenseProvider.totalExpenses,
      totalSavings: 0,
    );
  }

  /// Actualiza la información financiera del Dashboard.
  Future<void> _refreshDashboard() async {
    // Obtiene el perfil local de la aplicación.
    final localProfileProvider = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    );

    final usuario = localProfileProvider.currentUser;

    // No continúa si no existe una sesión activa.
    if (usuario == null) return;

    // Obtiene los providers necesarios para cargar el resumen.
    final dashboardProvider = Provider.of<DashboardProvider>(
      context,
      listen: false,
    );

    final budgetProvider = Provider.of<BudgetProvider>(context, listen: false);

    final incomeProvider = Provider.of<IncomeProvider>(context, listen: false);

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

    // Consolida los datos financieros del usuario.
    await dashboardProvider.loadDashboard(
      idUsuario: usuario.idUsuario!,
      registrationDate: DateTime.parse(usuario.fechaRegistro),
      fixedIncome: usuario.ingresoFijoMensual,
      budgetProvider: budgetProvider,
      incomeProvider: incomeProvider,
      expenseProvider: expenseProvider,
      goalProvider: goalProvider,
      obligationProvider: obligationProvider,
      debtProvider: debtProvider,
    );
  }

  /// Limpia los datos en memoria después de eliminar el perfil anterior.
  Future<void> _handleUserDataDeleted() async {
    if (!mounted) return;

    // Restablece los datos de todos los providers financieros.
    context.read<ExpenseProvider>().clearData();
    context.read<IncomeProvider>().clearData();
    context.read<BudgetProvider>().clearData();
    context.read<FixedIncomeProvider>().clearData();
    context.read<GoalProvider>().clearData();
    context.read<ObligationProvider>().clearData();
    context.read<DebtProvider>().clearData();

    // Limpia el Dashboard y las notificaciones anteriores.
    context.read<DashboardProvider>().clearData();
    context.read<NotificationProvider>().clearData();

    // Restablece la navegación y reconstruye las pantallas secundarias.
    setState(() {
      _selectedIndex = 0;

      _showObligations = false;
      _showDebts = false;
      _showReports = false;
      _showNotifications = false;
      _showNotificationSettings = false;

      _previousIndex = null;
      _previousMoreScreen = null;

      _obligationsKey = UniqueKey();
      _debtsKey = UniqueKey();
    });

    // Carga el Dashboard utilizando el nuevo perfil local.
    await _refreshDashboard();
  }

  int _selectedIndex = 0;

  /// Indica si dentro de la sección Más
  /// se está mostrando Obligaciones.
  bool _showObligations = false;

  /// Permite reconstruir ObligationsScreen cada vez
  /// que se vuelve a abrir.
  Key _obligationsKey = UniqueKey();

  /// Indica si dentro de la sección Más
  /// se está mostrando Deudas.
  bool _showDebts = false;

  /// Indica si se está mostrando la pantalla de Reportes.
  bool _showReports = false;

  /// Indica si se está mostrando la pantalla de Notificaciones.
  bool _showNotifications = false;

  /// Guarda la sección desde la que se abrió Notificaciones.
  int? _previousIndex;

  /// Guarda si Notificaciones se abrió desde otra pantalla de Más.
  String? _previousMoreScreen;

  /// Indica si se está mostrando la configuración de notificaciones.
  bool _showNotificationSettings = false;

  /// Permite reconstruir DebtsScreen cada vez
  /// que se vuelve a abrir.
  Key _debtsKey = UniqueKey();

  /// Información de cada pestaña de la aplicación.
  late final List<MainTab> _tabs;

  @override
  void initState() {
    super.initState();

    _tabs = [
      MainTab(
        screen: DashboardScreen(
          onAvatarPressed: _openDrawer,
          onNotificationPressed: _openNotifications,
          onRetry: _refreshDashboard, // Permite reintentar la carga.
        ),
        title: 'Dashboard',
        isDashboard: true,
      ),

      MainTab(
        screen: IncomesScreen(
          // Utiliza el mismo Drawer que Gastos y Metas.
          onAvatarPressed: _openDrawer,
        ),
        title: 'Ingresos',
      ),

      MainTab(
        screen: ExpensesScreen(
          // Utiliza el mismo Drawer que abre el avatar de Metas.
          onAvatarPressed: _openDrawer,
          onNotificationPressed: _openNotifications,
        ),
        title: 'Gastos',
      ),

      MainTab(
        screen: GoalsScreen(
          // Utiliza el mismo Drawer que abre el avatar del Dashboard.
          onAvatarPressed: _openDrawer,
          onNotificationPressed: _openNotifications,
        ),
        title: 'Metas',
      ),

      MainTab(
        screen: MoreScreen(
          onObligationsPressed: _openObligations,
          onDebtsPressed: _openDebts,
          onReportsPressed: _openReports,
          onNotificationsPressed: _openNotifications,
          onAvatarPressed: _openDrawer,
        ),
        title: 'Más',
      ),
    ];

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        // Actualiza la información del Dashboard.
        _refreshDashboard();

        // Comprueba las notificaciones de ingresos fijos.
        _checkFixedIncomeNotifications();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,

      // Evita que el teclado redimensione la pantalla principal.
      resizeToAvoidBottomInset: false,

      // Conecta la recarga de datos después de restaurar una copia de seguridad.
      drawer: AppDrawer(
        onBackupRestored: _refreshIncomes,
        onUserDataDeleted: _handleUserDataDeleted,
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          ..._tabs.take(4).map((tab) => tab.screen),

          _showObligations
              ? ObligationsScreen(
                  key: _obligationsKey,
                  onAvatarPressed: _openDrawer,
                  onNotificationPressed: _openNotifications,
                )
              : _showDebts
              ? DebtsScreen(
                  key: _debtsKey,
                  onAvatarPressed: _openDrawer,
                  onNotificationPressed: _openNotifications,
                )
              : _showReports
              ? ReportsScreen(
                  onAvatarPressed: _openDrawer,
                  onNotificationPressed: _openNotifications,
                )
              : _showNotificationSettings
              ? NotificationSettingsScreen(
                  onBackPressed: _backToNotifications,
                  onAvatarPressed: _openDrawer,
                )
              : _showNotifications
              ? NotificationsScreen(
                  onAvatarPressed: _openDrawer,
                  onSettingsPressed: _openNotificationSettings,
                  onBackPressed: _backFromNotifications,
                )
              : MoreScreen(
                  onObligationsPressed: _openObligations,
                  onDebtsPressed: _openDebts,
                  onReportsPressed: _openReports,
                  onNotificationsPressed: _openNotifications,
                  onAvatarPressed: _openDrawer,
                ),
        ],
      ),

      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,

        onTap: (index) {
          setState(() {
            _selectedIndex = index;

            // Al volver a Más, mostrar nuevamente MoreScreen.
            if (index == 4) {
              _showObligations = false;
              _showDebts = false;
              _showReports = false;
              _showNotifications = false;
              _showNotificationSettings = false;
            }
          });

          switch (index) {
            case 0:
              _refreshDashboard();
              break;

            case 1:
              _refreshIncomes();
              break;

            case 2:
              _refreshExpenses();
              break;
          }
        },

        type: BottomNavigationBarType.fixed,

        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.dashboard_outlined),
            label: 'Dashboard',
          ),

          BottomNavigationBarItem(
            icon: Icon(Icons.attach_money),
            label: 'Ingreso',
          ),

          BottomNavigationBarItem(
            icon: Icon(Icons.shopping_cart_outlined),
            label: 'Gasto',
          ),

          BottomNavigationBarItem(
            icon: Icon(Icons.savings_outlined),
            label: 'Meta',
          ),

          BottomNavigationBarItem(icon: Icon(Icons.more_horiz), label: 'Más'),
        ],
      ),
    );
  }

  /// Abre Obligaciones y fuerza una nueva carga de datos.
  void _openObligations() {
    setState(() {
      _obligationsKey = UniqueKey();
      _showObligations = true;
      _showDebts = false;
      _showReports = false;
    });
  }

  /// Abre Deudas y fuerza una nueva carga de datos.
  void _openDebts() {
    setState(() {
      _debtsKey = UniqueKey();
      _showDebts = true;
      _showObligations = false;
      _showReports = false;
    });
  }

  /// Abre la pantalla de Reportes.
  void _openReports() {
    setState(() {
      _showObligations = false;
      _showDebts = false;
      _showReports = true;
    });
  }

  /// Abre Notificaciones y guarda la pantalla de origen.
  void _openNotifications() {
    setState(() {
      // Guarda la pestaña principal desde la que se abrió.
      _previousIndex = _selectedIndex;

      // Identifica si se abrió desde alguna pantalla de Más.
      if (_showObligations) {
        _previousMoreScreen = 'obligations';
      } else if (_showDebts) {
        _previousMoreScreen = 'debts';
      } else if (_showReports) {
        _previousMoreScreen = 'reports';
      } else {
        _previousMoreScreen = null;
      }

      _selectedIndex = 4;

      // Muestra Notificaciones.
      _showObligations = false;
      _showDebts = false;
      _showReports = false;
      _showNotificationSettings = false;
      _showNotifications = true;
    });
  }

  /// Abre la configuración de notificaciones.
  void _openNotificationSettings() {
    setState(() {
      _showObligations = false;
      _showDebts = false;
      _showReports = false;
      _showNotifications = false;
      _showNotificationSettings = true;
    });
  }

  /// Regresa a la pantalla desde la que se abrieron las notificaciones.
  void _backFromNotifications() {
    setState(() {
      _showNotifications = false;

      // Si se abrió desde otra pantalla de la sección Más,
      // restaura esa pantalla.
      _showObligations = _previousMoreScreen == 'obligations';
      _showDebts = _previousMoreScreen == 'debts';
      _showReports = _previousMoreScreen == 'reports';

      // Si no había una pantalla secundaria de Más,
      // restaura la pestaña principal anterior.
      if (_previousMoreScreen == null && _previousIndex != null) {
        _selectedIndex = _previousIndex!;
      }

      // Limpia el origen guardado.
      _previousIndex = null;
      _previousMoreScreen = null;
    });
  }

  /// Regresa desde la configuración al listado de notificaciones.
  void _backToNotifications() {
    setState(() {
      _showNotificationSettings = false;
      _showNotifications = true;
    });
  }

  /// Comprueba si existen nuevas notificaciones de ingresos fijos
  /// y presenta un diálogo por cada una que aún no se haya mostrado.
  Future<void> _checkFixedIncomeNotifications() async {
    /// Obtiene el perfil local de la aplicación.
    final localProfileProvider = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    );

    final usuario = localProfileProvider.currentUser;

    if (usuario == null) return;

    final idUsuario = usuario.idUsuario!;

    // Obtiene los providers necesarios.
    final fixedIncomeProvider = Provider.of<FixedIncomeProvider>(
      context,
      listen: false,
    );

    final notificationProvider = Provider.of<NotificationProvider>(
      context,
      listen: false,
    );

    // Genera las recepciones vencidas y sus notificaciones.
    await fixedIncomeProvider.generateDueReceipts(idUsuario);

    // Consulta las notificaciones que todavía no se han presentado.
    final pendingNotifications = await notificationProvider
        .loadPendingAppNotifications(idUsuario);

    if (!mounted || pendingNotifications.isEmpty) return;

    // Presenta cada notificación pendiente una sola vez.
    for (final notification in pendingNotifications) {
      if (!mounted) return;

      // Marca la notificación antes de mostrarla para evitar duplicados.
      final marked = await notificationProvider.markAsShownInApp(
        idNotificacion: notification.idNotificacion!,
        idUsuario: idUsuario,
      );

      if (!marked || !mounted) continue;

      // Muestra el aviso personalizado y centrado dentro de la aplicación.
      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          // Obtiene los colores principales del tema de la aplicación.
          final primaryColor = Theme.of(context).colorScheme.primary;

          return Dialog(
            // Personaliza los bordes y el fondo del diálogo.
            backgroundColor: Theme.of(context).colorScheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Icono de billetera dentro de un círculo.
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.account_balance_wallet_outlined,
                      color: primaryColor,
                      size: 32,
                    ),
                  ),

                  const SizedBox(height: 18),

                  // Título principal del aviso.
                  const Text(
                    'Ingreso fijo pendiente',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.w600),
                  ),

                  const SizedBox(height: 14),

                  // Mensaje de la notificación.
                  Text(
                    notification.mensaje,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: Theme.of(context).colorScheme.onSurface,
                      height: 1.5,
                    ),
                  ),

                  const SizedBox(height: 22),

                  // Recuadro informativo para el usuario.
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'RECUERDA',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 7),
                        const Text(
                          'Registra la recepción cuando recibas el dinero '
                          'para mantener actualizado tu saldo.',
                          style: TextStyle(fontSize: 13, height: 1.5),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 22),

                  // Botón para cerrar el aviso.
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(dialogContext).pop();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Entendido',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }
  }
}
