// Permite notificar cambios a la interfaz
import 'package:flutter/material.dart';

// Servicio de autenticación
import '../data/services/auth_service.dart';

// Modelo usuario
import '../data/models/user_model.dart';

// Servicio centralizado de sincronización de recordatorios
import '../data/services/reminder_sync_service.dart';
// Servicio de notificaciones locales de Android.
import '../data/services/local_notification_service.dart';
// Repositorio para guardar las preferencias del usuario.
import '../data/repositories/user_repository.dart';

// Proveedor de autenticación para manejar el estado de autenticación del usuario y las operaciones relacionadas.
class AuthProvider extends ChangeNotifier {
  // Permite inyectar un servicio simulado durante las pruebas.
  AuthProvider({AuthService? authService})
    : _authService = authService ?? AuthService();

  // Servicio encargado de la autenticación.
  final AuthService _authService;

  // Repositorio encargado de administrar los usuarios locales.
  final UserRepository _userRepository = UserRepository();

  // Usuario autenticado actualmente
  UserModel? _currentUser;

  // Mensajes de respuesta para mostrar en pantalla
  String _message = '';

  // Mensaje correspondiente a la última actualización del perfil.
  String _profileMessage = '';

  String get profileMessage => _profileMessage;

  // Indica si se está ejecutando una operación
  bool _isLoading = false;

  // Getters (lectura pública)

  UserModel? get currentUser => _currentUser;

  String get message => _message;

  bool get isLoading => _isLoading;

  /// Metodo para registrar usuario
  Future<void> registerUser({
    required String nombre,
    required String correo,
    required String contrasena,
  }) async {
    _isLoading = true;

    // Actualiza la interfaz
    notifyListeners();

    _message = await _authService.registerUser(
      nombre: nombre,
      correo: correo,
      contrasena: contrasena,
    );

    _isLoading = false;

    notifyListeners();
  }

  /// Método para iniciar sesión.
  Future<bool> login({
    required String correo,
    required String contrasena,
  }) async {
    _isLoading = true;

    notifyListeners();

    try {
      // Autentica al usuario.
      _currentUser = await _authService.login(
        correo: correo,
        contrasena: contrasena,
      );

      // Si la autenticación falla, no continúa con la sincronización.
      if (_currentUser == null) {
        return false;
      }

      try {
        // Inicializa el servicio de notificaciones locales.
        final localNotificationService = LocalNotificationService();

        // Solicita permiso para mostrar notificaciones.
        final permisoNotificaciones = await localNotificationService
            .requestPermissions();

        debugPrint('PERMISO NOTIFICACIONES: $permisoNotificaciones');

        // Comprueba el permiso para programar alarmas exactas.
        bool permisoExacto = await localNotificationService
            .canScheduleExactAlarms();

        // Solicita el permiso si todavía no está concedido.
        if (!permisoExacto) {
          permisoExacto = await localNotificationService
              .requestExactAlarmPermission();
        }

        debugPrint('PERMISO ALARMAS EXACTAS: $permisoExacto');

        // Sincroniza los recordatorios de las tres categorías.
        final reminderSyncService = ReminderSyncService();

        debugPrint('========== INICIO SINCRONIZACIÓN ==========');

        await reminderSyncService.sincronizarRecordatorios(
          _currentUser!.idUsuario!,
        );

        debugPrint('========== FIN SINCRONIZACIÓN ==========');
      } catch (e) {
        // Evita que un error de notificaciones impida iniciar sesión.
        debugPrint('Error al sincronizar recordatorios: $e');
      }

      return _currentUser != null;
    } finally {
      // Restaura el estado de carga incluso si ocurre un error.
      _isLoading = false;

      notifyListeners();
    }
  }

