import 'dart:io';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/date_symbol_data_local.dart';

// Firebase
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';

// Providers
import 'providers/auth_provider.dart';
import 'providers/income_provider.dart';
import 'providers/expense_provider.dart';
import 'providers/budget_provider.dart';
import 'providers/goal_provider.dart';
import 'providers/contribution_provider.dart';
import 'providers/obligation_provider.dart';
import 'providers/debt_provider.dart';
import 'providers/report_provider.dart';
import 'providers/notification_provider.dart';

// Pantalla de inicio de sesión
import 'features/auth/screens/login_screen.dart';
import 'shared/themes/app_theme.dart';

// Provider del Dashboard
import 'features/dashboard/providers/dashboard_provider.dart';

// Pantalla principal de la aplicación.
import 'features/main/screens/main_screen.dart';

// Servicio de control de inactividad.
import 'data/services/session_timeout_service.dart';

/// Modelos y servicios de ingresos fijos.
import 'providers/fixed_income_provider.dart';

/// Punto de entrada principal de la aplicación.
Future<void> main() async {
  // Inicializa Flutter antes de configurar la aplicación.
  WidgetsFlutterBinding.ensureInitialized();

  // Inicializa Firebase con la configuración de cada plataforma.
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Inicializa los datos de fechas en español colombiano.
  await initializeDateFormatting('es_CO');

  // La aplicación funcionará únicamente en orientación vertical.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  // Configuración necesaria para Windows.
  if (Platform.isWindows) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  // Ejecuta la aplicación con los proveedores.
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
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
}

/// Widget principal de la aplicación.
class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  // Controla si terminó la restauración inicial de sesión.
  bool _sessionChecked = false;

  // Servicio encargado de controlar los 15 minutos de inactividad.
  final SessionTimeoutService _timeoutService = SessionTimeoutService();

  // Permite acceder al proveedor de autenticación.
  late final AuthProvider _authProvider;

  // Identifica al usuario cuyo tiempo de inactividad se está controlando.
  int? _activeUserId;

  // Permite navegar al Login después de expirar la sesión.
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  // Permite mostrar mensajes después de cerrar la sesión.
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();

    // Registra la observación del ciclo de vida de la aplicación.
    WidgetsBinding.instance.addObserver(this);

    // Obtiene el proveedor de autenticación.
    _authProvider = context.read<AuthProvider>();

    // Escucha los cambios en el estado de autenticación.
    _authProvider.addListener(_handleAuthStateChanged);

    // Comprueba la sesión después de inicializar los providers.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _restoreSession();
    });
  }

  /// Recupera la sesión guardada en Firebase.
  Future<void> _restoreSession() async {
    // Comprueba si existe una sesión activa.
    await _authProvider.restoreSession();

    if (!mounted) return;

    // Indica que terminó la comprobación inicial.
    setState(() {
      _sessionChecked = true;
    });
  }

  /// Detecta cambios en el usuario autenticado.
  void _handleAuthStateChanged() {
    final user = _authProvider.currentUser;

    // Si no existe usuario, detiene el control de inactividad.
    if (user == null) {
      _timeoutService.stop();
      _activeUserId = null;
      return;
    }

    // Evita reiniciar el contador ante notificaciones normales.
    if (_activeUserId == user.idUsuario) return;

    // Registra el usuario que tiene una sesión activa.
    _activeUserId = user.idUsuario;

    // Inicia el control de inactividad.
    _timeoutService.start(onTimeout: _handleSessionTimeout);
  }

  /// Registra cualquier interacción del usuario.
  void _registerUserActivity() {
    // Solo controla la actividad cuando existe una sesión.
    if (_authProvider.currentUser == null) return;

    // Reinicia el contador de inactividad.
    _timeoutService.registerActivity(onTimeout: _handleSessionTimeout);
  }

  /// Detecta cuándo la aplicación vuelve al primer plano.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Comprueba si se superaron los 15 minutos en segundo plano.
      _timeoutService.checkTimeout(onTimeout: _handleSessionTimeout);
    }
  }

  /// Cierra la sesión cuando se supera el tiempo permitido.
  Future<void> _handleSessionTimeout() async {
    // Cierra la sesión de Firebase y limpia el usuario local.
    await _authProvider.logout();

    // Verifica que el widget siga disponible y que el cierre haya funcionado.
    if (!mounted || _authProvider.currentUser != null) return;

    // Regresa al Login y elimina las rutas anteriores.
    _navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );

    // Informa al usuario por qué terminó su sesión.
    _messengerKey.currentState?.showSnackBar(
      const SnackBar(
        content: Text(
          'Tu sesión se cerró por inactividad. Inicia sesión nuevamente.',
        ),
        duration: Duration(seconds: 5),
      ),
    );
  }

  @override
  void dispose() {
    // Deja de escuchar los cambios de autenticación.
    _authProvider.removeListener(_handleAuthStateChanged);

    // Detiene y libera el servicio de inactividad.
    _timeoutService.dispose();

    // Deja de observar el ciclo de vida de la aplicación.
    WidgetsBinding.instance.removeObserver(this);

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        final user = authProvider.currentUser;

        // Determina si se debe utilizar alto contraste.
        final bool altoContraste = user?.altoContraste ?? false;

        // Determina el tamaño de texto seleccionado.
        final double escalaTexto = switch (user?.tamanoTexto) {
          'grande' => 1.15,
          'muy_grande' => 1.30,
          _ => 1.0,
        };

        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Finanzas App',

          // Permite controlar la navegación y los mensajes globales.
          navigatorKey: _navigatorKey,
          scaffoldMessengerKey: _messengerKey,

          // Selecciona el tema según las preferencias del usuario.
          theme: altoContraste
              ? AppTheme.highContrastTheme
              : AppTheme.lightTheme,

          // Aplica el tamaño de texto y detecta interacciones globales.
          builder: (context, child) {
            return Listener(
              behavior: HitTestBehavior.translucent,

              // Registra las interacciones táctiles y del mouse.
              onPointerDown: (_) => _registerUserActivity(),

              child: MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(escalaTexto)),
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },

          // Selecciona la pantalla según el estado de la sesión.
          home: !_sessionChecked
              ? const Scaffold(body: Center(child: CircularProgressIndicator()))
              : user != null
              ? const MainScreen()
              : const LoginScreen(),
        );
      },
    );
  }
}
