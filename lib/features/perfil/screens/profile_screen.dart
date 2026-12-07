import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/local_profile_provider.dart';

import '../../../data/services/backup_service.dart';

/// Pantalla para consultar y actualizar los datos personales.
class ProfileScreen extends StatefulWidget {
  // Callback para actualizar los Providers después de restaurar un backup.
  final Future<void> Function()? onBackupRestored;

  // Callback para actualizar la aplicación después de eliminar los datos.
  final Future<void> Function()? onUserDataDeleted;

  const ProfileScreen({
    super.key,
    this.onBackupRestored,
    this.onUserDataDeleted,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  // Controladores de los campos editables.
  late final TextEditingController _nombreController;
  late final TextEditingController _correoController;

  // Controla el estado de la exportación.
  bool _isExportingBackup = false;

  // Controla el estado de la selección del respaldo.
  bool _isImportingBackup = false;

  // Controla el estado de la eliminación de datos.
  bool _isDeletingData = false;

  /// Solicita una contraseña y genera la copia de seguridad.
  Future<void> _exportBackup(int idUsuario) async {
    // Variables para almacenar las contraseñas ingresadas.
    String password = '';
    String confirmPassword = '';

    try {
      // Muestra el diálogo para solicitar la contraseña.
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            // Permite desplazar el contenido cuando aparece el teclado.
            scrollable: true,
            title: const Text('Crear copia de seguridad'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Define una contraseña para proteger tu respaldo. '
                  'La necesitarás para restaurarlo.',
                ),
                const SizedBox(height: 16),

                // Campo para ingresar la contraseña.
                TextField(
                  obscureText: true,
                  onChanged: (value) {
                    password = value;
                  },
                  decoration: const InputDecoration(
                    labelText: 'Contraseña del respaldo',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),

                // Campo para confirmar la contraseña.
                TextField(
                  obscureText: true,
                  onChanged: (value) {
                    confirmPassword = value;
                  },
                  decoration: const InputDecoration(
                    labelText: 'Confirmar contraseña',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
            actions: [
              // Cancela la operación.
              TextButton(
                onPressed: () {
                  FocusScope.of(dialogContext).unfocus();
                  Navigator.pop(dialogContext, false);
                },
                child: const Text('Cancelar'),
              ),

              // Valida las contraseñas antes de continuar.
              ElevatedButton(
                onPressed: () {
                  if (password.isEmpty || confirmPassword.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Completa los dos campos de contraseña.'),
                      ),
                    );
                    return;
                  }

                  if (password != confirmPassword) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Las contraseñas no coinciden.'),
                      ),
                    );
                    return;
                  }

                  // Cierra el diálogo y confirma la operación.
                  FocusScope.of(dialogContext).unfocus();
                  Navigator.pop(dialogContext, true);
                },
                child: const Text('Continuar'),
              ),
            ],
          );
        },
      );

      // Si el usuario cancela, no continúa con la exportación.
      if (!mounted || confirmed != true) return;

      setState(() {
        _isExportingBackup = true;
      });

      // Genera y guarda el respaldo cifrado.
      final backupService = BackupService();

      final result = await backupService.exportBackup(
        idUsuario: idUsuario,
        password: password,
      );

      if (!mounted) return;

      // Informa el resultado de la operación.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result == null
                ? 'Exportación cancelada.'
                : 'Copia de seguridad guardada correctamente.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      // Informa si ocurrió un error durante la exportación.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al crear la copia de seguridad: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      // Restablece el estado del botón de exportación.
      if (mounted) {
        setState(() {
          _isExportingBackup = false;
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();

    // Obtiene los datos del perfil local.
    final user = context.read<LocalProfileProvider>().currentUser;

    _nombreController = TextEditingController(text: user?.nombre ?? '');
    _correoController = TextEditingController(text: user?.correo ?? '');
  }

  @override
  void dispose() {
    // Libera los controladores al cerrar la pantalla.
    _nombreController.dispose();
    _correoController.dispose();
    super.dispose();
  }

  /// Detecta si está activo el modo de alto contraste.
  bool _isHighContrast(BuildContext context) {
    return Theme.of(context).colorScheme.primary == const Color(0xFF003B8E);
  }

  /// Formatea la fecha de registro.
  String _formatDate(String value) {
    final date = DateTime.tryParse(value);

    if (date == null) return value;

    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }

  /// Guarda los cambios del perfil local.
  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    // Obtiene el proveedor del perfil local.
    final localProfileProvider = context.read<LocalProfileProvider>();

    final success = await localProfileProvider.updateProfile(
      nombre: _nombreController.text,
      correo: _correoController.text,
    );

    if (!mounted) return;

    // Muestra el resultado de la actualización.
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          localProfileProvider.message ??
              (success
                  ? 'Perfil actualizado correctamente.'
                  : 'No fue posible actualizar el perfil.'),
        ),
        backgroundColor: success ? Colors.green : Colors.red,
      ),
    );
  }

  /// Solicita confirmación y elimina todos los datos locales del usuario.
  Future<void> _deleteUserData() async {
    // Solicita confirmación antes de ejecutar la eliminación.
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          icon: const Icon(
            Icons.warning_amber_rounded,
            color: Colors.red,
            size: 48,
          ),
          title: const Text('Eliminar todos los datos'),
          content: const Text(
            'Esta acción eliminará permanentemente tus datos financieros '
            'almacenados en este dispositivo, incluyendo ingresos, gastos, '
            'presupuestos, metas, deudas y obligaciones.\n\n'
            'No podrás recuperar esta información desde la aplicación, '
            'salvo que tengas una copia de seguridad.\n\n'
            'Las copias de seguridad exportadas no serán eliminadas.\n\n'
            '¿Estás seguro de que deseas continuar?',
            textAlign: TextAlign.center,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Eliminar datos'),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true) return;

    setState(() {
      _isDeletingData = true;
    });

    // Conserva el ScaffoldMessenger para informar el resultado.
    final messenger = ScaffoldMessenger.of(context);

    try {
      // Ejecuta la eliminación desde el proveedor del perfil local.
      final provider = context.read<LocalProfileProvider>();
      final success = await provider.deleteCurrentUserData();

      if (!mounted) return;

      if (!success) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              provider.message ?? 'No fue posible eliminar los datos.',
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      // Actualiza los Providers y las pantallas de la aplicación.
      try {
        await widget.onUserDataDeleted?.call();
      } catch (e) {
        // La eliminación ya se completó; registra el error de actualización.
        debugPrint('Error al actualizar la aplicación: $e');
      }

      if (!mounted) return;

      // Cierra la pantalla de perfil.
      Navigator.pop(context);

      // Informa que la eliminación terminó correctamente.
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Todos los datos locales fueron eliminados.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      messenger.showSnackBar(
        SnackBar(
          content: Text('Error al eliminar los datos: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isDeletingData = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Obtiene el perfil local y observa sus cambios.
    final localProfileProvider = context.watch<LocalProfileProvider>();
    final user = localProfileProvider.currentUser;
    final highContrast = _isHighContrast(context);

    // Define los colores de los campos según el tema.
    final textColor = highContrast ? Colors.black : null;
    final borderColor = highContrast ? Colors.black : null;

    if (user == null) {
      return Scaffold(
        backgroundColor: highContrast ? Colors.white : null,
        appBar: AppBar(title: const Text('Datos personales')),
        body: Center(
          child: Text(
            'No hay un perfil local disponible',
            style: TextStyle(color: textColor),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: highContrast ? Colors.white : null,
      appBar: AppBar(
        title: const Text(
          'Datos personales',
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: const Color(0xFF3F6DB5),
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Encabezado del perfil.
              Center(
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 42,
                      backgroundColor: highContrast
                          ? const Color(0xFF003B8E)
                          : null,
                      foregroundColor: Colors.white,
                      child: const Icon(Icons.person, size: 46),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      user.nombre,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Información de tu cuenta',
                      style: TextStyle(color: textColor),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 30),

              // Campo editable del nombre.
              Text(
                'Nombre completo',
                style: TextStyle(fontWeight: FontWeight.w600, color: textColor),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _nombreController,
                textCapitalization: TextCapitalization.words,
                style: TextStyle(color: textColor),
                decoration: _buildInputDecoration(
                  icon: Icons.person_outline,
                  hint: 'Ingrese su nombre',
                  highContrast: highContrast,
                  borderColor: borderColor,
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'El nombre es obligatorio';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 20),

              // Campo editable del correo.
              Text(
                'Correo electrónico',
                style: TextStyle(fontWeight: FontWeight.w600, color: textColor),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _correoController,
                keyboardType: TextInputType.emailAddress,
                style: TextStyle(color: textColor),
                decoration: _buildInputDecoration(
                  icon: Icons.email_outlined,
                  hint: 'Ingrese su correo',
                  highContrast: highContrast,
                  borderColor: borderColor,
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'El correo es obligatorio';
                  }

                  final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

                  if (!emailRegex.hasMatch(value.trim())) {
                    return 'Ingrese un correo válido';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 30),

              // Datos informativos de la cuenta.
              Text(
                'Información de la cuenta',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
              ),

              const SizedBox(height: 12),

              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.calendar_today_outlined, color: textColor),
                title: Text(
                  'Fecha de registro',
                  style: TextStyle(color: textColor),
                ),
                subtitle: Text(
                  _formatDate(user.fechaRegistro),
                  style: TextStyle(color: textColor),
                ),
              ),

              Divider(
                color: highContrast ? Colors.black : null,
                thickness: highContrast ? 1.5 : null,
              ),

              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.account_balance_wallet_outlined,
                  color: textColor,
                ),
                title: Text(
                  'Ingreso fijo mensual',
                  style: TextStyle(color: textColor),
                ),
                subtitle: Text(
                  '\$ ${user.ingresoFijoMensual.toStringAsFixed(0)}',
                  style: TextStyle(color: textColor),
                ),
              ),

              // Sección para gestionar las copias de seguridad.
              Text(
                'Copia de seguridad',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
              ),

              const SizedBox(height: 8),

              Text(
                'Protege tus datos financieros creando una copia '
                'de seguridad cifrada.',
                style: TextStyle(color: textColor),
              ),

              const SizedBox(height: 12),

              // Botón para exportar los datos del usuario.
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _isExportingBackup
                      ? null
                      : () {
                          // Comprueba que el usuario tenga un identificador válido.
                          final idUsuario = user.idUsuario;

                          if (idUsuario != null) {
                            _exportBackup(idUsuario);
                          }
                        },
                  icon: _isExportingBackup
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.backup_outlined),
                  label: Text(
                    _isExportingBackup
                        ? 'Generando respaldo...'
                        : 'Crear copia de seguridad',
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // Botón para seleccionar un respaldo existente.
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _isImportingBackup || _isExportingBackup
                      ? null
                      : _selectBackupFile,
                  icon: _isImportingBackup
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.restore),
                  label: Text(
                    _isImportingBackup
                        ? 'Leyendo respaldo...'
                        : 'Seleccionar copia para restaurar',
                  ),
                ),
              ),

              // Sección para eliminar los datos locales.
              const SizedBox(height: 30),

              Text(
                'Eliminar datos locales',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.red,
                ),
              ),

              const SizedBox(height: 8),

              Text(
                'Elimina permanentemente toda tu información financiera '
                'almacenada en este dispositivo.',
                style: TextStyle(color: textColor),
              ),

              const SizedBox(height: 12),

              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed:
                      _isDeletingData ||
                          localProfileProvider.isLoading ||
                          _isExportingBackup ||
                          _isImportingBackup
                      ? null
                      : _deleteUserData,
                  icon: _isDeletingData
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.delete_forever_outlined),
                  label: Text(
                    _isDeletingData
                        ? 'Eliminando datos...'
                        : 'Eliminar todos los datos',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // Botón para guardar los cambios.
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: localProfileProvider.isLoading
                      ? null
                      : _saveProfile,
                  icon: localProfileProvider.isLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(
                    localProfileProvider.isLoading
                        ? 'Guardando...'
                        : 'Guardar cambios',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: highContrast
                        ? const Color(0xFF003B8E)
                        : const Color(0xFF3F6DB5),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Construye la decoración de los campos del formulario.
  InputDecoration _buildInputDecoration({
    required IconData icon,
    required String hint,
    required bool highContrast,
    Color? borderColor,
  }) {
    // Define el borde de los campos según el tema activo.
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: BorderSide(
        color: borderColor ?? Colors.grey,
        width: highContrast ? 1.5 : 1,
      ),
    );

    return InputDecoration(
      prefixIcon: Icon(icon, color: highContrast ? Colors.black : null),
      hintText: hint,
      hintStyle: TextStyle(color: highContrast ? Colors.black54 : null),
      border: border,
      enabledBorder: border,
      focusedBorder: highContrast
          ? border.copyWith(
              borderSide: const BorderSide(color: Color(0xFF003B8E), width: 2),
            )
          : null,
    );
  }

  /// Selecciona, descifra, valida y restaura una copia de seguridad.
  Future<void> _selectBackupFile() async {
    setState(() {
      _isImportingBackup = true;
    });

    // Controlador para la contraseña del respaldo.
    final passwordController = TextEditingController();

    try {
      // Permite seleccionar el archivo de respaldo.
      final backupService = BackupService();
      final backupContent = await backupService.selectBackupFile();

      if (!mounted) return;

      // Comprueba si el usuario canceló la selección.
      if (backupContent == null) return;

      // Solicita la contraseña utilizada al crear el respaldo.
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Restaurar copia de seguridad'),
            content: TextField(
              controller: passwordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Contraseña del respaldo',
                border: OutlineInputBorder(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: () {
                  if (passwordController.text.isEmpty) return;
                  Navigator.pop(dialogContext, true);
                },
                child: const Text('Continuar'),
              ),
            ],
          );
        },
      );

      if (!mounted || confirmed != true) return;

      // Descifra y valida el contenido del respaldo.
      final backupData = await backupService.decryptBackup(
        backupContent: backupContent,
        password: passwordController.text,
      );

      backupService.validateBackupData(backupData);

      if (!mounted) return;

      // Solicita confirmación antes de reemplazar los datos actuales.
      final restoreConfirmed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return AlertDialog(
            icon: const Icon(
              Icons.warning_amber_rounded,
              color: Colors.orange,
              size: 48,
            ),
            title: const Text('Confirmar restauración'),
            content: const Text(
              'Esta operación reemplazará los datos financieros actuales '
              'de tu cuenta por los contenidos en la copia de seguridad. '
              'Esta acción no se puede deshacer.\n\n'
              '¿Deseas continuar?',
              textAlign: TextAlign.center,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Restaurar'),
              ),
            ],
          );
        },
      );

      if (!mounted || restoreConfirmed != true) return;

      // Comprueba que exista un perfil local con ID válido.
      final user = context.read<LocalProfileProvider>().currentUser;
      final idUsuario = user?.idUsuario;

      if (idUsuario == null) {
        throw Exception('No se encontró un perfil local válido.');
      }

      // Restaura los datos del usuario dentro de una transacción.
      await backupService.restoreUserData(
        idUsuario: idUsuario,
        backupData: backupData,
      );

      if (!mounted) return;

      // Actualiza los Providers después de restaurar los datos en SQLite.
      try {
        await widget.onBackupRestored?.call();
      } catch (e) {
        // La restauración ya se completó; informa si falla la actualización visual.
        debugPrint('Error al actualizar los datos después de restaurar: $e');
      }

      if (!mounted) return;

      // Informa que la restauración terminó correctamente.
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return AlertDialog(
            icon: const Icon(
              Icons.check_circle_outline,
              color: Colors.green,
              size: 48,
            ),
            title: const Text('Restauración completada'),
            content: const Text(
              'Los datos de la copia de seguridad fueron restaurados '
              'correctamente.',
              textAlign: TextAlign.center,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Aceptar'),
              ),
            ],
          );
        },
      );
    } catch (e) {
      if (!mounted) return;

      // Identifica si el error corresponde a una contraseña incorrecta.
      final isIncorrectPassword = e.toString().contains(
        'SecretBoxAuthenticationError',
      );

      // Define un mensaje comprensible según el error.
      final errorMessage = isIncorrectPassword
          ? 'La contraseña ingresada es incorrecta. Verifica e intenta nuevamente.'
          : 'No fue posible completar la operación. Comprueba el respaldo e intenta nuevamente.';

      // Muestra el error en una ventana centrada.
      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            icon: const Icon(Icons.error_outline, color: Colors.red, size: 48),
            title: const Text('Error en la restauración'),
            content: Text(errorMessage, textAlign: TextAlign.center),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Aceptar'),
              ),
            ],
          );
        },
      );
    } finally {
      // Libera el controlador de contraseña.
      passwordController.dispose();

      // Restablece el estado del botón.
      if (mounted) {
        setState(() {
          _isImportingBackup = false;
        });
      }
    }
  }
}
