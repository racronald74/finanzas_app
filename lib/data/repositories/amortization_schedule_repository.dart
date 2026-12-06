import 'package:sqflite/sqflite.dart';

import '../database/database_helper.dart';
import '../models/amortization_installment_model.dart';

/// Encapsula el acceso SQLite del calendario de amortización.
class AmortizationScheduleRepository {
  final DatabaseHelper _databaseHelper = DatabaseHelper.instance;

  /// Inserta las cuotas de un calendario dentro de una misma transacción.
  Future<void> insertInstallments(
    List<AmortizationInstallmentModel> installments, {
    required DatabaseExecutor executor,
  }) async {
    final batch = executor.batch();
    for (final installment in installments) {
      batch.insert('cuota_amortizacion', installment.toMap());
    }
    await batch.commit(noResult: true);
  }

  /// Devuelve las cuotas en el orden en que vencen.
  Future<List<AmortizationInstallmentModel>> getByDebt(int idDeuda) async {
    final db = await _databaseHelper.database;
    final result = await db.query(
      'cuota_amortizacion',
      where: 'id_deuda = ?',
      whereArgs: [idDeuda],
      orderBy: 'numero_cuota ASC',
    );
    return result.map(AmortizationInstallmentModel.fromMap).toList();
  }

  /// Devuelve las cuotas aún no pagadas en orden de vencimiento.
  Future<List<AmortizationInstallmentModel>> getOutstandingByDebt(
    int idDeuda, {
    required DatabaseExecutor executor,
  }) async {
    final result = await executor.query(
      'cuota_amortizacion',
      where: "id_deuda = ? AND estado != 'PAGADA'",
      whereArgs: [idDeuda],
      orderBy: 'numero_cuota ASC',
    );
    return result.map(AmortizationInstallmentModel.fromMap).toList();
  }

  /// Devuelve las cuotas no pagadas de todas las deudas activas de un usuario.
  ///
  /// Se incluyen cuotas pendientes y parciales. Las cuotas pagadas y las
  /// deudas completamente pagadas se excluyen de la consulta.
  Future<List<AmortizationInstallmentModel>> getOutstandingByUser(
    int idUsuario,
  ) async {
    final db = await _databaseHelper.database;

    // Consulta las cuotas relacionadas con las deudas del usuario.
    final result = await db.rawQuery(
      '''
      SELECT cuota.*
      FROM cuota_amortizacion AS cuota
      INNER JOIN deuda AS deuda
        ON cuota.id_deuda = deuda.id_deuda
      WHERE deuda.id_usuario = ?
        AND cuota.estado != 'PAGADA'
        AND deuda.estado != 'Pagada'
      ORDER BY cuota.fecha_vencimiento ASC,
              cuota.numero_cuota ASC
      ''',
      [idUsuario],
    );

    // Convierte los registros obtenidos en modelos de cuotas.
    return result.map(AmortizationInstallmentModel.fromMap).toList();
  }

  /// Actualiza los importes aplicados y el estado de una cuota.
  Future<void> updateInstallment(
    AmortizationInstallmentModel installment, {
    required DatabaseExecutor executor,
  }) async {
    await executor.update(
      'cuota_amortizacion',
      installment.toMap(),
      where: 'id_cuota_amortizacion = ?',
      whereArgs: [installment.idCuotaAmortizacion],
    );
  }

  /// Elimina solo las cuotas aún no pagadas antes de recalcularlas.
  Future<void> deleteOutstandingByDebt(
    int idDeuda, {
    required DatabaseExecutor executor,
  }) async {
    await executor.delete(
      'cuota_amortizacion',
      where: "id_deuda = ? AND estado != 'PAGADA'",
      whereArgs: [idDeuda],
    );
  }
}
