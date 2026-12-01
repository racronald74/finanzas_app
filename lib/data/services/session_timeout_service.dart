import 'dart:async';

/// Servicio encargado de controlar la expiración de la sesión por inactividad.
class SessionTimeoutService {
  // Tiempo máximo permitido sin actividad.
  static const Duration timeoutDuration = Duration(minutes: 15);

  // Temporizador que controla la expiración de la sesión.
  Timer? _timer;

  // Registra la fecha y hora de la última interacción.
  DateTime? _lastActivity;

  // Indica si el servicio está activo.
  bool _isActive = false;

  /// Inicia el control de inactividad.
  void start({required Future<void> Function() onTimeout}) {
    // Registra el inicio del control.
    _isActive = true;
    _lastActivity = DateTime.now();

    // Programa la expiración de la sesión.
    _scheduleTimeout(onTimeout);
  }

  /// Registra una interacción del usuario y reinicia el contador.
  void registerActivity({required Future<void> Function() onTimeout}) {
    // No registra actividad si el servicio está detenido.
    if (!_isActive) return;

    // Actualiza la fecha de la última interacción.
    _lastActivity = DateTime.now();

    // Reinicia el temporizador.
    _scheduleTimeout(onTimeout);
  }

  /// Comprueba si se superó el tiempo máximo de inactividad.
  Future<void> checkTimeout({
    required Future<void> Function() onTimeout,
  }) async {
    // No comprueba si el servicio está detenido.
    if (!_isActive || _lastActivity == null) return;

    // Calcula el tiempo transcurrido desde la última interacción.
    final elapsed = DateTime.now().difference(_lastActivity!);

    // Expira la sesión si se superaron los 15 minutos.
    if (elapsed >= timeoutDuration) {
      await _expireSession(onTimeout);
    } else {
      // Programa el tiempo restante.
      _scheduleTimeout(onTimeout);
    }
  }

  /// Programa el temporizador con el tiempo restante.
  void _scheduleTimeout(Future<void> Function() onTimeout) {
    // Cancela cualquier temporizador anterior.
    _timer?.cancel();

    // Calcula cuánto tiempo queda antes de expirar.
    final elapsed = DateTime.now().difference(_lastActivity!);
    final remaining = timeoutDuration - elapsed;

    // Programa la expiración.
    _timer = Timer(remaining, () {
      _expireSession(onTimeout);
    });
  }

  /// Ejecuta el cierre de sesión por inactividad.
  Future<void> _expireSession(Future<void> Function() onTimeout) async {
    // Evita ejecutar varias veces el cierre de sesión.
    if (!_isActive) return;

    // Detiene el control antes de ejecutar la acción.
    stop();

    // Ejecuta la acción de expiración.
    await onTimeout();
  }

  /// Detiene el control de inactividad.
  void stop() {
    _timer?.cancel();
    _timer = null;
    _lastActivity = null;
    _isActive = false;
  }

  /// Libera los recursos del servicio.
  void dispose() {
    stop();
  }
}
