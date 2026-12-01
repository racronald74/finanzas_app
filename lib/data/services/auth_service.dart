import 'package:firebase_auth/firebase_auth.dart';
import 'package:sqflite/sqflite.dart';

import '../models/user_model.dart';
import '../repositories/user_repository.dart';

import 'package:flutter/foundation.dart';

// Servicio de autenticación y administración de perfiles locales.
class AuthService {
  // Permite recibir FirebaseAuth simulado durante las pruebas.
  AuthService({FirebaseAuth? firebaseAuth})
    : _firebaseAuthInstance = firebaseAuth;

  // Repositorio encargado de administrar los perfiles locales.
  final UserRepository _userRepository = UserRepository();

  // Instancia opcional de Firebase Authentication.
  final FirebaseAuth? _firebaseAuthInstance;

  // Utiliza Firebase real cuando no se proporciona una instancia simulada.
  FirebaseAuth get _firebaseAuth =>
      _firebaseAuthInstance ?? FirebaseAuth.instance;

  /// Registra una cuenta en Firebase y crea su perfil local en SQLite.
  Future<String> registerUser({
    required String nombre,
    required String correo,
    required String contrasena,
  }) async {
    final normalizedName = nombre.trim();
    final normalizedEmail = correo.trim().toLowerCase();
    final normalizedPassword = contrasena.trim();

    if (normalizedName.isEmpty) {
      return 'Ingrese su nombre';
    }

    if (!_isValidEmail(normalizedEmail)) {
      return 'Ingrese un correo valido';
    }

    if (!_isValidPassword(normalizedPassword)) {
      return 'La contrasena debe tener al menos 8 caracteres';
    }

    UserCredential? credential;

    try {
      // Crea la cuenta de autenticación en Firebase.
      credential = await _firebaseAuth.createUserWithEmailAndPassword(
        email: normalizedEmail,
        password: normalizedPassword,
      );

      final firebaseUser = credential.user;

      if (firebaseUser == null) {
        return 'No fue posible crear la cuenta';
      }

      // Guarda el nombre en el perfil de Firebase.
      await firebaseUser.updateDisplayName(normalizedName);

      // Crea el perfil local asociado al UID de Firebase.
      final user = UserModel(
        nombre: normalizedName,
        correo: normalizedEmail,
        firebaseUid: firebaseUser.uid,
        // Firebase administra la contraseña; SQLite conserva un valor vacío
        // únicamente para cumplir la restricción NOT NULL de la tabla.
        contrasena: '',
        ingresoFijoMensual: 0,
        fechaRegistro: DateTime.now().toIso8601String(),
      );

      await _userRepository.insertUser(user);

      return 'Usuario registrado correctamente';
    } on FirebaseAuthException catch (e) {
      // Devuelve mensajes específicos de Firebase.
      switch (e.code) {
        case 'email-already-in-use':
          return 'El correo ya esta registrado';
        case 'invalid-email':
          return 'El correo no es valido';
        case 'weak-password':
          return 'La contrasena es demasiado debil';
        case 'network-request-failed':
          return 'No se pudo conectar con el servidor';
        default:
          return 'Error al registrar la cuenta: ${e.message ?? e.code}';
      }
    } catch (e, stackTrace) {
      // Muestra el error original para identificar el problema en SQLite.
      debugPrint('ERROR AL GUARDAR PERFIL LOCAL: $e');
      debugPrint('DETALLES DEL ERROR: $stackTrace');

      // Elimina la cuenta Firebase si falló la creación del perfil local.
      if (credential?.user != null) {
        try {
          await credential!.user!.delete();
          debugPrint('Cuenta Firebase eliminada correctamente.');
        } catch (deleteError) {
          debugPrint('ERROR AL ELIMINAR CUENTA FIREBASE: $deleteError');
        }
      }

      return 'No fue posible guardar el perfil local';
    }
  }

