import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:finanzas_app/main.dart';
import 'package:finanzas_app/features/main/screens/main_screen.dart';

import 'package:finanzas_app/data/services/password_hasher.dart';
import 'package:finanzas_app/data/models/income_model.dart';

import 'package:finanzas_app/providers/local_profile_provider.dart';
import 'package:finanzas_app/providers/income_provider.dart';
import 'package:finanzas_app/providers/fixed_income_provider.dart';
import 'package:finanzas_app/providers/expense_provider.dart';
import 'package:finanzas_app/providers/budget_provider.dart';
// Provider encargado de administrar los datos del Dashboard.
import 'package:finanzas_app/features/dashboard/providers/dashboard_provider.dart';
import 'package:finanzas_app/providers/goal_provider.dart';
import 'package:finanzas_app/providers/contribution_provider.dart';
import 'package:finanzas_app/providers/obligation_provider.dart';
import 'package:finanzas_app/providers/debt_provider.dart';
import 'package:finanzas_app/providers/report_provider.dart';
import 'package:finanzas_app/providers/notification_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// Simula el perfil local sin acceder a SQLite ni a servicios nativos.
class FakeLocalProfileProvider extends LocalProfileProvider {
  @override
  Future<void> initialize() async {
    // La inicialización termina inmediatamente durante la prueba.
  }

  @override
  get currentUser => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Inicializa SQLite FFI para permitir el acceso a la base de datos
  // durante las pruebas automatizadas.
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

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

  testWidgets('La aplicación inicia en la pantalla principal', (
    WidgetTester tester,
  ) async {
    // Registra los proveedores necesarios para construir MainScreen.
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<LocalProfileProvider>(
            create: (_) => FakeLocalProfileProvider(),
          ),
          ChangeNotifierProvider(create: (_) => IncomeProvider()),
          ChangeNotifierProvider(create: (_) => FixedIncomeProvider()),
          ChangeNotifierProvider(create: (_) => ExpenseProvider()),
          ChangeNotifierProvider(create: (_) => BudgetProvider()),
          ChangeNotifierProvider(create: (_) => DashboardProvider()),
          ChangeNotifierProvider(create: (_) => GoalProvider()),
          ChangeNotifierProvider(create: (_) => ContributionProvider()),
          ChangeNotifierProvider(create: (_) => ObligationProvider()),
          ChangeNotifierProvider(create: (_) => DebtProvider()),
          ChangeNotifierProvider(create: (_) => ReportProvider()),
          ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ],
        child: const MyApp(),
      ),
    );

    // Procesa la inicialización simulada del perfil local.
    await tester.pump();

    // Comprueba que se muestra la pantalla principal.
    expect(find.byType(MainScreen), findsOneWidget);
  });
}
