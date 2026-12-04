import 'dart:io';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/date_symbol_data_local.dart';

// Providers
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
import 'shared/themes/app_theme.dart';

// Provider del Dashboard
import 'features/dashboard/providers/dashboard_provider.dart';

// Pantalla principal de la aplicación.
import 'features/main/screens/main_screen.dart';

/// Modelos y servicios de ingresos fijos.
import 'providers/fixed_income_provider.dart';

// Provider del perfil local.
import 'providers/local_profile_provider.dart';

/// Punto de entrada principal de la aplicación.
Future<void> main() async {
  // Inicializa Flutter antes de configurar la aplicación.
  WidgetsFlutterBinding.ensureInitialized();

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
        // Administra el perfil local y sus preferencias.
        ChangeNotifierProvider(create: (_) => LocalProfileProvider()),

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

class _MyAppState extends State<MyApp> {
  // Controla si terminó la inicialización del perfil local.
  bool _profileInitialized = false;

  @override
  void initState() {
    super.initState();

    // Inicializa el perfil local después de construir el widget.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeLocalProfile();
    });
  }

  /// Inicializa el perfil local y sus servicios asociados.
  Future<void> _initializeLocalProfile() async {
    await context.read<LocalProfileProvider>().initialize();

    if (!mounted) return;

    // Permite mostrar la pantalla principal.
    setState(() {
      _profileInitialized = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<LocalProfileProvider>(
      builder: (context, localProfileProvider, child) {
        final user = localProfileProvider.currentUser;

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

          // Selecciona el tema según las preferencias del perfil local.
          theme: altoContraste
              ? AppTheme.highContrastTheme
              : AppTheme.lightTheme,

          // Aplica el tamaño de texto seleccionado.
          builder: (context, child) {
            return MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(escalaTexto)),
              child: child ?? const SizedBox.shrink(),
            );
          },

          // Muestra la pantalla principal después de inicializar el perfil.
          home: !_profileInitialized
              ? const Scaffold(body: Center(child: CircularProgressIndicator()))
              : const MainScreen(),
        );
      },
    );
  }
}
