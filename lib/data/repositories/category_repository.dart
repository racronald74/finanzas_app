import '../database/database_helper.dart';
import '../models/category_model.dart';
import 'package:sqflite/sqflite.dart';

class CategoryRepository {
  // Comprueba si una categoría tiene registros asociados.
  // Recibe DatabaseExecutor para funcionar con Database y Transaction.
  Future<bool> _hasAssociatedRecords(
    DatabaseExecutor executor, {
    required int idCategoria,
    required int idUsuario,
    required String nombre,
    required String tipo,
  }) async {
    // Comprueba si existen registros en una tabla.
    Future<bool> tieneRegistros(
      String tabla,
      String condicion,
      List<Object?> argumentos,
    ) async {
      final resultado = await executor.rawQuery(
        'SELECT EXISTS(SELECT 1 FROM $tabla WHERE $condicion) AS existe',
        argumentos,
      );

      return resultado.first['existe'] == 1;
    }

    // Verifica los ingresos asociados.
    final tieneIngresos = await tieneRegistros(
      'ingreso',
      'id_categoria = ? AND id_usuario = ?',
      [idCategoria, idUsuario],
    );

    // Verifica los abonos relacionados con los ingresos.
    final tieneAbonos = await tieneRegistros(
      'ingreso_fijo_abono',
      '''
        id_ingreso_fijo IN (
          SELECT id_ingreso FROM ingreso
          WHERE id_categoria = ? AND id_usuario = ?
        )
        OR id_ingreso_adicional IN (
          SELECT id_ingreso FROM ingreso
          WHERE id_categoria = ? AND id_usuario = ?
        )
      ''',
      [idCategoria, idUsuario, idCategoria, idUsuario],
    );

    // Verifica los gastos.
    final tieneGastos = await tieneRegistros(
      'gasto',
      'id_categoria = ? AND id_usuario = ?',
      [idCategoria, idUsuario],
    );

    // Verifica las obligaciones por identificador o nombre.
    final tieneObligaciones = await tieneRegistros(
      'obligacion',
      '(id_categoria = ? OR categoria = ?) AND id_usuario = ?',
      [idCategoria, nombre, idUsuario],
    );

    // Verifica los presupuestos.
    final tienePresupuestos = await tieneRegistros(
      'presupuesto',
      'id_categoria = ? AND id_usuario = ?',
      [idCategoria, idUsuario],
    );

    // Las metas utilizan el nombre de la categoría.
    final tieneMetas = tipo == 'META'
        ? await tieneRegistros('meta', 'categoria = ? AND id_usuario = ?', [
            nombre,
            idUsuario,
          ])
        : false;

    return tieneIngresos ||
        tieneAbonos ||
        tieneGastos ||
        tieneObligaciones ||
        tienePresupuestos ||
        tieneMetas;
  }

  // Consulta si una categoría personalizada está en uso.
  Future<bool> isCategoryInUse({
    required int idCategoria,
    required int idUsuario,
  }) async {
    final db = await DatabaseHelper.instance.database;

    // Busca únicamente categorías personalizadas del usuario.
    final categorias = await db.query(
      'categoria',
      columns: ['nombre', 'tipo'],
      where: '''
        id_categoria = ?
        AND es_sistema = 0
        AND id_usuario = ?
      ''',
      whereArgs: [idCategoria, idUsuario],
      limit: 1,
    );

    if (categorias.isEmpty) {
      return false;
    }

    return _hasAssociatedRecords(
      db,
      idCategoria: idCategoria,
      idUsuario: idUsuario,
      nombre: categorias.first['nombre'] as String,
      tipo: categorias.first['tipo'] as String,
    );
  }

  /// Inserta una categoría.
  ///
  /// El modelo proporciona el icono predeterminado cuando no se especifica.
  Future<int> insertCategory(CategoryModel category) async {
    final db = await DatabaseHelper.instance.database;

    return await db.insert('categoria', category.toMap());
  }

