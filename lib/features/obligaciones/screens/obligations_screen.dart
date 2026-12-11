import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/local_profile_provider.dart';
import '../../../providers/obligation_provider.dart';
import '../../../shared/helpers/currency_formatter.dart';
import '../../../shared/themes/app_colors.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../data/models/obligation_model.dart';
import '../../../data/services/obligation_service.dart';
import 'add_obligation_screen.dart';
import '../../../providers/income_provider.dart';
import '../../../providers/expense_provider.dart';
import '../../../providers/budget_provider.dart';
import '../../../shared/widgets/app_background.dart';
import '../../../data/models/projected_cycle_model.dart';
import '../../../shared/widgets/search_filter_field.dart';

// Servicio para consultar las categorías financieras.
import '../../../data/services/category_service.dart';

// Catálogo de iconos Iconsax para los historiales.
import '../../../shared/constants/category_iconsax.dart';

// Proveedores necesarios para actualizar el Dashboard.
import '../../../features/dashboard/providers/dashboard_provider.dart';
import '../../../providers/goal_provider.dart';
import '../../../providers/debt_provider.dart';

/// Pantalla principal del módulo Obligaciones.
class ObligationsScreen extends StatefulWidget {
  final VoidCallback? onBackPressed;
  final VoidCallback? onAvatarPressed;
  final VoidCallback? onNotificationPressed;

  const ObligationsScreen({
    super.key,
    this.onBackPressed,
    this.onAvatarPressed,
    this.onNotificationPressed,
  });

  @override
  State<ObligationsScreen> createState() => _ObligationsScreenState();
}

class _ObligationsScreenState extends State<ObligationsScreen> {
  // Controla el desplazamiento del contenido de la pantalla.
  final ScrollController _screenScrollController = ScrollController();

  // Identifica la posición del campo de búsqueda.
  final GlobalKey _searchFieldKey = GlobalKey();

  /// Filtro seleccionado actualmente.
  String _filtroSeleccionado = 'Todas';

  /// Texto utilizado para buscar obligaciones.
  String _searchQuery = '';

  /// Sección que se muestra actualmente en la pantalla.
  String _seccionSeleccionada = 'Obligaciones';

  /// Detecta si está activo el tema de alto contraste.
  bool _isHighContrast(BuildContext context) {
    return Theme.of(context).colorScheme.primary == const Color(0xFF003B8E);
  }

  /// Relaciona el identificador de cada categoría con su icono.
  Map<int, String> _categoryIconKeys = {};

  /// Carga las categorías de obligaciones desde SQLite.
  Future<void> _loadCategoryIcons() async {
    final categories = await CategoryService().getCategoriesByType(
      'OBLIGACION',
    );

    if (!mounted) return;

    setState(() {
      // Relaciona cada categoría con su clave de icono.
      _categoryIconKeys = {
        for (final category in categories)
          if (category.idCategoria != null)
            category.idCategoria!: category.icono,
      };
    });
  }

  /// Obtiene las obligaciones correspondientes al período actual.
  List<ObligationModel> _currentPeriodObligations(
    List<ObligationModel> obligations,
  ) {
    final now = DateTime.now();

    return obligations.where((obligation) {
      final fecha = DateTime.tryParse(obligation.fechaVencimiento);

      if (fecha == null) return false;

      return fecha.year == now.year && fecha.month == now.month;
    }).toList();
  }

