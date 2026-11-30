import 'package:shared_preferences/shared_preferences.dart';

// Servicio encargado de administrar los correos recordados en el dispositivo.
class RememberedEmailService {
  // Clave utilizada para almacenar la lista de correos.
  static const String _emailsKey = 'remembered_emails';

  // Claves utilizadas por la versión anterior del almacenamiento.
  static const String _oldRememberKey = 'remember_email';
  static const String _oldEmailKey = 'remembered_email';

  // Obtiene los correos guardados y migra el correo anterior si es necesario.
  Future<List<String>> getRememberedEmails() async {
    final prefs = await SharedPreferences.getInstance();

    // Comprueba si ya existe la lista nueva.
    if (!prefs.containsKey(_emailsKey)) {
      final remember = prefs.getBool(_oldRememberKey) ?? false;
      final oldEmail = prefs.getString(_oldEmailKey)?.trim() ?? '';

      // Conserva el correo guardado con la implementación anterior.
      final emails = <String>[];

      if (remember && oldEmail.isNotEmpty) {
        emails.add(oldEmail);
      }

      await prefs.setStringList(_emailsKey, emails);

      // Elimina las claves anteriores después de migrar.
      await prefs.remove(_oldRememberKey);
      await prefs.remove(_oldEmailKey);
    }

    // Devuelve la lista almacenada.
    return prefs.getStringList(_emailsKey) ?? [];
  }

  // Agrega el correo y lo coloca al final para identificar el último utilizado.
  Future<void> addEmail(String email) async {
    final normalizedEmail = email.trim().toLowerCase();

    if (normalizedEmail.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final emails = await getRememberedEmails();

    // Elimina el correo si ya existe para evitar duplicados.
    emails.removeWhere(
      (savedEmail) => savedEmail.toLowerCase() == normalizedEmail,
    );

    // Lo agrega al final como el último correo utilizado.
    emails.add(normalizedEmail);

    await prefs.setStringList(_emailsKey, emails);
  }

  // Elimina un correo específico de la lista.
  Future<void> removeEmail(String email) async {
    final prefs = await SharedPreferences.getInstance();
    final emails = await getRememberedEmails();

    emails.removeWhere(
      (savedEmail) => savedEmail.toLowerCase() == email.trim().toLowerCase(),
    );

    await prefs.setStringList(_emailsKey, emails);
  }
}
