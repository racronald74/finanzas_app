import 'package:finanzas_app/data/services/password_hasher.dart';
import 'package:finanzas_app/data/models/income_model.dart';
import 'package:finanzas_app/main.dart';
import 'package:finanzas_app/providers/auth_provider.dart';
import 'package:finanzas_app/providers/income_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:finanzas_app/data/models/user_model.dart';
import 'package:finanzas_app/data/services/auth_service.dart';

// Servicio simulado para ejecutar las pruebas sin inicializar Firebase.
class FakeAuthService extends AuthService {
  @override
  Future<UserModel?> restoreSession() async {
    // Simula que no existe una sesión activa.
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('PasswordHasher stores a hash and verifies the original password', () {
    const password = 'contrasena-segura';

    final hash = PasswordHasher.hash(password);

    expect(hash, isNot(password));
    expect(hash.startsWith(r'pbkdf2$'), isTrue);
    expect(PasswordHasher.verify(password, hash), isTrue);
    expect(PasswordHasher.verify('otra-contrasena', hash), isFalse);
  });

  test('IncomeModel does not send null default columns to SQLite', () {
    final income = IncomeModel(
      descripcion: '',
      monto: 500000,
      fecha: DateTime(2026, 6, 18).toIso8601String(),
      tipo: 'ADICIONAL',
      idCategoria: 2,
      idUsuario: 1,
    );

    final map = income.toMap();

    expect(map.containsKey('fecha_registro'), isFalse);
    expect(map.containsKey('id_ingreso'), isFalse);
    expect(map['monto'], 500000);
  });

  testWidgets('App starts on the login screen', (WidgetTester tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            // Utiliza un servicio simulado para no depender de Firebase.
            create: (_) => AuthProvider(authService: FakeAuthService()),
          ),
          ChangeNotifierProvider(create: (_) => IncomeProvider()),
        ],
        child: const MyApp(),
      ),
    );

    // Permite ejecutar la restauración de sesión programada al iniciar MyApp.
    await tester.pump();

    // Procesa la actualización que muestra la pantalla de inicio de sesión.
    await tester.pump();

    // Comprueba que se muestra la pantalla de inicio de sesión.
    expect(find.text('Iniciar sesión'), findsWidgets);
    expect(find.text('Correo'), findsOneWidget);
    expect(find.text('Contraseña'), findsOneWidget);
    expect(find.text('No tienes cuenta? Regístrate'), findsOneWidget);
  });
}
