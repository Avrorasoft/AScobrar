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
  final LicenseStatusInfo initialLicense;
  const LoginScreen({super.key, required this.initialLicense});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _userCtrl = TextEditingController(text: 'admin');
  final _passCtrl = TextEditingController();
  late LicenseStatusInfo _license;
  bool _loading = false;
  Map<String, Object?>? _loggedUser;

  @override
  void initState() {
    super.initState();
    _license = widget.initialLicense;
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshLicense() async {
    final info = await AsserialService.instance.evaluateScope(AppConstants.scopePc);
    if (mounted) setState(() => _license = info);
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

    setState(() => _loggedUser = rows.first);
  }

  @override
  Widget build(BuildContext context) {
    if (_loggedUser != null) {
      final userId = _loggedUser!['id'] as int?;
      final userName = (_loggedUser!['nombre_completo'] as String? ?? 'Usuario');
      final role = (_loggedUser!['rol'] as String? ?? AppConstants.roleCobrador);
      final isAdmin = role == AppConstants.roleAdminPc;

      return OperationsScreen(
        cobradorId: userId,
        cobradorNombre: userName,
        currentUserRole: role,
        origenDispositivo: AppConstants.scopePc,
        isAdmin: isAdmin,
        onLogout: () {
          setState(() {
            _loggedUser = null;
            _passCtrl.clear();
          });
          _refreshLicense();
        },
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF070C17),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Card(
            color: const Color(0xFF0E1729),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: AppTheme.accentCyan.withOpacity(0.45)),
            ),
            margin: const EdgeInsets.all(24),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    AppConstants.appNamePc,
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppTheme.accentCyan),
                  ),
                  const SizedBox(height: 4),
                  const Text(AppConstants.brandName, style: TextStyle(color: Colors.white70)),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.bgSurface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _license.statusColor),
                    ),
                    child: Text(
                      'Licencia: ${_license.statusLabel} · ${_license.countdownText}',
                      style: TextStyle(color: _license.statusColor, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _userCtrl,
                    decoration: const InputDecoration(labelText: 'Usuario', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _passCtrl,
                    obscureText: true,
                    onSubmitted: (_) => _login(),
                    decoration: const InputDecoration(labelText: 'Contraseña', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentGreen, foregroundColor: Colors.black),
                    onPressed: _loading ? null : _login,
                    child: Text(_loading ? 'Verificando...' : 'Iniciar sesión'),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const LicenseScreen(scope: AppConstants.scopePc)),
                      );
                      await _refreshLicense();
                    },
                    icon: const Icon(Icons.vpn_key),
                    label: const Text('Activar o ver UID / licencia ASserial'),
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
