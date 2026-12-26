import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:win32_registry/win32_registry.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database/app_database.dart';

class LicenseStatusInfo {
  final String scope;
  final String uid;
  final String username;
  final String serial25;
  final int bitmask;
  final bool isValidSignature;
  final bool isPerpetual;
  final bool isExpired;
  final bool clockTampered;
  final DateTime? expiresAtUtc;
  final Duration remaining;
  final String statusCode;
  final String statusLabel;
  final Color statusColor;

  const LicenseStatusInfo({
    required this.scope,
    required this.uid,
    required this.username,
    required this.serial25,
    required this.bitmask,
    required this.isValidSignature,
    required this.isPerpetual,
    required this.isExpired,
    required this.clockTampered,
    required this.expiresAtUtc,
    required this.remaining,
    required this.statusCode,
    required this.statusLabel,
    required this.statusColor,
  });

  String get countdownText {
    if (clockTampered) return 'Revisar fecha del sistema';
    if (!isValidSignature || serial25.isEmpty) return 'Sin activar';
    if (isPerpetual) return 'Licencia perpetua';
    if (isExpired || remaining <= Duration.zero) return 'Vencida (0d 00h 00m)';

    final days = remaining.inDays;
    final hours = remaining.inHours.remainder(24).toString().padLeft(2, '0');
    final minutes = remaining.inMinutes.remainder(60).toString().padLeft(2, '0');
    return '${days}d ${hours}h ${minutes}m';
  }
}

class _ParsedAsserial {
  final bool valid;
  final String normalizedSerial;
  final bool isPerpetual;
  final int meses;
  final int bitmask;

  const _ParsedAsserial({
    required this.valid,
    required this.normalizedSerial,
    required this.isPerpetual,
    required this.meses,
    required this.bitmask,
  });
}

class AsserialService {
  AsserialService._();
  static final AsserialService instance = AsserialService._();

  // Fórmula oficial sincronizada con C:\ASserial\lib\main.dart
  static const String _hmacSecret = 'AvroraSoft_AScafe_Key_2026_Secure';
  static const String _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const String _appNameAsserial = 'AScobrar';
  static const String _appCodeAsserial = 'CBRX0';

  // Bits de módulos de ASserial
  static const int moduleBase = 1 << 0;
  static const int moduleSyncHybrid = 1 << 1;
  static const int moduleAsbanco = 1 << 2;
  static const int moduleMovilClonAdmin = 1 << 3;

  Future<String> getHardwareUid() async {
    try {
      final key = Registry.openPath(
        RegistryHive.localMachine,
        path: r'SOFTWARE\Microsoft\Cryptography',
      );
      final guid = key.getValueAsString('MachineGuid');
      key.close();
      if (guid != null && guid.trim().isNotEmpty) {
        return guid.replaceAll(RegExp(r'[{}]'), '').trim().toUpperCase();
      }
    } catch (_) {}

    final info = DeviceInfoPlugin();
    final win = await info.windowsInfo;
    return win.deviceId.replaceAll(RegExp(r'[{}]'), '').trim().toUpperCase();
  }

  String normalizeSerial25(String raw) {
    final clean = raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (clean.length != 25) return clean;
    final parts = <String>[];
    for (var i = 0; i < 25; i += 5) {
      parts.add(clean.substring(i, i + 5));
    }
    return parts.join('-');
  }

  String _computeFirma5(String payload) {
    final digest = Hmac(sha256, utf8.encode(_hmacSecret))
        .convert(utf8.encode(payload))
        .bytes;

    final firmaChars = StringBuffer();
    int acc = 0;
    int bits = 0;
    for (final b in digest) {
      acc = (acc << 8) | (b & 0xFF);
      bits += 8;
      while (bits >= 5) {
        bits -= 5;
        firmaChars.write(_alphabet[(acc >> bits) & 0x1F]);
        if (firmaChars.length == 5) break;
      }
      if (firmaChars.length == 5) break;
    }
    while (firmaChars.length < 5) {
      firmaChars.write(_alphabet[0]);
    }
    return firmaChars.toString();
  }

