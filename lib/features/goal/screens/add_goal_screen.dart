import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/models/goal_model.dart';
import '../../../providers/local_profile_provider.dart';
import '../../../providers/goal_provider.dart';

import '../../../shared/themes/app_colors.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/custom_text_field.dart';
import '../../../shared/widgets/custom_button.dart';

import '../../../data/models/category_model.dart';
import '../../../data/services/category_service.dart';
import '../../../shared/constants/category_icons.dart';
import '../../../shared/widgets/category_management_sheet.dart';

/// Pantalla para registrar una nueva meta de ahorro.
class AddGoalScreen extends StatefulWidget {
  const AddGoalScreen({super.key});

  @override
  State<AddGoalScreen> createState() => _AddGoalScreenState();
}

class _AddGoalScreenState extends State<AddGoalScreen> {
  /// Controlador del nombre de la meta.
  final TextEditingController _nameController = TextEditingController();

  /// Controlador del monto objetivo.
  final TextEditingController _targetAmountController = TextEditingController();

  /// Controlador de la fecha límite.
  final TextEditingController _deadlineController = TextEditingController();

  /// Controlador del aporte inicial.
  final TextEditingController _initialAmountController =
      TextEditingController();

  /// Categoría seleccionada.
  String _selectedCategory = 'Viajes';

  // Servicio encargado de consultar las categorías.
  final CategoryService _categoryService = CategoryService();

  // Categorías almacenadas en SQLite.
  List<CategoryModel> _categories = [];

  // Indica si se están cargando las categorías.
  bool _isLoadingCategories = true;

  /// Prioridad seleccionada.
  String _selectedPriority = 'Media';

  /// Indica si los recordatorios están activados.
  bool _reminderEnabled = false;

  // Carga las categorías de tipo META desde SQLite.
  Future<void> _loadCategories() async {
    try {
      final categories = await _categoryService.getCategoriesByType('META');

      if (!mounted) return;

      setState(() {
        _categories = categories;

        // Selecciona la primera categoría si Viajes no existe.
        if (!_categories.any(
          (category) => category.nombre == _selectedCategory,
        )) {
          _selectedCategory = _categories.isNotEmpty
              ? _categories.first.nombre
              : '';
        }

        _isLoadingCategories = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _isLoadingCategories = false);
      _showError('No fue posible cargar las categorías.');
    }
  }

  // Abre el administrador de categorías y recarga la lista al cerrarlo.
  Future<void> _openCategoryManagement() async {
    final usuario = context.read<LocalProfileProvider>().currentUser;

    if (usuario?.idUsuario == null) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) =>
          CategoryManagementSheet(tipo: 'META', idUsuario: usuario!.idUsuario!),
    );

    if (!mounted) return;

