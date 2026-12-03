import '../database/database_helper.dart';
import '../models/fixed_income_config_model.dart';
import '../models/fixed_income_receipt_model.dart';
import '../models/fixed_income_payment_model.dart';
import '../models/income_model.dart';
// Permite utilizar las estrategias de resolución de conflictos de SQLite.
import 'package:sqflite/sqflite.dart';

/// Repositorio encargado de administrar los ingresos fijos en SQLite.
class FixedIncomeRepository {
  /// Obtiene la configuración activa de un usuario.
  Future<FixedIncomeConfigModel?> getActiveConfig(int idUsuario) async {
    final db = await DatabaseHelper.instance.database;

    final result = await db.query(
      'ingreso_fijo_configuracion',
      where: 'id_usuario = ? AND estado = ?',
      whereArgs: [idUsuario, 'ACTIVA'],
      limit: 1,
    );

    if (result.isEmpty) return null;

    return FixedIncomeConfigModel.fromMap(result.first);
  }

  /// Obtiene todas las configuraciones históricas de un usuario.
  Future<List<FixedIncomeConfigModel>> getConfigsByUser(int idUsuario) async {
    final db = await DatabaseHelper.instance.database;

    final result = await db.query(
      'ingreso_fijo_configuracion',
      where: 'id_usuario = ?',
      whereArgs: [idUsuario],
      orderBy: 'fecha_inicio DESC',
    );

    return result.map(FixedIncomeConfigModel.fromMap).toList();
  }

  /// Registra una nueva configuración de ingreso fijo.
  Future<int> insertConfig(FixedIncomeConfigModel config) async {
    final db = await DatabaseHelper.instance.database;

    return db.insert('ingreso_fijo_configuracion', _configToMap(config));
  }

  /// Actualiza los datos modificables de una configuración existente.
  Future<int> updateConfig(FixedIncomeConfigModel config) async {
    final db = await DatabaseHelper.instance.database;

    // Verifica que la configuración tenga identificador.
    if (config.idConfiguracion == null) {
      throw ArgumentError('La configuración no tiene identificador.');
    }

    // Actualiza únicamente los campos permitidos.
    return db.update(
      'ingreso_fijo_configuracion',
      {
        'monto': config.monto,
        'periodicidad': config.periodicidad,
        'fecha_inicio': config.fechaInicio,
        'fecha_referencia': config.fechaReferencia,
        'dia_pago_1': config.diaPago1,
        'dia_pago_2': config.diaPago2,
      },
      where: 'id_configuracion = ? AND id_usuario = ?',
      whereArgs: [config.idConfiguracion, config.idUsuario],
    );
  }

  /// Convierte la configuración a un mapa para almacenarla en SQLite.
  Map<String, dynamic> _configToMap(FixedIncomeConfigModel config) {
    final map = {
      'id_usuario': config.idUsuario,
      'monto': config.monto,
      'periodicidad': config.periodicidad,
      'fecha_inicio': config.fechaInicio,
      'fecha_fin': config.fechaFin,
      'fecha_referencia': config.fechaReferencia,
      'dia_pago_1': config.diaPago1,
      'dia_pago_2': config.diaPago2,
      'estado': config.estado,
    };

    // Si no se proporciona fecha de registro, SQLite utiliza CURRENT_TIMESTAMP.
    if (config.fechaRegistro != null) {
      map['fecha_registro'] = config.fechaRegistro;
    }

    return map;
  }

  /// Desactiva una configuración sin eliminar su historial.
  Future<int> deactivateConfig({
    required int idConfiguracion,
    required int idUsuario,
    required String fechaFin,
  }) async {
    final db = await DatabaseHelper.instance.database;

    return db.update(
      'ingreso_fijo_configuracion',
      {'estado': 'INACTIVA', 'fecha_fin': fechaFin},
      where: 'id_configuracion = ? AND id_usuario = ?',
      whereArgs: [idConfiguracion, idUsuario],
    );
  }

  /// Obtiene las recepciones asociadas a una configuración.
  Future<List<FixedIncomeReceiptModel>> getReceiptsByConfig(
    int idConfiguracion,
  ) async {
    final db = await DatabaseHelper.instance.database;

    final result = await db.query(
      'ingreso_fijo_recepcion',
      where: 'id_configuracion = ?',
      whereArgs: [idConfiguracion],
      orderBy: 'fecha_programada DESC',
    );

    return result.map(FixedIncomeReceiptModel.fromMap).toList();
  }