  _ParsedAsserial _verifySerialUniversal25({
    required String serialInput,
    required String cliente,
    required String uid,
  }) {
    final normalized = normalizeSerial25(serialInput);
    final parts = normalized.split('-');
    if (parts.length != 5 || parts.any((p) => p.length != 5)) {
      return _ParsedAsserial(
        valid: false,
        normalizedSerial: normalized,
        isPerpetual: false,
        meses: 0,
        bitmask: 0,
      );
    }

    final sec1 = parts[0];
    final sec2 = parts[1];
    final sec3 = parts[2];
    final sec4 = parts[3];
    final nonce5 = parts[4];

    if (sec1 != _appCodeAsserial) {
      return _ParsedAsserial(
        valid: false,
        normalizedSerial: normalized,
        isPerpetual: false,
        meses: 0,
        bitmask: 0,
      );
    }

    bool isPerpetual = false;
    int meses = 0;
    if (sec2 == 'PERPX') {
      isPerpetual = true;
    } else {
      final mMatch = RegExp(r'^M(\d{2})XX$').firstMatch(sec2);
      if (mMatch == null) {
        return _ParsedAsserial(
          valid: false,
          normalizedSerial: normalized,
          isPerpetual: false,
          meses: 0,
          bitmask: 0,
        );
      }
      meses = int.tryParse(mMatch.group(1) ?? '0') ?? 0;
      if (meses <= 0) {
        return _ParsedAsserial(
          valid: false,
          normalizedSerial: normalized,
          isPerpetual: false,
          meses: 0,
          bitmask: 0,
        );
      }
    }

    final modMatch = RegExp(r'^MD(\d{2})X$').firstMatch(sec3);
    if (modMatch == null) {
      return _ParsedAsserial(
        valid: false,
        normalizedSerial: normalized,
        isPerpetual: isPerpetual,
        meses: meses,
        bitmask: 0,
      );
    }
    final maskCod = int.tryParse(modMatch.group(1) ?? '0') ?? 0;

    final vigenciaTag = isPerpetual ? 'PERPETUA' : 'MESES_$meses';
    final cleanClient = cliente.trim();
    final cleanUid = uid.replaceAll(RegExp(r'[{}]'), '').trim().toUpperCase();

    final payload =
        '$sec1|$_appNameAsserial|$cleanClient|$cleanUid|$vigenciaTag|MOD_$maskCod|$sec2|$sec3|$nonce5';
    final expectedSec4 = _computeFirma5(payload);

    return _ParsedAsserial(
      valid: cleanClient.isNotEmpty && sec4 == expectedSec4,
      normalizedSerial: normalized,
      isPerpetual: isPerpetual,
      meses: meses,
      bitmask: maskCod,
    );
  }

