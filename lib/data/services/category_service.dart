import '../models/category_model.dart';
import '../repositories/category_repository.dart';

// Servicio de categorías para manejar las operaciones relacionadas con la base de datos.
class CategoryService {
  final CategoryRepository _repository = CategoryRepository();

  Future<int> createCategory(CategoryModel category) async {
    return await _repository.insertCategory(category);
  }

  // Solicita al repositorio actualizar una categoría personalizada.
  Future<int> updateCategory({
    required int idCategoria,
    required String nombre,
    required int idUsuario,
  }) async {
    return await _repository.updateCategory(
      idCategoria: idCategoria,
      nombre: nombre,
      idUsuario: idUsuario,
    );
  }

  // Solicita al repositorio eliminar una categoría personalizada.
  // Puede lanzar StateError si existen registros asociados.
  Future<int> deleteCategory({
    required int idCategoria,
    required int idUsuario,
  }) async {
    return await _repository.deleteCategory(
      idCategoria: idCategoria,
      idUsuario: idUsuario,
    );
  }

  // Consulta si una categoría tiene registros asociados.
  Future<bool> isCategoryInUse({
    required int idCategoria,
    required int idUsuario,
  }) async {
    return await _repository.isCategoryInUse(
      idCategoria: idCategoria,
      idUsuario: idUsuario,
    );
  }

  Future<List<CategoryModel>> getCategories() async {
    return await _repository.getCategories();
  }

  Future<List<CategoryModel>> getCategoriesByType(String tipo) async {
    return await _repository.getCategoriesByType(tipo);
  }
}
