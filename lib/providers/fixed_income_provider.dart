import 'package:flutter/material.dart';

import '../data/models/fixed_income_config_model.dart';
import '../data/models/fixed_income_receipt_model.dart';
import '../data/models/fixed_income_payment_model.dart';
import '../data/models/income_model.dart';
import '../data/services/fixed_income_service.dart';
import '../data/repositories/fixed_income_repository.dart';
import '../data/services/notification_service.dart';

/// Proveedor encargado de administrar los ingresos fijos.
class FixedIncomeProvider extends ChangeNotifier {
  final FixedIncomeService _service = FixedIncomeService();

  final FixedIncomeRepository _repository = FixedIncomeRepository();
  // Servicio encargado de crear las notificaciones de ingresos fijos.
  final NotificationService _notificationService = NotificationService();

  FixedIncomeConfigModel? _activeConfig;

  List<FixedIncomeReceiptModel> _receipts = [];
  List<FixedIncomeReceiptModel> _pendingReceipts = [];
  List<FixedIncomeReceiptModel> _partialReceipts = [];
  // Próxima fecha programada de recepción.
  DateTime? _nextScheduledDate;

  bool _isLoading = false;
  String? _errorMessage;

  FixedIncomeConfigModel? get activeConfig => _activeConfig;

  List<FixedIncomeReceiptModel> get receipts => _receipts;

  List<FixedIncomeReceiptModel> get pendingReceipts => _pendingReceipts;

  List<FixedIncomeReceiptModel> get partialReceipts => _partialReceipts;

  // Permite consultar la próxima fecha de recepción desde la interfaz.
  DateTime? get nextScheduledDate => _nextScheduledDate;

  bool get isLoading => _isLoading;

  String? get errorMessage => _errorMessage;

  /// Carga la configuración y las recepciones de un usuario.
  Future<void> loadData(int idUsuario) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _activeConfig = await _service.getActiveConfig(idUsuario);

      // Calcula la próxima fecha de recepción programada.
      _nextScheduledDate = _activeConfig == null
          ? null
          : await _service.getNextScheduledDate(_activeConfig!);

      _receipts = await _service.getReceiptsByUser(idUsuario);

      _pendingReceipts = await _service.getPendingReceipts(idUsuario);

      _partialReceipts = await _service.getPartialReceipts(idUsuario);
    } catch (error) {
      _errorMessage = error.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Crea una configuración de ingreso fijo.
  Future<bool> createConfig(FixedIncomeConfigModel config) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Solicita al servicio crear la configuración.
      await _service.createConfig(config);

      // Recarga los datos del usuario.
      await loadData(config.idUsuario);

      return true;
    } catch (error) {
      _errorMessage = error.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Actualiza una configuración de ingreso fijo.
  Future<bool> updateConfig(FixedIncomeConfigModel config) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Solicita al servicio actualizar la configuración.
      await _service.updateConfig(config);

      // Recarga la configuración y las recepciones del usuario.
      await loadData(config.idUsuario);

      return true;
    } catch (error) {
      _errorMessage = error.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Desactiva la configuración activa.
  Future<bool> deactivateConfig({
    required int idConfiguracion,
    required int idUsuario,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _service.deactivateConfig(
        idConfiguracion: idConfiguracion,
        idUsuario: idUsuario,
      );

      await loadData(idUsuario);
      return true;
    } catch (error) {
      _errorMessage = error.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Cancela una recepción pendiente o parcial y actualiza las listas.
  Future<bool> cancelReceipt({
    required int idRecepcion,
    required int idUsuario,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Solicita al servicio cancelar la recepción.
      final result = await _service.cancelReceipt(
        idRecepcion: idRecepcion,
        idUsuario: idUsuario,
      );

      // Verifica que la recepción se haya actualizado.
      if (result == 0) {
        throw Exception('No se pudo cancelar la recepción.');
      }

      // Recarga los datos para actualizar pendientes, parciales e historial.
      await loadData(idUsuario);
      return true;
    } catch (error) {
      _errorMessage = error.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Genera las recepciones vencidas y crea sus notificaciones.
  Future<bool> generateDueReceipts(int idUsuario) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Consulta las recepciones existentes antes de generar nuevas.
      final previousReceipts = await _service.getReceiptsByUser(idUsuario);

      // Guarda los identificadores que ya estaban registrados.
      final previousIds = previousReceipts
          .map((receipt) => receipt.idRecepcion)
          .whereType<int>()
          .toSet();

      // Genera las recepciones que ya llegaron a su fecha programada.
      await _service.generateDueReceipts(idUsuario);

      // Consulta nuevamente las recepciones después de la generación.
      final updatedReceipts = await _service.getReceiptsByUser(idUsuario);

      // Identifica únicamente las recepciones nuevas que están pendientes.
      final newReceipts = updatedReceipts.where((receipt) {
        return receipt.idRecepcion != null &&
            !previousIds.contains(receipt.idRecepcion) &&
            receipt.estado == 'PENDIENTE';
      }).toList();

      // Crea una notificación para cada nueva recepción.
      for (final receipt in newReceipts) {
        await _notificationService.generarNotificacion(
          idUsuario: idUsuario,
          tipo: 'ingreso_fijo',
          mensaje: 'Tienes un ingreso fijo pendiente de recibir.',
          idEventoOrigen: receipt.idRecepcion,
          fechaEvento: receipt.fechaProgramadaOriginal,
          fechaProgramada: DateTime.parse(receipt.fechaProgramadaOriginal),
          mostrarEnAndroid: false,
        );
      }

      // Recarga los datos para actualizar las listas del módulo.
      await loadData(idUsuario);

      return true;
    } catch (error) {
      _errorMessage = error.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Reprograma una recepción sin modificar su fecha original.
  Future<bool> rescheduleReceipt({
    required int idRecepcion,
    required int idUsuario,
    required String nuevaFecha,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _repository.rescheduleReceipt(
        idRecepcion: idRecepcion,
        idUsuario: idUsuario,
        nuevaFecha: nuevaFecha,
      );

      await loadData(idUsuario);
      return true;
    } catch (error) {
      _errorMessage = error.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Registra un abono y actualiza las recepciones del usuario.
  Future<bool> registerPayment({
    required int idUsuario,
    required int idRecepcion,
    required double montoTotalRecibido,
    required String fechaRecepcion,
    required IncomeModel fixedIncome,
    IncomeModel? additionalIncome,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _repository.registerPayment(
        idUsuario: idUsuario,
        idRecepcion: idRecepcion,
        montoTotalRecibido: montoTotalRecibido,
        fechaRecepcion: fechaRecepcion,
        fixedIncome: fixedIncome,
        additionalIncome: additionalIncome,
      );

      await loadData(idUsuario);
      return true;
    } catch (error) {
      _errorMessage = error.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Obtiene los abonos registrados para una recepción.
  Future<List<FixedIncomePaymentModel>> getPaymentsByReceipt(int idRecepcion) {
    return _repository.getPaymentsByReceipt(idRecepcion);
  }

  /// Limpia la configuración y las recepciones de ingresos fijos.
  void clearData() {
    _activeConfig = null;
    _receipts = [];
    _pendingReceipts = [];
    _partialReceipts = [];
    _nextScheduledDate = null;
    _isLoading = false;
    _errorMessage = null;

    notifyListeners();
  }
}