  Future<UserModel?> login({
    required String correo,
    required String contrasena,
  }) async {
    // Normaliza el correo y la contraseña.
    final normalizedEmail = correo.trim().toLowerCase();
    final normalizedPassword = contrasena.trim();

    try {
      // Firebase valida las credenciales del usuario.
      final credential = await _firebaseAuth.signInWithEmailAndPassword(
        email: normalizedEmail,
        password: normalizedPassword,
      );

      // Obtiene el UID de la cuenta autenticada.
      final firebaseUser = credential.user;

      if (firebaseUser == null) {
        return null;
      }

      // Busca el perfil local asociado a la cuenta de Firebase.
      final user = await _userRepository.getUserByFirebaseUid(firebaseUser.uid);

      // Si no existe el perfil local, cierra la sesión de Firebase.
      if (user == null) {
        await _firebaseAuth.signOut();
        debugPrint('No existe un perfil local para el UID autenticado.');
        return null;
      }

      // Actualiza la fecha del último acceso.
      await _userRepository.updateLastAccess(user.idUsuario!);

      // Devuelve el perfil local del usuario autenticado.
      return user;
    } on FirebaseAuthException catch (e) {
      // Registra el código del error para facilitar su diagnóstico.
      debugPrint('ERROR DE AUTENTICACIÓN FIREBASE: ${e.code}');
      return null;
    } catch (e, stackTrace) {
      // Registra errores diferentes a los de autenticación.
      debugPrint('ERROR AL INICIAR SESIÓN: $e');
      debugPrint('$stackTrace');
      return null;
    }
  }

  // Envía un correo electrónico para restablecer la contraseña mediante Firebase.
  Future<String> resetPassword({required String correo}) async {
    // Normaliza el correo antes de validarlo y enviarlo.
    final normalizedEmail = correo.trim().toLowerCase();

    // Comprueba que el correo tenga un formato válido.
    if (!_isValidEmail(normalizedEmail)) {
      return 'Ingrese un correo electrónico válido';
    }

    try {
      // Solicita a Firebase el envío del enlace de recuperación.
      await _firebaseAuth.sendPasswordResetEmail(email: normalizedEmail);

      // No revela si el correo está registrado en la aplicación.
      return 'Si existe una cuenta asociada a este correo, recibirás un mensaje con las instrucciones para restablecer tu contraseña.';
    } on FirebaseAuthException catch (e) {
      // Gestiona los errores conocidos de Firebase.
      switch (e.code) {
        case 'invalid-email':
          return 'El formato del correo electrónico no es válido';

        case 'too-many-requests':
          return 'Se han realizado demasiadas solicitudes. Inténtalo más tarde';

        case 'network-request-failed':
          return 'No se pudo conectar. Comprueba tu conexión a internet';

        default:
          return 'No fue posible procesar la solicitud. Inténtalo más tarde';
      }
    } catch (e) {
      // Gestiona cualquier otro error inesperado.
      return 'Ocurrió un error al solicitar la recuperación de contraseña';
    }
  }

  /// Actualiza los datos personales del usuario.
  /// Comprueba que el correo no esté registrado por otra cuenta.
  Future<String?> updateUser({
    required int idUsuario,
    required String nombre,
    required String correo,
  }) async {
    final normalizedName = nombre.trim();
    final normalizedEmail = correo.trim().toLowerCase();

    // Valida el nombre.
    if (normalizedName.isEmpty) {
      return 'Ingrese su nombre';
    }

    // Valida el formato del correo.
    if (!_isValidEmail(normalizedEmail)) {
      return 'Ingrese un correo válido';
    }

    // Comprueba si el correo pertenece a otro usuario.
    final existingUser = await _userRepository.getUserByEmail(normalizedEmail);

    if (existingUser != null && existingUser.idUsuario != idUsuario) {
      return 'El correo ya está registrado por otro usuario';
    }

    try {
      // Guarda los cambios en SQLite.
      final result = await _userRepository.updateUser({
        'id_usuario': idUsuario,
        'nombre': normalizedName,
        'correo': normalizedEmail,
      });

      return result > 0 ? null : 'No fue posible actualizar los datos';
    } on DatabaseException catch (e) {
      // Controla posibles conflictos con la restricción UNIQUE.
      if (e.toString().contains('UNIQUE constraint failed')) {
        return 'El correo ya está registrado por otro usuario';
      }

      return 'Ocurrió un error al actualizar los datos';
    }
  }

