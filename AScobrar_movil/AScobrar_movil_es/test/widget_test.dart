import 'package:flutter_test/flutter_test.dart';
import 'package:ascobrar_movil_es/core/constants/app_constants.dart';
import 'package:ascobrar_movil_es/core/theme/app_theme.dart';
import 'package:ascobrar_movil_es/main.dart';
import 'package:ascobrar_movil_es/services/asserial/asserial_service.dart';

void main() {
  testWidgets('AScobrarMovilApp renders login screen', (WidgetTester tester) async {
    const lic = LicenseStatusInfo(
      scope: AppConstants.scopeMovilCobrador,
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

    await tester.pumpWidget(const AScobrarMovilApp(initialCollectorLicense: lic));
    expect(find.text(AppConstants.appNameMovil), findsOneWidget);
  });
}
