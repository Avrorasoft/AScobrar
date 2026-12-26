import 'package:flutter_test/flutter_test.dart';
import 'package:ascobrar_pc_es/core/constants/app_constants.dart';
import 'package:ascobrar_pc_es/core/theme/app_theme.dart';
import 'package:ascobrar_pc_es/main.dart';
import 'package:ascobrar_pc_es/services/asserial/asserial_service.dart';

void main() {
  testWidgets('AScobrarPcApp renders login screen', (WidgetTester tester) async {
    const lic = LicenseStatusInfo(
      scope: AppConstants.scopePc,
      uid: 'TEST-UID',
      username: '',
      serial25: '',
      bitmask: 0,
      isValidSignature: false,
      isPerpetual: false,
      isExpired: true,
      clockTampered: false,
      expiresAtUtc: null,
      remaining: Duration.zero,
      statusCode: 'pendiente',
      statusLabel: 'Sin licencia',
      statusColor: AppTheme.accentFuchsia,
    );

    await tester.pumpWidget(const AScobrarPcApp(initialLicense: lic));
    expect(find.text(AppConstants.appNamePc), findsOneWidget);
  });
}
