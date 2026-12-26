import 'package:flutter/material.dart';
import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'data/database/app_database.dart';
import 'features/auth/login_screen.dart';
import 'services/asserial/asserial_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppDatabase.instance.database;
  final initialCollectorLicense =
      await AsserialService.instance.evaluateScope(AppConstants.scopeMovilCobrador);
  runApp(AScobrarMovilApp(initialCollectorLicense: initialCollectorLicense));
}

class AScobrarMovilApp extends StatelessWidget {
  final LicenseStatusInfo initialCollectorLicense;
  const AScobrarMovilApp({super.key, required this.initialCollectorLicense});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appNameMovil,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme(),
      home: LoginScreen(initialCollectorLicense: initialCollectorLicense),
    );
  }
}