  /// Obtiene las recepciones de un usuario.
  Future<List<FixedIncomeReceiptModel>> getReceiptsByUser(int idUsuario) async {
    final db = await DatabaseHelper.instance.database;

    final result = await db.rawQuery(
      '''
      SELECT r.*
      FROM ingreso_fijo_recepcion r
      INNER JOIN ingreso_fijo_configuracion c
        ON c.id_configuracion = r.id_configuracion
      WHERE c.id_usuario = ?
      ORDER BY r.fecha_programada DESC
      ''',
      [idUsuario],
    );

    return result.map(FixedIncomeReceiptModel.fromMap).toList();
  }

  /// Obtiene las recepciones de un usuario según su estado.
  Future<List<FixedIncomeReceiptModel>> getReceiptsByStatus({
    required int idUsuario,
    required String estado,
  }) async {
    final db = await DatabaseHelper.instance.database;

    final result = await db.rawQuery(
      '''
      SELECT r.*
      FROM ingreso_fijo_recepcion r
      INNER JOIN ingreso_fijo_configuracion c
        ON c.id_configuracion = r.id_configuracion
      WHERE c.id_usuario = ? AND r.estado = ?
      ORDER BY r.fecha_programada DESC
      ''',
      [idUsuario, estado],
    );

    return result.map(FixedIncomeReceiptModel.fromMap).toList();
  }