  // Actualiza el nombre de una categoría personalizada.
  // No permite modificar categorías que tengan registros asociados.
  Future<int> updateCategory({
    required int idCategoria,
    required String nombre,
    required int idUsuario,
  }) async {
    return await DatabaseHelper.instance.transaction((txn) async {
      // Busca la categoría y verifica que pertenezca al usuario.
      final categorias = await txn.query(
        'categoria',
        columns: ['nombre', 'tipo'],
        where: '''
          id_categoria = ?
          AND es_sistema = 0
          AND id_usuario = ?
        ''',
        whereArgs: [idCategoria, idUsuario],
        limit: 1,
      );

      // No permite modificar categorías del sistema ni de otro usuario.
      if (categorias.isEmpty) {
        return 0;
      }

      final nombreActual = categorias.first['nombre'] as String;
      final tipo = categorias.first['tipo'] as String;

      // Comprueba si la categoría tiene registros asociados.
      final tieneRegistros = await _hasAssociatedRecords(
        txn,
        idCategoria: idCategoria,
        idUsuario: idUsuario,
        nombre: nombreActual,
        tipo: tipo,
      );

      // Impide modificar categorías que estén en uso.
      if (tieneRegistros) {
        throw StateError(
          'No se puede editar esta categoría porque tiene '
          'registros asociados.',
        );
      }

      // Actualiza únicamente el nombre de la categoría personalizada.
      return await txn.update(
        'categoria',
        {'nombre': nombre},
        where: '''
          id_categoria = ?
          AND es_sistema = 0
          AND id_usuario = ?
        ''',
        whereArgs: [idCategoria, idUsuario],
      );
    });
  }

  // Elimina una categoría personalizada si no tiene registros asociados.
  Future<int> deleteCategory({
    required int idCategoria,
    required int idUsuario,
  }) async {
    return await DatabaseHelper.instance.transaction((txn) async {
      // Busca la categoría y verifica que pertenezca al usuario.
      final categorias = await txn.query(
        'categoria',
        columns: ['nombre', 'tipo'],
        where: '''
          id_categoria = ?
          AND es_sistema = 0
          AND id_usuario = ?
        ''',
        whereArgs: [idCategoria, idUsuario],
        limit: 1,
      );

      // No permite eliminar categorías del sistema ni de otro usuario.
      if (categorias.isEmpty) {
        return 0;
      }

      final nombre = categorias.first['nombre'] as String;
      final tipo = categorias.first['tipo'] as String;

      // Comprueba si la categoría tiene registros asociados.
      final tieneRegistros = await _hasAssociatedRecords(
        txn,
        idCategoria: idCategoria,
        idUsuario: idUsuario,
        nombre: nombre,
        tipo: tipo,
      );

      // Impide eliminar categorías que estén en uso.
      if (tieneRegistros) {
        throw StateError(
          'No se puede eliminar esta categoría porque tiene '
          'registros asociados.',
        );
      }

      // Elimina únicamente la categoría personalizada del usuario.
      return await txn.delete(
        'categoria',
        where: '''
          id_categoria = ?
          AND es_sistema = 0
          AND id_usuario = ?
        ''',
        whereArgs: [idCategoria, idUsuario],
      );
    });
  }

  /// Obtiene todas las categorías.
  Future<List<CategoryModel>> getCategories() async {
    final db = await DatabaseHelper.instance.database;

    final result = await db.query('categoria');

    return result.map((e) => CategoryModel.fromMap(e)).toList();
  }

  /// Obtiene las categorías correspondientes a un tipo.
  Future<List<CategoryModel>> getCategoriesByType(String tipo) async {
    final db = await DatabaseHelper.instance.database;

    final result = await db.query(
      'categoria',
      where: 'tipo = ?',
      whereArgs: [tipo],
    );

    return result.map((e) => CategoryModel.fromMap(e)).toList();
  }
}
