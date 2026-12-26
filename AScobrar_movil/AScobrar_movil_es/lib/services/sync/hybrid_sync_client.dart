import 'dart:convert';
import 'dart:io';
import 'package:sqflite/sqflite.dart';
import '../../data/database/app_database.dart';

typedef JsonMap = Map<String, Object?>;
typedef IntMap = Map<String, int>;

class SyncResult {
  final bool success;
  final String channel;
  final int pushedEvents;
  final int pulledClients;
  final int pulledLoans;
  final String message;

  const SyncResult({
    required this.success,
    required this.channel,
    required this.pushedEvents,
    required this.pulledClients,
    required this.pulledLoans,
    required this.message,
  });
}

class HybridSyncClient {
  HybridSyncClient._();
  static final HybridSyncClient instance = HybridSyncClient._();

  Future<SyncResult> syncNow() async {
    final db = await AppDatabase.instance.database;
    final cfgRows = await db.query('configuracion_negocio', where: 'id = 1', limit: 1);
    final JsonMap cfg = cfgRows.isNotEmpty ? cfgRows.first : {};

    final host = (cfg['intranet_host'] as String? ?? '192.168.1.10').trim();
    final port = ((cfg['intranet_puerto'] as num?) ?? 8085).toInt();
    final internetUrl = (cfg['internet_url'] as String? ?? '').trim().replaceAll(RegExp(r'/+$'), '');
    final modo = (cfg['modo_conexion'] as String? ?? 'auto').trim().toLowerCase();

    String? activeBaseUrl;
    String activeChannel = '';

    final lanUrl = 'http://$host:$port';

    if (modo != 'internet' && host.isNotEmpty) {
      if (await _ping(lanUrl, timeoutSeconds: 4)) {
        activeBaseUrl = lanUrl;
        activeChannel = 'Wi-Fi Local ($host:$port)';
      }
    }

    if (activeBaseUrl == null && modo != 'intranet' && internetUrl.isNotEmpty) {
      if (await _ping(internetUrl, timeoutSeconds: 8)) {
        activeBaseUrl = internetUrl;
        activeChannel = 'Internet';
      }
    }

    if (activeBaseUrl == null) {
      return SyncResult(
        success: false,
        channel: 'Sin conexión',
        pushedEvents: 0,
        pulledClients: 0,
        pulledLoans: 0,
        message: 'No se pudo conectar a la PC ($lanUrl)${internetUrl.isNotEmpty ? " ni a $internetUrl" : ""}. Verifica que ambos estén en el mismo Wi-Fi y la IP en Configuración.',
      );
    }

    try {
      final pending = await db.query(
        'cola_sincronizacion',
        where: "estado = 'pendiente'",
        orderBy: 'id ASC',
      );

      int pushedCount = 0;
      if (pending.isNotEmpty) {
        final pushRes = await _postJson(
          '$activeBaseUrl/api/sync/push',
          {'events': pending},
          timeoutSeconds: 10,
        );
        final processed = pushRes['processed'];
        if (processed is List) {
          final nowUtc = DateTime.now().toUtc().toIso8601String();
          for (final evUuid in processed) {
            await db.update(
              'cola_sincronizacion',
              {'estado': 'sincronizado', 'procesado_en': nowUtc},
              where: 'evento_uuid = ?',
              whereArgs: [evUuid.toString()],
            );
            pushedCount++;
          }
        }
      }

      final snapshot = await _getJson('$activeBaseUrl/api/sync/snapshot', timeoutSeconds: 12);
      if (snapshot['ok'] != true) {
        return SyncResult(
          success: false,
          channel: activeChannel,
          pushedEvents: pushedCount,
          pulledClients: 0,
          pulledLoans: 0,
          message: 'El servidor respondió con error al solicitar los datos.',
        );
      }

      final counts = await _applySnapshot(db, snapshot);
      return SyncResult(
        success: true,
        channel: activeChannel,
        pushedEvents: pushedCount,
        pulledClients: counts['clientes'] ?? 0,
        pulledLoans: counts['prestamos'] ?? 0,
        message: 'Sincronizado vía $activeChannel · Enviados: $pushedCount · Clientes: ${counts['clientes']} · Préstamos: ${counts['prestamos']}',
      );
    } catch (e) {
      return SyncResult(
        success: false,
        channel: activeChannel,
        pushedEvents: 0,
        pulledClients: 0,
        pulledLoans: 0,
        message: 'Error durante la sincronización: $e',
      );
    }
  }

  Future<IntMap> _applySnapshot(Database db, JsonMap snap) async {
    int clientsCount = 0;
    int loansCount = 0;

    await db.execute('PRAGMA foreign_keys = OFF;');
    try {
      await db.transaction((txn) async {
        // 1. Limpiar en orden inverso (hijas primero, padres después)
        await txn.delete('comprobantes');
        await txn.delete('pagos');
        await txn.delete('cuotas');
        await txn.delete('prestamos');
        await txn.delete('clientes');
        await txn.delete('rutas');
        await txn.delete('solicitudes_autorizacion');
        await txn.delete('gastos_operativos');
        await txn.delete('usuarios');

        Future<int> insertTable(String table, Object? rawList) async {
          if (rawList is! List) return 0;
          int count = 0;
          for (final item in rawList) {
            if (item is Map) {
              await txn.insert(
                table,
                JsonMap.from(item),
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
              count++;
            }
          }
          return count;
        }

        // 2. Insertar en orden padre -> hija
        await insertTable('usuarios', snap['usuarios']);
        await insertTable('rutas', snap['rutas']);
        clientsCount = await insertTable('clientes', snap['clientes']);
        loansCount = await insertTable('prestamos', snap['prestamos']);
        await insertTable('cuotas', snap['cuotas']);
        await insertTable('pagos', snap['pagos']);
        await insertTable('comprobantes', snap['comprobantes']);
        await insertTable('solicitudes_autorizacion', snap['solicitudes_autorizacion']);
        await insertTable('gastos_operativos', snap['gastos_operativos']);
      });
    } finally {
      await db.execute('PRAGMA foreign_keys = ON;');
    }

    return {
      'clientes': clientsCount,
      'prestamos': loansCount,
    };
  }

  Future<bool> _ping(String baseUrl, {required int timeoutSeconds}) async {
    final client = HttpClient()..connectionTimeout = Duration(seconds: timeoutSeconds);
    try {
      final req = await client.getUrl(Uri.parse('$baseUrl/api/ping'));
      final res = await req.close().timeout(Duration(seconds: timeoutSeconds));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<JsonMap> _getJson(String url, {required int timeoutSeconds}) async {
    final client = HttpClient()..connectionTimeout = Duration(seconds: timeoutSeconds);
    try {
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close().timeout(Duration(seconds: timeoutSeconds));
      final body = await utf8.decoder.bind(res).join();
      final decoded = jsonDecode(body);
      return decoded is Map ? JsonMap.from(decoded) : {};
    } finally {
      client.close(force: true);
    }
  }

  Future<JsonMap> _postJson(
    String url,
    JsonMap payload, {
    required int timeoutSeconds,
  }) async {
    final client = HttpClient()..connectionTimeout = Duration(seconds: timeoutSeconds);
    try {
      final req = await client.postUrl(Uri.parse(url));
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(payload));
      final res = await req.close().timeout(Duration(seconds: timeoutSeconds));
      final body = await utf8.decoder.bind(res).join();
      final decoded = jsonDecode(body);
      return decoded is Map ? JsonMap.from(decoded) : {};
    } finally {
      client.close(force: true);
    }
  }
}
