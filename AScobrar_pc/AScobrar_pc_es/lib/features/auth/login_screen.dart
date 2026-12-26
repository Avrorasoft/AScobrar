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

  Future<bool> _showFirstLoginPasswordDialog(Map<String, Object?> user) async {
    final newPassCtrl = TextEditingController();
    final confirmPassCtrl = TextEditingController();
    String? errorText;

    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppTheme.bgCard,
          title: const Text('Primer inicio: cambia tu contraseña'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Hola ${user['nombre_completo']}. Por seguridad, establece tu nueva contraseña personal antes de ingresar.',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: newPassCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Nueva contraseña', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: confirmPassCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Confirmar nueva contraseña', border: OutlineInputBorder()),
                ),
                if (errorText != null) ...[
                  const SizedBox(height: 8),
                  Text(errorText!, style: const TextStyle(color: AppTheme.accentFuchsia, fontSize: 12.5)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentGreen, foregroundColor: Colors.black),
              onPressed: () async {
                final p1 = newPassCtrl.text.trim();
                final p2 = confirmPassCtrl.text.trim();
                if (p1.length < 4) {
                  setLocal(() => errorText = 'La contraseña debe tener al menos 4 caracteres.');
                  return;
                }
                if (p1 != p2) {
                  setLocal(() => errorText = 'Las contraseñas no coinciden.');
                  return;
                }
                final hash = sha256.convert(utf8.encode(p1)).toString();
                await AppDatabase.instance.updateUserPassword(
                  userId: user['id'] as int,
                  newPasswordHash: hash,
                  clearMustChange: true,
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Guardar e ingresar'),
            ),
          ],
        ),
      ),
    );

    newPassCtrl.dispose();
    confirmPassCtrl.dispose();
    return changed == true;
  }

  Future<void> _showSelfChangePasswordDialog() async {
    final loginCtrl = TextEditingController(text: _userCtrl.text.trim());
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? errorText;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppTheme.bgCard,
          title: const Text('Cambiar mi contraseña'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: loginCtrl,
                    decoration: const InputDecoration(labelText: 'Usuario', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: currentCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Contraseña actual', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: newCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Nueva contraseña', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: confirmCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Confirmar nueva contraseña', border: OutlineInputBorder()),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 8),
                    Text(errorText!, style: const TextStyle(color: AppTheme.accentFuchsia, fontSize: 12.5)),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentCyan, foregroundColor: Colors.black),
              onPressed: () async {
                final login = loginCtrl.text.trim().toLowerCase();
                final currentHash = sha256.convert(utf8.encode(currentCtrl.text.trim())).toString();
                final p1 = newCtrl.text.trim();
                final p2 = confirmCtrl.text.trim();
                if (login.isEmpty || currentCtrl.text.trim().isEmpty) {
                  setLocal(() => errorText = 'Ingresa usuario y contraseña actual.');
                  return;
                }
                if (p1.length < 4) {
                  setLocal(() => errorText = 'La nueva contraseña debe tener al menos 4 caracteres.');
                  return;
                }
                if (p1 != p2) {
                  setLocal(() => errorText = 'Las contraseñas nuevas no coinciden.');
                  return;
                }

                final db = await AppDatabase.instance.database;
                final rows = await db.query(
                  'usuarios',
                  where: 'usuario_login = ? AND password_hash = ? AND activo = 1',
                  whereArgs: [login, currentHash],
                  limit: 1,
                );
                if (rows.isEmpty) {
                  setLocal(() => errorText = 'Usuario o contraseña actual incorrectos.');
                  return;
                }

                final newHash = sha256.convert(utf8.encode(p1)).toString();
                await AppDatabase.instance.updateUserPassword(
                  userId: rows.first['id'] as int,
                  newPasswordHash: newHash,
                  clearMustChange: true,
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Actualizar contraseña'),
            ),
          ],
        ),
      ),
    );

    loginCtrl.dispose();
    currentCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();

    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Contraseña actualizada correctamente.')),
      );
    }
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

    final user = Map<String, Object?>.from(rows.first);
    final mustChange = ((user['debe_cambiar_password'] as num?) ?? 0).toInt() == 1;
    if (mustChange) {
      final changed = await _showFirstLoginPasswordDialog(user);
      if (!changed || !mounted) return;
      user['debe_cambiar_password'] = 0;
    }

    setState(() => _loggedUser = user);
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
                  const SizedBox(height: 6),
                  TextButton.icon(
                    onPressed: _showSelfChangePasswordDialog,
                    icon: const Icon(Icons.lock_reset, color: AppTheme.accentYellow),
                    label: const Text('Cambiar mi contraseña', style: TextStyle(color: AppTheme.accentYellow)),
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
