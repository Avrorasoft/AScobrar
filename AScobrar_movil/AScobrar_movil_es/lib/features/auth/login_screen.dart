import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database/app_database.dart';
import '../../services/asserial/asserial_service.dart';
import '../collections/operations_screen.dart';
import '../license/license_screen.dart';

class LoginScreen extends StatefulWidget {
  final LicenseStatusInfo initialCollectorLicense;
  const LoginScreen({super.key, required this.initialCollectorLicense});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _userCtrl = TextEditingController(text: 'cobrador');
  final _passCtrl = TextEditingController();

  bool _cloneMode = false;
  bool _loading = false;
  late LicenseStatusInfo _collectorLicense;
  LicenseStatusInfo? _cloneLicense;
  Map<String, Object?>? _loggedUser;

  @override
  void initState() {
    super.initState();
    _collectorLicense = widget.initialCollectorLicense;
    _refreshLicenses();
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshLicenses() async {
    final collector = await AsserialService.instance.evaluateScope(AppConstants.scopeMovilCobrador);
    final clone = await AsserialService.instance.evaluateScope(AppConstants.scopeMovilClonAdmin);
    if (!mounted) return;
    setState(() {
      _collectorLicense = collector;
      _cloneLicense = clone;
    });
  }

  Future<void> _login() async {
    setState(() => _loading = true);
    final db = await AppDatabase.instance.database;
    final hash = sha256.convert(utf8.encode(_passCtrl.text.trim())).toString();
    final rows = await db.query(
      'usuarios',
      where: 'usuario_login = ? AND password_hash = ? AND activo = 1',
      whereArgs: [_userCtrl.text.trim().toLowerCase(), hash],
      limit: 1,
    );
    if (!mounted) return;
    setState(() => _loading = false);

    if (rows.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Usuario o contraseña incorrectos.')),
      );
      return;
    }

    final user = rows.first;
    final role = (user['rol'] as String? ?? AppConstants.roleCobrador);
    if (_cloneMode || role == AppConstants.roleClonAdmin) {
      final cloneLic = await AsserialService.instance.evaluateScope(AppConstants.scopeMovilClonAdmin);
      if (!mounted) return;
      if (!cloneLic.isValidSignature || cloneLic.isExpired || cloneLic.clockTampered) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('El modo Clon PC requiere licencia ASserial activa aparte.')),
        );
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const LicenseScreen(initialTabIndex: 1)),
        );
        await _refreshLicenses();
        return;
      }
    }

    setState(() => _loggedUser = user);
  }

  @override
  Widget build(BuildContext context) {
    if (_loggedUser != null) {
      final userId = _loggedUser!['id'] as int?;
      final userName = (_loggedUser!['nombre_completo'] as String? ?? 'Usuario');
      final role = (_loggedUser!['rol'] as String? ?? AppConstants.roleCobrador);
      final isAdmin = _cloneMode || role == AppConstants.roleClonAdmin;
      final origen = isAdmin ? AppConstants.scopeMovilClonAdmin : AppConstants.scopeMovilCobrador;

      return OperationsScreen(
        cobradorId: userId,
        cobradorNombre: userName,
        currentUserRole: role,
        origenDispositivo: origen,
        isAdmin: isAdmin,
        onLogout: () {
          setState(() {
            _loggedUser = null;
            _passCtrl.clear();
          });
          _refreshLicenses();
        },
      );
    }

    final activePreview = _cloneMode ? (_cloneLicense ?? _collectorLicense) : _collectorLicense;

    return Scaffold(
      backgroundColor: const Color(0xFF070C17),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Card(
            color: const Color(0xFF0E1729),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: AppTheme.accentCyan.withOpacity(0.45)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    AppConstants.appNameMovil,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppTheme.accentCyan),
                  ),
                  const Text(AppConstants.brandName, style: TextStyle(color: Colors.white70)),
                  const SizedBox(height: 12),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Cobrador')),
                      ButtonSegment(value: true, label: Text('Clon PC')),
                    ],
                    selected: {_cloneMode},
                    onSelectionChanged: (s) => setState(() => _cloneMode = s.first),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.bgSurface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: activePreview.statusColor),
                    ),
                    child: Text(
                      '${_cloneMode ? "Licencia Clon Admin" : "Licencia Cobrador"}: ${activePreview.statusLabel} · ${activePreview.countdownText}',
                      style: TextStyle(color: activePreview.statusColor, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(controller: _userCtrl, decoration: const InputDecoration(labelText: 'Usuario', border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  TextField(controller: _passCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Contraseña', border: OutlineInputBorder())),
                  const SizedBox(height: 14),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentGreen, foregroundColor: Colors.black),
                    onPressed: _loading ? null : _login,
                    child: Text(_loading ? 'Verificando...' : 'Entrar'),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => LicenseScreen(initialTabIndex: _cloneMode ? 1 : 0)),
                      );
                      await _refreshLicenses();
                    },
                    icon: const Icon(Icons.vpn_key),
                    label: const Text('Activar o ver UID / licencias ASserial'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
