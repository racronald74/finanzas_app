import 'package:sqflite/sqflite.dart';

import '../database/database_helper.dart';
import '../models/user_model.dart';

// Repositorio de usuarios para manejar las operaciones relacionadas con la base de datos.
class UserRepository {
  final DatabaseHelper _databaseHelper = DatabaseHelper.instance;

  Future<int> insertUser(UserModel user) async {
    final Database db = await _databaseHelper.database;

    return db.insert('usuario', user.toMap());
  }

  /// Recupera el perfil local existente o crea uno si es la primera ejecución.
  Future<UserModel> getOrCreateLocalUser() async {
    final Database db = await _databaseHelper.database;

    // Busca el primer perfil registrado en la base de datos.
    final users = await db.query(
      'usuario',
      orderBy: 'id_usuario ASC',
      limit: 1,
    );

    // Si existe un perfil, lo devuelve sin modificarlo.
    if (users.isNotEmpty) {
      return UserModel.fromMap(users.first);
    }

    // Construye el perfil inicial para el funcionamiento local.
    final localUser = UserModel(
      nombre: 'Usuario',
      correo: 'usuario_local@finanzasapp.local',
      contrasena: '',
      ingresoFijoMensual: 0,
      fechaRegistro: DateTime.now().toIso8601String(),
    );

    // Guarda el perfil y obtiene su identificador en SQLite.
    final idUsuario = await db.insert('usuario', localUser.toMap());

    // Recupera y devuelve el perfil recién creado.
    final createdUser = await getUserById(idUsuario);

    if (createdUser == null) {
      throw Exception('No fue posible crear el perfil local.');
    }

    return createdUser;
  }

  /// Elimina el perfil y todos sus datos locales asociados.
  ///
  /// La eliminación se delega a DatabaseHelper para mantener
  /// las operaciones dentro de una única transacción SQLite.
  Future<void> deleteUserData(int idUsuario) async {
    await _databaseHelper.deleteUserData(idUsuario);
  }

  Future<UserModel?> getUserByEmail(String email) async {
    final Database db = await _databaseHelper.database;

    final result = await db.query(
      'usuario',
      where: 'correo = ?',
      whereArgs: [email.trim().toLowerCase()],
      limit: 1,
    );

    if (result.isEmpty) return null;

    return UserModel.fromMap(result.first);
  }

  /// Obtiene un usuario mediante su identificador.
  Future<UserModel?> getUserById(int idUsuario) async {
    final Database db = await _databaseHelper.database;

    // Busca el usuario correspondiente al identificador.
    final result = await db.query(
      'usuario',
      where: 'id_usuario = ?',
      whereArgs: [idUsuario],
      limit: 1,
    );

    // Devuelve null si el usuario no existe.
    if (result.isEmpty) return null;

    return UserModel.fromMap(result.first);
  }

  /// Busca un usuario local mediante su UID de Firebase.
  Future<UserModel?> getUserByFirebaseUid(String firebaseUid) async {
    final Database db = await _databaseHelper.database;

    final result = await db.query(
      'usuario',
      where: 'firebase_uid = ?',
      whereArgs: [firebaseUid],
      limit: 1,
    );

    // Devuelve null si no existe un perfil asociado al UID.
    if (result.isEmpty) return null;

    return UserModel.fromMap(result.first);
  }

  /// Asocia un perfil local existente con una cuenta de Firebase.
  Future<int> updateFirebaseUid({
    required int idUsuario,
    required String firebaseUid,
  }) async {
    final Database db = await _databaseHelper.database;

    return db.update(
      'usuario',
      {'firebase_uid': firebaseUid},
      where: 'id_usuario = ?',
      whereArgs: [idUsuario],
    );
  }

  Future<int> updateUser(Map<String, dynamic> user) async {
    final db = await _databaseHelper.database;

    return db.update(
      'usuario',
      user,
      where: 'id_usuario = ?',
      whereArgs: [user['id_usuario']],
    );
  }

  /// Actualiza las preferencias generales e individuales
  /// de notificaciones de un usuario.
  Future<int> updateNotificationPreferences({
    required int idUsuario,
    required bool notificacionesActivas,
    required bool notificacionesMetas,
    required bool notificacionesDeudas,
    required bool notificacionesObligaciones,
  }) async {
    final db = await _databaseHelper.database;

    // Guarda las preferencias como valores enteros en SQLite.
    return db.update(
      'usuario',
      {
        'notificaciones_activas': notificacionesActivas ? 1 : 0,
        'notificaciones_metas': notificacionesMetas ? 1 : 0,
        'notificaciones_deudas': notificacionesDeudas ? 1 : 0,
        'notificaciones_obligaciones': notificacionesObligaciones ? 1 : 0,
      },
      where: 'id_usuario = ?',
      whereArgs: [idUsuario],
    );
  }

  /// Actualiza las preferencias de accesibilidad de un usuario.
  Future<int> updateAccessibilityPreferences({
    required int idUsuario,
    required String tamanoTexto,
    required bool altoContraste,
  }) async {
    final db = await _databaseHelper.database;

    // Guarda las preferencias utilizando los tipos compatibles con SQLite.
    return db.update(
      'usuario',
      {'tamano_texto': tamanoTexto, 'alto_contraste': altoContraste ? 1 : 0},
      where: 'id_usuario = ?',
      whereArgs: [idUsuario],
    );
  }

  Future<int> updatePassword({
    required int idUsuario,
    required String nuevaContrasena,
  }) async {
    final db = await _databaseHelper.database;

    return db.update(
      'usuario',
      {'contrasena': nuevaContrasena},
      where: 'id_usuario = ?',
      whereArgs: [idUsuario],
    );
  }

  Future<int> updatePasswordByEmail({
    required String correo,
    required String nuevaContrasena,
  }) async {
    final db = await _databaseHelper.database;

    return db.update(
      'usuario',
      {'contrasena': nuevaContrasena},
      where: 'correo = ?',
      whereArgs: [correo.trim().toLowerCase()],
    );
  }

  /// Actualiza el ingreso fijo actual y registra
  /// el nuevo valor en el historial mensual.
  Future<int> updateFixedIncome({
    required int idUsuario,
    required double ingresoFijoMensual,
  }) async {
    final db = await _databaseHelper.database;

    return db.transaction((txn) async {
      // Actualiza el valor vigente del ingreso fijo.
      final updatedRows = await txn.update(
        'usuario',
        {'ingreso_fijo_mensual': ingresoFijoMensual},
        where: 'id_usuario = ?',
        whereArgs: [idUsuario],
      );

      if (updatedRows == 0) {
        return 0;
      }

      // Registra el nuevo valor desde el primer día
      // del mes en el que se realiza la modificación.
      final currentDate = DateTime.now();
      final periodStart = DateTime(currentDate.year, currentDate.month, 1);

      await txn.insert('ingreso_fijo_historico', {
        'id_usuario': idUsuario,
        'monto': ingresoFijoMensual,
        'fecha_inicio': periodStart.toIso8601String(),
      });

      return updatedRows;
    });
  }

  Future<int> updateLastAccess(int idUsuario) async {
    final db = await _databaseHelper.database;

    return db.update(
      'usuario',
      {'ultimo_acceso': DateTime.now().toIso8601String()},
      where: 'id_usuario = ?',
      whereArgs: [idUsuario],
    );
  }
}
