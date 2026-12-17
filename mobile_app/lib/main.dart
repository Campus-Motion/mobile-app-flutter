import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:mobile_app/config/routes.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/constants/typography.dart';
import 'package:mobile_app/services/api_service.dart';
import 'package:mobile_app/services/auth_service.dart';

const String sessionExpiredMessage =
    'Your session has expired. Please sign in again.';

String detectRequestedRoute() {
  final platformRoute =
      WidgetsBinding.instance.platformDispatcher.defaultRouteName;
  if (platformRoute.isNotEmpty && platformRoute != Navigator.defaultRouteName) {
    return platformRoute;
  }
  if (kIsWeb && Uri.base.path.isNotEmpty && Uri.base.path != '/') {
    return Uri.base.path;
  }
  return AppRoutes.login;
}

Future<String> resolveInitialRoute({String? requestedRoute}) async {
  final restored = await AuthService().restoreSession();
  if (AppRoutes.isUserProfileRoute(requestedRoute)) {
    return requestedRoute!;
  }
  return restored ? AppRoutes.dashboard : AppRoutes.login;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final requestedRoute = detectRequestedRoute();
  final initialRoute = await resolveInitialRoute(
    requestedRoute: requestedRoute,
  );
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
        fontFamily: AppType.family,
      ),
      //Routes
      initialRoute: widget.initialRoute,
      onGenerateInitialRoutes: AppRoutes.generateInitialRoutes,
      onGenerateRoute: AppRoutes.generateRoute,
    );
  }
}
