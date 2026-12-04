import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';

import '../../../shared/themes/app_colors.dart';
import '../../../shared/widgets/app_background.dart';
import '../../../providers/local_profile_provider.dart';
import '../../../providers/fixed_income_provider.dart';
import '../../../data/models/fixed_income_receipt_model.dart';
import 'fixed_income_config_screen.dart';
import '../../../data/models/income_model.dart';
import 'package:flutter/services.dart';

/// Pantalla principal para consultar y administrar los ingresos fijos.
class FixedIncomeScreen extends StatefulWidget {
  /// Acción para abrir la pantalla de configuración.
  final VoidCallback? onConfigurePressed;

  const FixedIncomeScreen({super.key, this.onConfigurePressed});

  @override
  State<FixedIncomeScreen> createState() => _FixedIncomeScreenState();
}

class _FixedIncomeScreenState extends State<FixedIncomeScreen> {
  /// Formatea los valores monetarios.
  String _formatCurrency(double value) {
    final formatted = NumberFormat('#,##0', 'es_CO').format(value);
    return '\$$formatted';
  }

  /// Formatea las fechas para mostrarlas en pantalla.
  String _formatDate(String value) {
    final date = DateTime.tryParse(value);

    if (date == null) return value;

    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }

  @override
  void initState() {
    super.initState();

    // Carga la información y genera las recepciones que ya vencieron.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;

      // Obtiene el perfil local de la aplicación.
      final localProfileProvider = Provider.of<LocalProfileProvider>(
        context,
        listen: false,
      );
      final user = localProfileProvider.currentUser;

      // Verifica que el perfil local esté disponible.
      if (user == null || user.idUsuario == null) return;

      final provider = Provider.of<FixedIncomeProvider>(context, listen: false);

      await provider.generateDueReceipts(user.idUsuario!);
    });
  }

  /// Actualiza la información de la pantalla.
  Future<void> _refreshData() async {
    // Obtiene el perfil local de la aplicación.
    final user = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    ).currentUser;

    // Verifica que el perfil local esté disponible.
    if (user == null || user.idUsuario == null) return;

    await Provider.of<FixedIncomeProvider>(
      context,
      listen: false,
    ).generateDueReceipts(user.idUsuario!);
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<FixedIncomeProvider>(context);

    final bool highContrast =
        Theme.of(context).colorScheme.primary == const Color(0xFF003B8E);

    final Color primaryColor = highContrast
        ? const Color(0xFF003B8E)
        : AppColors.primary;

    final Color textColor = highContrast ? Colors.black : Colors.black87;

    final config = provider.activeConfig;

    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              // Encabezado de la pantalla.
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 18,
                ),
                decoration: BoxDecoration(color: primaryColor),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                    ),
                    const Expanded(
                      child: Text(
                        'Ingresos fijos',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),

              Expanded(
                child: provider.isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : RefreshIndicator(
                        onRefresh: _refreshData,
                        child: ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            // Muestra la configuración activa.
                            _buildConfigCard(
                              config: config,
                              primaryColor: primaryColor,
                              textColor: textColor,
                              highContrast: highContrast,
                            ),

                            const SizedBox(height: 20),

                            // Resumen de recepciones pendientes.
                            Text(
                              'Recepciones pendientes',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: textColor,
                              ),
                            ),

                            const SizedBox(height: 10),

                            if (provider.pendingReceipts.isEmpty &&
                                provider.partialReceipts.isEmpty)
                              _buildEmptyMessage(
                                'No tienes recepciones pendientes.',
                                highContrast,
                              )
                            else
                              // Incluye las recepciones pendientes y parciales.
                              // Las parciales todavía tienen un saldo pendiente por recibir.
                              ...[
                                ...provider.pendingReceipts,
                                ...provider.partialReceipts,
                              ].map(
                                (receipt) => _buildReceiptCardWithPayments(
                                  receipt,
                                  primaryColor,
                                  highContrast,
                                  showReceivedAmount: false,
                                ),
                              ),

                            const SizedBox(height: 20),

                            // Historial de recepciones.
                            Text(
                              'Historial de recepciones',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: textColor,
                              ),
                            ),

                            const SizedBox(height: 10),

                            finalHistory(provider, primaryColor, highContrast),
                          ],
                        ),
                      ),
              ),

              // Botón para configurar o administrar el ingreso fijo.
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: widget.onConfigurePressed ?? _openConfigScreen,
                    icon: const Icon(Icons.settings),
                    label: Text(
                      config == null
                          ? 'Configurar ingreso fijo'
                          : 'Modificar configuración',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: Colors.white,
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
    );
  }

  /// Construye la tarjeta con los datos de la configuración activa.
  Widget _buildConfigCard({
    required dynamic config,
    required Color primaryColor,
    required Color textColor,
    required bool highContrast,
  }) {
    return Card(
      color: Colors.white,
      elevation: highContrast ? 0 : 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: highContrast
            ? const BorderSide(color: Colors.black, width: 1.5)
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: config == null
            ? Column(
                children: [
                  Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 42,
                    color: primaryColor,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'No tienes un ingreso fijo configurado.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: textColor),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Monto esperado por recepción',
                    style: TextStyle(fontSize: 14),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _formatCurrency(config.monto),
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                      color: primaryColor,
                    ),
                  ),
                  const Divider(height: 24),
                  _buildConfigDetail(
                    'Periodicidad',
                    _getPeriodicityName(config.periodicidad),
                  ),
                  _buildConfigDetail(
                    'Fecha de inicio',
                    _formatDate(config.fechaInicio),
                  ),
                  if (config.diaPago1 != null)
                    _buildConfigDetail(
                      'Día de pago',
                      config.diaPago2 == null
                          ? '${config.diaPago1}'
                          : '${config.diaPago1} y ${config.diaPago2}',
                    ),
                  if (config.fechaReferencia != null)
                    _buildConfigDetail(
                      'Próxima recepción',
                      _formatDate(config.fechaReferencia),
                    ),

                  // Permite desactivar la configuración de ingreso fijo.
                  const SizedBox(height: 12),

                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _confirmDeactivateConfig(config),
                      icon: const Icon(
                        Icons.power_settings_new,
                        color: Colors.red,
                      ),
                      label: const Text(
                        'Desactivar ingreso fijo',
                        style: TextStyle(color: Colors.red),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.red),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  /// Construye una fila de información de la configuración.
  Widget _buildConfigDetail(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  /// Convierte el código de periodicidad en un texto legible.
  String _getPeriodicityName(String periodicity) {
    switch (periodicity) {
      case 'SEMANAL':
        return 'Semanal';
      case 'QUINCENAL_CALENDARIO':
        return 'Quincenal por calendario';
      case 'QUINCENAL_14_DIAS':
        return 'Cada 14 días';
      case 'MENSUAL':
        return 'Mensual';
      default:
        return periodicity;
    }
  }

  /// Consulta los abonos de una recepción y calcula sus valores acumulados.
  Widget _buildReceiptCardWithPayments(
    FixedIncomeReceiptModel receipt,
    Color primaryColor,
    bool highContrast, {
    required bool showReceivedAmount,
  }) {
    return FutureBuilder(
      future: Provider.of<FixedIncomeProvider>(
        context,
        listen: false,
      ).getPaymentsByReceipt(receipt.idRecepcion!),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        if (snapshot.hasError) {
          return _buildReceiptCard(receipt, primaryColor, highContrast);
        }

        // Suma únicamente el dinero aplicado a la recepción.
        final payments = snapshot.data ?? [];
        final totalReceived = payments.fold<double>(
          0,
          (total, payment) => total + payment.montoAplicado,
        );

        final remaining = (receipt.montoEsperado - totalReceived)
            .clamp(0, receipt.montoEsperado)
            .toDouble();

        return _buildReceiptCard(
          receipt,
          primaryColor,
          highContrast,
          totalReceived: totalReceived,
          remaining: remaining,
          showHistoryDetails: showReceivedAmount,
        );
      },
    );
  }

  /// Construye la tarjeta visual de una recepción de ingreso fijo.
  Widget _buildReceiptCard(
    FixedIncomeReceiptModel receipt,
    Color primaryColor,
    bool highContrast, {
    double totalReceived = 0,
    double? remaining,
    bool showHistoryDetails = false,
  }) {
    // Calcula el saldo pendiente cuando no se proporciona.
    final pendingAmount = remaining ?? (receipt.montoEsperado - totalReceived);

    // Asigna un color según el estado de la recepción.
    final statusColor = receipt.estado == 'PARCIAL'
        ? Colors.orange
        : receipt.estado == 'CANCELADA'
        ? Colors.red
        : receipt.estado == 'RECIBIDO'
        ? Colors.green
        : primaryColor;

    // Adapta el texto del estado según la sección donde se muestra.
    final statusText = switch (receipt.estado) {
      'PARCIAL' =>
        showHistoryDetails ? 'Recepción parcial' : 'Recepción pendiente',
      'PENDIENTE' => 'Recepción pendiente',
      'RECIBIDO' => 'Recibido',
      'CANCELADA' => 'Cancelada',
      _ => 'Pendiente de recibir',
    };

    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      elevation: highContrast ? 0 : 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: highContrast
            ? const BorderSide(color: Colors.black, width: 1.5)
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            // Primera fila: icono, fecha, estado y monto.
            Row(
              children: [
                CircleAvatar(
                  radius: 25,
                  backgroundColor: statusColor.withValues(alpha: 0.12),
                  child: Icon(Icons.payments_outlined, color: statusColor),
                ),
                const SizedBox(width: 12),

                // Información de la recepción.
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _formatDate(receipt.fechaProgramada),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(statusText, style: TextStyle(color: statusColor)),
                    ],
                  ),
                ),

                const SizedBox(width: 8),

                // Muestra los valores según el estado de la recepción.
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (receipt.estado == 'CANCELADA') ...[
                      const Text(
                        'Recibido',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                      Text(
                        _formatCurrency(totalReceived),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Cancelado',
                        style: TextStyle(fontSize: 11, color: Colors.red),
                      ),
                      Text(
                        _formatCurrency(pendingAmount),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.red,
                        ),
                      ),
                    ] else if (receipt.estado == 'PARCIAL' &&
                        showHistoryDetails) ...[
                      const Text(
                        'Recibido',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                      Text(
                        _formatCurrency(totalReceived),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Pendiente',
                        style: TextStyle(fontSize: 11, color: Colors.orange),
                      ),
                      Text(
                        _formatCurrency(pendingAmount),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.orange,
                        ),
                      ),
                    ] else
                      Text(
                        _formatCurrency(
                          receipt.estado == 'RECIBIDO'
                              ? totalReceived
                              : pendingAmount,
                        ),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                  ],
                ),
              ],
            ),

            // Los botones solo aparecen en recepciones administrables.
            if (!showHistoryDetails &&
                (receipt.estado == 'PENDIENTE' ||
                    receipt.estado == 'PARCIAL')) ...[
              const SizedBox(height: 16),

              // Segunda fila: acciones alineadas horizontalmente.
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _confirmRegisterPayment(
                        receipt,
                        remaining: pendingAmount,
                      ),
                      icon: const Icon(Icons.add_circle_outline, size: 18),
                      label: const Text(
                        'Registrar abono',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: primaryColor,
                        side: BorderSide(color: primaryColor),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 12,
                        ),
                        textStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _confirmCancelReceipt(receipt),
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const Text(
                        'Cancelar recepción',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: const BorderSide(color: Colors.red),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 12,
                        ),
                        textStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Construye el mensaje para listas vacías.
  Widget _buildEmptyMessage(String message, bool highContrast) {
    return Card(
      color: Colors.white,
      elevation: highContrast ? 0 : 1,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Center(
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey),
          ),
        ),
      ),
    );
  }

  /// Muestra las recepciones recibidas y canceladas.
  Widget finalHistory(
    FixedIncomeProvider provider,
    Color primaryColor,
    bool highContrast,
  ) {
    // Incluye las recepciones parciales, recibidas y canceladas.
    final history = provider.receipts.where(
      (receipt) =>
          receipt.estado == 'PARCIAL' ||
          receipt.estado == 'RECIBIDO' ||
          receipt.estado == 'CANCELADA',
    );

    if (history.isEmpty) {
      return _buildEmptyMessage(
        'Todavía no hay recepciones en el historial.',
        highContrast,
      );
    }

    return Column(
      children: history
          .map(
            (receipt) => _buildReceiptCardWithPayments(
              receipt,
              primaryColor,
              highContrast,
              showReceivedAmount: true,
            ),
          )
          .toList(),
    );
  }

  /// Abre el formulario para crear o modificar el ingreso fijo.
  Future<void> _openConfigScreen() async {
    // Obtiene la configuración activa para precargar el formulario.
    final provider = Provider.of<FixedIncomeProvider>(context, listen: false);

    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => FixedIncomeConfigScreen(config: provider.activeConfig),
      ),
    );

    if (!mounted || result != true) return;

    // Obtiene el perfil local de la aplicación.
    final user = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    ).currentUser;

    // Verifica que el perfil local esté disponible.
    if (user == null || user.idUsuario == null) return;

    await provider.generateDueReceipts(user.idUsuario!);
  }

  /// Solicita confirmación antes de desactivar el ingreso fijo.
  Future<void> _confirmDeactivateConfig(dynamic config) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Desactivar ingreso fijo'),
        content: const Text(
          '¿Estás seguro de desactivar esta configuración? '
          'No se generarán nuevas recepciones, pero se conservarán '
          'las recepciones pendientes, parciales y el historial.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Desactivar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    // Obtiene el perfil local de la aplicación.
    final user = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    ).currentUser;

    // Verifica el perfil y la configuración que se va a desactivar.
    if (user == null ||
        user.idUsuario == null ||
        config.idConfiguracion == null) {
      return;
    }
    final provider = Provider.of<FixedIncomeProvider>(context, listen: false);

    // Ejecuta la desactivación de la configuración.
    final success = await provider.deactivateConfig(
      idConfiguracion: config.idConfiguracion,
      idUsuario: user.idUsuario!,
    );

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'Ingreso fijo desactivado correctamente'
              : provider.errorMessage ??
                    'No fue posible desactivar el ingreso fijo',
        ),
      ),
    );
  }

  /// Solicita confirmación antes de cancelar una recepción.
  Future<void> _confirmCancelReceipt(FixedIncomeReceiptModel receipt) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancelar recepción'),
        content: const Text(
          '¿Estás seguro de cancelar esta recepción?\n\n'
          'Se cancelará únicamente el saldo pendiente. '
          'El dinero recibido anteriormente y sus movimientos '
          'financieros se conservarán.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Volver'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Confirmar cancelación'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    // Obtiene el perfil local de la aplicación.
    final user = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    ).currentUser;

    // Verifica que el perfil local esté disponible.
    if (user == null || user.idUsuario == null) return;

    final provider = Provider.of<FixedIncomeProvider>(context, listen: false);

    // Ejecuta la cancelación de la recepción.
    final success = await provider.cancelReceipt(
      idRecepcion: receipt.idRecepcion!,
      idUsuario: user.idUsuario!,
    );

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'Recepción cancelada correctamente'
              : provider.errorMessage ?? 'No fue posible cancelar la recepción',
        ),
      ),
    );
  }

  /// Solicita el monto recibido y registra el abono,
  /// contabilizando como ingreso adicional cualquier excedente.
  Future<void> _confirmRegisterPayment(
    FixedIncomeReceiptModel receipt, {
    required double remaining,
  }) async {
    final montoRecibido = await showDialog<double>(
      context: context,
      builder: (dialogContext) {
        final amountController = TextEditingController();

        return AlertDialog(
          title: const Text('Registrar recepción'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Monto esperado: ${_formatCurrency(receipt.montoEsperado)}'),
              Text('Saldo pendiente: ${_formatCurrency(remaining)}'),
              const SizedBox(height: 16),
              const Text('¿Cuánto dinero recibiste?'),
              const SizedBox(height: 8),
              TextField(
                controller: amountController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Monto recibido',
                  prefixText: '\$ ',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Si recibes más del saldo pendiente, '
                'el excedente se registrará como ingreso adicional.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () {
                final amount = double.tryParse(amountController.text.trim());

                // Solo se exige que el monto recibido sea positivo.
                if (amount == null || amount <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Ingresa un monto válido mayor que cero.'),
                    ),
                  );
                  return;
                }

                Navigator.pop(dialogContext, amount);
              },
              child: const Text('Confirmar'),
            ),
          ],
        );
      },
    );

    if (montoRecibido == null || !mounted) return;

    // Obtiene el perfil local de la aplicación.
    final user = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    ).currentUser;

    // Verifica que el perfil local esté disponible.
    if (user == null || user.idUsuario == null) return;

    final now = DateTime.now();
    final fechaActual = now.toIso8601String();

    // Calcula cuánto corresponde al ingreso fijo y cuánto al excedente.
    final montoAplicado = montoRecibido.clamp(0, remaining).toDouble();
    final montoExcedente = (montoRecibido - remaining)
        .clamp(0, double.infinity)
        .toDouble();

    // Construye el movimiento correspondiente al ingreso fijo.
    final fixedIncome = IncomeModel(
      descripcion: 'Recepción de ingreso fijo',
      monto: montoAplicado,
      fecha: fechaActual,
      tipo: 'FIJO',
      fuente: 'Ingreso fijo',
      origen: 'Sistema',
      idCategoria: null,
      idUsuario: user.idUsuario!,
      fechaRegistro: fechaActual,
    );

    // Construye el ingreso adicional solamente si existe un excedente.
    final IncomeModel? additionalIncome = montoExcedente > 0
        ? IncomeModel(
            descripcion: 'Excedente de recepción de ingreso fijo',
            monto: montoExcedente,
            fecha: fechaActual,
            tipo: 'ADICIONAL',
            fuente: 'Ingreso adicional',
            origen: 'Sistema',
            idCategoria: null,
            idUsuario: user.idUsuario!,
            fechaRegistro: fechaActual,
          )
        : null;

    final provider = Provider.of<FixedIncomeProvider>(context, listen: false);

    // Envía ambos movimientos al Repository para registrarlos
    // dentro de la misma transacción de base de datos.
    final success = await provider.registerPayment(
      idUsuario: user.idUsuario!,
      idRecepcion: receipt.idRecepcion!,
      montoTotalRecibido: montoRecibido,
      fechaRecepcion: fechaActual,
      fixedIncome: fixedIncome,
      additionalIncome: additionalIncome,
    );

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? montoExcedente > 0
                    ? 'Recepción registrada. Excedente contabilizado como ingreso adicional.'
                    : 'Recepción registrada correctamente'
              : provider.errorMessage ??
                    'No fue posible registrar la recepción',
        ),
      ),
    );
  }
}