  /// Cambia la contraseña del usuario autenticado en Firebase.
  Future<String?> updatePassword({
    required String contrasenaActual,
    required String nuevaContrasena,
  }) async {
    // Obtiene el usuario que mantiene la sesión activa en Firebase.
    final firebaseUser = _firebaseAuth.currentUser;

    // Comprueba que exista un usuario autenticado.
    if (firebaseUser == null || firebaseUser.email == null) {
      return 'No hay un usuario autenticado';
    }

    // Valida la longitud de la nueva contraseña.
    if (!_isValidPassword(nuevaContrasena)) {
      return 'La nueva contraseña debe tener al menos 8 caracteres';
    }

    try {
      // Construye las credenciales con el correo y la contraseña actual.
      final credential = EmailAuthProvider.credential(
        email: firebaseUser.email!,
        password: contrasenaActual,
      );

      // Verifica la identidad del usuario antes de cambiar la contraseña.
      await firebaseUser.reauthenticateWithCredential(credential);

      // Actualiza la contraseña directamente en Firebase.
      await firebaseUser.updatePassword(nuevaContrasena);

      // Indica que la operación terminó correctamente.
      return null;
    } on FirebaseAuthException catch (e) {
      // Gestiona los errores de autenticación.
      switch (e.code) {
        case 'wrong-password':
        case 'invalid-credential':
          return 'La contraseña actual es incorrecta';

        case 'weak-password':
          return 'La nueva contraseña es demasiado débil';

        case 'requires-recent-login':
          return 'Debes iniciar sesión nuevamente para realizar este cambio';

        case 'network-request-failed':
          return 'Comprueba tu conexión a internet e inténtalo nuevamente';

        default:
          return 'No fue posible cambiar la contraseña';
      }
    } catch (e) {
      // Controla errores inesperados.
      debugPrint('Error al cambiar la contraseña: $e');
      return 'Ocurrió un error al cambiar la contraseña';
    }
  }

  Future<bool> updateFixedIncome({
    required int idUsuario,
    required double ingresoFijoMensual,
  }) async {
    if (ingresoFijoMensual < 0) {
      return false;
    }

    final result = await _userRepository.updateFixedIncome(
      idUsuario: idUsuario,
      ingresoFijoMensual: ingresoFijoMensual,
    );

    return result > 0;
  }

  bool _isValidEmail(String value) {
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value);
  }

  bool _isValidPassword(String value) {
    return value.trim().length >= 8;
  }

  /// Cierra la sesión del usuario en Firebase.
  Future<void> logout() async {
    await _firebaseAuth.signOut();
  }

  /// Recupera el perfil local del usuario con sesión activa en Firebase.
  Future<UserModel?> restoreSession() async {
    try {
      // Consulta el usuario que mantiene autenticado Firebase.
      final firebaseUser = _firebaseAuth.currentUser;

      // Si no existe una sesión activa, no hay usuario que recuperar.
      if (firebaseUser == null) {
        return null;
      }

      // Busca el perfil local asociado al UID de Firebase.
      final user = await _userRepository.getUserByFirebaseUid(firebaseUser.uid);

      // Si no existe el perfil local, cierra la sesión.
      if (user == null) {
        await _firebaseAuth.signOut();
        return null;
      }

      // Devuelve el perfil recuperado.
      return user;
    } catch (e, stackTrace) {
      // Registra cualquier error durante la recuperación.
      debugPrint('ERROR AL RESTAURAR SESIÓN: $e');
      debugPrint('$stackTrace');
      return null;
    }
  }
}
