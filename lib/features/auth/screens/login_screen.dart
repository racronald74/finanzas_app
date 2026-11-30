import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/auth_provider.dart';
import '../../../data/services/remembered_email_service.dart';
import '../../../shared/widgets/custom_button.dart';
import '../../../shared/widgets/custom_text_field.dart';
import '../../main/screens/main_screen.dart';
import 'register_screen.dart';

// Pantalla de inicio de sesión para ingresar a la aplicación.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _correoController = TextEditingController();
  final TextEditingController _contrasenaController = TextEditingController();
  final TextEditingController _resetCorreoController = TextEditingController();
  final TextEditingController _resetContrasenaController =
      TextEditingController();

  // Servicio encargado de administrar los correos recordados.
  final RememberedEmailService _rememberedEmailService =
      RememberedEmailService();

  List<String> _rememberedEmails = [];

  bool _obscurePassword = true;
  bool _rememberEmail = false;

  @override
  void initState() {
    super.initState();
    _loadRememberedEmails();
  }

  @override
  void dispose() {
    _correoController.dispose();
    _contrasenaController.dispose();
    _resetCorreoController.dispose();
    _resetContrasenaController.dispose();
    super.dispose();
  }

  // Carga los correos recordados y muestra el último utilizado.
  Future<void> _loadRememberedEmails() async {
    final emails = await _rememberedEmailService.getRememberedEmails();

    if (!mounted) return;

    setState(() {
      _rememberedEmails = emails;

      // Selecciona automáticamente el último correo guardado.
      if (emails.isNotEmpty) {
        _correoController.text = emails.last;
        _rememberEmail = true;
      }
    });
  }

  // Selecciona un correo de la lista y completa el campo.
  void _selectEmail(String email) {
    setState(() {
      _correoController.text = email;
      _rememberEmail = true;
    });
  }

  // Elimina un correo recordado.
  Future<void> _removeRememberedEmail(String email) async {
    await _rememberedEmailService.removeEmail(email);

    if (!mounted) return;

    await _loadRememberedEmails();

    if (_correoController.text.trim().toLowerCase() == email.toLowerCase()) {
      setState(() {
        _rememberEmail = false;
      });
    }
  }

  // Muestra los correos recordados en un menú desplegable.
  Widget _buildRememberedEmailsMenu() {
    return PopupMenuButton<String>(
      tooltip: 'Ver correos recordados',
      icon: const Icon(Icons.arrow_drop_down),
      enabled: _rememberedEmails.isNotEmpty,
      onSelected: _selectEmail,
      itemBuilder: (context) {
        return _rememberedEmails.map((email) {
          return PopupMenuItem<String>(
            value: email,
            child: Row(
              children: [
                const Icon(Icons.email_outlined, size: 20),
                const SizedBox(width: 10),
                Expanded(child: Text(email, overflow: TextOverflow.ellipsis)),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 20),
                  tooltip: 'Eliminar correo',
                  onPressed: () {
                    Navigator.pop(context);
                    _removeRememberedEmail(email);
                  },
                ),
              ],
            ),
          );
        }).toList();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Iniciar sesion')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            CustomTextField(
              controller: _correoController,
              label: 'Correo',
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              prefixIcon: const Icon(Icons.email),
              suffixIcon: _buildRememberedEmailsMenu(),
            ),
            const SizedBox(height: 16),
            CustomTextField(
              controller: _contrasenaController,
              label: 'Contrasena',
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              onSubmitted: _login,
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword ? Icons.visibility_off : Icons.visibility,
                ),
                onPressed: () {
                  setState(() {
                    _obscurePassword = !_obscurePassword;
                  });
                },
              ),
            ),

            // Permite recordar el correo después de un acceso exitoso.
            CheckboxListTile(
              value: _rememberEmail,
              onChanged: (value) {
                setState(() {
                  _rememberEmail = value ?? false;
                });
              },
              title: const Text('Recordar correo'),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            ),
            const SizedBox(height: 24),
            CustomButton(
              text: 'Iniciar sesion',
              isLoading: authProvider.isLoading,
              onPressed: authProvider.isLoading ? null : _login,
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: _showResetPasswordDialog,
              child: const Text('Olvide mi contrasena'),
            ),
            TextButton(
              onPressed: () async {
                final registered = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => const RegisterScreen()),
                );

                // Actualiza la lista si se registró un correo recordado.
                if (registered == true) {
                  await _loadRememberedEmails();
                }
              },
              child: const Text('No tienes cuenta? Registrate'),
            ),
          ],
        ),
      ),
    );
  }

  // Realiza la autenticación y guarda el correo si corresponde.
  Future<void> _login() async {
    final success = await Provider.of<AuthProvider>(context, listen: false)
        .login(
          correo: _correoController.text,
          contrasena: _contrasenaController.text,
        );

    if (!mounted) return;

    if (success) {
      // Guarda el correo si el usuario seleccionó recordarlo.
      if (_rememberEmail) {
        await _rememberedEmailService.addEmail(_correoController.text);
      }

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const MainScreen()),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Correo o contrasena incorrectos')),
    );
  }

  // Muestra el formulario para recuperar la contraseña.
  Future<void> _showResetPasswordDialog() async {
    _resetCorreoController.text = _correoController.text.trim();
    _resetContrasenaController.clear();

    final shouldReset = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Recuperar contrasena'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _resetCorreoController,
                decoration: const InputDecoration(labelText: 'Correo'),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _resetContrasenaController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Nueva contrasena',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Actualizar'),
            ),
          ],
        );
      },
    );

    if (shouldReset != true) return;
    if (!mounted) return;

    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    await authProvider.resetPassword(
      correo: _resetCorreoController.text,
      nuevaContrasena: _resetContrasenaController.text,
    );

    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(authProvider.message)));

    if (authProvider.message == 'Contrasena actualizada correctamente') {
      _correoController.text = _resetCorreoController.text.trim();
      _contrasenaController.text = _resetContrasenaController.text.trim();
    }
  }
}
