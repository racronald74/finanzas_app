import 'package:flutter/material.dart';

import '../data/models/goal_model.dart';
import '../data/services/goal_service.dart';

/// Proveedor encargado de administrar el estado de las metas.
class GoalProvider extends ChangeNotifier {
  final GoalService _goalService = GoalService();

  List<GoalModel> _goals = [];

  bool _isLoading = false;

  // Indica si ya se completó la primera carga de metas.
  bool _hasLoadedGoals = false;

  String? _errorMessage;

  /// Lista de metas registradas.
  List<GoalModel> get goals => _goals;

  /// Indica si existe una operación en curso.
  bool get isLoading => _isLoading;

  /// Indica si ya se realizó la primera carga de metas.
  bool get hasLoadedGoals => _hasLoadedGoals;

  /// Mensaje de error de la última operación.
  String? get errorMessage => _errorMessage;

  /// Calcula el total ahorrado en todas las metas.
  double get totalSavings {
    double total = 0;

    for (final goal in _goals) {
      total += goal.savedAmount;
    }

    return total;
  }

  /// Cuenta las metas que actualmente están activas.
  int get activeGoals {
    return _goals.where((goal) => goal.status == 'Activa').length;
  }

  /// Calcula el progreso global de todas las metas.
  int get totalProgress {
    if (_goals.isEmpty) {
      return 0;
    }

    double totalTarget = 0;
    double totalSaved = 0;

    for (final goal in _goals) {
      totalTarget += goal.targetAmount;
      totalSaved += goal.savedAmount;
    }

    if (totalTarget <= 0) {
      return 0;
    }

    return ((totalSaved / totalTarget) * 100).round().clamp(0, 100);
  }

  /// Calcula el aporte mensual requerido para todas las metas activas.
  double get monthlyGoal {
    double total = 0;

    for (final goal in _goals) {
      // Solo se consideran las metas que todavía están activas.
      if (goal.status == 'Activa') {
        total += _goalService.calcularAporteMensual(goal);
      }
    }

    return total;
  }

  /// Recupera las metas sin modificar el estado de carga ni notificar.
  ///
  /// La lista obtenida también se utiliza para sincronizar los recordatorios,
  /// evitando realizar una segunda consulta a SQLite.
  Future<void> _fetchGoals(int idUsuario) async {
    // Recupera todas las metas del usuario.
    _goals = await _goalService.listarMetas(idUsuario);

    // Sincroniza los recordatorios utilizando la lista ya consultada.
    await _goalService.sincronizarRecordatoriosDeMetas(_goals);
  }

  /// Crea una nueva meta.
  Future<bool> createGoal(GoalModel goal) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Guarda la nueva meta.
      await _goalService.crearMeta(goal);

      // Actualiza la lista sin iniciar otra operación de carga.
      await _fetchGoals(goal.idUsuario);

      return true;
    } catch (error) {
      _errorMessage = error.toString();
      return false;
    } finally {
      // Finaliza la operación y notifica una sola vez.
      _isLoading = false;
      _hasLoadedGoals = true;
      notifyListeners();
    }
  }

  /// Actualiza una meta existente.
  Future<bool> updateGoal(GoalModel goal) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Actualiza la meta y sincroniza su recordatorio desde el servicio.
      await _goalService.actualizarMeta(goal);

      // Recupera la lista actualizada sin notificaciones intermedias.
      await _fetchGoals(goal.idUsuario);

      return true;
    } catch (error) {
      _errorMessage = error.toString();
      return false;
    } finally {
      // Finaliza la operación y notifica una sola vez.
      _isLoading = false;
      _hasLoadedGoals = true;
      notifyListeners();
    }
  }

  /// Elimina una meta.
  Future<bool> deleteGoal(GoalModel goal) async {
    if (goal.idMeta == null) {
      return false;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Elimina la meta y cancela sus recordatorios asociados.
      await _goalService.eliminarMeta(
        idMeta: goal.idMeta!,
        idUsuario: goal.idUsuario,
      );

      // Recupera la lista actualizada.
      await _fetchGoals(goal.idUsuario);

      return true;
    } catch (error) {
      _errorMessage = error.toString();
      return false;
    } finally {
      // Finaliza la operación y notifica una sola vez.
      _isLoading = false;
      _hasLoadedGoals = true;
      notifyListeners();
    }
  }

  /// Obtiene una meta específica mediante su identificador.
  Future<GoalModel?> getGoalById(int idMeta) async {
    try {
      return await _goalService.obtenerMetaPorIdMeta(idMeta);
    } catch (error) {
      _errorMessage = error.toString();
      notifyListeners();

      return null;
    }
  }

  /// Carga todas las metas y sincroniza sus recordatorios.
  Future<void> loadGoals(int idUsuario) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _fetchGoals(idUsuario);
    } catch (error) {
      _errorMessage = error.toString();
    } finally {
      _isLoading = false;
      _hasLoadedGoals = true;
      notifyListeners();
    }
  }

  /// Carga las metas activas y sincroniza los recordatorios.
  Future<void> loadActiveGoals(int idUsuario) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Recupera únicamente las metas activas para la lista del provider.
      _goals = await _goalService.listarMetasActivas(idUsuario);

      // La sincronización conserva el comportamiento anterior:
      // considera todas las metas del usuario.
      final todasLasMetas = await _goalService.listarMetas(idUsuario);

      await _goalService.sincronizarRecordatoriosDeMetas(todasLasMetas);
    } catch (error) {
      _errorMessage = error.toString();
    } finally {
      _isLoading = false;
      _hasLoadedGoals = true;
      notifyListeners();
    }
  }

  /// Carga únicamente las metas completadas.
  Future<void> loadCompletedGoals(int idUsuario) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _goals = await _goalService.listarMetasCompletadas(idUsuario);
    } catch (error) {
      _errorMessage = error.toString();
    } finally {
      _isLoading = false;
      _hasLoadedGoals = true;
      notifyListeners();
    }
  }

  /// Limpia las metas almacenadas en memoria.
  void clearData() {
    _goals = [];
    _isLoading = false;
    _hasLoadedGoals = false;
    _errorMessage = null;

    notifyListeners();
  }
}
