import 'package:flutter/material.dart';

import '../../data/models/category_model.dart';
import '../../data/services/category_service.dart';
import '../constants/category_icons.dart';

// Componente reutilizable para administrar categorías de cada módulo.
class CategoryManagementSheet extends StatefulWidget {
  final String tipo;
  final int idUsuario;

  const CategoryManagementSheet({
    super.key,
    required this.tipo,
    required this.idUsuario,
  });

  @override
  State<CategoryManagementSheet> createState() =>
      _CategoryManagementSheetState();
}

class _CategoryManagementSheetState extends State<CategoryManagementSheet> {
  final CategoryService _categoryService = CategoryService();

  List<CategoryModel> _categories = [];
  bool _isLoading = true;

  // Almacena si cada categoría personalizada tiene registros asociados.
  Map<int, bool> _categoryUsage = {};

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  // Consulta las categorías y verifica cuáles tienen registros asociados.
  Future<void> _loadCategories() async {
    try {
      final categories = await _categoryService.getCategoriesByType(
        widget.tipo,
      );

      // Consulta el estado de uso de cada categoría personalizada.
      final usageEntries = await Future.wait(
        categories.where((category) => category.esSistema == 0).map((
          category,
        ) async {
          final idCategoria = category.idCategoria!;

          final isInUse = await _categoryService.isCategoryInUse(
            idCategoria: idCategoria,
            idUsuario: widget.idUsuario,
          );

          return MapEntry(idCategoria, isInUse);
        }),
      );

      if (!mounted) return;

      setState(() {
        _categories = categories;
        _categoryUsage = Map.fromEntries(usageEntries);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _isLoading = false);
      _showMessage('No fue posible cargar las categorías.');
    }
  }

  // Abre el formulario para crear o editar una categoría.
  Future<void> _showCategoryDialog({CategoryModel? category}) async {
    final isEditing = category != null;

    // El controlador se crea dentro del diálogo y se libera
    // cuando el propio widget del diálogo termina su ciclo de vida.
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return _CategoryNameDialog(
          initialName: category?.nombre ?? '',
          isEditing: isEditing,
        );
      },
    );

    if (name == null || name.trim().isEmpty || !mounted) return;

    try {
      if (isEditing) {
        // Actualiza únicamente la categoría personalizada.
        await _categoryService.updateCategory(
          idCategoria: category.idCategoria!,
          nombre: name.trim(),
          idUsuario: widget.idUsuario,
        );
      } else {
        // Registra una nueva categoría personalizada.
        await _categoryService.createCategory(
          CategoryModel(
            nombre: name.trim(),
            tipo: widget.tipo,
            esSistema: 0,
            idUsuario: widget.idUsuario,
          ),
        );
      }

      await _loadCategories();

      if (!mounted) return;

      _showMessage(isEditing ? 'Categoría actualizada.' : 'Categoría creada.');
    } catch (e) {
      if (!mounted) return;
      _showMessage('No fue posible guardar la categoría: $e');
    }
  }

  // Solicita confirmación antes de eliminar una categoría.
  Future<void> _confirmDelete(CategoryModel category) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Eliminar categoría'),
          content: Text('¿Deseas eliminar la categoría "${category.nombre}"?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Eliminar'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    try {
      // El repositorio verifica que no existan registros asociados.
      await _categoryService.deleteCategory(
        idCategoria: category.idCategoria!,
        idUsuario: widget.idUsuario,
      );

      await _loadCategories();

      if (!mounted) return;

      _showMessage('Categoría eliminada.');
    } on StateError catch (e) {
      // Informa cuando la categoría tiene registros asociados.
      if (!mounted) return;
      _showMessage(e.message.toString());
    } catch (e) {
      if (!mounted) return;
      _showMessage('No fue posible eliminar la categoría.');
    }
  }

  // Muestra mensajes de resultado al usuario.
  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Material(
        // Establece un fondo opaco para evitar transparencias.
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.65,
            child: Column(
              children: [
                // Encabezado del administrador.
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Administrar categorías',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => _showCategoryDialog(),
                        icon: const Icon(Icons.add_circle_outline),
                        tooltip: 'Agregar categoría',
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                        tooltip: 'Cerrar',
                      ),
                    ],
                  ),
                ),

                const Divider(height: 1),

                // Lista de categorías disponibles.
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : _categories.isEmpty
                      ? const Center(
                          child: Text('No hay categorías disponibles.'),
                        )
                      : ListView.builder(
                          itemCount: _categories.length,
                          itemBuilder: (context, index) {
                            final category = _categories[index];

                            // Las categorías del sistema son de solo lectura.
                            final isSystem = category.esSistema == 1;

                            // Identifica si la categoría tiene registros asociados.
                            final isInUse =
                                _categoryUsage[category.idCategoria] ?? false;

                            return ListTile(
                              // Muestra el icono almacenado en SQLite.
                              leading: Icon(
                                CategoryIcons.getIcon(category.icono),
                                color: Theme.of(context).primaryColor,
                                size: 24,
                              ),
                              title: Text(category.nombre),
                              subtitle: Text(
                                isSystem
                                    ? 'Categoría del sistema'
                                    : isInUse
                                    ? 'En uso: no se puede editar'
                                    : 'Categoría personalizada',
                              ),
                              trailing: isSystem
                                  ? const Icon(Icons.lock_outline)
                                  : Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          // Deshabilita la edición cuando existen registros asociados.
                                          onPressed: isInUse
                                              ? null
                                              : () => _showCategoryDialog(
                                                  category: category,
                                                ),
                                          icon: const Icon(Icons.edit_outlined),
                                          tooltip: isInUse
                                              ? 'Categoría en uso'
                                              : 'Editar',
                                        ),
                                        IconButton(
                                          onPressed: () =>
                                              _confirmDelete(category),
                                          icon: const Icon(
                                            Icons.delete_outline,
                                            color: Colors.red,
                                          ),
                                          tooltip: 'Eliminar',
                                        ),
                                      ],
                                    ),
                            );
                          },
                        ),
                ),

                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'Las categorías del sistema no se pueden modificar ni eliminar.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Diálogo independiente para crear o editar el nombre de una categoría.
class _CategoryNameDialog extends StatefulWidget {
  final String initialName;
  final bool isEditing;

  const _CategoryNameDialog({
    required this.initialName,
    required this.isEditing,
  });

  @override
  State<_CategoryNameDialog> createState() => _CategoryNameDialogState();
}

class _CategoryNameDialogState extends State<_CategoryNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();

    // Inicializa el controlador con el nombre existente o vacío.
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    // Libera el controlador cuando se destruye el diálogo.
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.isEditing ? 'Editar categoría' : 'Nueva categoría'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 40,
        decoration: const InputDecoration(
          labelText: 'Nombre de la categoría',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: () {
            final value = _controller.text.trim();

            if (value.isEmpty) return;

            Navigator.pop(context, value);
          },
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
