import 'package:flutter/material.dart';

import '../data/models/income_model.dart';
import '../data/services/income_service.dart';

/// Proveedor de ingresos
class IncomeProvider extends ChangeNotifier {
  final IncomeService _incomeService = IncomeService();

  List<IncomeModel> _incomes = [];

  bool _isLoading = false;

  String? _errorMessage;

  List<IncomeModel> get incomes => _incomes;

  bool get isLoading => _isLoading;

  String? get errorMessage => _errorMessage;

  /// Crear ingreso
  Future<bool> createIncome(IncomeModel income) async {
    _isLoading = true;
    _errorMessage = null;

    notifyListeners();

    try {
      await _incomeService.createIncome(income);

      // Actualiza los datos sin emitir notificaciones intermedias.
      await _fetchIncomeData(income.idUsuario);

      return true;
    } catch (error) {
      _errorMessage = error.toString();
      return false;
    } finally {
      _isLoading = false;

      notifyListeners();
    }
  }

  Future<bool> updateIncome(IncomeModel income) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _incomeService.updateIncome(income);
      // Actualiza los datos sin emitir notificaciones intermedias.
      await _fetchIncomeData(income.idUsuario);
      return true;
    } catch (error) {
      _errorMessage = error.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> deleteIncome(IncomeModel income) async {
    if (income.idIngreso == null) return false;

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _incomeService.deleteIncome(
        idIngreso: income.idIngreso!,
        idUsuario: income.idUsuario,
      );
      // Actualiza los datos sin emitir notificaciones intermedias.
      await _fetchIncomeData(income.idUsuario);
      return true;
    } catch (error) {
      _errorMessage = error.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Cargar ingresos de un usuario
  Future<void> loadIncomes(int idUsuario) async {
    _incomes = await _incomeService.getIncomesByUser(idUsuario);

    notifyListeners();
  }

  /// Obtiene los ingresos registrados dentro de un período.
  ///
  /// La fecha de inicio se incluye y la fecha de fin no se incluye.
  Future<List<IncomeModel>> loadIncomesByPeriod(
    int idUsuario,
    String fechaInicio,
    String fechaFin,
  ) async {
    return await _incomeService.getIncomesByPeriod(
      idUsuario,
      fechaInicio,
      fechaFin,
    );
  }

  /// Obtiene el total de ingresos fijos confirmados de un período.
  Future<double> getFixedIncomeTotalByPeriod(
    int idUsuario,
    String fechaInicio,
    String fechaFin,
  ) async {
    return await _incomeService.getFixedIncomeTotalByPeriod(
      idUsuario,
      fechaInicio,
      fechaFin,
    );
  }

  IncomeModel? _fixedIncome;

  List<IncomeModel> _additionalIncomes = [];

  IncomeModel? get fixedIncome => _fixedIncome;

  List<IncomeModel> get additionalIncomes => _additionalIncomes;

  /// Consulta los ingresos fijos y adicionales sin notificar cambios.
  /// Se utiliza internamente durante las operaciones del provider.
  Future<void> _fetchIncomeData(int idUsuario) async {
    // Consulta la información directamente desde el servicio.
    _fixedIncome = await _incomeService.getFixedIncome(idUsuario);

    _additionalIncomes = await _incomeService.getAdditionalIncomes(idUsuario);
  }

  /// Carga la información de ingresos de un usuario.
  Future<void> loadIncomeData(int idUsuario) async {
    _isLoading = true;
    notifyListeners();

    try {
      // Consulta los ingresos fijos y adicionales.
      await _fetchIncomeData(idUsuario);
    } finally {
      // Finaliza la carga y notifica una sola vez.
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Limpia los ingresos almacenados en memoria.
  void clearData() {
    _incomes = [];
    _fixedIncome = null;
    _additionalIncomes = [];
    _isLoading = false;
    _errorMessage = null;

    notifyListeners();
  }

  /// Total de ingresos adicionales del usuario.
  double get totalIncome {
    double total = 0;

    for (final income in _additionalIncomes) {
      total += income.monto;
    }

    return total;
  }

  /// Total de ingresos adicionales del mes actual.
  double get currentMonthAdditionalIncome {
    final now = DateTime.now();
    double total = 0;

    for (final income in _additionalIncomes) {
      final fecha = DateTime.tryParse(income.fecha);

      if (fecha == null) continue;

      if (fecha.year == now.year && fecha.month == now.month) {
        total += income.monto;
      }
    }

    return total;
  }

  /// Total utilizado para el cálculo del presupuesto.
  ///
  /// Corresponde al ingreso fijo mensual más
  /// todos los ingresos adicionales registrados.
  double get totalBudgetIncome {
    double total = totalIncome;

    if (_fixedIncome != null) {
      total += _fixedIncome!.monto;
    }

    return total;
  }
}
