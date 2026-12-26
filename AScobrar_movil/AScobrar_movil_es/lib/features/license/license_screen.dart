import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../services/asserial/asserial_service.dart';

class LicenseScreen extends StatefulWidget {
  final int initialTabIndex;
  final bool embedded;

  const LicenseScreen({
    super.key,
    this.initialTabIndex = 0,
    this.embedded = false,
  });

  @override
  State<LicenseScreen> createState() => _LicenseScreenState();
}

class _LicenseScreenState extends State<LicenseScreen> {
  late int _selectedScopeIndex;

  @override
  void initState() {
    super.initState();
    _selectedScopeIndex = widget.initialTabIndex == 1 ? 1 : 0;
  }

  Widget _scopeButton(int idx, String label, IconData icon) {
    final active = _selectedScopeIndex == idx;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => setState(() => _selectedScopeIndex = idx),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: active ? AppTheme.accentCyan : const Color(0xFF0E1626),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? AppTheme.accentCyan : AppTheme.accentCyan.withOpacity(0.35),
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: active ? Colors.black : Colors.white),
              const SizedBox(width: 10),
              Text(
                label,
                style: TextStyle(
                  color: active ? Colors.black : Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _scopeButton(0, 'Licencia Cobrador (Campo)', Icons.badge),
        _scopeButton(1, 'Licencia Clon Admin (Aparte)', Icons.admin_panel_settings),
        const SizedBox(height: 8),
        _selectedScopeIndex == 0
            ? const _ScopeLicensePanel(
                key: ValueKey('scope_cobrador'),
                scope: AppConstants.scopeMovilCobrador,
                title: 'Licencia Operativa Cobrador',
              )
            : const _ScopeLicensePanel(
                key: ValueKey('scope_clon'),
                scope: AppConstants.scopeMovilClonAdmin,
                title: 'Licencia Clon PC / Administrador',
              ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      return _buildBody();
    }
    return Scaffold(
      backgroundColor: const Color(0xFF070C17),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1120),
        title: Text('Licencias ASserial — ${AppConstants.appNameMovil}'),
      ),
      body: _buildBody(),
    );
  }
}

class _ScopeLicensePanel extends StatefulWidget {
  final String scope;
  final String title;
  const _ScopeLicensePanel({super.key, required this.scope, required this.title});

  @override
  State<_ScopeLicensePanel> createState() => _ScopeLicensePanelState();
}

class _ScopeLicensePanelState extends State<_ScopeLicensePanel> {
  final _userCtrl = TextEditingController();
  final _serialCtrl = TextEditingController();
  final _whatsappCtrl = TextEditingController(text: '59100000000');
  final _emailCtrl = TextEditingController(text: 'soporte@avrorasoft.com');

  LicenseStatusInfo? _status;
  Timer? _ticker;
  bool _loading = true;
  bool _saving = false;
  bool _perpetual = false;
  final DateTime _issuedAt = DateTime.now().toUtc();
  DateTime _expiresAt = DateTime.now().toUtc().add(const Duration(days: 30));

  @override
  void initState() {
    super.initState();
    _load();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _userCtrl.dispose();
    _serialCtrl.dispose();
    _whatsappCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final info = await AsserialService.instance.evaluateScope(widget.scope);
    if (!mounted) return;
    setState(() {
      _status = info;
      if (info.username.isNotEmpty && _userCtrl.text.isEmpty) _userCtrl.text = info.username;
      if (info.serial25.isNotEmpty && _serialCtrl.text.isEmpty) _serialCtrl.text = info.serial25;
      _perpetual = info.isPerpetual;
      if (info.expiresAtUtc != null) _expiresAt = info.expiresAtUtc!;
      _loading = false;
    });
  }

  Future<void> _activate() async {
    setState(() => _saving = true);
    final bitmask = widget.scope == AppConstants.scopeMovilClonAdmin
        ? (AsserialService.moduleBase | AsserialService.moduleMovilClonAdmin)
        : AsserialService.moduleBase;
    final info = await AsserialService.instance.activateLicense(
      scope: widget.scope,
      username: _userCtrl.text,
      serialInput: _serialCtrl.text,
      bitmask: bitmask,
      issuedAtUtc: _issuedAt,
      expiresAtUtc: _perpetual ? null : _expiresAt,
      isPerpetual: _perpetual,
    );
    if (!mounted) return;
    setState(() {
      _status = info;
      _saving = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${widget.title}: ${info.statusLabel}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = _status;
    if (_loading || st == null) return const Center(child: CircularProgressIndicator());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF0E1729),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: st.statusColor, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 4),
              Text('Estado: ${st.statusLabel}', style: TextStyle(color: st.statusColor, fontWeight: FontWeight.bold)),
              Text('Cuenta regresiva: ${st.countdownText}', style: TextStyle(color: st.statusColor, fontSize: 18)),
              SelectableText('UID Teléfono: ${st.uid}'),
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: st.uid));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('UID copiado.')));
                },
                icon: const Icon(Icons.copy, size: 16),
                label: const Text('Copiar UID'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextField(controller: _whatsappCtrl, decoration: const InputDecoration(labelText: 'WhatsApp soporte (sin +)', border: OutlineInputBorder())),
        const SizedBox(height: 8),
        TextField(controller: _emailCtrl, decoration: const InputDecoration(labelText: 'Correo soporte', border: OutlineInputBorder())),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentGreen, foregroundColor: Colors.black),
              onPressed: () => AsserialService.instance.sendRequestWhatsApp(
                phoneE164NoPlus: _whatsappCtrl.text,
                scope: widget.scope,
                uid: st.uid,
                username: _userCtrl.text,
                isRenewal: st.isExpired,
              ),
              icon: const Icon(Icons.chat),
              label: const Text('WhatsApp'),
            ),
            OutlinedButton.icon(
              onPressed: () => AsserialService.instance.sendRequestEmail(
                emailTo: _emailCtrl.text,
                scope: widget.scope,
                uid: st.uid,
                username: _userCtrl.text,
                isRenewal: st.isExpired,
              ),
              icon: const Icon(Icons.email),
              label: const Text('Correo'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(controller: _userCtrl, decoration: const InputDecoration(labelText: 'Nombre de usuario', border: OutlineInputBorder())),
        const SizedBox(height: 8),
        TextField(controller: _serialCtrl, decoration: const InputDecoration(labelText: 'Serial ASserial (25 caracteres)', border: OutlineInputBorder())),
        SwitchListTile(
          title: const Text('Licencia perpetua'),
          value: _perpetual,
          onChanged: (v) => setState(() => _perpetual = v),
        ),
        SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentCyan, foregroundColor: Colors.black),
            onPressed: _saving ? null : _activate,
            icon: const Icon(Icons.verified_user),
            label: Text(_saving ? 'Validando...' : 'Activar ${widget.title}'),
          ),
        ),
      ],
    );
  }
}
