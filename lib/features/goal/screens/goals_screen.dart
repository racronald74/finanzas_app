import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/local_profile_provider.dart';
import '../../../providers/goal_provider.dart';
import '../../../shared/widgets/app_header.dart';
import '../widgets/goal_overview_card.dart';
import '../widgets/goal_card.dart';
import 'add_goal_screen.dart';
import '../../../shared/helpers/currency_formatter.dart';
import 'goal_detail_screen.dart';
import 'add_contribution_screen.dart';
import '../../../shared/themes/app_colors.dart';
import '../../../shared/widgets/app_background.dart';
import '../../../shared/constants/category_iconsax.dart';
import '../../../data/services/category_service.dart';

// Proveedores necesarios para actualizar el Dashboard.
import '../../../features/dashboard/providers/dashboard_provider.dart';
import '../../../providers/income_provider.dart';
import '../../../providers/expense_provider.dart';
import '../../../providers/budget_provider.dart';
import '../../../providers/obligation_provider.dart';
import '../../../providers/debt_provider.dart';

/// Pantalla principal del módulo Metas.
class GoalsScreen extends StatefulWidget {
  /// Acción ejecutada al pulsar el avatar.
  final VoidCallback? onAvatarPressed;

  /// Acción ejecutada al pulsar la campana de notificaciones.
  final VoidCallback? onNotificationPressed;

  const GoalsScreen({
    super.key,
    this.onAvatarPressed,
    this.onNotificationPressed,
  });

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  // Almacena la clave del icono asociada a cada categoría.
  Map<String, String> _categoryIconKeys = {};

  // Evita consultar repetidamente las categorías.
  bool _categoriesLoaded = false;

  // Normaliza el nombre para facilitar la comparación.
  String _normalizeCategory(String category) {
    return category
        .trim()
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
  }

