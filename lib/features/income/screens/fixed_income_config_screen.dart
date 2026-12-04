import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';

import '../../../shared/themes/app_colors.dart';
import '../../../shared/widgets/app_background.dart';
import '../../../providers/local_profile_provider.dart';
import '../../../providers/fixed_income_provider.dart';
import '../../../data/models/fixed_income_config_model.dart';

/// Formulario para crear o modificar un ingreso fijo.
class FixedIncomeConfigScreen extends StatefulWidget {
  // Configuración existente. Si es null, se creará una nueva.
  final FixedIncomeConfigModel? config;

  const FixedIncomeConfigScreen({super.key, this.config});

  @override
  State<FixedIncomeConfigScreen> createState() =>
      _FixedIncomeConfigScreenState();
}

class _FixedIncomeConfigScreenState extends State<FixedIncomeConfigScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();

  String _periodicity = 'MENSUAL';

  // Fecha automática de creación de la configuración.
  late final DateTime _startDate;

  // Fecha completa de la primera recepción programada.
  DateTime? _referenceDate;

  // Segundo día de pago, utilizado únicamente en quincenal calendario.
  int? _paymentDay2;

  bool _isSaving = false;

  final List<Map<String, String>> _periodicities = [
    {'value': 'SEMANAL', 'label': 'Semanal'},
    {'value': 'QUINCENAL_CALENDARIO', 'label': 'Quincenal por calendario'},
    {'value': 'QUINCENAL_14_DIAS', 'label': 'Cada 14 días'},
    {'value': 'MENSUAL', 'label': 'Mensual'},
  ];

  @override
  void initState() {
    super.initState();

    // Consulta si se recibió una configuración para modificar.
    final config = widget.config;

    if (config == null) {
      // En una configuración nueva se utiliza la fecha actual.
      _startDate = DateTime.now();
      return;
    }

    // Conserva la fecha de inicio de la configuración existente.
    _startDate = DateTime.parse(config.fechaInicio);

    // Precarga el monto con el formato numérico utilizado por el formulario.
    _amountController.text = NumberFormat(
      '#,##0.##',
      'es_CO',
    ).format(config.monto);

    // Precarga la periodicidad y los datos asociados.
    _periodicity = config.periodicidad;

    _referenceDate = config.fechaReferencia == null
        ? null
        : DateTime.parse(config.fechaReferencia!);

    _paymentDay2 = config.diaPago2;
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  /// Solo la periodicidad quincenal calendario necesita un segundo día.
  bool get _usesSecondPaymentDay => _periodicity == 'QUINCENAL_CALENDARIO';

  /// Formatea una fecha para almacenarla en SQLite.
  String _formatDate(DateTime date) {
    return DateFormat('yyyy-MM-dd').format(date);
  }

  /// Formatea una fecha para mostrarla en pantalla.
  String _displayDate(DateTime date) {
    return DateFormat('dd/MM/yyyy').format(date);
  }

  /// Abre el selector de fecha.
  Future<DateTime?> _selectDate(DateTime initialDate) async {
    return showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Seleccionar fecha',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
  }

  /// Selecciona la fecha de referencia.
  Future<void> _selectReferenceDate() async {
    final date = await _selectDate(_referenceDate ?? _startDate);

    if (date == null) return;

    setState(() {
      _referenceDate = date;
    });
  }

  /// Obtiene el último día de un mes.
  int _lastDayOfMonth(int year, int month) {
    return DateTime(year, month + 1, 0).day;
  }

  /// Guarda una configuración nueva o actualiza la existente.
  Future<void> _saveConfig() async {
    // Valida el formulario antes de continuar.
    if (!_formKey.currentState!.validate()) return;

    // Obtiene el perfil local de la aplicación.
    final localProfileProvider = Provider.of<LocalProfileProvider>(
      context,
      listen: false,
    );

    final user = localProfileProvider.currentUser;

    // Verifica que el perfil local esté disponible.
    if (user == null || user.idUsuario == null) {
      _showMessage('No se pudo identificar el perfil local.');
      return;
    }

    // Convierte el monto ingresado a un valor numérico.
    final amountText = _amountController.text
        .trim()
        .replaceAll('.', '')
        .replaceAll(',', '.');

    final amount = double.tryParse(amountText);

    if (amount == null || amount <= 0) {
      _showMessage('Ingrese un monto válido.');
      return;
    }

    // Verifica que se haya seleccionado la primera recepción.
    if (_referenceDate == null) {
      _showMessage('Seleccione la fecha de primera recepción.');
      return;
    }

    // Verifica que el segundo día sea válido para quincenal calendario.
    if (_usesSecondPaymentDay && _paymentDay2 == null) {
      _showMessage('Seleccione el segundo día de pago.');
      return;
    }

    // Evita que el segundo día coincida con el día de la primera recepción.
    if (_usesSecondPaymentDay && _paymentDay2 == _referenceDate!.day) {
      _showMessage('Seleccione un segundo día diferente.');
      return;
    }

    setState(() {
      _isSaving = true;
    });

    // Obtiene la configuración anterior, si se está modificando.
    final existingConfig = widget.config;

    // La nueva programación comienza desde la fecha del cambio.
    final startDate = DateTime.now();

    // Construye la configuración conservando sus datos históricos.
    final config = FixedIncomeConfigModel(
      idConfiguracion: existingConfig?.idConfiguracion,
      idUsuario: user.idUsuario!,
      monto: amount,
      periodicidad: _periodicity,
      fechaInicio: _formatDate(startDate),
      fechaFin: existingConfig?.fechaFin,
      // Guarda la fecha completa de la primera recepción.
      fechaReferencia: _formatDate(_referenceDate!),

      // Guarda el segundo día únicamente para quincenal calendario.
      diaPago1: null,
      diaPago2: _usesSecondPaymentDay ? _paymentDay2 : null,
      estado: existingConfig?.estado ?? 'ACTIVA',
      fechaRegistro: existingConfig?.fechaRegistro,
    );

    final provider = Provider.of<FixedIncomeProvider>(context, listen: false);

    // Decide si debe crear o actualizar la configuración.
    final success = existingConfig == null
        ? await provider.createConfig(config)
        : await provider.updateConfig(config);

    if (!mounted) return;

    setState(() {
      _isSaving = false;
    });

    if (success) {
      // Genera las nuevas recepciones según la programación vigente.
      await provider.generateDueReceipts(user.idUsuario!);

      if (!mounted) return;

      Navigator.pop(context, true);
    } else {
      _showMessage(
        provider.errorMessage ?? 'No fue posible guardar la configuración.',
      );
    }
  }

  /// Muestra mensajes de validación o resultado.
  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Construye un selector de día del mes.
  Widget _buildDaySelector({
    required String label,
    required int? selectedDay,
    required ValueChanged<int?> onChanged,
  }) {
    return DropdownButtonFormField<int>(
      initialValue: selectedDay,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      items: List.generate(
        31,
        (index) =>
            DropdownMenuItem(value: index + 1, child: Text('${index + 1}')),
      ),
      onChanged: onChanged,
      validator: (value) {
        if (value == null) {
          return 'Seleccione un día.';
        }

        return null;
      },
    );
  }

  /// Construye un selector de fecha.
  Widget _buildDateSelector({
    required String label,
    required DateTime? date,
    required VoidCallback onPressed,
  }) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          suffixIcon: const Icon(Icons.calendar_month),
        ),
        child: Text(date == null ? 'Seleccionar fecha' : _displayDate(date)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool highContrast =
        Theme.of(context).colorScheme.primary == const Color(0xFF003B8E);

    final Color primaryColor = highContrast
        ? const Color(0xFF003B8E)
        : AppColors.primary;

    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: [
              // Encabezado de la pantalla.
              Container(
                width: double.infinity,
                color: primaryColor,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 16,
                ),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                    ),
                    Expanded(
                      child: Text(
                        widget.config == null
                            ? 'Configurar ingreso fijo'
                            : 'Modificar ingreso fijo',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),

              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Card(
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
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Datos del ingreso fijo',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                              ),
                            ),

                            const SizedBox(height: 18),

                            // Monto esperado por cada recepción.
                            TextFormField(
                              controller: _amountController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Monto esperado por recepción',
                                prefixText: r'$ ',
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) {
                                final text = value?.trim() ?? '';
                                final normalized = text
                                    .replaceAll('.', '')
                                    .replaceAll(',', '.');

                                final amount = double.tryParse(normalized);

                                if (amount == null || amount <= 0) {
                                  return 'Ingrese un monto válido.';
                                }

                                return null;
                              },
                            ),

                            const SizedBox(height: 18),

                            // Periodicidad del ingreso.
                            DropdownButtonFormField<String>(
                              initialValue: _periodicity,
                              decoration: const InputDecoration(
                                labelText: 'Periodicidad',
                                border: OutlineInputBorder(),
                              ),
                              items: _periodicities.map((item) {
                                return DropdownMenuItem(
                                  value: item['value'],
                                  child: Text(item['label']!),
                                );
                              }).toList(),
                              onChanged: (value) {
                                if (value == null) return;

                                setState(() {
                                  _periodicity = value;

                                  // Conserva la fecha de primera recepción al cambiar periodicidad.
                                  _referenceDate ??= _startDate;

                                  // Limpia el segundo día cuando no se utiliza.
                                  if (_periodicity == 'QUINCENAL_CALENDARIO') {
                                    _paymentDay2 = _lastDayOfMonth(
                                      _referenceDate!.year,
                                      _referenceDate!.month,
                                    );
                                  } else {
                                    _paymentDay2 = null;
                                  }
                                });
                              },
                            ),

                            const SizedBox(height: 18),

                            // Fecha completa de la primera recepción para todas las periodicidades.
                            _buildDateSelector(
                              label: 'Fecha de primera recepción',
                              date: _referenceDate,
                              onPressed: _selectReferenceDate,
                            ),

                            const SizedBox(height: 18),

                            // Segundo día de pago para periodicidad quincenal calendario.
                            if (_usesSecondPaymentDay) ...[
                              _buildDaySelector(
                                label: 'Segundo día de pago',
                                selectedDay: _paymentDay2,
                                onChanged: (value) {
                                  setState(() {
                                    _paymentDay2 = value;
                                  });
                                },
                              ),
                              const SizedBox(height: 18),
                            ],

                            // Explica cómo se manejarán las fechas.
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade50,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Text(
                                'El monto configurado representa el valor '
                                'esperado de cada recepción. No se agregará '
                                'al saldo disponible hasta que registres '
                                'el dinero recibido.',
                                style: TextStyle(fontSize: 13),
                              ),
                            ),

                            const SizedBox(height: 24),

                            // Guarda la configuración.
                            SizedBox(
                              width: double.infinity,
                              height: 48,
                              child: ElevatedButton(
                                onPressed: _isSaving ? null : _saveConfig,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: primaryColor,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                child: _isSaving
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Text(
                                        widget.config == null
                                            ? 'Guardar configuración'
                                            : 'Guardar cambios',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                              ),
                            ),
                          ],
                        ),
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
}
