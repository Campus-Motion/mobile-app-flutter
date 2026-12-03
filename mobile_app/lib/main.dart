import 'package:flutter/material.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';

const String sessionExpiredMessage =
    'Your session has expired. Please sign in again.';

Future<String> resolveInitialRoute() async {
  final restored = await AuthService().restoreSession();
  return restored ? AppRoutes.dashboard : AppRoutes.login;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final initialRoute = await resolveInitialRoute();
  runApp(MyApp(initialRoute: initialRoute));
}

class MyApp extends StatefulWidget {
  final String initialRoute;

  const MyApp({super.key, this.initialRoute = AppRoutes.login});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    ApiService.onSessionExpired = _handleSessionExpired;
  }

  @override
  void dispose() {
    if (ApiService.onSessionExpired == _handleSessionExpired) {
      ApiService.onSessionExpired = null;
    }
    super.dispose();
  }

  void _handleSessionExpired() {
    AuthService().clearCurrentUser();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ApiService().isAuthenticated) return;
      _navigatorKey.currentState?.pushNamedAndRemoveUntil(
        AppRoutes.login,
        (_) => false,
      );
      _scaffoldMessengerKey.currentState
        ?..clearSnackBars()
        ..showSnackBar(const SnackBar(content: Text(sessionExpiredMessage)));
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Campus Motion',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _scaffoldMessengerKey,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
      ),
      //Routes
      initialRoute: widget.initialRoute,
      onGenerateRoute: AppRoutes.generateRoute,
    );
  }
}
