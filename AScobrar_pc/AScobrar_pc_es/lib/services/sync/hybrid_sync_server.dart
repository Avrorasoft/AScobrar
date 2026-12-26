import 'dart:convert';
import 'dart:io';
import '../../data/database/app_database.dart';
import '../../data/repositories/operations_repository.dart';

typedef JsonMap = Map<String, Object?>;

class HybridSyncServer {
  HybridSyncServer._();
  static final HybridSyncServer instance = HybridSyncServer._();

  HttpServer? _server;
  int _port = 8085;
  String? _lastError;

  bool get isRunning => _server != null;
  int get port => _port;
  String? get lastError => _lastError;

  Future<void> start({int? customPort}) async {
    if (_server != null) return;
    try {
      final db = await AppDatabase.instance.database;
      final cfgRows = await db.query('configuracion_negocio', where: 'id = 1', limit: 1);
      if (customPort != null) {
        _port = customPort;
      } else if (cfgRows.isNotEmpty) {
        _port = ((cfgRows.first['intranet_puerto'] as num?) ?? 8085).toInt();
      }

      _server = await HttpServer.bind(InternetAddress.anyIPv4, _port, shared: true);
      _lastError = null;
      _server!.listen(_handleRequest);
    } catch (e) {
      _lastError = e.toString();
    }
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }

