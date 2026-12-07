import 'package:flutter/foundation.dart';

import '../data/models/user_model.dart';
import '../data/repositories/user_repository.dart';
import '../data/services/local_notification_service.dart';
import '../data/services/reminder_sync_service.dart';

/// Proveedor encargado de administrar el perfil local de FinanzasApp.
class LocalProfileProvider extends ChangeNotifier {
  // Repositorio encargado de consultar y actualizar el perfil en SQLite.
  final UserRepository _userRepository = UserRepository();

  // Servicios encargados de las notificaciones y recordatorios.
  final LocalNotificationService _notificationService =
      LocalNotificationService();
  final ReminderSyncService _reminderSyncService = ReminderSyncService();

  // Perfil local actualmente cargado.
  UserModel? _currentUser;

  // Estado de carga e inicialización.
  bool _isLoading = false;
  bool _isInitialized = false;

  // Mensaje para informar resultados o errores.
  String? _message;

  // Getters para consultar el estado desde la interfaz.
  UserModel? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  bool get isInitialized => _isInitialized;
  String? get message => _message;

  /// Recupera el perfil local o lo crea si es la primera ejecución.
  Future<void> initialize() async {
    if (_isInitialized || _isLoading) return;

    _isLoading = true;
    _message = null;
    notifyListeners();

    try {
      // Recupera o crea el perfil local en SQLite.
      _currentUser = await _userRepository.getOrCreateLocalUser();

      // Inicializa el servicio de notificaciones.
      await _notificationService.initialize();

      // Solicita permisos para mostrar notificaciones.
      await _notificationService.requestPermissions();

      // Solicita permiso de alarmas exactas solamente si hace falta.
      final tienePermisoAlarmas = await _notificationService
          .canScheduleExactAlarms();

      if (!tienePermisoAlarmas) {
        await _notificationService.requestExactAlarmPermission();
      }

      // Sincroniza los recordatorios asociados al perfil local.
      await _reminderSyncService.sincronizarRecordatorios(
        _currentUser!.idUsuario!,
      );

      _isInitialized = true;
    } catch (e) {
      _message = 'Error al inicializar el perfil local: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Actualiza los datos personales del perfil.
  Future<bool> updateProfile({
    required String nombre,
    required String correo,
  }) async {
    if (_currentUser?.idUsuario == null) return false;

    try {
      // Actualiza los datos personales en SQLite.
      await _userRepository.updateUser({
        'id_usuario': _currentUser!.idUsuario,
        'nombre': nombre.trim(),
        'correo': correo.trim().toLowerCase(),
      });

      // Recupera el perfil actualizado desde la base de datos.
      _currentUser = await _userRepository.getUserById(
        _currentUser!.idUsuario!,
      );

      _message = 'Perfil actualizado correctamente.';
      notifyListeners();

      return true;
    } catch (e) {
      _message = 'No fue posible actualizar el perfil: $e';
      notifyListeners();

      return false;
    }
  }

  /// Actualiza las preferencias de accesibilidad del usuario.
  Future<bool> updateAccessibilityPreferences({
    required String tamanoTexto,
    required bool altoContraste,
  }) async {
    if (_currentUser?.idUsuario == null) return false;

    try {
      // Guarda las preferencias en SQLite.
      await _userRepository.updateAccessibilityPreferences(
        idUsuario: _currentUser!.idUsuario!,
        tamanoTexto: tamanoTexto,
        altoContraste: altoContraste,
      );

      // Recupera el perfil con las preferencias actualizadas.
      _currentUser = await _userRepository.getUserById(
        _currentUser!.idUsuario!,
      );

      notifyListeners();
      return true;
    } catch (e) {
      _message = 'Error al guardar las preferencias: $e';
      notifyListeners();

      return false;
    }
  }

  /// Actualiza el ingreso fijo mensual del usuario.
  Future<bool> updateFixedIncome(double ingresoFijoMensual) async {
    if (_currentUser?.idUsuario == null) return false;

    try {
      // Actualiza el ingreso fijo y registra su historial mensual.
      await _userRepository.updateFixedIncome(
        idUsuario: _currentUser!.idUsuario!,
        ingresoFijoMensual: ingresoFijoMensual,
      );

      // Recupera el perfil actualizado.
      _currentUser = await _userRepository.getUserById(
        _currentUser!.idUsuario!,
      );

      notifyListeners();
      return true;
    } catch (e) {
      _message = 'Error al actualizar el ingreso fijo: $e';
      notifyListeners();

      return false;
    }
  }

  /// Elimina todos los datos locales del usuario y crea un perfil nuevo.
  Future<bool> deleteCurrentUserData() async {
    final idUsuario = _currentUser?.idUsuario;

    if (idUsuario == null || _isLoading) return false;

    _isLoading = true;
    _message = null;
    notifyListeners();

    try {
      // Cancela las notificaciones programadas en el dispositivo.
      await _notificationService.cancelAllNotifications();

      // Elimina el perfil y todos sus datos de SQLite.
      await _userRepository.deleteUserData(idUsuario);

      // Crea un perfil local vacío para continuar utilizando la aplicación.
      _currentUser = await _userRepository.getOrCreateLocalUser();

      // Sincroniza los recordatorios del nuevo perfil.
      await _reminderSyncService.sincronizarRecordatorios(
        _currentUser!.idUsuario!,
      );

      _isInitialized = true;
      _message = 'Todos los datos locales fueron eliminados correctamente.';

      return true;
    } catch (e) {
      // Permite volver a inicializar el perfil si ocurrió un error.
      _currentUser = null;
      _isInitialized = false;
      _message = 'No fue posible eliminar los datos locales: $e';

      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Limpia el mensaje de estado.
  void clearMessage() {
    _message = null;
    notifyListeners();
  }
}
