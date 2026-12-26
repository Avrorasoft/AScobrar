import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database/app_database.dart';
import '../../services/asserial/asserial_service.dart';
import '../../services/demo/demo_seed_service.dart';

typedef UserRow = Map<String, Object?>;

class SettingsPanel extends StatefulWidget {
  final VoidCallback? onOpenLicense;
  final VoidCallback? onOpenBackup;
  final VoidCallback? onDataReset;

  const SettingsPanel({
    super.key,
    this.onOpenLicense,
    this.onOpenBackup,
    this.onDataReset,
  });

  @override
  State<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<SettingsPanel> {
  final _empresaCtrl = TextEditingController();
  final _direccionCtrl = TextEditingController();
  final _telefonoCtrl = TextEditingController();
  final _correoCtrl = TextEditingController();
  final _monedaCtrl = TextEditingController(text: 'Bs.');
  final _pieReclamoCtrl = TextEditingController();
  final _impresoraUsbCtrl = TextEditingController();
  final _intranetHostCtrl = TextEditingController();
  final _internetUrlCtrl = TextEditingController();

  int _papelMm = 58;
  double _fontScale = 1.0;
  List<UserRow> _users = [];
  LicenseStatusInfo? _license;
  Timer? _ticker;
  bool _loading = true;
  bool _demoBusy = false;
  bool _hasDemoData = false;

  @override
  void initState() {
    super.initState();
    _loadAll();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    for (final c in [
      _empresaCtrl, _direccionCtrl, _telefonoCtrl, _correoCtrl, _monedaCtrl,
      _pieReclamoCtrl, _impresoraUsbCtrl, _intranetHostCtrl, _internetUrlCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadAll() async {
    final db = await AppDatabase.instance.database;
    final cfgRows = await db.query('configuracion_negocio', where: 'id = 1', limit: 1);
    final users = await db.query('usuarios', orderBy: 'id ASC');
    final lic = await AsserialService.instance.evaluateScope(AppConstants.scopePc);
    final hasDemo = await DemoSeedService.instance.hasDemoData();

    if (cfgRows.isNotEmpty) {
      final cfg = cfgRows.first;
      _empresaCtrl.text = (cfg['nombre_empresa'] as String? ?? '');
      _direccionCtrl.text = (cfg['direccion'] as String? ?? '');
      _telefonoCtrl.text = (cfg['telefono'] as String? ?? '');
      _correoCtrl.text = (cfg['correo'] as String? ?? '');
      _monedaCtrl.text = (cfg['moneda_simbolo'] as String? ?? 'Bs.');
      _pieReclamoCtrl.text = (cfg['ticket_pie_reclamo'] as String? ?? AppConstants.defaultClaimFooter);
      _impresoraUsbCtrl.text = (cfg['impresora_usb_nombre'] as String? ?? '');
      _intranetHostCtrl.text = (cfg['intranet_host'] as String? ?? '192.168.1.10');
      _internetUrlCtrl.text = (cfg['internet_url'] as String? ?? '');
      _papelMm = (cfg['papel_mm'] as int?) ?? 58;
      _fontScale = ((cfg['tamano_fuente'] as num?) ?? 1.0).toDouble();
    }
    if (!mounted) return;
    setState(() {
      _users = List<UserRow>.from(users);
      _license = lic;
      _hasDemoData = hasDemo;
      _loading = false;
    });
  }

  Future<void> _installDemoData() async {
    setState(() => _demoBusy = true);
    try {
      final count = await DemoSeedService.instance.installDemoDatabase(origenDispositivo: 'pc');
      await _loadAll();
      widget.onDataReset?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Base de datos de ejemplo instalada ($count clientes con créditos activos).')),
      );
    } finally {
      if (mounted) setState(() => _demoBusy = false);
    }
  }

  Future<void> _clearDemoData() async {
    setState(() => _demoBusy = true);
    try {
      await DemoSeedService.instance.clearDemoDatabase();
      await _loadAll();
      widget.onDataReset?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Base de datos de ejemplo eliminada.')),
      );
    } finally {
      if (mounted) setState(() => _demoBusy = false);
    }
  }

  String _formatBigCountdown(LicenseStatusInfo lic) {
    if (lic.clockTampered) return 'REVISAR RELOJ';
    if (!lic.isValidSignature || lic.serial25.isEmpty) return 'SIN ACTIVAR';
    if (lic.isPerpetual) return 'LICENCIA PERPETUA';
    if (lic.isExpired || lic.remaining <= Duration.zero) return '0 días  00:00:00';
    final d = lic.remaining.inDays;
    final h = lic.remaining.inHours.remainder(24).toString().padLeft(2, '0');
    final m = lic.remaining.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = lic.remaining.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$d días   $h:$m:$s';
  }

  Future<void> _saveBusinessConfig() async {
    final db = await AppDatabase.instance.database;
    await db.update(
      'configuracion_negocio',
      {
        'nombre_empresa': _empresaCtrl.text.trim(),
        'direccion': _direccionCtrl.text.trim(),
        'telefono': _telefonoCtrl.text.trim(),
        'correo': _correoCtrl.text.trim(),
        'moneda_simbolo': _monedaCtrl.text.trim(),
        'ticket_pie_reclamo': _pieReclamoCtrl.text.trim(),
        'impresora_usb_nombre': _impresoraUsbCtrl.text.trim(),
        'intranet_host': _intranetHostCtrl.text.trim(),
        'internet_url': _internetUrlCtrl.text.trim(),
        'papel_mm': _papelMm,
        'tamano_fuente': _fontScale,
      },
      where: 'id = 1',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Preferencias del negocio guardadas.')),
    );
  }

  Future<void> _changePasswordForUser(UserRow user) async {
    String newPass = '';
    String confirmPass = '';
    String? err;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppTheme.bgCard,
          title: Text('Cambiar contraseña — ${user['usuario_login']}'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  obscureText: true,
                  onChanged: (v) => newPass = v,
                  decoration: const InputDecoration(labelText: 'Nueva contraseña', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  obscureText: true,
                  onChanged: (v) => confirmPass = v,
                  decoration: const InputDecoration(labelText: 'Confirmar nueva contraseña', border: OutlineInputBorder()),
                ),
                if (err != null) ...[
                  const SizedBox(height: 8),
                  Text(err!, style: const TextStyle(color: AppTheme.accentFuchsia, fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                FocusManager.instance.primaryFocus?.unfocus();
                Navigator.pop(ctx, false);
              },
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentCyan, foregroundColor: Colors.black),
              onPressed: () async {
                final p1 = newPass.trim();
                final p2 = confirmPass.trim();
                if (p1.length < 4) {
                  setLocal(() => err = 'Mínimo 4 caracteres.');
                  return;
                }
                if (p1 != p2) {
                  setLocal(() => err = 'Las contraseñas no coinciden.');
                  return;
                }
                FocusManager.instance.primaryFocus?.unfocus();
                final hash = sha256.convert(utf8.encode(p1)).toString();
                await AppDatabase.instance.updateUserPassword(
                  userId: user['id'] as int,
                  newPasswordHash: hash,
                  clearMustChange: true,
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );

    if (ok == true && mounted) {
      await Future.delayed(const Duration(milliseconds: 220));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Contraseña actualizada para ${user['usuario_login']}.')),
      );
    }
  }

  Future<bool> _confirmAndDeleteUser(UserRow user) async {
    final login = (user['usuario_login'] as String? ?? '').toLowerCase();
    if (login == 'admin') return false;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        title: const Text('Eliminar usuario', style: TextStyle(color: AppTheme.accentFuchsia)),
        content: Text(
          '¿Seguro que deseas eliminar a "${user['nombre_completo']}" (${user['usuario_login']})? Sus préstamos asignados quedarán sin cobrador.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentFuchsia, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await AppDatabase.instance.deleteUserById(user['id'] as int);
      await _loadAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Usuario ${user['usuario_login']} eliminado.')),
        );
      }
      return true;
    }
    return false;
  }

  Future<void> _showUsersDialog() async {
    final nameCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    String selectedRole = AppConstants.roleCobrador;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppTheme.bgCard,
          title: const Text('Usuarios, Cobradores y Contraseñas'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Nombre completo / usuario'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Contraseña inicial (la cambiará en su primer inicio)'),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: selectedRole,
                    decoration: const InputDecoration(labelText: 'Rol del usuario'),
                    items: const [
                      DropdownMenuItem(value: AppConstants.roleCobrador, child: Text('Cobrador (Sin acceso a Configuración)')),
                      DropdownMenuItem(value: AppConstants.roleAdminPc, child: Text('Administrador PC (Acceso total)')),
                    ],
                    onChanged: (v) => setLocal(() => selectedRole = v ?? AppConstants.roleCobrador),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentCyan, foregroundColor: Colors.black),
                      onPressed: () async {
                        if (nameCtrl.text.trim().isEmpty || passCtrl.text.trim().isEmpty) return;
                        final db = await AppDatabase.instance.database;
                        final now = DateTime.now().toUtc().toIso8601String();
                        final hash = sha256.convert(utf8.encode(passCtrl.text.trim())).toString();
                        await db.insert('usuarios', {
                          'uuid': const Uuid().v4(),
                          'nombre_completo': nameCtrl.text.trim(),
                          'usuario_login': nameCtrl.text.trim().toLowerCase().replaceAll(' ', '_'),
                          'password_hash': hash,
                          'pin_hash': null,
                          'rol': selectedRole,
                          'activo': 1,
                          'debe_cambiar_password': 1,
                          'creado_en': now,
                          'actualizado_en': now,
                        });
                        nameCtrl.clear();
                        passCtrl.clear();
                        await _loadAll();
                        setLocal(() {});
                      },
                      icon: const Icon(Icons.person_add),
                      label: const Text('Crear cuenta'),
                    ),
                  ),
                  const Divider(height: 24),
                  ..._users.map(
                    (u) {
                      final isRootAdmin = (u['usuario_login'] as String? ?? '').toLowerCase() == 'admin';
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          u['rol'] == AppConstants.roleAdminPc ? Icons.admin_panel_settings : Icons.badge,
                          color: u['rol'] == AppConstants.roleAdminPc ? AppTheme.accentCyan : AppTheme.accentYellow,
                        ),
                        title: Text('${u['nombre_completo']} (${u['usuario_login']})'),
                        subtitle: Text('Rol: ${u['rol']}${isRootAdmin ? " · Protegido" : ""}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Cambiar contraseña',
                              icon: const Icon(Icons.lock_reset, color: AppTheme.accentYellow, size: 20),
                              onPressed: () => _changePasswordForUser(u),
                            ),
                            if (!isRootAdmin)
                              IconButton(
                                tooltip: 'Eliminar usuario',
                                icon: const Icon(Icons.delete_outline, color: AppTheme.accentFuchsia, size: 20),
                                onPressed: () async {
                                  final deleted = await _confirmAndDeleteUser(u);
                                  if (deleted) setLocal(() {});
                                },
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                FocusManager.instance.primaryFocus?.unfocus();
                Navigator.pop(ctx);
              },
              child: const Text('Cerrar'),
            ),
          ],
        ),
      ),
    );
    await Future.delayed(const Duration(milliseconds: 220));
    nameCtrl.dispose();
    passCtrl.dispose();
  }

  Future<void> _showPreferencesDialog() async {
    int tempPapel = _papelMm;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppTheme.bgCard,
          title: const Text('Preferencias del Negocio y Comprobantes'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: _empresaCtrl, decoration: const InputDecoration(labelText: 'Nombre de la empresa')),
                  TextField(controller: _direccionCtrl, decoration: const InputDecoration(labelText: 'Dirección')),
                  TextField(controller: _telefonoCtrl, decoration: const InputDecoration(labelText: 'Teléfono / WhatsApp Admin')),
                  TextField(controller: _correoCtrl, decoration: const InputDecoration(labelText: 'Correo electrónico')),
                  TextField(controller: _monedaCtrl, decoration: const InputDecoration(labelText: 'Moneda (ej. Bs.)')),
                  TextField(controller: _pieReclamoCtrl, decoration: const InputDecoration(labelText: 'Pie de aviso de reclamo')),
                  TextField(controller: _impresoraUsbCtrl, decoration: const InputDecoration(labelText: 'Impresora USB Windows')),
                  TextField(controller: _intranetHostCtrl, decoration: const InputDecoration(labelText: 'IP Intranet PC (LAN)')),
                  TextField(controller: _internetUrlCtrl, decoration: const InputDecoration(labelText: 'URL servidor propio (Internet)')),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    value: tempPapel,
                    decoration: const InputDecoration(labelText: 'Ancho de papel'),
                    items: const [
                      DropdownMenuItem(value: 58, child: Text('Térmica 58 mm')),
                      DropdownMenuItem(value: 80, child: Text('Térmica 80 mm')),
                      DropdownMenuItem(value: 210, child: Text('Oficina A4 / Carta')),
                    ],
                    onChanged: (v) => setLocal(() => tempPapel = v ?? 58),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                FocusManager.instance.primaryFocus?.unfocus();
                Navigator.pop(ctx, false);
              },
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentCyan, foregroundColor: Colors.black),
              onPressed: () {
                FocusManager.instance.primaryFocus?.unfocus();
                _papelMm = tempPapel;
                Navigator.pop(ctx, true);
              },
              child: const Text('Guardar Preferencias'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await Future.delayed(const Duration(milliseconds: 220));
      if (!mounted) return;
      await _saveBusinessConfig();
    }
  }

  Future<void> _factoryResetDialog() async {
    String confirmText = '';
    bool keepConfig = true;
    bool deleteClients = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppTheme.bgCard,
          title: const Text('Resetear a Fábrica', style: TextStyle(color: AppTheme.accentFuchsia)),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Borra préstamos, cuotas, pagos, comprobantes, gastos, solicitudes y todos los usuarios creados. Solo permanecen la licencia ASserial y el usuario admin.',
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  value: deleteClients,
                  activeColor: AppTheme.accentFuchsia,
                  onChanged: (v) => setLocal(() => deleteClients = v ?? false),
                  title: const Text(
                    'Borrar también la base de datos de clientes',
                    style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.accentYellow),
                  ),
                  subtitle: const Text('Si queda sin marcar, tus clientes no se borran.'),
                ),
                CheckboxListTile(
                  value: keepConfig,
                  onChanged: (v) => setLocal(() => keepConfig = v ?? true),
                  title: const Text('Conservar datos del negocio e impresora'),
                ),
                TextField(
                  onChanged: (v) => confirmText = v,
                  decoration: const InputDecoration(labelText: 'Escribe RESETEAR para confirmar'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                FocusManager.instance.primaryFocus?.unfocus();
                Navigator.pop(ctx, false);
              },
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentFuchsia, foregroundColor: Colors.white),
              onPressed: () {
                FocusManager.instance.primaryFocus?.unfocus();
                Navigator.pop(ctx, confirmText.trim().toUpperCase() == 'RESETEAR');
              },
              child: const Text('Ejecutar reseteo'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      await Future.delayed(const Duration(milliseconds: 220));
      if (!mounted) return;
      await AppDatabase.instance.resetFactoryOperationalData(
        keepConfig: keepConfig,
        deleteClients: deleteClients,
      );
      await _loadAll();
      widget.onDataReset?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            deleteClients
                ? 'Reseteo completo ejecutado (usuarios creados y clientes eliminados; solo queda admin).'
                : 'Reseteo ejecutado (usuarios creados eliminados; clientes y admin conservados).',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final lic = _license;
    if (_loading || lic == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF0E1729),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.accentCyan.withOpacity(0.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'TIEMPO RESTANTE DE LICENCIA',
                      style: TextStyle(
                        color: AppTheme.accentCyan,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        letterSpacing: 0.8,
                      ),
                    ),
                    if (widget.onOpenLicense != null)
                      TextButton.icon(
                        onPressed: widget.onOpenLicense,
                        icon: const Icon(Icons.vpn_key, size: 16, color: AppTheme.accentCyan),
                        label: const Text('Gestionar ASserial', style: TextStyle(color: AppTheme.accentCyan)),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _formatBigCountdown(lic),
                  style: const TextStyle(
                    color: AppTheme.accentYellow,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  lic.isPerpetual
                      ? 'Licencia oficial perpetua activa'
                      : (lic.expiresAtUtc != null
                          ? 'Vence el: ${DateFormat("dd/MM/yyyy HH:mm").format(lic.expiresAtUtc!.toLocal())}'
                          : 'Estado: ${lic.statusLabel}'),
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
                const Divider(height: 22, color: Colors.white12),
                Wrap(
                  spacing: 18,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Cliente: ${lic.username.isEmpty ? "-" : lic.username}'),
                    Text('Serial: ${lic.serial25.isEmpty ? "-" : lic.serial25}'),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('UID: ${lic.uid}', style: const TextStyle(color: AppTheme.accentCyan)),
                        IconButton(
                          icon: const Icon(Icons.copy, size: 16, color: Colors.white70),
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: lic.uid));
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('UID copiado al portapapeles.')),
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF0E1729),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.accentYellow.withOpacity(0.5)),
            ),
            child: Row(
              children: [
                const Icon(Icons.dataset, color: AppTheme.accentYellow, size: 28),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Base de Datos de Ejemplo (15 clientes con créditos)',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _hasDemoData
                            ? 'Estado: Instalada. Puedes borrarla cuando desees sin afectar clientes reales.'
                            : 'Estado: No instalada. Instala 15 clientes completos con mapas, créditos activos y pagos de prueba.',
                        style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.accentYellow,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      onPressed: _demoBusy ? null : _installDemoData,
                      icon: const Icon(Icons.download, size: 18),
                      label: const Text('Instalar ejemplo', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.accentFuchsia,
                        side: const BorderSide(color: AppTheme.accentFuchsia),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      onPressed: (_demoBusy || !_hasDemoData) ? null : _clearDemoData,
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const Text('Borrar ejemplo', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (widget.onOpenBackup != null) ...[
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF0E1729),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.accentGreen.withOpacity(0.5)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.backup, color: AppTheme.accentGreen, size: 28),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Respaldo y Restauración de Base de Datos',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Crea copias completas de toda la aplicación (clientes, préstamos, pagos, contabilidad y usuarios) o restaura un respaldo anterior.',
                          style: TextStyle(color: Colors.white70, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.accentGreen,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    ),
                    onPressed: widget.onOpenBackup,
                    icon: const Icon(Icons.settings_backup_restore),
                    label: const Text('Abrir Respaldos', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF0E1729),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.accentCyan.withOpacity(0.45)),
            ),
            child: Row(
              children: [
                const Icon(Icons.group, color: AppTheme.accentCyan, size: 28),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Usuarios, Cobradores y Contraseñas',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Crea, elimina (excepto admin) o cambia contraseñas de cobradores y administradores.',
                        style: TextStyle(color: Colors.white70, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.accentCyan,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  ),
                  onPressed: _showUsersDialog,
                  icon: const Icon(Icons.manage_accounts),
                  label: const Text('Usuarios y Cobradores', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF0E1729),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.accentCyan.withOpacity(0.45)),
            ),
            child: Row(
              children: [
                const Icon(Icons.delete_sweep, color: AppTheme.accentYellow, size: 28),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Mantenimiento y Reseteo a Fábrica',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Limpia operaciones y usuarios creados (solo queda admin). Elige si deseas borrar también la base de datos de clientes.',
                        style: TextStyle(color: Colors.white70, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.accentFuchsia,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  ),
                  onPressed: _factoryResetDialog,
                  icon: const Icon(Icons.restore),
                  label: const Text('Resetear a Fábrica', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E1729),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.accentCyan.withOpacity(0.45)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.store, color: AppTheme.accentGreen),
                          SizedBox(width: 8),
                          Text('Preferencias del Negocio', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Edita el nombre de la empresa, dirección, teléfono, correo, moneda, impresora USB y pie de reclamo para comprobantes.',
                        style: TextStyle(color: Colors.white70, fontSize: 12.5),
                      ),
                      const SizedBox(height: 14),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF7DF9FF),
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        onPressed: _showPreferencesDialog,
                        icon: const Icon(Icons.edit),
                        label: const Text('Editar Preferencias', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E1729),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.accentCyan.withOpacity(0.45)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.dark_mode, color: AppTheme.accentCyan),
                          SizedBox(width: 8),
                          Text('Estilo de Interfaz', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Modo actual: Interfaz Oscura Avrora Soft. Escala de texto: ${(_fontScale * 100).round()}%.',
                        style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                      ),
                      Slider(
                        min: 0.9,
                        max: 1.25,
                        value: _fontScale,
                        onChanged: (v) => setState(() => _fontScale = v),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.accentCyan,
                          side: const BorderSide(color: AppTheme.accentCyan),
                        ),
                        onPressed: _saveBusinessConfig,
                        icon: const Icon(Icons.check),
                        label: const Text('Guardar Estilo'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