  Future<List<String>> getLocalIpv4Addresses() async {
    final ips = <String>[];
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback && !addr.address.startsWith('169.254.')) {
            ips.add(addr.address);
          }
        }
      }
    } catch (_) {}
    return ips;
  }

  Future<void> _handleRequest(HttpRequest request) async {
    request.response.headers.contentType = ContentType.json;
    request.response.headers.set('Access-Control-Allow-Origin', '*');
    request.response.headers.set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    request.response.headers.set('Access-Control-Allow-Headers', 'Content-Type');

    if (request.method == 'OPTIONS') {
      request.response.statusCode = HttpStatus.noContent;
      await request.response.close();
      return;
    }

    try {
      final path = request.uri.path;

      if (request.method == 'GET' && path == '/api/ping') {
        _sendJson(request, {
          'ok': true,
          'app': 'AScobrar_PC',
          'port': _port,
          'timestamp': DateTime.now().toUtc().toIso8601String(),
        });
        return;
      }

      if (request.method == 'GET' && path == '/api/sync/snapshot') {
        final snapshot = await _buildSnapshot();
        _sendJson(request, snapshot);
        return;
      }

      if (request.method == 'POST' && path == '/api/sync/push') {
        final bodyStr = await utf8.decoder.bind(request).join();
        final decoded = jsonDecode(bodyStr);
        final processed = await _processPush(decoded is Map ? decoded : {});
        _sendJson(request, {
          'ok': true,
          'processed': processed,
        });
        return;
      }

      request.response.statusCode = HttpStatus.notFound;
      _sendJson(request, {'ok': false, 'error': 'Ruta no encontrada'});
    } catch (e) {
      request.response.statusCode = HttpStatus.internalServerError;
      _sendJson(request, {'ok': false, 'error': e.toString()});
    }
  }

  void _sendJson(HttpRequest request, JsonMap data) {
    request.response.write(jsonEncode(data));
    request.response.close();
  }

  Future<JsonMap> _buildSnapshot() async {
    final db = await AppDatabase.instance.database;
    final usuarios = await db.query('usuarios', orderBy: 'id ASC');
    final rutas = await db.query('rutas', orderBy: 'id ASC');
    final clientes = await db.query('clientes', orderBy: 'id ASC');
    final prestamos = await db.query('prestamos', orderBy: 'id ASC');
    final cuotas = await db.query('cuotas', orderBy: 'id ASC');
    final pagos = await db.query('pagos', orderBy: 'id ASC');
    final comprobantes = await db.query('comprobantes', orderBy: 'id ASC');
    final solicitudes = await db.query('solicitudes_autorizacion', orderBy: 'id ASC');
    final gastos = await db.query('gastos_operativos', orderBy: 'id ASC');

    return {
      'ok': true,
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'usuarios': usuarios,
      'rutas': rutas,
      'clientes': clientes,
      'prestamos': prestamos,
      'cuotas': cuotas,
      'pagos': pagos,
      'comprobantes': comprobantes,
      'solicitudes_autorizacion': solicitudes,
      'gastos_operativos': gastos,
    };
  }

  Future<List<String>> _processPush(Map<dynamic, dynamic> body) async {
    final events = body['events'];
    if (events is! List) return [];

    final db = await AppDatabase.instance.database;
    final processedUuids = <String>[];

    for (final rawEv in events) {
      if (rawEv is! Map) continue;
      final eventoUuid = (rawEv['evento_uuid'] as String? ?? '').trim();
      final entidad = (rawEv['entidad'] as String? ?? '').trim();
      final payloadRaw = rawEv['payload_json'];
      JsonMap payload = {};
      if (payloadRaw is String && payloadRaw.isNotEmpty) {
        final parsed = jsonDecode(payloadRaw);
        if (parsed is Map) {
          payload = JsonMap.from(parsed);
        }
      }

      if (entidad == 'pago') {
        final payUuid = (payload['payment_uuid'] as String? ?? '').trim();
        if (payUuid.isNotEmpty) {
          final exists = await db.query(
            'pagos',
            columns: ['id'],
            where: 'payment_uuid = ?',
            whereArgs: [payUuid],
            limit: 1,
          );
          if (exists.isEmpty) {
            final prestamoId = (payload['prestamo_id'] as num?)?.toInt();
            final monto = (payload['monto_pagado'] as num?)?.toDouble() ?? 0;
            if (prestamoId != null && monto > 0) {
              await OperationsRepository.instance.registerPayment(
                prestamoId: prestamoId,
                cobradorId: (payload['cobrador_id'] as num?)?.toInt(),
                cobradorNombre: (payload['cobrador_nombre'] as String? ?? 'Cobrador'),
                montoPagado: monto,
                medioPago: (payload['medio_pago'] as String? ?? 'efectivo'),
                deviceId: (payload['device_id'] as String? ?? 'MOVIL'),
                origenDispositivo: (payload['origen_dispositivo'] as String? ?? 'movil_cobrador'),
              );
            }
          }
        }
        if (eventoUuid.isNotEmpty) processedUuids.add(eventoUuid);
      } else if (entidad == 'solicitud_autorizacion') {
        final reqUuid = (payload['uuid'] as String? ?? '').trim();
        if (reqUuid.isNotEmpty) {
          final exists = await db.query(
            'solicitudes_autorizacion',
            columns: ['id'],
            where: 'uuid = ?',
            whereArgs: [reqUuid],
            limit: 1,
          );
          if (exists.isEmpty) {
            final innerPayload = payload['payload'];
            await db.insert(
              'solicitudes_autorizacion',
              {
                'uuid': reqUuid,
                'tipo_entidad': (payload['tipo_entidad'] as String? ?? 'cliente'),
                'payload_json': jsonEncode(innerPayload ?? {}),
                'resumen': (payload['resumen'] as String? ?? 'Solicitud desde móvil'),
                'solicitado_por_id': null,
                'solicitado_por_nombre': (payload['solicitado_por_nombre'] as String? ?? 'Cobrador'),
                'origen_dispositivo': 'movil_cobrador',
                'estado': 'pendiente',
                'revisado_por_nombre': null,
                'nota_admin': null,
                'creado_en': DateTime.now().toUtc().toIso8601String(),
                'revisado_en': null,
              },
            );
          }
        }
        if (eventoUuid.isNotEmpty) processedUuids.add(eventoUuid);
      } else if (eventoUuid.isNotEmpty) {
        processedUuids.add(eventoUuid);
      }
    }

    return processedUuids;
  }
}
