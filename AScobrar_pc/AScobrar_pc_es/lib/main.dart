import 'package:flutter/material.dart';
import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'data/database/app_database.dart';
import 'features/auth/login_screen.dart';
import 'services/asserial/asserial_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppDatabase.instance.database;
  final initialLicense = await AsserialService.instance.evaluateScope(AppConstants.scopePc);
  runApp(AScobrarPcApp(initialLicense: initialLicense));
}

class AScobrarPcApp extends StatelessWidget {
  final LicenseStatusInfo initialLicense;
  const AScobrarPcApp({super.key, required this.initialLicense});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appNamePc,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme(),
      home: LoginScreen(initialLicense: initialLicense),
    );
  }
}
