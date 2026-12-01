class UserModel {
  final int? idUsuario;
  final String? firebaseUid;
  final String nombre;
  final String correo;

  // Se conserva temporalmente por compatibilidad con el código existente.
  final String? contrasena;

  final double ingresoFijoMensual;
  final String fechaRegistro;

  // Preferencias generales de notificaciones.
  final bool notificacionesActivas;

  // Preferencias individuales de notificaciones.
  final bool notificacionesMetas;
  final bool notificacionesDeudas;
  final bool notificacionesObligaciones;

  // Preferencias de accesibilidad.
  final String tamanoTexto;
  final bool altoContraste;

  UserModel({
    this.idUsuario,
    this.firebaseUid,
    required this.nombre,
    required this.correo,
    this.contrasena,
    required this.ingresoFijoMensual,
    required this.fechaRegistro,
    this.notificacionesActivas = true,
    this.notificacionesMetas = true,
    this.notificacionesDeudas = true,
    this.notificacionesObligaciones = true,
    this.tamanoTexto = 'normal',
    this.altoContraste = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'id_usuario': idUsuario,
      'firebase_uid': firebaseUid,
      'nombre': nombre,
      'correo': correo,
      'contrasena': contrasena,
      'ingreso_fijo_mensual': ingresoFijoMensual,
      'fecha_registro': fechaRegistro,
      'notificaciones_activas': notificacionesActivas ? 1 : 0,
      'notificaciones_metas': notificacionesMetas ? 1 : 0,
      'notificaciones_deudas': notificacionesDeudas ? 1 : 0,
      'notificaciones_obligaciones': notificacionesObligaciones ? 1 : 0,
      'tamano_texto': tamanoTexto,
      'alto_contraste': altoContraste ? 1 : 0,
    };
  }

  factory UserModel.fromMap(Map<String, dynamic> map) {
    return UserModel(
      idUsuario: map['id_usuario'],
      firebaseUid: map['firebase_uid'],
      nombre: map['nombre'],
      correo: map['correo'],
      contrasena: map['contrasena'],
      ingresoFijoMensual: (map['ingreso_fijo_mensual'] ?? 0).toDouble(),
      fechaRegistro: map['fecha_registro'],

      // Convierte los valores de SQLite a booleanos.
      notificacionesActivas:
          map['notificaciones_activas'] == 1 ||
          map['notificaciones_activas'] == true,
      notificacionesMetas:
          map['notificaciones_metas'] == 1 ||
          map['notificaciones_metas'] == true,
      notificacionesDeudas:
          map['notificaciones_deudas'] == 1 ||
          map['notificaciones_deudas'] == true,
      notificacionesObligaciones:
          map['notificaciones_obligaciones'] == 1 ||
          map['notificaciones_obligaciones'] == true,

      // Recupera las preferencias de accesibilidad.
      tamanoTexto: map['tamano_texto'] ?? 'normal',
      altoContraste:
          map['alto_contraste'] == 1 || map['alto_contraste'] == true,
    );
  }

  /// Crea una copia del usuario modificando únicamente
  /// los campos enviados como parámetro.
  UserModel copyWith({
    int? idUsuario,
    String? firebaseUid,
    String? nombre,
    String? correo,
    String? contrasena,
    double? ingresoFijoMensual,
    String? fechaRegistro,
    bool? notificacionesActivas,
    bool? notificacionesMetas,
    bool? notificacionesDeudas,
    bool? notificacionesObligaciones,
    String? tamanoTexto,
    bool? altoContraste,
  }) {
    return UserModel(
      idUsuario: idUsuario ?? this.idUsuario,
      firebaseUid: firebaseUid ?? this.firebaseUid,
      nombre: nombre ?? this.nombre,
      correo: correo ?? this.correo,
      contrasena: contrasena ?? this.contrasena,
      ingresoFijoMensual: ingresoFijoMensual ?? this.ingresoFijoMensual,
      fechaRegistro: fechaRegistro ?? this.fechaRegistro,
      notificacionesActivas:
          notificacionesActivas ?? this.notificacionesActivas,
      notificacionesMetas: notificacionesMetas ?? this.notificacionesMetas,
      notificacionesDeudas: notificacionesDeudas ?? this.notificacionesDeudas,
      notificacionesObligaciones:
          notificacionesObligaciones ?? this.notificacionesObligaciones,
      tamanoTexto: tamanoTexto ?? this.tamanoTexto,
      altoContraste: altoContraste ?? this.altoContraste,
    );
  }
}