  @override
  void initState() {
    super.initState();

    // Carga las metas después de construir la pantalla.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadGoals();
    });
  }

  /// Carga las metas correspondientes al perfil local.
  Future<void> _loadGoals() async {
    // Obtiene los proveedores sin crear suscripciones.
    final localProfileProvider = context.read<LocalProfileProvider>();
    final goalProvider = context.read<GoalProvider>();

    final usuario = localProfileProvider.currentUser;

    // Verifica que exista un perfil local con identificador.
    if (usuario == null || usuario.idUsuario == null) {
      return;
    }

    // Carga las categorías solamente la primera vez.
    if (!_categoriesLoaded) {
      await _loadCategoryIcons();

      if (!mounted) return;
    }

    // Carga las metas del usuario.
    // Las recargas posteriores ya no ocultan el contenido de la pantalla.
    await goalProvider.loadGoals(usuario.idUsuario!);
  }

  /// Obtiene el icono registrado para la categoría de la meta.
  IconData _getGoalIcon(String category) {
    final String categoryKey = _normalizeCategory(category);

    // Busca el icono asociado a la categoría en el catálogo.
    final String? iconKey = _categoryIconKeys[categoryKey];

    return CategoryIconsax.getIcon(iconKey);
  }

  /// Convierte una fecha DateTime al formato utilizado
  /// visualmente en las tarjetas de metas.
  String _formatDeadline(DateTime deadline) {
    return '${deadline.day.toString().padLeft(2, '0')}/'
        '${deadline.month.toString().padLeft(2, '0')}/'
        '${deadline.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          // Encabezado principal.
          AppHeader(
            title: 'Metas',
            showAvatar: true,
            showNotification: true,
            onAvatarPressed: widget.onAvatarPressed,
            onNotificationPressed: widget.onNotificationPressed,
          ),

          Expanded(
            child: AppBackground(
              child: Consumer<GoalProvider>(
                builder: (context, goalProvider, child) {
                  // Muestra el indicador únicamente durante la primera carga.
                  if (goalProvider.isLoading && !goalProvider.hasLoadedGoals) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  // Muestra el error cuando todavía no existen datos
                  // disponibles para presentar.
                  if (goalProvider.errorMessage != null &&
                      goalProvider.goals.isEmpty) {
                    return Center(
                      child: Text(
                        goalProvider.errorMessage!,
                        textAlign: TextAlign.center,
                      ),
                    );
                  }

                  final goals = goalProvider.goals;

                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Tarjeta de resumen del módulo.
                        GoalOverviewCard(
                          totalSavings: goalProvider.totalSavings,
                          activeGoals: goalProvider.activeGoals,
                          totalProgress: goalProvider.totalProgress,
                          monthlyGoal: goalProvider.monthlyGoal,
                          messageTitle: 'Objetivo mensual estimado',
                          message:
                              'Para alcanzar tus metas a tiempo, procura aportar aproximadamente '
                              '${CurrencyFormatter.format(goalProvider.monthlyGoal)} este mes.',
                        ),

                        const SizedBox(height: 12),

                        // Título de la sección.
                        const Text(
                          'Mis metas',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 12),

                        // Esta sección ocupa todo el espacio disponible.
                        Expanded(
                          child: goals.isEmpty
                              ? SizedBox(
                                  width: double.infinity,
                                  child: Card(
                                    color: Colors.white,
                                    child: SingleChildScrollView(
                                      // Permite desplazar el contenido cuando aumenta el tamaño del texto.
                                      padding: const EdgeInsets.all(16),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          // Icono representativo del estado vacío.
                                          const Icon(
                                            Icons.flag_outlined,
                                            size: 60,
                                            color: Colors.grey,
                                          ),

                                          const SizedBox(height: 16),

                                          // Mensaje principal.
                                          const Text(
                                            'No hay metas registradas',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),

                                          const SizedBox(height: 8),

                                          // Explicación del estado vacío.
                                          const Text(
                                            'Crea tu primera meta para comenzar a planificar tus objetivos.',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 14,
                                              color: Colors.grey,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                )
                              : ListView(
                                  padding: EdgeInsets.zero,
                                  children: [
                                    ...goals.map((goal) {
                                      // Calcula el progreso de la meta.
                                      final double progress =
                                          goal.targetAmount > 0
                                          ? (goal.savedAmount /
                                                    goal.targetAmount)
                                                .clamp(0.0, 1.0)
                                          : 0.0;

                                      return GoalCard(
                                        icon: _getGoalIcon(goal.category),
                                        title: goal.name,
                                        description: goal.category,
                                        status: goal.status,
                                        savedAmount: goal.savedAmount,
                                        targetAmount: goal.targetAmount,
                                        progress: progress,
                                        deadline: _formatDeadline(
                                          goal.deadline,
                                        ),
                                        onDetails: () async {
                                          // Abre el detalle de la meta.
                                          await Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  GoalDetailScreen(goal: goal),
                                            ),
                                          );

                                          if (!mounted) return;

                                          // Actualiza la lista y el Dashboard.
                                          await _loadGoals();

                                          if (!mounted) return;

                                          await _refreshDashboard();
                                        },
                                        onContribute: () async {
                                          // Abre el formulario para registrar un aporte.
                                          final bool? contributionCreated =
                                              await Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      AddContributionScreen(
                                                        goal: goal,
                                                      ),
                                                ),
                                              );

                                          if (contributionCreated == true &&
                                              mounted) {
                                            // Actualiza las metas después del aporte.
                                            await _loadGoals();

                                            if (!mounted) return;

                                            await _refreshDashboard();
                                          }
                                        },
                                      );
                                    }),
                                  ],
                                ),
                        ),

                        const SizedBox(height: 12),

                        // Botón principal para crear una nueva meta.
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton.icon(
                            onPressed: () async {
                              // Abre el formulario para crear una nueva meta.
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const AddGoalScreen(),
                                ),
                              );

                              if (!mounted) return;

                              // Actualiza las metas y el Dashboard.
                              await _loadGoals();

                              if (!mounted) return;

                              await _refreshDashboard();
                            },
                            icon: const Icon(Icons.add),
                            label: const Text(
                              'Crear nueva meta',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              elevation: 2,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 12),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Carga las categorías de metas y sus iconos desde SQLite.
  Future<void> _loadCategoryIcons() async {
    final categories = await CategoryService().getCategoriesByType('META');

    if (!mounted) return;

    // Relaciona el nombre de cada categoría con su icono.
    _categoryIconKeys = {
      for (final category in categories)
        _normalizeCategory(category.nombre): category.icono,
    };

    _categoriesLoaded = true;
  }

  /// Actualiza el resumen financiero del Dashboard.
  Future<void> _refreshDashboard() async {
    // Obtiene los proveedores antes de iniciar operaciones asíncronas.
    final localProfileProvider = context.read<LocalProfileProvider>();
    final dashboardProvider = context.read<DashboardProvider>();
    final incomeProvider = context.read<IncomeProvider>();
    final expenseProvider = context.read<ExpenseProvider>();
    final budgetProvider = context.read<BudgetProvider>();
    final obligationProvider = context.read<ObligationProvider>();
    final debtProvider = context.read<DebtProvider>();
    final goalProvider = context.read<GoalProvider>();

    final usuario = localProfileProvider.currentUser;

    if (usuario == null || usuario.idUsuario == null) return;

    final now = DateTime.now();

    // Obtiene los ingresos fijos del período actual.
    final fixedIncome = await incomeProvider.getFixedIncomeTotalByPeriod(
      usuario.idUsuario!,
      DateTime(now.year, now.month, 1).toIso8601String(),
      DateTime(now.year, now.month + 1, 1).toIso8601String(),
    );

    if (!mounted) return;

    // Actualiza el resumen con los datos financieros actuales.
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
}