  @override
  void initState() {
    super.initState();

    // Carga las obligaciones después de construir la pantalla.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadObligations();
    });
  }

  /// Carga las obligaciones del perfil local.
  Future<void> _loadObligations() async {
    // Obtiene el perfil local del usuario.
    final localProfileProvider = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    );

    final obligationProvider = Provider.of<ObligationProvider>(
      context,
      listen: false,
    );

    final usuario = localProfileProvider.currentUser;

    // Verifica que exista un perfil local válido.
    if (usuario == null || usuario.idUsuario == null) return;

    // Carga los iconos de las categorías de obligaciones.
    await _loadCategoryIcons();

    if (!mounted) return;

    await obligationProvider.loadObligations(usuario.idUsuario!);

    // Carga los ciclos del flujo de caja proyectado.
    await obligationProvider.loadProjectedCycles(usuario.idUsuario!);
  }

  /// Filtra las obligaciones según el filtro seleccionado.
  List<ObligationModel> _filterObligations(List<ObligationModel> obligations) {
    if (_filtroSeleccionado == 'Todas') {
      return obligations;
    }

    final currentPeriod = _currentPeriodObligations(obligations);

    switch (_filtroSeleccionado) {
      case 'Fijas':
        return currentPeriod
            .where((obligation) => obligation.esRecurrente)
            .toList();

      case 'Variables':
        return currentPeriod
            .where((obligation) => !obligation.esRecurrente)
            .toList();

      case 'Pagadas':
        return currentPeriod
            .where(
              (obligation) =>
                  obligation.estado == ObligationService.estadoPagada,
            )
            .toList();

      default:
        return currentPeriod;
    }
  }

  /// Construye un botón de filtro.
  Widget _buildFilterButton(String text) {
    final bool selected = _filtroSeleccionado == text;
    final bool highContrast = _isHighContrast(context);

    return Expanded(
      child: SizedBox(
        height: 40,
        child: ElevatedButton(
          onPressed: () {
            setState(() {
              _filtroSeleccionado = text;
            });
          },
          style: ElevatedButton.styleFrom(
            // El filtro seleccionado utiliza un azul claro para reducir
            // el peso visual y mantener una buena legibilidad.
            backgroundColor: highContrast
                ? Colors.white
                : selected
                ? const Color(0xFFDCEBFA)
                : Colors.white,
            foregroundColor: highContrast
                ? Colors.black
                : selected
                ? const Color(0xFF174A7E)
                : Colors.grey.shade700,
            elevation: 0,
            side: BorderSide(
              color: highContrast
                  ? Colors.black
                  : selected
                  ? AppColors.primary
                  : Colors.grey.shade300,
              width: highContrast ? 1.5 : 1,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 6),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              text,
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ),
      ),
    );
  }

  /// Construye los botones para cambiar entre Obligaciones y Flujo de caja.
  Widget _buildSectionButton(String text) {
    // Identifica si la sección corresponde a la seleccionada.
    final bool selected = _seccionSeleccionada == text;
    final bool highContrast = _isHighContrast(context);

    // Asigna un icono según la sección.
    final IconData icon = text == 'Obligaciones'
        ? Icons.list_alt_outlined
        : Icons.account_balance_wallet_outlined;

    return Expanded(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          boxShadow: selected && !highContrast
              ? [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.25),
                    blurRadius: 7,
                    offset: const Offset(0, 3),
                  ),
                ]
              : [],
        ),
        child: SizedBox(
          height: 44,
          child: ElevatedButton(
            onPressed: () {
              // Actualiza la sección que se mostrará.
              setState(() {
                _seccionSeleccionada = text;
              });
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: selected
                  ? const Color(0xFFB8D5F5)
                  : Colors.white,
              foregroundColor: selected
                  ? const Color(0xFF174A82)
                  : highContrast
                  ? Colors.black
                  : Colors.grey.shade700,
              elevation: 0,
              side: BorderSide(
                color: highContrast
                    ? Colors.black
                    : selected
                    ? AppColors.primary
                    : Colors.grey.shade300,
                width: highContrast ? 1.5 : 1,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Icono representativo de cada sección.
                Icon(icon, size: 19),
                const SizedBox(width: 7),

                // Nombre de la sección.
                Flexible(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Construye una tarjeta compacta para el resumen financiero.
  Widget _buildSummaryCard({
    required IconData icon,
    required Color iconColor,
    required Color iconBackground,
    required String title,
    required String value,
    required Color valueColor,
  }) {
    final bool highContrast = _isHighContrast(context);

    return Expanded(
      child: Container(
        height: 100,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: highContrast ? Colors.black : const Color(0xFFDCE6F0),
            width: highContrast ? 1.5 : 1,
          ),
          boxShadow: highContrast
              ? []
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 7,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Row(
          children: [
            // Icono del indicador financiero.
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: highContrast ? Colors.white : iconBackground,
                borderRadius: BorderRadius.circular(10),
                border: highContrast ? Border.all(color: Colors.black) : null,
              ),
              child: Icon(
                icon,
                size: 22,
                color: highContrast ? Colors.black : iconColor,
              ),
            ),

            const SizedBox(width: 8),

            // Título y valor del indicador.
            Flexible(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.2,
                      color: highContrast ? Colors.black : Colors.black87,
                    ),
                  ),

                  const SizedBox(height: 5),

                  SizedBox(
                    width: double.infinity,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        value,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: highContrast ? Colors.black : valueColor,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Construye la tarjeta desplegable de un ciclo proyectado.
  Widget _buildProjectedCycleCard(
    ProjectedCycleModel cycle,
    bool highContrast,
  ) {
    final bool isNegative = cycle.projectedAvailable < 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: highContrast ? Colors.black : const Color(0xFFD5E1ED),
          width: highContrast ? 1.5 : 1,
        ),
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),

        // Encabezado del ciclo.
        title: Text(
          '${_formatDate(cycle.startDate.toIso8601String())} - '
          '${_formatDate(cycle.endDate.toIso8601String())}',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),

        // Valor disponible al finalizar los compromisos del ciclo.
        subtitle: Text(
          'Disponible: ${CurrencyFormatter.format(cycle.projectedAvailable)}',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isNegative ? Colors.red : const Color(0xFF16B86A),
          ),
        ),

        children: [
          const Divider(),

          // Resumen financiero del ciclo.
          _buildProjectedDetailRow(
            'Saldo real',
            cycle.realBalance,
            highContrast,
          ),
          _buildProjectedDetailRow(
            'Ingresos previstos',
            cycle.expectedIncome,
            highContrast,
          ),
          _buildProjectedDetailRow(
            'Compromisos pendientes',
            cycle.pendingCommitments,
            highContrast,
          ),
          _buildProjectedDetailRow(
            'Disponible proyectado',
            cycle.projectedAvailable,
            highContrast,
            highlight: true,
          ),

          const SizedBox(height: 12),

          // Listado de compromisos incluidos en el ciclo.
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Compromisos del ciclo',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: highContrast ? Colors.black : Colors.black87,
              ),
            ),
          ),

          const SizedBox(height: 6),

          if (cycle.commitments.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No hay compromisos pendientes en este ciclo.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            )
          else
            ...cycle.commitments.map((commitment) {
              // Identifica las cuotas de deuda.
              final String type = commitment.sourceType == 'CUOTA_DEUDA'
                  ? 'Cuota de deuda'
                  : 'Obligación';

              return ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  commitment.description,
                  style: const TextStyle(fontSize: 13, color: Colors.black87),
                ),
                subtitle: Text(
                  '$type - Vence: '
                  '${_formatDate(commitment.dueDate.toIso8601String())}',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
                trailing: Text(
                  CurrencyFormatter.format(commitment.amount),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  /// Construye una fila del resumen financiero del ciclo.
  Widget _buildProjectedDetailRow(
    String title,
    double amount,
    bool highContrast, {
    bool highlight = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 12,
                fontWeight: highlight ? FontWeight.w600 : FontWeight.normal,
                color: highContrast ? Colors.black : Colors.black87,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            CurrencyFormatter.format(amount),
            style: TextStyle(
              fontSize: 12,
              fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
              color: highlight && cycleAmountIsNegative(amount)
                  ? Colors.red
                  : highContrast
                  ? Colors.black
                  : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  /// Comprueba si el valor del disponible es negativo.
  bool cycleAmountIsNegative(double amount) => amount < 0;

  /// Construye la tarjeta de una obligación.
  Widget _buildObligationCard(ObligationModel obligation) {
    final bool pagada = obligation.estado == ObligationService.estadoPagada;

    final bool highContrast = _isHighContrast(context);

    return Container(
      constraints: const BoxConstraints(minHeight: 70),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: highContrast
            ? Border.all(color: Colors.black, width: 1.5)
            : null,
        boxShadow: highContrast
            ? []
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 7,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Icono de la obligación.
          _buildObligationIcon(obligation),

          const SizedBox(width: 9),

          // Información principal.
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Permite abrir la edición al presionar el nombre.
                GestureDetector(
                  onTap: pagada
                      ? null
                      : () async {
                          // Abre el formulario de edición.
                          final result = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => AddObligationScreen(
                                initialObligation: obligation,
                              ),
                            ),
                          );

                          if (result == true && mounted) {
                            await _loadObligations();
                            await _refreshDashboard();
                          }
                        },
                  child: Text(
                    obligation.nombre,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: highContrast ? Colors.black : Colors.black87,
                    ),
                  ),
                ),

                const SizedBox(height: 3),

                Text(
                  'Vence: ${_formatDate(obligation.fechaVencimiento)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: highContrast ? Colors.black : Colors.grey,
                  ),
                ),

                const SizedBox(height: 2),

                Text(
                  obligation.esRecurrente
                      ? 'Fija - ${obligation.frecuencia}'
                      : 'Única',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: highContrast ? Colors.black : Colors.grey,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 8),

          // Monto y estado de la obligación.
          SizedBox(
            width: 105,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  CurrencyFormatter.format(obligation.monto),
                  maxLines: 2,
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.black,
                  ),
                ),

                const SizedBox(height: 5),

                // Permite cambiar el estado únicamente si está pendiente.
                GestureDetector(
                  onTap: pagada
                      ? null
                      : () async {
                          final provider = Provider.of<ObligationProvider>(
                            context,
                            listen: false,
                          );

                          // Solicita confirmación antes de registrar el pago.
                          final confirmed = await _confirmMarkAsPaid(
                            obligation,
                          );

                          if (!confirmed) return;

                          final success = await provider.markAsPaid(obligation);

                          if (!mounted) return;

                          if (!success) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  provider.errorMessage.isEmpty
                                      ? 'No fue posible marcar la obligación como pagada'
                                      : provider.errorMessage,
                                ),
                              ),
                            );
                            return;
                          }

                          // Obtiene los proveedores necesarios.
                          final localProfileProvider =
                              Provider.of<LocalProfileProvider>(
                                context,
                                listen: false,
                              );

                          final incomeProvider = Provider.of<IncomeProvider>(
                            context,
                            listen: false,
                          );

                          final expenseProvider = Provider.of<ExpenseProvider>(
                            context,
                            listen: false,
                          );

                          final budgetProvider = Provider.of<BudgetProvider>(
                            context,
                            listen: false,
                          );

                          // Recupera el perfil local para actualizar los datos financieros.
                          final usuario = localProfileProvider.currentUser;

                          // Verifica que exista un perfil local válido.
                          if (usuario == null || usuario.idUsuario == null) {
                            return;
                          }

                          // Recarga ingresos y gastos después del pago.
                          await incomeProvider.loadIncomeData(
                            usuario.idUsuario!,
                          );

                          await expenseProvider.loadExpenses(
                            usuario.idUsuario!,
                          );

                          if (!mounted) return;

                          // Calcula el inicio del período financiero actual.
                          final now = DateTime.now();

                          final currentPeriodStart = DateTime(
                            now.year,
                            now.month,
                            1,
                          );

                          // Recalcula el saldo inicial del período.
                          final initialBalance = await budgetProvider
                              .calculateInitialBalance(
                                idUsuario: usuario.idUsuario!,
                                currentPeriodStart: currentPeriodStart,
                                registrationDate: DateTime.parse(
                                  usuario.fechaRegistro,
                                ),
                              );

                          if (!mounted) return;

                          // Actualiza el resumen del presupuesto.
                          budgetProvider.updateBudget(
                            initialBalance: initialBalance,
                            fixedIncome: usuario.ingresoFijoMensual,
                            additionalIncome:
                                incomeProvider.currentMonthAdditionalIncome,
                            totalExpenses: expenseProvider.totalExpenses,
                            totalSavings: 0,
                          );

                          // Actualiza el resumen financiero del Dashboard.
                          await _refreshDashboard();
                        },

                  // Etiqueta del estado.
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: highContrast
                          ? Colors.white
                          : pagada
                          ? const Color(0xFFD7F3E5)
                          : const Color(0xFFFFCACA),
                      borderRadius: BorderRadius.circular(5),
                      border: highContrast
                          ? Border.all(color: Colors.black, width: 1.2)
                          : null,
                    ),
                    child: Text(
                      pagada ? 'Pagada' : 'Pendiente',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: highContrast
                            ? Colors.black
                            : pagada
                            ? const Color(0xFF15965A)
                            : const Color(0xFFE53935),
                        fontWeight: highContrast
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Construye el icono de la obligación según su categoría.
  Widget _buildObligationIcon(ObligationModel obligation) {
    final bool highContrast = _isHighContrast(context);

    // Obtiene la clave del icono correspondiente a la categoría.
    final String? iconKey = _categoryIconKeys[obligation.idCategoria];

    // Resuelve el icono mediante el catálogo Iconsax.
    final IconData icon = CategoryIconsax.getIcon(iconKey);

    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        // Conserva el diseño circular de las tarjetas.
        color: highContrast ? Colors.white : const Color(0xFFFFE8CC),
        shape: BoxShape.circle,
        border: highContrast
            ? Border.all(color: Colors.black, width: 1.5)
            : null,
      ),
      child: Icon(
        icon,
        size: 20,
        color: highContrast
            ? Colors.black
            : const Color.fromARGB(255, 238, 160, 70),
      ),
    );
  }

  /// Formatea una fecha ISO para mostrarla en pantalla.
  String _formatDate(String fecha) {
    final date = DateTime.tryParse(fecha);

    if (date == null) {
      return fecha;
    }

    final months = [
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

    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final obligationProvider = Provider.of<ObligationProvider>(context);

    // Obtiene los ciclos calculados por el servicio de proyección.
    final projectedCycles = obligationProvider.projectedCycles;

    // Identifica el ciclo que contiene la fecha actual.
    final today = DateTime.now();

    final currentCycle = projectedCycles.where((cycle) {
      final start = DateTime(
        cycle.startDate.year,
        cycle.startDate.month,
        cycle.startDate.day,
      );

      final end = DateTime(
        cycle.endDate.year,
        cycle.endDate.month,
        cycle.endDate.day,
      );

      final currentDate = DateTime(today.year, today.month, today.day);

      return !currentDate.isBefore(start) && !currentDate.isAfter(end);
    }).firstOrNull;

    final bool highContrast = _isHighContrast(context);

    // Detecta si el teclado está visible.
    final bool isKeyboardVisible = MediaQuery.of(context).viewInsets.bottom > 0;

    // Aplica primero el filtro seleccionado.
    final filteredObligations = _filterObligations(
      obligationProvider.obligations,
    );

    // Aplica la búsqueda sobre las obligaciones filtradas.
    final query = _searchQuery.trim().toLowerCase();

    final obligations = query.isEmpty
        ? filteredObligations
        : filteredObligations.where((obligation) {
            // Busca por nombre.
            final nombre = obligation.nombre.toLowerCase();

            // Busca por monto, admitiendo formatos con puntos y comas.
            final montoBuscado = query.replaceAll(RegExp(r'[^0-9]'), '');

            final monto = obligation.monto.toString();
            final montoEntero = obligation.monto.toStringAsFixed(0);

            final coincideNombre = nombre.contains(query);

            final coincideMonto =
                montoBuscado.isNotEmpty &&
                (monto.contains(montoBuscado) ||
                    montoEntero.contains(montoBuscado));

            return coincideNombre || coincideMonto;
          }).toList();

    // Construye la parte superior de la pantalla.
    final topSection = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Selector de sección.
        Row(
          children: [
            _buildSectionButton('Obligaciones'),
            const SizedBox(width: 8),
            _buildSectionButton('Flujo de caja'),
          ],
        ),

        const SizedBox(height: 12),

        // Resumen financiero.
        Row(
          children: [
            _buildSummaryCard(
              icon: Icons.account_balance_outlined,
              iconColor: const Color(0xFF2196F3),
              iconBackground: const Color(0xFFD7ECFF),
              title: 'Total comprometido',
              value: CurrencyFormatter.format(
                obligationProvider.totalCommitted,
              ),
              valueColor: AppColors.primary,
            ),
            const SizedBox(width: 10),
            _buildSummaryCard(
              icon: Icons.calendar_month_outlined,
              iconColor: const Color(0xFF16B86A),
              iconBackground: const Color(0xFFD7F3E5),
              title: 'Disponible proyectado',
              value: currentCycle == null
                  ? 'No disponible'
                  : CurrencyFormatter.format(currentCycle.projectedAvailable),
              valueColor:
                  currentCycle != null && currentCycle.projectedAvailable < 0
                  ? Colors.red
                  : const Color(0xFF16B86A),
            ),
          ],
        ),

        const SizedBox(height: 12),

        // Filtros y buscador de obligaciones.
        if (_seccionSeleccionada == 'Obligaciones') ...[
          Row(
            children: [
              _buildFilterButton('Todas'),
              const SizedBox(width: 6),
              _buildFilterButton('Fijas'),
              const SizedBox(width: 6),
              _buildFilterButton('Variables'),
              const SizedBox(width: 6),
              _buildFilterButton('Pagadas'),
            ],
          ),
          const SizedBox(height: 12),

          // Buscador que se desplaza cuando aparece el teclado.
          SearchFilterField(
            key: _searchFieldKey,
            hintText: 'Buscar obligación por nombre o monto',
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
      ],
    );

    // Construye el contenido del historial o del flujo de caja.
    final resultsSection = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_seccionSeleccionada == 'Obligaciones') ...[
          // Encabezado del historial.
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Lista de obligaciones',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                Text(
                  '${obligations.length} obligaciones',
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ],
            ),
          ),

          // Historial de obligaciones.
          if (obligations.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
              child: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: highContrast
                          ? Colors.white
                          : const Color(0xFFD7F3E5),
                      shape: BoxShape.circle,
                      border: highContrast
                          ? Border.all(color: Colors.black, width: 1.5)
                          : null,
                    ),
                    child: Icon(
                      Icons.calendar_month_outlined,
                      size: 32,
                      color: highContrast
                          ? Colors.black
                          : const Color(0xFF16B86A),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _searchQuery.trim().isNotEmpty
                        ? 'No se encontraron obligaciones con esa búsqueda'
                        : 'No tienes obligaciones registradas',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: highContrast
                          ? Colors.black
                          : const Color(0xFF303030),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    'Registra tus obligaciones mensuales para '
                    'llevar un mejor control de tus pagos.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.3,
                      color: highContrast
                          ? Colors.black
                          : const Color(0xFF666666),
                    ),
                  ),
                ],
              ),
            )
          else
            ...obligations.map(
              (obligation) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _buildObligationCard(obligation),
              ),
            ),
        ],

        // Información del flujo de caja proyectado.
        if (_seccionSeleccionada == 'Flujo de caja') ...[
          if (obligationProvider.isLoadingProjectedCycles)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (projectedCycles.isNotEmpty)
            ...projectedCycles.map(
              (cycle) => _buildProjectedCycleCard(cycle, highContrast),
            )
          else
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(
                child: Text(
                  'No hay información de flujo de caja disponible.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
        ],
      ],
    );

    // Botón para registrar una nueva obligación.
    final registerButton = SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton.icon(
        onPressed: () async {
          final result = await Navigator.push<bool>(
            context,
            MaterialPageRoute(builder: (_) => const AddObligationScreen()),
          );

          if (result == true && mounted) {
            await _loadObligations();
            await _refreshDashboard();
          }
        },
        icon: const Icon(Icons.add),
        label: const Text(
          'Registrar nueva obligación',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: Theme.of(context).colorScheme.primary,
          foregroundColor: Colors.white,
          elevation: highContrast ? 0 : 2,
          side: highContrast
              ? const BorderSide(color: Colors.black, width: 1.5)
              : BorderSide.none,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Column(
        children: [
          // Encabezado principal: siempre permanece fijo.
          AppHeader(
            title: 'Obligaciones',
            showAvatar: true,
            showNotification: true,
            onAvatarPressed: widget.onAvatarPressed,
            onNotificationPressed: widget.onNotificationPressed,
          ),

          Expanded(
            child: AppBackground(
              child: isKeyboardVisible
                  // Modo búsqueda: todo el contenido puede desplazarse.
                  ? SingleChildScrollView(
                      controller: _screenScrollController,
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          topSection,
                          const SizedBox(height: 10),
                          resultsSection,
                          const SizedBox(height: 12),
                        ],
                      ),
                    )
                  // Modo normal: parte superior y botón fijos.
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                      child: Column(
                        children: [
                          // Parte superior fija.
                          topSection,

                          const SizedBox(height: 10),

                          // Solo el historial puede desplazarse.
                          Expanded(
                            child: SingleChildScrollView(child: resultsSection),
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

  /// Solicita confirmación antes de marcar una obligación como pagada.
  Future<bool> _confirmMarkAsPaid(ObligationModel obligation) async {
    final bool highContrast = _isHighContrast(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: highContrast
              ? RoundedRectangleBorder(
                  side: const BorderSide(color: Colors.black, width: 2),
                  borderRadius: BorderRadius.circular(12),
                )
              : null,
          title: const Text(
            'Confirmar pago',
            style: TextStyle(color: Colors.black),
          ),
          content: Text(
            '¿Deseas marcar la obligación "${obligation.nombre}" como pagada?',
            style: const TextStyle(color: Colors.black),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                'Cancelar',
                style: TextStyle(
                  color: highContrast
                      ? Colors.black
                      : Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Marcar como pagada'),
            ),
          ],
        );
      },
    );

    return confirmed ?? false;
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

  @override
  void dispose() {
    // Libera el controlador de desplazamiento.
    _screenScrollController.dispose();

    super.dispose();
  }
}
