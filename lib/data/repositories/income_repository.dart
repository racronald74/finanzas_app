import '../database/database_helper.dart';
import '../models/income_model.dart';

// Repositorio para manejar operaciones relacionadas con ingresos
class IncomeRepository {
  /// Inserta un ingreso
  Future<int> insertIncome(IncomeModel income) async {
    final db = await DatabaseHelper.instance.database;

    return await db.insert('ingreso', income.toMap());
  }

  Future<int> updateIncome(IncomeModel income) async {
    final db = await DatabaseHelper.instance.database;

    return db.update(
      'ingreso',
      income.toMap(),
      where: 'id_ingreso = ? AND id_usuario = ?',
      whereArgs: [income.idIngreso, income.idUsuario],
    );
  }

  Future<int> deleteIncome({
    required int idIngreso,
    required int idUsuario,
  }) async {
    final db = await DatabaseHelper.instance.database;

    return db.delete(
      'ingreso',
      where: 'id_ingreso = ? AND id_usuario = ?',
      whereArgs: [idIngreso, idUsuario],
    );
  }

  /// Obtener ingresos de un usuario
  Future<List<IncomeModel>> getIncomesByUser(int idUsuario) async {
    final db = await DatabaseHelper.instance.database;

    final result = await db.query(
      'ingreso',

      where: 'id_usuario = ?',

      whereArgs: [idUsuario],

      orderBy: 'fecha DESC',
    );

    return result.map((e) => IncomeModel.fromMap(e)).toList();
  }

  /// Obtener ingreso fijo mensual
  Future<IncomeModel?> getFixedIncome(int idUsuario) async {
    final db = await DatabaseHelper.instance.database;

    final result = await db.query(
      'ingreso',

      where: 'id_usuario = ? AND tipo = ?',

      whereArgs: [idUsuario, 'FIJO'],

      limit: 1,
    );

    if (result.isEmpty) {
      return null;
    }

    return IncomeModel.fromMap(result.first);
  }

  /// Obtener ingresos adicionales
  Future<List<IncomeModel>> getAdditionalIncomes(int idUsuario) async {
    final db = await DatabaseHelper.instance.database;

    final result = await db.query(
      'ingreso',

      where: 'id_usuario = ? AND tipo = ?',

      whereArgs: [idUsuario, 'ADICIONAL'],

      orderBy: 'fecha DESC',
    );

    return result.map((e) => IncomeModel.fromMap(e)).toList();
  }

  /// Obtiene los ingresos registrados dentro de un período.
  ///
  /// El período se define mediante una fecha de inicio
  /// incluida y una fecha de fin no incluida.
  Future<List<IncomeModel>> getIncomesByPeriod(
    int idUsuario,
    String fechaInicio,
    String fechaFin,
  ) async {
    final db = await DatabaseHelper.instance.database;

    final result = await db.query(
      'ingreso',
      where: 'id_usuario = ? AND fecha >= ? AND fecha < ?',
      whereArgs: [idUsuario, fechaInicio, fechaFin],
      orderBy: 'fecha DESC',
    );

    return result.map((e) => IncomeModel.fromMap(e)).toList();
  }

  /// Obtiene el total de ingresos fijos confirmados dentro de un período.
  ///
  /// Solo suma movimientos FIJO registrados en la tabla ingreso.
  /// La fecha de inicio se incluye y la fecha de fin no se incluye.
  Future<double> getFixedIncomeTotalByPeriod(
    int idUsuario,
    String fechaInicio,
    String fechaFin,
  ) async {
    final db = await DatabaseHelper.instance.database;

    // Consulta la suma de los ingresos fijos del período.
    final result = await db.rawQuery(
      '''
      SELECT COALESCE(SUM(monto), 0) AS total
      FROM ingreso
      WHERE id_usuario = ?
        AND tipo = ?
        AND fecha >= ?
        AND fecha < ?
      ''',
      [idUsuario, 'FIJO', fechaInicio, fechaFin],
    );

    // Devuelve cero cuando todavía no existen ingresos fijos.
    return (result.first['total'] as num).toDouble();
  }

  /// Obtiene el total de ingresos anteriores a una fecha.
  ///
  /// Solo contabiliza ingresos FIJO y ADICIONAL.
  /// La fecha límite no se incluye en el cálculo.
  Future<double> getIncomeTotalBeforeDate(
    int idUsuario,
    String fechaLimite,
  ) async {
    final db = await DatabaseHelper.instance.database;

    // Calcula directamente el total de ingresos en SQLite.
    final result = await db.rawQuery(
      '''
    SELECT COALESCE(SUM(monto), 0) AS total
    FROM ingreso
    WHERE id_usuario = ?
      AND tipo IN (?, ?)
      AND fecha < ?
    ''',
      [idUsuario, 'FIJO', 'ADICIONAL', fechaLimite],
    );

    return (result.first['total'] as num).toDouble();
  }
}