  /// Registra una nueva recepción programada.
  /// Si ya existe una recepción para esa configuración y fecha original,
  /// SQLite ignora la inserción para evitar duplicados.
  Future<int> insertReceipt(FixedIncomeReceiptModel receipt) async {
    final db = await DatabaseHelper.instance.database;

    return db.insert(
      'ingreso_fijo_recepcion',
      receipt.toMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  /// Actualiza una recepción existente.
  Future<int> updateReceipt(FixedIncomeReceiptModel receipt) async {
    final db = await DatabaseHelper.instance.database;

    return db.update(
      'ingreso_fijo_recepcion',
      receipt.toMap(),
      where: 'id_recepcion = ?',
      whereArgs: [receipt.idRecepcion],
    );
  }

  /// Reprograma una recepción sin modificar su fecha original.
  Future<int> rescheduleReceipt({
    required int idRecepcion,
    required int idUsuario,
    required String nuevaFecha,
  }) async {
    final db = await DatabaseHelper.instance.database;

    return db.rawUpdate(
      '''
      UPDATE ingreso_fijo_recepcion
      SET fecha_programada = ?
      WHERE id_recepcion = ?
        AND estado IN ('PENDIENTE', 'PARCIAL')
        AND id_configuracion IN (
          SELECT id_configuracion
          FROM ingreso_fijo_configuracion
          WHERE id_usuario = ?
        )
      ''',
      [nuevaFecha, idRecepcion, idUsuario],
    );
  }

  /// Cancela una recepción pendiente o parcial sin eliminar sus abonos.
  Future<int> cancelReceipt({
    required int idRecepcion,
    required int idUsuario,
    required String fechaCancelacion,
  }) async {
    final db = await DatabaseHelper.instance.database;

    return db.rawUpdate(
      '''
      UPDATE ingreso_fijo_recepcion
      SET estado = 'CANCELADA',
          fecha_cancelacion = ?
      WHERE id_recepcion = ?
        AND estado IN ('PENDIENTE', 'PARCIAL')
        AND id_configuracion IN (
          SELECT id_configuracion
          FROM ingreso_fijo_configuracion
          WHERE id_usuario = ?
        )
      ''',
      [fechaCancelacion, idRecepcion, idUsuario],
    );
  }

  /// Consulta los abonos registrados para una recepción.
  Future<List<FixedIncomePaymentModel>> getPaymentsByReceipt(
    int idRecepcion,
  ) async {
    final db = await DatabaseHelper.instance.database;

    final result = await db.query(
      'ingreso_fijo_abono',
      where: 'id_recepcion = ?',
      whereArgs: [idRecepcion],
      orderBy: 'fecha_recepcion ASC',
    );

    return result.map(FixedIncomePaymentModel.fromMap).toList();
  }

  /// Registra un abono y sus movimientos financieros en una transacción.
  ///
  /// El monto aplicado se registra como ingreso fijo.
  /// Si existe un excedente, se registra como ingreso adicional.
  /// Todas las operaciones se revierten si alguna falla.
  Future<Map<String, dynamic>> registerPayment({
    required int idUsuario,
    required int idRecepcion,
    required double montoTotalRecibido,
    required String fechaRecepcion,
    required IncomeModel fixedIncome,
    IncomeModel? additionalIncome,
  }) async {
    if (montoTotalRecibido <= 0) {
      throw ArgumentError('El monto recibido debe ser mayor que cero.');
    }

    final db = await DatabaseHelper.instance.database;

    return db.transaction((txn) async {
      // Verifica que la recepción pertenezca al usuario.
      final receipts = await txn.rawQuery(
        '''
        SELECT r.*
        FROM ingreso_fijo_recepcion r
        INNER JOIN ingreso_fijo_configuracion c
          ON c.id_configuracion = r.id_configuracion
        WHERE r.id_recepcion = ? AND c.id_usuario = ?
        ''',
        [idRecepcion, idUsuario],
      );

      if (receipts.isEmpty) {
        throw Exception('No se encontró la recepción solicitada.');
      }

      final receipt = receipts.first;
      final estado = receipt['estado'] as String;

      if (estado != 'PENDIENTE' && estado != 'PARCIAL') {
        throw Exception('La recepción no admite nuevos abonos.');
      }

      final montoEsperado = (receipt['monto_esperado'] as num).toDouble();

      // Calcula cuánto dinero se ha aplicado anteriormente.
      final previousPayments = await txn.rawQuery(
        '''
        SELECT COALESCE(SUM(monto_aplicado), 0) AS total
        FROM ingreso_fijo_abono
        WHERE id_recepcion = ?
        ''',
        [idRecepcion],
      );

      final montoAcumulado = (previousPayments.first['total'] as num)
          .toDouble();

      final saldoPendiente = montoEsperado - montoAcumulado;

      if (saldoPendiente <= 0) {
        throw Exception('La recepción ya fue completada.');
      }

      // Separa el monto aplicado del posible excedente.
      final montoAplicado = montoTotalRecibido > saldoPendiente
          ? saldoPendiente
          : montoTotalRecibido;

      final montoExcedente = montoTotalRecibido - montoAplicado;

      if (montoExcedente > 0 && additionalIncome == null) {
        throw ArgumentError(
          'Se requiere el ingreso adicional para registrar el excedente.',
        );
      }

      // Registra el movimiento correspondiente al ingreso fijo.
      final fixedIncomeMap = fixedIncome.toMap();
      fixedIncomeMap['monto'] = montoAplicado;
      fixedIncomeMap['tipo'] = 'FIJO';

      final idIngresoFijo = await txn.insert('ingreso', fixedIncomeMap);

      int? idIngresoAdicional;

      // Registra el excedente como un ingreso independiente.
      if (montoExcedente > 0) {
        final additionalIncomeMap = additionalIncome!.toMap();
        additionalIncomeMap['monto'] = montoExcedente;
        additionalIncomeMap['tipo'] = 'ADICIONAL';

        idIngresoAdicional = await txn.insert('ingreso', additionalIncomeMap);
      }

      // Registra el abono asociado a los movimientos creados.
      final payment = FixedIncomePaymentModel(
        idRecepcion: idRecepcion,
        montoTotalRecibido: montoTotalRecibido,
        montoAplicado: montoAplicado,
        montoExcedente: montoExcedente,
        fechaRecepcion: fechaRecepcion,
        idIngresoFijo: idIngresoFijo,
        idIngresoAdicional: idIngresoAdicional,
      );

      final idAbono = await txn.insert('ingreso_fijo_abono', payment.toMap());

      // Actualiza el estado según el monto acumulado.
      final nuevoAcumulado = montoAcumulado + montoAplicado;
      final nuevoEstado = nuevoAcumulado >= montoEsperado
          ? 'RECIBIDO'
          : 'PARCIAL';

      await txn.update(
        'ingreso_fijo_recepcion',
        {'estado': nuevoEstado},
        where: 'id_recepcion = ?',
        whereArgs: [idRecepcion],
      );

      return {
        'id_abono': idAbono,
        'id_ingreso_fijo': idIngresoFijo,
        'id_ingreso_adicional': idIngresoAdicional,
        'monto_aplicado': montoAplicado,
        'monto_excedente': montoExcedente,
        'estado': nuevoEstado,
      };
    });
  }
}