    await _loadCategories();
  }

  /// Abre el selector de fecha.
  Future<void> _selectDeadline() async {
    final DateTime? selectedDate = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
    );

    if (selectedDate == null) return;

    _deadlineController.text =
        '${selectedDate.day.toString().padLeft(2, '0')}/'
        '${selectedDate.month.toString().padLeft(2, '0')}/'
        '${selectedDate.year}';
  }

  /// Convierte la fecha del formulario, que está en formato
  /// dd/MM/yyyy, en un objeto DateTime.
  DateTime? _parseDeadline() {
    final String dateText = _deadlineController.text.trim();

    if (dateText.isEmpty) {
      return null;
    }

    final List<String> parts = dateText.split('/');

    // Verifica que la fecha tenga día, mes y año.
    if (parts.length != 3) {
      return null;
    }

    final int? day = int.tryParse(parts[0]);
    final int? month = int.tryParse(parts[1]);
    final int? year = int.tryParse(parts[2]);

    if (day == null || month == null || year == null) {
      return null;
    }

    return DateTime(year, month, day);
  }

  /// Construye la meta utilizando los datos ingresados
  /// en el formulario.
  GoalModel? _buildGoal() {
    // Obtiene el perfil local de la aplicación.
    final localProfileProvider = context.read<LocalProfileProvider>();
    final usuario = localProfileProvider.currentUser;

    // Verifica que exista un perfil local con identificador.
    if (usuario == null || usuario.idUsuario == null) {
      _showError('No se encontró el perfil local.');
      return null;
    }

    // Convierte el monto objetivo a número.
    final double? targetAmount = double.tryParse(
      _targetAmountController.text.trim(),
    );

    if (targetAmount == null) {
      _showError('El monto objetivo no es válido.');
      return null;
    }

    // Convierte el aporte inicial.
    // Si está vacío, se considera cero.
    final String initialAmountText = _initialAmountController.text.trim();

    final double initialAmount = initialAmountText.isEmpty
        ? 0
        : double.tryParse(initialAmountText) ?? 0;

    // Convierte la fecha del formulario a DateTime.
    final DateTime? deadline = _parseDeadline();

    if (deadline == null) {
      _showError('La fecha límite no es válida.');
      return null;
    }

    // Crea el modelo de la meta.
    return GoalModel(
      name: _nameController.text.trim(),
      category: _selectedCategory,
      targetAmount: targetAmount,
      savedAmount: initialAmount,
      deadline: deadline,
      status: initialAmount >= targetAmount ? 'Completada' : 'Activa',
      priority: _selectedPriority,
      reminderEnabled: _reminderEnabled,
      userId: usuario.idUsuario!,
      completedAt: initialAmount >= targetAmount ? DateTime.now() : null,
      createdAt: DateTime.now(),
    );
  }

  /// Guarda la meta utilizando el GoalProvider.
  ///
  /// Valida el formulario, construye el modelo y solicita
  /// al Provider que registre la meta en SQLite.
  Future<void> _saveGoal() async {
    // Valida los datos antes de intentar guardar.
    if (!_validateForm()) {
      return;
    }

    // Construye el modelo a partir de los datos del formulario.
    final GoalModel? goal = _buildGoal();

    if (goal == null) {
      return;
    }

    // Obtiene el Provider encargado de administrar las metas.
    final goalProvider = context.read<GoalProvider>();

    // Solicita la creación de la meta.
    final bool success = await goalProvider.createGoal(goal);

    // Verifica que la pantalla siga montada después de la operación
    // asíncrona antes de utilizar el BuildContext.
    if (!mounted) return;

    if (success) {
      // Informa al usuario que la meta fue creada correctamente.
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Meta creada correctamente.')),
      );

      // Regresa a la pantalla anterior.
      Navigator.pop(context);
    } else {
      // Muestra el error proporcionado por el Provider.
      _showError(goalProvider.errorMessage ?? 'No se pudo crear la meta.');
    }
  }

  @override
  void initState() {
    super.initState();

    final DateTime today = DateTime.now();

    _deadlineController.text =
        '${today.day.toString().padLeft(2, '0')}/'
        '${today.month.toString().padLeft(2, '0')}/'
        '${today.year}';

    // Carga las categorías disponibles.
    _loadCategories();
  }

  /// Valida los datos ingresados en el formulario.
  ///
  /// Retorna true cuando todos los datos son válidos.
  /// En caso contrario, muestra un mensaje y retorna false.
  bool _validateForm() {
    // El nombre de la meta es obligatorio.
    if (_nameController.text.trim().isEmpty) {
      _showError('El nombre de la meta es obligatorio.');
      return false;
    }

    // Convierte el monto objetivo a número.
    final double? targetAmount = double.tryParse(
      _targetAmountController.text.trim(),
    );

    // El monto objetivo debe ser un número válido y mayor que cero.
    if (targetAmount == null || targetAmount <= 0) {
      _showError('El monto objetivo debe ser mayor que cero.');
      return false;
    }

    // El aporte inicial es opcional.
    // Si se ingresa, debe ser mayor que cero.
    final String initialAmountText = _initialAmountController.text.trim();

    if (initialAmountText.isNotEmpty) {
      final double? initialAmount = double.tryParse(initialAmountText);

      if (initialAmount == null || initialAmount <= 0) {
        _showError('El aporte inicial debe ser mayor que cero.');
        return false;
      }

      // El aporte inicial no debe superar el monto objetivo.
      if (initialAmount > targetAmount) {
        _showError('El aporte inicial no puede superar el monto objetivo.');
        return false;
      }
    }

    // La fecha límite debe estar seleccionada.
    if (_deadlineController.text.trim().isEmpty) {
      _showError('La fecha límite es obligatoria.');
      return false;
    }

    return true;
  }

  /// Muestra un mensaje de error al usuario.
  void _showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            /// Encabezado de la pantalla.
            const AppHeader(title: 'Crear meta', showBackButton: true),

            /// Contenido.
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    /// Nombre de la meta.
                    const Text(
                      'Nombre de la meta',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    const SizedBox(height: 8),

                    CustomTextField(
                      controller: _nameController,
                      label: 'Nombre de la meta',
                      hintText: 'Ej. Viaje a Cartagena',
                      prefixIcon: const Icon(Icons.flag_outlined),
                    ),

                    const SizedBox(height: 24),

                    // Categorías de la meta.
                    const Text(
                      'Categoría',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    const SizedBox(height: 8),

                    if (_isLoadingCategories)
                      const Center(child: CircularProgressIndicator())
                    else if (_categories.isEmpty)
                      const Text(
                        'No hay categorías disponibles para seleccionar.',
                      )
                    else
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: _categories.map((category) {
                          return _CategoryChip(
                            icon: CategoryIcons.getIcon(category.icono),
                            label: category.nombre,
                            selected: _selectedCategory == category.nombre,
                            onTap: () {
                              setState(() {
                                _selectedCategory = category.nombre;
                              });
                            },
                          );
                        }).toList(),
                      ),

                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _openCategoryManagement,
                        icon: const Icon(Icons.settings_outlined),
                        label: const Text('Administrar categorías'),
                      ),
                    ),

                    const SizedBox(height: 24),

                    /// Prioridad.
                    const Text(
                      'Prioridad',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    const SizedBox(height: 8),

                    Wrap(
                      spacing: 10,
                      children: [
                        _PriorityChip(
                          label: 'Baja',
                          selected: _selectedPriority == 'Baja',
                          onTap: () {
                            setState(() {
                              _selectedPriority = 'Baja';
                            });
                          },
                        ),
                        _PriorityChip(
                          label: 'Media',
                          selected: _selectedPriority == 'Media',
                          onTap: () {
                            setState(() {
                              _selectedPriority = 'Media';
                            });
                          },
                        ),
                        _PriorityChip(
                          label: 'Alta',
                          selected: _selectedPriority == 'Alta',
                          onTap: () {
                            setState(() {
                              _selectedPriority = 'Alta';
                            });
                          },
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    /// Monto objetivo.
                    CustomTextField(
                      controller: _targetAmountController,
                      label: 'Monto objetivo',
                      hintText: 'Ej. \$2.000.000',
                      keyboardType: TextInputType.number,
                      prefixIcon: const Icon(Icons.attach_money),
                    ),

                    const SizedBox(height: 24),

                    /// Fecha límite.
                    CustomTextField(
                      controller: _deadlineController,
                      label: 'Fecha límite',
                      hintText: 'Selecciona una fecha',
                      readOnly: true,
                      onTap: _selectDeadline,
                      prefixIcon: const Icon(Icons.calendar_today_outlined),
                      suffixIcon: const Icon(Icons.arrow_drop_down),
                    ),

                    const SizedBox(height: 24),

                    /// Aporte inicial.
                    CustomTextField(
                      controller: _initialAmountController,
                      label: 'Aporte inicial (opcional)',
                      hintText: 'Ej. \$300.000',
                      keyboardType: TextInputType.number,
                      prefixIcon: const Icon(Icons.savings_outlined),
                    ),

                    const SizedBox(height: 24),

                    /// Recordatorio.
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Recordatorio',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Switch(
                          value: _reminderEnabled,
                          onChanged: (value) {
                            setState(() {
                              _reminderEnabled = value;
                            });
                          },
                        ),
                      ],
                    ),

                    const SizedBox(height: 32),

                    /// Botón para crear la meta.
                    CustomButton(
                      text: 'Crear meta',
                      icon: Icons.flag,
                      onPressed: _saveGoal,
                    ),

                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _targetAmountController.dispose();
    _deadlineController.dispose();
    _initialAmountController.dispose();
    super.dispose();
  }
}

/// Chip utilizado para representar una categoría de meta.
class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      avatar: Icon(icon, size: 18, color: selected ? Colors.white : null),
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

/// Chip utilizado para seleccionar la prioridad de la meta.
class _PriorityChip extends StatelessWidget {
  const _PriorityChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}