  Future<bool> _checkAndUpdateClockAntiTamper(String scope, DateTime nowUtc) async {
    final prefs = await SharedPreferences.getInstance();
    final prefKey = 'asserial_last_utc_$scope';
    final db = await AppDatabase.instance.database;

    DateTime? lastUtc;
    final rows = await db.query(
      'control_reloj_licencia',
      where: 'ambito = ?',
      whereArgs: [scope],
      limit: 1,
    );
    if (rows.isNotEmpty) {
      lastUtc = DateTime.tryParse(rows.first['ultima_fecha_vista_utc'] as String? ?? '')?.toUtc();
    }
    final prefMillis = prefs.getInt(prefKey);
    if (prefMillis != null) {
      final prefDt = DateTime.fromMillisecondsSinceEpoch(prefMillis, isUtc: true);
      if (lastUtc == null || prefDt.isAfter(lastUtc)) {
        lastUtc = prefDt;
      }
    }

    final tampered = lastUtc != null &&
        nowUtc.isBefore(lastUtc.subtract(const Duration(minutes: 5)));

    final safeUtc = tampered ? lastUtc : nowUtc;
    await prefs.setInt(prefKey, safeUtc.millisecondsSinceEpoch);
    await db.insert(
      'control_reloj_licencia',
      {
        'ambito': scope,
        'ultima_fecha_vista_utc': safeUtc.toIso8601String(),
        'desvio_detectado': tampered ? 1 : 0,
        'nota_bloqueo': tampered ? 'Reloj del equipo retrocedido respecto al último registro.' : null,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return tampered;
  }

  Future<LicenseStatusInfo> evaluateScope(String scope) async {
    final uid = await getHardwareUid();
    final nowUtc = DateTime.now().toUtc();
    final tampered = await _checkAndUpdateClockAntiTamper(scope, nowUtc);

    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'licencias_asserial',
      where: 'ambito = ? AND uid_equipo = ?',
      whereArgs: [scope, uid],
      orderBy: 'id DESC',
      limit: 1,
    );

    if (rows.isEmpty) {
      return LicenseStatusInfo(
        scope: scope,
        uid: uid,
        username: '',
        serial25: '',
        bitmask: 0,
        isValidSignature: false,
        isPerpetual: false,
        isExpired: true,
        clockTampered: tampered,
        expiresAtUtc: null,
        remaining: Duration.zero,
        statusCode: tampered ? 'reloj_alterado' : 'pendiente',
        statusLabel: tampered ? 'Fecha alterada' : 'Sin licencia',
        statusColor: AppTheme.accentFuchsia,
      );
    }

    final row = rows.first;
    final username = (row['usuario_licencia'] as String? ?? '').trim();
    final serial25 = normalizeSerial25(row['serial_25'] as String? ?? '');
    final expiresAtUtc = row['fecha_vencimiento_utc'] == null
        ? null
        : DateTime.tryParse(row['fecha_vencimiento_utc'] as String)?.toUtc();

    final parsed = _verifySerialUniversal25(
      serialInput: serial25,
      cliente: username,
      uid: uid,
    );

    final signatureValid = parsed.valid;
    final isPerpetual = parsed.isPerpetual;
    final remaining = isPerpetual || expiresAtUtc == null
        ? const Duration(days: 36500)
        : expiresAtUtc.difference(nowUtc);
    final expired = !signatureValid || (!isPerpetual && remaining <= Duration.zero);

    String code = 'activa';
    String label = 'Activa';
    Color color = AppTheme.accentGreen;

    if (tampered) {
      code = 'reloj_alterado';
      label = 'Reloj alterado';
      color = AppTheme.accentFuchsia;
    } else if (!signatureValid) {
      code = 'firma_invalida';
      label = 'Serial inválido';
      color = AppTheme.accentFuchsia;
    } else if (expired) {
      code = 'vencida';
      label = 'Vencida';
      color = AppTheme.accentFuchsia;
    } else if (!isPerpetual && remaining.inHours <= 72) {
      code = 'alerta_critica';
      label = 'Por vencer (urgente)';
      color = AppTheme.accentFuchsia;
    } else if (!isPerpetual && remaining.inDays <= 15) {
      code = 'por_vencer';
      label = 'Próxima a vencer';
      color = AppTheme.accentYellow;
    }

    return LicenseStatusInfo(
      scope: scope,
      uid: uid,
      username: username,
      serial25: serial25,
      bitmask: parsed.bitmask,
      isValidSignature: signatureValid,
      isPerpetual: isPerpetual,
      isExpired: expired,
      clockTampered: tampered,
      expiresAtUtc: isPerpetual ? null : expiresAtUtc,
      remaining: remaining < Duration.zero ? Duration.zero : remaining,
      statusCode: code,
      statusLabel: label,
      statusColor: color,
    );
  }

  Future<LicenseStatusInfo> activateLicense({
    required String scope,
    required String username,
    required String serialInput,
    required int bitmask,
    required DateTime issuedAtUtc,
    required DateTime? expiresAtUtc,
    required bool isPerpetual,
  }) async {
    final uid = await getHardwareUid();
    final cleanUser = username.trim();
    final parsed = _verifySerialUniversal25(
      serialInput: serialInput,
      cliente: cleanUser,
      uid: uid,
    );

    final nowUtc = DateTime.now().toUtc();
    final computedExpires = parsed.isPerpetual
        ? null
        : nowUtc.add(Duration(days: parsed.meses * 30));

    final db = await AppDatabase.instance.database;
    await db.insert(
      'licencias_asserial',
      {
        'ambito': scope,
        'uid_equipo': uid,
        'usuario_licencia': cleanUser,
        'serial_25': parsed.normalizedSerial,
        'bitmask_modulos': parsed.bitmask,
        'fecha_emision_utc': nowUtc.toIso8601String(),
        'fecha_vencimiento_utc': computedExpires?.toIso8601String(),
        'es_perpetua': parsed.isPerpetual ? 1 : 0,
        'estado': parsed.valid ? 'activa' : 'invalida',
        'firma_valida': parsed.valid ? 1 : 0,
        'actualizado_en': nowUtc.toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    return evaluateScope(scope);
  }

  String buildRequestMessage({
    required String scope,
    required String uid,
    required String username,
    bool isRenewal = false,
  }) {
    final action = isRenewal ? 'renovar' : 'activar';
    final userText = username.trim().isEmpty ? '(sin indicar)' : username.trim();
    return 'Hola, necesito $action mi licencia de ${AppConstants.appNamePc} '
        '($scope) de ${AppConstants.brandName}.\n'
        'Usuario: $userText\n'
        'UID: $uid';
  }

  Future<bool> sendRequestWhatsApp({
    required String phoneE164NoPlus,
    required String scope,
    required String uid,
    required String username,
    bool isRenewal = false,
  }) async {
    final msg = buildRequestMessage(
      scope: scope,
      uid: uid,
      username: username,
      isRenewal: isRenewal,
    );
    final uri = Uri.parse(
      'https://wa.me/${phoneE164NoPlus.trim()}?text=${Uri.encodeComponent(msg)}',
    );
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<bool> sendRequestEmail({
    required String emailTo,
    required String scope,
    required String uid,
    required String username,
    bool isRenewal = false,
  }) async {
    final subject = isRenewal
        ? 'Renovación licencia ${AppConstants.appNamePc} ($scope)'
        : 'Solicitud licencia ${AppConstants.appNamePc} ($scope)';
    final body = buildRequestMessage(
      scope: scope,
      uid: uid,
      username: username,
      isRenewal: isRenewal,
    );
    final uri = Uri(
      scheme: 'mailto',
      path: emailTo.trim(),
      queryParameters: {
        'subject': subject,
        'body': body,
      },
    );
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
