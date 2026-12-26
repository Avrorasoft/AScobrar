class AppConstants {
  AppConstants._();

  static const String brandName = 'Avrora Soft - Vibola LLC';
  static const String appNamePc = 'AScobrar PC';
  static const String appNameMovil = 'AScobrar Móvil';
  static const String appVersion = '1.0.0';
  static const String localeCode = 'es';

  // Ámbitos independientes de licencia ASserial
  static const String scopePc = 'pc';
  static const String scopeMovilCobrador = 'movil_cobrador';
  static const String scopeMovilClonAdmin = 'movil_clon_admin';

  // Roles locales
  static const String roleAdminPc = 'admin_pc';
  static const String roleCobrador = 'cobrador';
  static const String roleClonAdmin = 'clon_admin';

  // Modos de red
  static const String netAuto = 'auto';
  static const String netIntranet = 'intranet';
  static const String netInternet = 'internet';
  static const String netOffline = 'offline';

  // Comprobantes
  static const String defaultThanks = '¡Gracias por su pago!';
  static const String defaultClaimFooter =
      'Guarde este comprobante para cualquier reclamo o aclaración.';

  // Base de datos SQLite
  static const String dbFileName = 'ascobrar_es.db';
  static const int dbVersion = 1;
}
