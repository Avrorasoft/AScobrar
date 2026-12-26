import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  final _btMacCtrl = TextEditingController();
  final _intranetHostCtrl = TextEditingController();
  final _internetUrlCtrl = TextEditingController();

  final _newUserCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  String _newRole = AppConstants.roleCobrador;
  int _papelMm = 58;
  double _fontScale = 1.0;
  List<UserRow> _users = [];
  bool _loading = true;
  bool _demoBusy = false;
  bool _hasDemoData = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    for (final c in [
      _empresaCtrl, _direccionCtrl, _telefonoCtrl, _correoCtrl, _monedaCtrl,
      _pieReclamoCtrl, _btMacCtrl, _intranetHostCtrl, _internetUrlCtrl,
      _newUserCtrl, _newPassCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final db = await AppDatabase.instance.database;
    final cfgRows = await db.query('configuracion_negocio', where: 'id = 1', limit: 1);
    final users = await db.query('usuarios', orderBy: 'id ASC');
    final hasDemo = await DemoSeedService.instance.hasDemoData();
    if (cfgRows.isNotEmpty) {
      final cfg = cfgRows.first;
      _empresaCtrl.text = (cfg['nombre_empresa'] as String? ?? '');
      _direccionCtrl.text = (cfg['direccion'] as String? ?? '');
      _telefonoCtrl.text = (cfg['telefono'] as String? ?? '');
      _correoCtrl.text = (cfg['correo'] as String? ?? '');
      _monedaCtrl.text = (cfg['moneda_simbolo'] as String? ?? 'Bs.');
      _pieReclamoCtrl.text = (cfg['ticket_pie_reclamo'] as String? ?? AppConstants.defaultClaimFooter);
      _btMacCtrl.text = (cfg['impresora_bt_mac'] as String? ?? '');
      _intranetHostCtrl.text = (cfg['intranet_host'] as String? ?? '192.168.1.10');
      _internetUrlCtrl.text = (cfg['internet_url'] as String? ?? '');
      _papelMm = (cfg['papel_mm'] as int?) ?? 58;
      _fontScale = ((cfg['tamano_fuente'] as num?) ?? 1.0).toDouble();
    }
    if (!mounted) return;
    setState(() {
      _users = List<UserRow>.from(users);
      _hasDemoData = hasDemo;
      _loading = false;
    });
  }

  Future<void> _installDemoData() async {
    setState(() => _demoBusy = true);
    try {
      final count = await DemoSeedService.instance.installDemoDatabase(origenDispositivo: 'movil_clon_admin');
      await _loadSettings();
      widget.onDataReset?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Base de ejemplo instalada ($count clientes con créditos).')),
      );
    } finally {
      if (mounted) setState(() => _demoBusy = false);
    }
  }

  Future<void> _clearDemoData() async {
    setState(() => _demoBusy = true);
    try {
      await DemoSeedService.instance.clearDemoDatabase();
      await _loadSettings();
      widget.onDataReset?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Base de ejemplo eliminada.')),
      );
    } finally {
      if (mounted) setState(() => _demoBusy = false);
    }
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
        'impresora_bt_mac': _btMacCtrl.text.trim(),
        'intranet_host': _intranetHostCtrl.text.trim(),
        'internet_url': _internetUrlCtrl.text.trim(),
        'papel_mm': _papelMm,
        'tamano_fuente': _fontScale,
      },
      where: 'id = 1',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Preferencias guardadas.')),
    );
  }

  Future<void> _addUser() async {
    if (_newUserCtrl.text.trim().isEmpty || _newPassCtrl.text.trim().isEmpty) return;
    final db = await AppDatabase.instance.database;
    final now = DateTime.now().toUtc().toIso8601String();
    final hash = sha256.convert(utf8.encode(_newPassCtrl.text.trim())).toString();
    await db.insert('usuarios', {
      'uuid': const Uuid().v4(),
      'nombre_completo': _newUserCtrl.text.trim(),
      'usuario_login': _newUserCtrl.text.trim().toLowerCase().replaceAll(' ', '_'),
      'password_hash': hash,
      'pin_hash': null,
      'rol': _newRole,
      'activo': 1,
      'creado_en': now,
      'actualizado_en': now,
    });
    _newUserCtrl.clear();
    _newPassCtrl.clear();
    await _loadSettings();
  }

  Future<void> _factoryResetDialog() async {
    final confirmCtrl = TextEditingController();
    bool keepConfig = true;
    bool deleteClients = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppTheme.bgCard,
          title: const Text('Resetear a fábrica', style: TextStyle(color: AppTheme.accentFuchsia)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Borra préstamos, cuotas, pagos, comprobantes, gastos y solicitudes. Las licencias ASserial se conservan.'),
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
                  title: const Text('Conservar datos del negocio e impresora BT'),
                ),
                TextField(
                  controller: confirmCtrl,
                  decoration: const InputDecoration(labelText: 'Escribe RESETEAR para confirmar'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentFuchsia, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx, confirmCtrl.text.trim() == 'RESETEAR'),
              child: const Text('Ejecutar reseteo'),
            ),
          ],
        ),
      ),
    );
    confirmCtrl.dispose();
    if (ok == true) {
      await AppDatabase.instance.resetFactoryOperationalData(
        keepConfig: keepConfig,
        deleteClients: deleteClients,
      );
      await _loadSettings();
      widget.onDataReset?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            deleteClients
                ? 'Reseteo completo ejecutado (incluyendo clientes).'
                : 'Reseteo ejecutado (clientes conservados).',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.onOpenLicense != null)
          Card(
            color: const Color(0xFF0E1729),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: AppTheme.accentCyan.withOpacity(0.45)),
            ),
            child: ListTile(
              leading: const Icon(Icons.vpn_key, color: AppTheme.accentCyan),
              title: const Text('Licencias ASserial (Cobrador y Clon Admin)'),
              trailing: const Icon(Icons.chevron_right),
              onTap: widget.onOpenLicense,
            ),
          ),
        const SizedBox(height: 10),
        Card(
          color: const Color(0xFF0E1729),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: AppTheme.accentYellow.withOpacity(0.5)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Base de Datos de Ejemplo (15 clientes)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                ),
                const SizedBox(height: 4),
                Text(
                  _hasDemoData ? 'Instalada actualmente.' : 'No instalada.',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentYellow, foregroundColor: Colors.black),
                      onPressed: _demoBusy ? null : _installDemoData,
                      icon: const Icon(Icons.download, size: 16),
                      label: const Text('Instalar ejemplo'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.accentFuchsia,
                        side: const BorderSide(color: AppTheme.accentFuchsia),
                      ),
                      onPressed: (_demoBusy || !_hasDemoData) ? null : _clearDemoData,
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: const Text('Borrar ejemplo'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (widget.onOpenBackup != null) ...[
          const SizedBox(height: 10),
          Card(
            color: const Color(0xFF0E1729),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: AppTheme.accentGreen.withOpacity(0.5)),
            ),
            child: ListTile(
              leading: const Icon(Icons.backup, color: AppTheme.accentGreen),
              title: const Text('Respaldo y Restauración de Base de Datos'),
              subtitle: const Text('Crear copia completa o restaurar'),
              trailing: const Icon(Icons.chevron_right),
              onTap: widget.onOpenBackup,
            ),
          ),
        ],
        const SizedBox(height: 12),
        ExpansionTile(
          backgroundColor: const Color(0xFF0E1729),
          collapsedBackgroundColor: const Color(0xFF0E1729),
          title: const Text('Usuarios, Cobradores y Contraseñas'),
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  TextField(controller: _newUserCtrl, decoration: const InputDecoration(labelText: 'Nombre / usuario')),
                  TextField(controller: _newPassCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Contraseña')),
                  DropdownButton<String>(
                    isExpanded: true,
                    value: _newRole,
                    items: const [
                      DropdownMenuItem(value: AppConstants.roleCobrador, child: Text('Cobrador')),
                      DropdownMenuItem(value: AppConstants.roleClonAdmin, child: Text('Clon Admin PC')),
                    ],
                    onChanged: (v) => setState(() => _newRole = v ?? AppConstants.roleCobrador),
                  ),
                  ElevatedButton(onPressed: _addUser, child: const Text('Agregar usuario')),
                  ..._users.map((u) => ListTile(
                        dense: true,
                        title: Text('${u['nombre_completo']} (${u['usuario_login']})'),
                        subtitle: Text('Rol: ${u['rol']}'),
                      )),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ExpansionTile(
          backgroundColor: const Color(0xFF0E1729),
          collapsedBackgroundColor: const Color(0xFF0E1729),
          title: const Text('Preferencias del negocio, Bluetooth y red'),
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  TextField(controller: _empresaCtrl, decoration: const InputDecoration(labelText: 'Nombre de la empresa')),
                  TextField(controller: _direccionCtrl, decoration: const InputDecoration(labelText: 'Dirección')),
                  TextField(controller: _telefonoCtrl, decoration: const InputDecoration(labelText: 'Teléfono')),
                  TextField(controller: _correoCtrl, decoration: const InputDecoration(labelText: 'Correo electrónico')),
                  TextField(controller: _monedaCtrl, decoration: const InputDecoration(labelText: 'Moneda (ej. Bs.)')),
                  TextField(controller: _pieReclamoCtrl, decoration: const InputDecoration(labelText: 'Pie de aviso de reclamo')),
                  TextField(controller: _btMacCtrl, decoration: const InputDecoration(labelText: 'MAC impresora térmica Bluetooth')),
                  TextField(controller: _intranetHostCtrl, decoration: const InputDecoration(labelText: 'IP Intranet PC (LAN)')),
                  TextField(controller: _internetUrlCtrl, decoration: const InputDecoration(labelText: 'URL servidor propio (Internet)')),
                  DropdownButton<int>(
                    isExpanded: true,
                    value: _papelMm,
                    items: const [
                      DropdownMenuItem(value: 58, child: Text('Térmica 58 mm')),
                      DropdownMenuItem(value: 80, child: Text('Térmica 80 mm')),
                    ],
                    onChanged: (v) => setState(() => _papelMm = v ?? 58),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentGreen, foregroundColor: Colors.black),
                    onPressed: _saveBusinessConfig,
                    icon: const Icon(Icons.save),
                    label: const Text('Guardar preferencias'),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          color: const Color(0xFF0E1729),
          child: ListTile(
            leading: const Icon(Icons.restore, color: AppTheme.accentFuchsia),
            title: const Text('Resetear a fábrica'),
            subtitle: const Text('Incluye casilla opcional para borrar clientes'),
            onTap: _factoryResetDialog,
          ),
        ),
        const SizedBox(height: 12),
        Card(
          color: const Color(0xFF0E1729),
          child: ListTile(
            leading: const Icon(Icons.support_agent, color: AppTheme.accentYellow),
            title: Text('Soporte — ${AppConstants.brandName}'),
            subtitle: Text('${AppConstants.appNameMovil} v${AppConstants.appVersion}'),
            trailing: IconButton(
              icon: const Icon(Icons.copy),
              onPressed: () async {
                final uid = await AsserialService.instance.getHardwareUid();
                await Clipboard.setData(
                  ClipboardData(text: '${AppConstants.appNameMovil} v${AppConstants.appVersion} | UID: $uid | ${AppConstants.brandName}'),
                );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Diagnóstico copiado.')));
              },
            ),
          ),
        ),
      ],
    );
  }
}
