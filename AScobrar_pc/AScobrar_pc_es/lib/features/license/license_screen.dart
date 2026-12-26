import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../services/asserial/asserial_service.dart';

class LicenseScreen extends StatefulWidget {
  final String scope;
  final bool embedded;

  const LicenseScreen({
    super.key,
    this.scope = AppConstants.scopePc,
    this.embedded = false,
  });

  @override
  State<LicenseScreen> createState() => _LicenseScreenState();
}

class _LicenseScreenState extends State<LicenseScreen> {
  final _userCtrl = TextEditingController();
  final _serialCtrl = TextEditingController();
  final _whatsappCtrl = TextEditingController(text: '59100000000');
  final _emailCtrl = TextEditingController(text: 'soporte@avrorasoft.com');

  LicenseStatusInfo? _status;
  Timer? _ticker;
  bool _loading = true;
  bool _saving = false;
  bool _perpetual = false;
  int _bitmask = AsserialService.moduleBase | AsserialService.moduleSyncHybrid;
  DateTime _issuedAt = DateTime.now().toUtc();
  DateTime _expiresAt = DateTime.now().toUtc().add(const Duration(days: 30));

  @override
  void initState() {
    super.initState();
    _loadStatus();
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

  Future<void> _loadStatus() async {
    setState(() => _loading = true);
    final info = await AsserialService.instance.evaluateScope(widget.scope);
    if (!mounted) return;
    setState(() {
      _status = info;
      if (info.username.isNotEmpty && _userCtrl.text.isEmpty) {
        _userCtrl.text = info.username;
      }
      if (info.serial25.isNotEmpty && _serialCtrl.text.isEmpty) {
        _serialCtrl.text = info.serial25;
      }
      _bitmask = info.bitmask == 0 ? _bitmask : info.bitmask;
      _perpetual = info.isPerpetual;
      if (info.expiresAtUtc != null) {
        _expiresAt = info.expiresAtUtc!;
      }
      _loading = false;
    });
  }

  Future<void> _activate() async {
    setState(() => _saving = true);
    final info = await AsserialService.instance.activateLicense(
      scope: widget.scope,
      username: _userCtrl.text,
      serialInput: _serialCtrl.text,
      bitmask: _bitmask,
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
      SnackBar(
        content: Text(
          info.isValidSignature && !info.isExpired
              ? 'Licencia ASserial activada correctamente.'
              : 'Revisa el usuario, serial de 25 caracteres o fecha de vencimiento.',
        ),
      ),
    );
  }

  Widget _buildBody() {
    final st = _status;
    if (_loading || st == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF0E1729),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: st.statusColor, width: 1.5),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              runSpacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Estado: ${st.statusLabel}',
                      style: TextStyle(
                        color: st.statusColor,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('Ámbito: ${widget.scope}'),
                    SelectableText('UID PC: ${st.uid}'),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text('Cuenta regresiva', style: TextStyle(color: Colors.white70)),
                    Text(
                      st.countdownText,
                      style: TextStyle(
                        color: st.statusColor,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: st.uid));
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('UID copiado al portapapeles.')),
                        );
                      },
                      icon: const Icon(Icons.copy, size: 16),
                      label: const Text('Copiar UID'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _whatsappCtrl,
                  decoration: const InputDecoration(
                    labelText: 'WhatsApp soporte (sin +)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _emailCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Correo soporte',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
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
                label: Text(st.isExpired ? 'Renovar por WhatsApp' : 'Solicitar por WhatsApp'),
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
                label: Text(st.isExpired ? 'Renovar por correo' : 'Solicitar por correo'),
              ),
              OutlinedButton.icon(
                onPressed: _loadStatus,
                icon: const Icon(Icons.refresh),
                label: const Text('Recargar estado'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _userCtrl,
            decoration: const InputDecoration(
              labelText: 'Nombre de usuario / empresa autorizada',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _serialCtrl,
            decoration: const InputDecoration(
              labelText: 'Serial ASserial (25 caracteres)',
              hintText: 'XXXXX-XXXXX-XXXXX-XXXXX-XXXXX',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            title: const Text('Licencia perpetua'),
            value: _perpetual,
            onChanged: (v) => setState(() => _perpetual = v),
          ),
          if (!_perpetual)
            Wrap(
              spacing: 12,
              children: [
                OutlinedButton(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _issuedAt.toLocal(),
                      firstDate: DateTime(2024),
                      lastDate: DateTime(2035),
                    );
                    if (d != null) setState(() => _issuedAt = d.toUtc());
                  },
                  child: Text('Emisión: ${_issuedAt.toLocal().toIso8601String().split("T").first}'),
                ),
                OutlinedButton(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _expiresAt.toLocal(),
                      firstDate: DateTime(2024),
                      lastDate: DateTime(2035),
                    );
                    if (d != null) setState(() => _expiresAt = d.toUtc());
                  },
                  child: Text('Vencimiento: ${_expiresAt.toLocal().toIso8601String().split("T").first}'),
                ),
              ],
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentCyan, foregroundColor: Colors.black),
              onPressed: _saving ? null : _activate,
              icon: const Icon(Icons.verified_user),
              label: Text(_saving ? 'Validando...' : 'Activar licencia ASserial'),
            ),
          ),
        ],
      ),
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
        title: Text('Licencia ASserial — ${AppConstants.appNamePc}'),
        actions: [
          IconButton(onPressed: _loadStatus, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: _buildBody(),
    );
  }
}
