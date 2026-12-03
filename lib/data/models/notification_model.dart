/// Modelo que representa una notificación almacenada en SQLite.
class NotificationModel {
  final int? idNotificacion;
  final String tipo;
  final String mensaje;
  final String fecha;
  final bool leida;
  final int idUsuario;
  final String? fechaLectura;

  // Identificador de la meta, deuda u obligación que origina la notificación.
  final int? idEventoOrigen;

  // Fecha del evento que origina la notificación.
  final String? fechaEvento;

  // Indica si el usuario eliminó manualmente la notificación.
  final bool eliminada;

  // Indica si la notificación ya se mostró en una ventana emergente.
  final bool mostradaEnApp;

  NotificationModel({
    this.idNotificacion,
    required this.tipo,
    required this.mensaje,
    required this.fecha,
    this.leida = false,
    required this.idUsuario,
    this.fechaLectura,
    this.idEventoOrigen,
    this.fechaEvento,
    this.eliminada = false,
    this.mostradaEnApp = false,
  });

  /// Convierte la notificación en un mapa para SQLite.
  Map<String, dynamic> toMap() {
    return {
      'id_notificacion': idNotificacion,
      'tipo': tipo,
      'mensaje': mensaje,
      'fecha': fecha,
      'leida': leida ? 1 : 0,
      'id_usuario': idUsuario,
      'fecha_lectura': fechaLectura,
      'id_evento_origen': idEventoOrigen,
      'fecha_evento': fechaEvento,
      'eliminada': eliminada ? 1 : 0,
      'mostrada_en_app': mostradaEnApp ? 1 : 0,
    };
  }

  /// Construye una notificación a partir de un registro SQLite.
  factory NotificationModel.fromMap(Map<String, dynamic> map) {
    return NotificationModel(
      idNotificacion: map['id_notificacion'] as int?,
      tipo: map['tipo'] as String,
      mensaje: map['mensaje'] as String,
      fecha: map['fecha'] as String,
      leida: map['leida'] == 1 || map['leida'] == true,
      idUsuario: map['id_usuario'] as int,
      fechaLectura: map['fecha_lectura'] as String?,
      idEventoOrigen: map['id_evento_origen'] as int?,
      fechaEvento: map['fecha_evento'] as String?,
      eliminada: map['eliminada'] == 1 || map['eliminada'] == true,
      mostradaEnApp:
          map['mostrada_en_app'] == 1 || map['mostrada_en_app'] == true,
    );
  }

  /// Crea una copia permitiendo modificar campos específicos.
  NotificationModel copyWith({
    int? idNotificacion,
    String? tipo,
    String? mensaje,
    String? fecha,
    bool? leida,
    int? idUsuario,
    String? fechaLectura,
    int? idEventoOrigen,
    String? fechaEvento,
    bool? eliminada,
    bool? mostradaEnApp,
  }) {
    return NotificationModel(
      idNotificacion: idNotificacion ?? this.idNotificacion,
      tipo: tipo ?? this.tipo,
      mensaje: mensaje ?? this.mensaje,
      fecha: fecha ?? this.fecha,
      leida: leida ?? this.leida,
      idUsuario: idUsuario ?? this.idUsuario,
      fechaLectura: fechaLectura ?? this.fechaLectura,
      idEventoOrigen: idEventoOrigen ?? this.idEventoOrigen,
      fechaEvento: fechaEvento ?? this.fechaEvento,
      eliminada: eliminada ?? this.eliminada,
      mostradaEnApp: mostradaEnApp ?? this.mostradaEnApp,
    );
  }
}