  /// Restaura la sesión existente al iniciar la aplicación.
  Future<bool> restoreSession() async {
    _isLoading = true;
    notifyListeners();

    try {
      // Recupera el perfil local del usuario autenticado en Firebase.
      _currentUser = await _authService.restoreSession();

      // Si no existe una sesión válida, finaliza la restauración.
      if (_currentUser == null) {
        return false;
      }

      try {
        // Sincroniza los recordatorios del usuario recuperado.
        final reminderSyncService = ReminderSyncService();

        await reminderSyncService.sincronizarRecordatorios(
          _currentUser!.idUsuario!,
        );
      } catch (e) {
        // Un error de sincronización no debe impedir recuperar la sesión.
        debugPrint('Error al sincronizar recordatorios: $e');
      }

      return true;
    } catch (e) {
      debugPrint('Error al restaurar la sesión: $e');
      _currentUser = null;
      return false;
    } finally {
      // Finaliza el estado de carga y actualiza la interfaz.
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Cierra la sesión de Firebase y limpia el usuario local.
  Future<void> logout() async {
    try {
      // Cierra la sesión del usuario en Firebase.
      await _authService.logout();

      // Limpia el usuario autenticado en la aplicación.
      _currentUser = null;
    } catch (e) {
      debugPrint('Error al cerrar sesión: $e');
    } finally {
      // Notifica a la interfaz el cambio de estado.
      notifyListeners();
    }
  }

  /// Actualiza los datos personales del usuario autenticado.
  Future<bool> updateProfile({
    required String nombre,
    required String correo,
  }) async {
    if (_currentUser == null) {
      _profileMessage = 'No hay un usuario autenticado';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    notifyListeners();

    try {
      // Solicita al servicio la actualización de los datos.
      final result = await _authService.updateUser(
        idUsuario: _currentUser!.idUsuario!,
        nombre: nombre,
        correo: correo,
      );

      if (result != null) {
        _profileMessage = result;
        return false;
      }

      // Actualiza el usuario en memoria después de guardar en SQLite.
      _currentUser = _currentUser!.copyWith(
        nombre: nombre.trim(),
        correo: correo.trim().toLowerCase(),
      );

      _profileMessage = 'Datos personales actualizados correctamente';

      return true;
    } catch (e) {
      _profileMessage = 'Ocurrió un error al actualizar los datos';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Actualiza las preferencias de accesibilidad del usuario autenticado.
  Future<bool> updateAccessibilityPreferences({
    required String tamanoTexto,
    required bool altoContraste,
  }) async {
    // Comprueba que exista un usuario autenticado.
    if (_currentUser == null) {
      return false;
    }

    try {
      // Guarda las preferencias en SQLite.
      final updatedRows = await _userRepository.updateAccessibilityPreferences(
        idUsuario: _currentUser!.idUsuario!,
        tamanoTexto: tamanoTexto,
        altoContraste: altoContraste,
      );

      // Comprueba que el usuario haya sido actualizado.
      if (updatedRows == 0) {
        return false;
      }

      // Actualiza las preferencias del usuario en memoria.
      _currentUser = _currentUser!.copyWith(
        tamanoTexto: tamanoTexto,
        altoContraste: altoContraste,
      );

      // Notifica a los componentes que escuchan este proveedor.
      notifyListeners();

      return true;
    } catch (e) {
      debugPrint('Error al actualizar preferencias de accesibilidad: $e');
      return false;
    }
  }

  /// Cambia la contraseña del usuario autenticado.
  Future<bool> updatePassword({
    required String contrasenaActual,
    required String nuevaContrasena,
  }) async {
    // Comprueba que exista un usuario autenticado.
    if (_currentUser == null) {
      _profileMessage = 'No hay un usuario autenticado';
      notifyListeners();
      return false;
    }

    // Activa el indicador de carga.
    _isLoading = true;
    notifyListeners();

    try {
      // Solicita al servicio el cambio seguro de contraseña en Firebase.
      final result = await _authService.updatePassword(
        contrasenaActual: contrasenaActual,
        nuevaContrasena: nuevaContrasena,
      );

      // Si el servicio devuelve null, el cambio fue exitoso.
      if (result == null) {
        _profileMessage = 'Contraseña actualizada correctamente';
        return true;
      }

      // Conserva el mensaje del error para mostrarlo en la interfaz.
      _profileMessage = result;
      return false;
    } catch (e) {
      // Gestiona errores inesperados.
      _profileMessage = 'Ocurrió un error al cambiar la contraseña';
      return false;
    } finally {
      // Finaliza el estado de carga.
      _isLoading = false;
      notifyListeners();
    }
  }

  // Solicita el envío del correo para restablecer la contraseña.
  Future<void> resetPassword({required String correo}) async {
    // Activa el indicador de carga.
    _isLoading = true;
    notifyListeners();

    try {
      // Solicita a Firebase el envío del enlace de recuperación.
      _message = await _authService.resetPassword(correo: correo);
    } catch (e) {
      // Gestiona posibles errores inesperados.
      _message = 'No fue posible procesar la solicitud';
    } finally {
      // Finaliza el estado de carga.
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Metodo para actualizar el ingreso fijo mensual del usuario
  Future<bool> updateFixedIncome(double ingresoFijoMensual) async {
    if (_currentUser == null) {
      return false;
    }

    final success = await _authService.updateFixedIncome(
      idUsuario: _currentUser!.idUsuario!,
      ingresoFijoMensual: ingresoFijoMensual,
    );

    if (success) {
      _currentUser = _currentUser!.copyWith(
        ingresoFijoMensual: ingresoFijoMensual,
      );

      notifyListeners();
    }

    return success;
  }
}
