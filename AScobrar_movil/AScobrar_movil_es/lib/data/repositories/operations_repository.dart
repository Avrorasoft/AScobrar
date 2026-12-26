import 'dart:convert';
import 'dart:io';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import '../../core/constants/app_constants.dart';
import '../database/app_database.dart';
import '../../services/receipts/receipt_service.dart';

typedef DbRow = Map<String, Object?>;

class CollectorSummary {
  final String cobradorNombre;
  final double totalRecaudado;
  final double totalEfectivo;
  final double totalQr;
  final double totalTransferencia;
  final int clientesAtendidos;
  final int cantidadCobros;

  const CollectorSummary({
    required this.cobradorNombre,
    required this.totalRecaudado,
    required this.totalEfectivo,
    required this.totalQr,
    required this.totalTransferencia,
    required this.clientesAtendidos,
    required this.cantidadCobros,
  });
}

class AccountingReport {
  final String periodo;
  final String fechaInicio;
  final String fechaFin;
  final String moneda;
  final double totalRecaudado;
  final double totalEfectivo;
  final double totalQr;
  final double totalTransferencia;
  final double capitalRecuperado;
  final double gananciaBruta;
  final double totalGastos;
  final double gananciaNeta;
  final int totalCobros;
  final int totalClientesAtendidos;
  final List<CollectorSummary> porCobrador;
  final List<DbRow> gastos;
  final List<DbRow> comprobantes;

  const AccountingReport({
    required this.periodo,
    required this.fechaInicio,
    required this.fechaFin,
    required this.moneda,
    required this.totalRecaudado,
    required this.totalEfectivo,
    required this.totalQr,
    required this.totalTransferencia,
    required this.capitalRecuperado,
    required this.gananciaBruta,
    required this.totalGastos,
    required this.gananciaNeta,
    required this.totalCobros,
    required this.totalClientesAtendidos,
    required this.porCobrador,
    required this.gastos,
    required this.comprobantes,
  });
}

class OperationsRepository {
  OperationsRepository._();
  static final OperationsRepository instance = OperationsRepository._();

  final Uuid _uuid = const Uuid();

  Future<int> getDefaultPaperMm() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'configuracion_negocio',
      columns: ['papel_mm'],
      where: 'id = 1',
      limit: 1,
    );
    if (rows.isEmpty) return 58;
    return ((rows.first['papel_mm'] as num?) ?? 58).toInt();
  }

  Future<List<DbRow>> getClientCreditHistory(int clienteId) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery('''
      SELECT
        p.id,
        p.codigo_prestamo,
        p.capital,
        p.tasa_interes,
        p.frecuencia,
        p.num_cuotas,
        p.monto_cuota,
        p.total_a_pagar,
        p.fecha_desembolso,
        p.estado,
        COALESCE(u.nombre_completo, 'Sin asignar') AS cobrador_asignado_nombre,
        COALESCE((SELECT SUM(pg.monto_pagado) FROM pagos pg WHERE pg.prestamo_id = p.id AND pg.estado = 'valido'), 0) AS total_pagado,
        COALESCE((SELECT COUNT(*) FROM cuotas q WHERE q.prestamo_id = p.id AND q.estado = 'pagada'), 0) AS cuotas_pagadas,
        COALESCE((SELECT COUNT(*) FROM cuotas q WHERE q.prestamo_id = p.id AND q.estado != 'pagada'), 0) AS cuotas_faltantes,
        (SELECT MAX(pg.fecha_pago_local) FROM pagos pg WHERE pg.prestamo_id = p.id AND pg.estado = 'valido') AS fecha_ultimo_pago
      FROM prestamos p
      LEFT JOIN usuarios u ON u.id = p.cobrador_id
      WHERE p.cliente_id = ?
      ORDER BY CASE WHEN p.estado = 'activo' THEN 0 ELSE 1 END, p.id DESC
    ''', [clienteId]);
    return List<DbRow>.from(rows);
  }

  Future<DbRow?> getLoanSettlementData(int prestamoId) async {
    final db = await AppDatabase.instance.database;
    final cfgRows = await db.query('configuracion_negocio', where: 'id = 1', limit: 1);
    final cfg = cfgRows.isNotEmpty ? cfgRows.first : <String, Object?>{};

    final rows = await db.rawQuery('''
      SELECT
        p.id AS prestamo_id,
        p.codigo_prestamo,
        p.capital,
        p.tasa_interes,
        p.frecuencia,
        p.num_cuotas,
        p.total_a_pagar,
        p.fecha_desembolso,
        p.estado,
        c.codigo_cliente,
        c.nombre_completo AS cliente_nombre,
        c.documento AS cliente_documento,
        c.telefono AS cliente_telefono,
        c.correo AS cliente_correo,
        c.direccion AS cliente_direccion,
        COALESCE(u.nombre_completo, 'Administración') AS cobrador_asignado_nombre,
        COALESCE((SELECT SUM(pg.monto_pagado) FROM pagos pg WHERE pg.prestamo_id = p.id AND pg.estado = 'valido'), 0) AS total_pagado,
        COALESCE((SELECT COUNT(*) FROM cuotas q WHERE q.prestamo_id = p.id AND q.estado = 'pagada'), 0) AS cuotas_pagadas,
        (SELECT MAX(pg.fecha_pago_local) FROM pagos pg WHERE pg.prestamo_id = p.id AND pg.estado = 'valido') AS fecha_ultimo_pago
      FROM prestamos p
      INNER JOIN clientes c ON c.id = p.cliente_id
      LEFT JOIN usuarios u ON u.id = p.cobrador_id
      WHERE p.id = ?
      LIMIT 1
    ''', [prestamoId]);

    if (rows.isEmpty) return null;
    final data = Map<String, Object?>.from(rows.first);
    data['empresa_nombre'] = (cfg['nombre_empresa'] as String? ?? 'Mi Negocio');
    data['empresa_direccion'] = (cfg['direccion'] as String? ?? '');
    data['empresa_telefono'] = (cfg['telefono'] as String? ?? '');
    data['empresa_correo'] = (cfg['correo'] as String? ?? '');
    data['moneda_simbolo'] = (cfg['moneda_simbolo'] as String? ?? 'Bs.');
    return data;
  }

  Future<List<DbRow>> getCollectors() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'usuarios',
      columns: ['id', 'nombre_completo', 'usuario_login', 'rol'],
      where: 'activo = 1',
      orderBy: 'id ASC',
    );
    return List<DbRow>.from(rows);
  }

  Future<List<DbRow>> getClients() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery('''
      SELECT c.*
      FROM clientes c
      ORDER BY c.id DESC
    ''');
    return List<DbRow>.from(rows);
  }

  Future<List<DbRow>> getReceiptsHistory({
    String? searchQuery,
    String? fechaInicio,
    String? fechaFin,
  }) async {
    final db = await AppDatabase.instance.database;
    final whereParts = <String>[];
    final args = <Object>[];

    if (fechaInicio != null && fechaInicio.isNotEmpty) {
      whereParts.add('pg.fecha_pago_local >= ?');
      args.add(fechaInicio);
    }
    if (fechaFin != null && fechaFin.isNotEmpty) {
      whereParts.add('pg.fecha_pago_local <= ?');
      args.add(fechaFin);
    }
    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final like = '%${searchQuery.trim()}%';
      whereParts.add(
        '(comp.folio_recibo LIKE ? OR c.nombre_completo LIKE ? OR comp.cobrador_nombre LIKE ?)',
      );
      args.addAll([like, like, like]);
    }

    final whereSql = whereParts.isEmpty ? '' : 'WHERE ${whereParts.join(' AND ')}';

    final rows = await db.rawQuery('''
      SELECT
        comp.id AS comprobante_id,
        comp.folio_recibo,
        comp.total_pagado_dia,
        comp.total_pagado_general,
        comp.saldo_restante,
        comp.cuotas_pagadas,
        comp.cuotas_faltantes,
        comp.cobrador_nombre,
        comp.texto_whatsapp,
        comp.texto_ticket,
        pg.monto_pagado,
        pg.medio_pago,
        pg.fecha_pago_local,
        pg.hora_pago_local,
        p.codigo_prestamo,
        c.nombre_completo AS cliente_nombre,
        c.telefono AS cliente_telefono,
        c.correo AS cliente_correo
      FROM comprobantes comp
      INNER JOIN pagos pg ON pg.id = comp.pago_id
      INNER JOIN prestamos p ON p.id = pg.prestamo_id
      INNER JOIN clientes c ON c.id = p.cliente_id
      $whereSql
      ORDER BY comp.id DESC
    ''', args);

    return List<DbRow>.from(rows);
  }

  Future<int> createClient({
    required String nombreCompleto,
    required String documento,
    required String telefono,
    required String correo,
    required String direccion,
    String mapaUrl = '',
    int? rutaId,
    required String origenDispositivo,
  }) async {
    final db = await AppDatabase.instance.database;
    final now = DateTime.now().toUtc().toIso8601String();
    final uuid = _uuid.v4();
    final code = 'CLI-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
    return db.insert('clientes', {
      'uuid': uuid,
      'ruta_id': rutaId,
      'codigo_cliente': code,
      'nombre_completo': nombreCompleto.trim(),
      'documento': documento.trim(),
      'telefono': telefono.trim(),
      'correo': correo.trim(),
      'direccion': direccion.trim(),
      'referencia': '',
      'mapa_url': mapaUrl.trim(),
      'latitud': null,
      'longitud': null,
      'estado': 'activo',
      'origen_dispositivo': origenDispositivo,
      'sincronizado': 0,
      'actualizado_en': now,
    });
  }

  Future<bool> openClientMapGuide({
    required String mapaUrl,
    required String direccion,
    required String clienteNombre,
    Object? clientId,
  }) async {
    final raw = mapaUrl.trim();
    final lower = raw.toLowerCase();

    if (raw.isNotEmpty) {
      if (lower.endsWith('.html') || lower.endsWith('.htm')) {
        final localFile = File(raw);
        if (await localFile.exists()) {
          return launchUrl(
            Uri.file(localFile.path),
            mode: LaunchMode.externalApplication,
          );
        }
      }

      if (raw.contains('<') && raw.contains('>')) {
        final isFullDoc = lower.contains('<!doctype') || lower.contains('<html');
        final htmlDoc = isFullDoc
            ? raw
            : '''<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Mapa Casa — $clienteNombre</title>
  <style>
    html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: #070C17; color: #FFFFFF; font-family: sans-serif; }
    iframe { width: 100%; height: 100vh; border: 0; display: block; }
  </style>
</head>
<body>
$raw
</body>
</html>''';
        final safeId = clientId ?? DateTime.now().millisecondsSinceEpoch;
        final tempFile = File('${Directory.systemTemp.path}${Platform.pathSeparator}ascobrar_cliente_$safeId.html');
        await tempFile.writeAsString(htmlDoc, flush: true);
        return launchUrl(
          Uri.file(tempFile.path),
          mode: LaunchMode.externalApplication,
        );
      }

      final coordMatch = RegExp(r'(-?\d{1,2}\.\d+),\s*(-?\d{1,3}\.\d+)').firstMatch(raw);
      if (coordMatch != null) {
        final lat = coordMatch.group(1);
        final lng = coordMatch.group(2);
        final dirUri = Uri.parse(
          'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving',
        );
        return launchUrl(dirUri, mode: LaunchMode.externalApplication);
      }

      if (raw.startsWith('http://') || raw.startsWith('https://')) {
        final uri = Uri.tryParse(raw);
        if (uri != null) {
          return launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      } else if (raw.contains('maps.app.goo.gl') ||
          raw.contains('goo.gl/maps') ||
          raw.contains('google.com/maps')) {
        final uri = Uri.tryParse('https://$raw');
        if (uri != null) {
          return launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      }
    }

    final destination = raw.isNotEmpty
        ? raw
        : (direccion.trim().isNotEmpty ? direccion.trim() : clienteNombre.trim());
    final guideUri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${Uri.encodeComponent(destination)}&travelmode=driving',
    );
    return launchUrl(guideUri, mode: LaunchMode.externalApplication);
  }

  Future<List<DbRow>> getLoansWithSummary({bool onlyActive = false}) async {
    final db = await AppDatabase.instance.database;
    final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final whereClause = onlyActive ? "WHERE p.estado = 'activo'" : '';
    final rows = await db.rawQuery('''
      SELECT
        p.*,
        c.nombre_completo AS cliente_nombre,
        c.telefono AS cliente_telefono,
        c.correo AS cliente_correo,
        c.direccion AS cliente_direccion,
        c.mapa_url AS cliente_mapa_url,
        COALESCE(u.nombre_completo, 'Sin asignar') AS cobrador_asignado_nombre,
        COALESCE((SELECT SUM(pg.monto_pagado) FROM pagos pg WHERE pg.prestamo_id = p.id AND pg.estado = 'valido'), 0) AS total_pagado,
        COALESCE((SELECT COUNT(*) FROM cuotas q WHERE q.prestamo_id = p.id AND q.estado = 'pagada'), 0) AS cuotas_pagadas,
        COALESCE((SELECT COUNT(*) FROM cuotas q WHERE q.prestamo_id = p.id AND q.estado != 'pagada'), 0) AS cuotas_faltantes,
        COALESCE((SELECT COUNT(*) FROM cuotas q WHERE q.prestamo_id = p.id AND q.estado != 'pagada' AND q.fecha_vencimiento < ?), 0) AS cuotas_vencidas,
        (SELECT MIN(q.fecha_vencimiento) FROM cuotas q WHERE q.prestamo_id = p.id AND q.estado != 'pagada' AND q.fecha_vencimiento < ?) AS primera_vencida
      FROM prestamos p
      INNER JOIN clientes c ON c.id = p.cliente_id
      LEFT JOIN usuarios u ON u.id = p.cobrador_id
      $whereClause
      ORDER BY cuotas_vencidas DESC, p.id DESC
    ''', [todayStr, todayStr]);
    return List<DbRow>.from(rows);
  }

  Future<void> assignLoanCollector({
    required int prestamoId,
    required int? cobradorId,
  }) async {
    final db = await AppDatabase.instance.database;
    await db.update(
      'prestamos',
      {
        'cobrador_id': cobradorId,
        'sincronizado': 0,
        'actualizado_en': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [prestamoId],
    );
  }

  Future<int> createLoanWithInstallments({
    required int clienteId,
    int? rutaId,
    int? cobradorId,
    required double capital,
    required double tasaInteres,
    required String frecuencia,
    required int numCuotas,
    required int? creadoPorId,
    required String origenDispositivo,
  }) async {
    final db = await AppDatabase.instance.database;
    final nowLocal = DateTime.now();
    final nowUtc = nowLocal.toUtc().toIso8601String();
    final dateFmt = DateFormat('yyyy-MM-dd');
    final totalAPagar = double.parse((capital * (1 + (tasaInteres / 100.0))).toStringAsFixed(2));
    final montoCuota = double.parse((totalAPagar / numCuotas).toStringAsFixed(2));
    final loanUuid = _uuid.v4();
    final code = 'PR-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';

    return db.transaction((txn) async {
      final prestamoId = await txn.insert('prestamos', {
        'uuid': loanUuid,
        'codigo_prestamo': code,
        'cliente_id': clienteId,
        'ruta_id': rutaId,
        'cobrador_id': cobradorId,
        'capital': capital,
        'tasa_interes': tasaInteres,
        'modalidad_interes': 'fijo',
        'frecuencia': frecuencia,
        'num_cuotas': numCuotas,
        'monto_cuota': montoCuota,
        'total_a_pagar': totalAPagar,
        'mora_diaria': 0.0,
        'fecha_desembolso': dateFmt.format(nowLocal),
        'fecha_inicio_cobro': dateFmt.format(nowLocal.add(const Duration(days: 1))),
        'estado': 'activo',
        'creado_por_id': creadoPorId,
        'origen_dispositivo': origenDispositivo,
        'sincronizado': 0,
        'actualizado_en': nowUtc,
      });

      final stepDays = switch (frecuencia) {
        'semanal' => 7,
        'quincenal' => 15,
        'mensual' => 30,
        _ => 1,
      };

      var restante = totalAPagar;
      for (var i = 1; i <= numCuotas; i++) {
        final cuotaMonto = i == numCuotas ? double.parse(restante.toStringAsFixed(2)) : montoCuota;
        restante = (restante - cuotaMonto) < 0 ? 0.0 : (restante - cuotaMonto);
        final dueDate = nowLocal.add(Duration(days: stepDays * i));
        await txn.insert('cuotas', {
          'uuid': _uuid.v4(),
          'prestamo_id': prestamoId,
          'numero_cuota': i,
          'fecha_vencimiento': dateFmt.format(dueDate),
          'monto_programado': cuotaMonto,
          'monto_pagado': 0.0,
          'saldo_pendiente': cuotaMonto,
          'mora_acumulada': 0.0,
          'estado': 'pendiente',
          'actualizado_en': nowUtc,
        });
      }

      return prestamoId;
    });
  }

  Future<ReceiptData> registerPayment({
    required int prestamoId,
    required int? cobradorId,
    required String cobradorNombre,
    required double montoPagado,
    required String medioPago,
    required String deviceId,
    required String origenDispositivo,
  }) async {
    final db = await AppDatabase.instance.database;
    final nowLocal = DateTime.now();
    final nowUtc = nowLocal.toUtc().toIso8601String();
    final fechaLocal = DateFormat('yyyy-MM-dd').format(nowLocal);
    final horaLocal = DateFormat('HH:mm:ss').format(nowLocal);
    final paymentUuid = _uuid.v4();

    final pagoId = await db.transaction((txn) async {
      final cuotas = await txn.query(
        'cuotas',
        where: "prestamo_id = ? AND estado != 'pagada'",
        whereArgs: [prestamoId],
        orderBy: 'numero_cuota ASC',
      );

      int? firstCuotaId;
      var disponible = montoPagado;

      for (final c in cuotas) {
        if (disponible <= 0.001) break;
        final cId = c['id'] as int;
        firstCuotaId ??= cId;
        final saldoCuota = ((c['saldo_pendiente'] as num?) ?? 0).toDouble();
        final pagadoPrev = ((c['monto_pagado'] as num?) ?? 0).toDouble();

        final aplicado = disponible >= saldoCuota ? saldoCuota : disponible;
        final nuevoPagado = double.parse((pagadoPrev + aplicado).toStringAsFixed(2));
        final nuevoSaldo = double.parse((saldoCuota - aplicado).toStringAsFixed(2));
        final nuevoEstado = nuevoSaldo <= 0.009 ? 'pagada' : 'parcial';

        await txn.update(
          'cuotas',
          {
            'monto_pagado': nuevoPagado,
            'saldo_pendiente': nuevoSaldo < 0 ? 0.0 : nuevoSaldo,
            'estado': nuevoEstado,
            'actualizado_en': nowUtc,
          },
          where: 'id = ?',
          whereArgs: [cId],
        );

        disponible = double.parse((disponible - aplicado).toStringAsFixed(2));
      }

      final insertedPagoId = await txn.insert('pagos', {
        'payment_uuid': paymentUuid,
        'prestamo_id': prestamoId,
        'cuota_id': firstCuotaId,
        'cobrador_id': cobradorId,
        'cobrador_nombre': cobradorNombre.trim().isEmpty ? 'Cobrador' : cobradorNombre.trim(),
        'monto_pagado': montoPagado,
        'medio_pago': medioPago,
        'fecha_pago_local': fechaLocal,
        'hora_pago_local': horaLocal,
        'device_id': deviceId,
        'origen_dispositivo': origenDispositivo,
        'estado': 'valido',
        'motivo_anulacion': null,
        'sincronizado': 0,
        'creado_en': nowUtc,
      });

      final pendingCuotas = await txn.rawQuery(
        "SELECT COUNT(*) AS cnt FROM cuotas WHERE prestamo_id = ? AND estado != 'pagada'",
        [prestamoId],
      );
      final remainingCount = ((pendingCuotas.first['cnt'] as num?) ?? 0).toInt();
      if (remainingCount == 0) {
        await txn.update(
          'prestamos',
          {'estado': 'cancelado', 'actualizado_en': nowUtc},
          where: 'id = ?',
          whereArgs: [prestamoId],
        );
      }

      final payload = jsonEncode({
        'payment_uuid': paymentUuid,
        'prestamo_id': prestamoId,
        'cobrador_id': cobradorId,
        'cobrador_nombre': cobradorNombre.trim(),
        'monto_pagado': montoPagado,
        'medio_pago': medioPago,
        'fecha_pago_local': fechaLocal,
        'hora_pago_local': horaLocal,
        'device_id': deviceId,
        'origen_dispositivo': origenDispositivo,
      });

      await txn.insert('cola_sincronizacion', {
        'evento_uuid': _uuid.v4(),
        'entidad': 'pago',
        'registro_uuid': paymentUuid,
        'operacion': 'insert',
        'payload_json': payload,
        'canal_objetivo': 'pc_lan',
        'intentos': 0,
        'ultimo_error': null,
        'estado': 'pendiente',
        'creado_en': nowUtc,
        'procesado_en': null,
      });

      return insertedPagoId;
    });

    return ReceiptService.instance.buildAndPersistReceipt(pagoId: pagoId);
  }

  Future<int> createAuthorizationRequest({
    required String tipoEntidad,
    required DbRow payload,
    required String resumen,
    required int? solicitadoPorId,
    required String solicitadoPorNombre,
    required String origenDispositivo,
  }) async {
    final db = await AppDatabase.instance.database;
    final nowUtc = DateTime.now().toUtc().toIso8601String();
    final reqUuid = _uuid.v4();
    final payloadJson = jsonEncode(payload);

    final id = await db.insert('solicitudes_autorizacion', {
      'uuid': reqUuid,
      'tipo_entidad': tipoEntidad,
      'payload_json': payloadJson,
      'resumen': resumen.trim(),
      'solicitado_por_id': solicitadoPorId,
      'solicitado_por_nombre': solicitadoPorNombre.trim(),
      'origen_dispositivo': origenDispositivo,
      'estado': 'pendiente',
      'revisado_por_nombre': null,
      'nota_admin': null,
      'creado_en': nowUtc,
      'revisado_en': null,
    });

    await db.insert('cola_sincronizacion', {
      'evento_uuid': _uuid.v4(),
      'entidad': 'solicitud_autorizacion',
      'registro_uuid': reqUuid,
      'operacion': 'insert',
      'payload_json': jsonEncode({
        'uuid': reqUuid,
        'tipo_entidad': tipoEntidad,
        'resumen': resumen.trim(),
        'solicitado_por_nombre': solicitadoPorNombre.trim(),
        'payload': payload,
      }),
      'canal_objetivo': 'pc_lan',
      'intentos': 0,
      'ultimo_error': null,
      'estado': 'pendiente',
      'creado_en': nowUtc,
      'procesado_en': null,
    });

    return id;
  }

  Future<List<DbRow>> getAuthorizationRequests({String? estado}) async {
    final db = await AppDatabase.instance.database;
    final rows = estado == null
        ? await db.query('solicitudes_autorizacion', orderBy: 'id DESC')
        : await db.query(
            'solicitudes_autorizacion',
            where: 'estado = ?',
            whereArgs: [estado],
            orderBy: 'id DESC',
          );
    return List<DbRow>.from(rows);
  }

  Future<void> approveAuthorizationRequest({
    required int requestId,
    required String adminNombre,
  }) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query(
      'solicitudes_autorizacion',
      where: 'id = ?',
      whereArgs: [requestId],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final req = rows.first;
    if (req['estado'] != 'pendiente') return;

    final tipo = req['tipo_entidad'] as String;
    final data = Map<String, Object?>.from(
      jsonDecode(req['payload_json'] as String) as Map,
    );
    final origen = (req['origen_dispositivo'] as String? ?? 'cobrador');

    if (tipo == 'cliente') {
      await createClient(
        nombreCompleto: (data['nombre_completo'] as String? ?? 'Cliente'),
        documento: (data['documento'] as String? ?? ''),
        telefono: (data['telefono'] as String? ?? ''),
        correo: (data['correo'] as String? ?? ''),
        direccion: (data['direccion'] as String? ?? ''),
        mapaUrl: (data['mapa_url'] as String? ?? ''),
        rutaId: (data['ruta_id'] as num?)?.toInt(),
        origenDispositivo: origen,
      );
    } else if (tipo == 'prestamo') {
      await createLoanWithInstallments(
        clienteId: (data['cliente_id'] as num).toInt(),
        rutaId: (data['ruta_id'] as num?)?.toInt(),
        cobradorId: (data['cobrador_id'] as num?)?.toInt() ?? (req['solicitado_por_id'] as num?)?.toInt(),
        capital: (data['capital'] as num).toDouble(),
        tasaInteres: (data['tasa_interes'] as num).toDouble(),
        frecuencia: (data['frecuencia'] as String? ?? 'diario'),
        numCuotas: (data['num_cuotas'] as num).toInt(),
        creadoPorId: (req['solicitado_por_id'] as num?)?.toInt(),
        origenDispositivo: origen,
      );
    }

    await db.update(
      'solicitudes_autorizacion',
      {
        'estado': 'aprobada',
        'revisado_por_nombre': adminNombre.trim(),
        'nota_admin': 'Aprobada e ingresada al sistema',
        'revisado_en': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [requestId],
    );
  }

  Future<void> rejectAuthorizationRequest({
    required int requestId,
    required String adminNombre,
    String nota = 'Rechazada por el administrador',
  }) async {
    final db = await AppDatabase.instance.database;
    await db.update(
      'solicitudes_autorizacion',
      {
        'estado': 'rechazada',
        'revisado_por_nombre': adminNombre.trim(),
        'nota_admin': nota.trim(),
        'revisado_en': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [requestId],
    );
  }

  String buildAuthorizationMessage({
    required String tipoEntidad,
    required String resumen,
    required String cobradorNombre,
  }) {
    final tipoLabel = tipoEntidad.toUpperCase();
    return '🔔 *SOLICITUD DE AUTORIZACIÓN — AScobrar*\n'
        '• *Tipo:* $tipoLabel\n'
        '• *Cobrador:* $cobradorNombre\n'
        '• *Detalle:* $resumen\n'
        'Por favor, revisa tu bandeja de Autorizaciones en AScobrar para aprobar o rechazar este ingreso.\n'
        '_${AppConstants.brandName}_';
  }

  Future<bool> sendAuthorizationWhatsApp({
    required String adminPhoneDigits,
    required String message,
  }) async {
    final cleanPhone = adminPhoneDigits.replaceAll(RegExp(r'[^0-9]'), '');
    final uri = Uri.parse(
      'https://wa.me/$cleanPhone?text=${Uri.encodeComponent(message)}',
    );
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<int> addExpense({
    required String concepto,
    required String categoria,
    required double monto,
    required String registradoPor,
  }) async {
    final db = await AppDatabase.instance.database;
    final nowLocal = DateTime.now();
    return db.insert('gastos_operativos', {
      'uuid': _uuid.v4(),
      'concepto': concepto.trim(),
      'categoria': categoria.trim().isEmpty ? 'general' : categoria.trim(),
      'monto': monto,
      'fecha_local': DateFormat('yyyy-MM-dd').format(nowLocal),
      'registrado_por': registradoPor.trim(),
      'creado_en': nowLocal.toUtc().toIso8601String(),
    });
  }

  Future<AccountingReport> getAccountingReport({required String periodo}) async {
    final db = await AppDatabase.instance.database;
    final now = DateTime.now();
    final dateFmt = DateFormat('yyyy-MM-dd');

    DateTime startDt;
    if (periodo == 'semanal') {
      startDt = now.subtract(Duration(days: now.weekday - 1));
    } else if (periodo == 'mensual') {
      startDt = DateTime(now.year, now.month, 1);
    } else if (periodo == 'anual') {
      startDt = DateTime(now.year, 1, 1);
    } else {
      startDt = DateTime(now.year, now.month, now.day);
    }

    final startStr = dateFmt.format(startDt);
    final endStr = dateFmt.format(now);

    final cfgRows = await db.query('configuracion_negocio', where: 'id = 1', limit: 1);
    final moneda = cfgRows.isNotEmpty
        ? (cfgRows.first['moneda_simbolo'] as String? ?? 'Bs.')
        : 'Bs.';

    final pagosRows = await db.rawQuery('''
      SELECT
        pg.monto_pagado,
        pg.medio_pago,
        pg.cobrador_nombre,
        p.cliente_id,
        p.capital,
        p.total_a_pagar
      FROM pagos pg
      INNER JOIN prestamos p ON p.id = pg.prestamo_id
      WHERE pg.estado = 'valido'
        AND pg.fecha_pago_local >= ?
        AND pg.fecha_pago_local <= ?
    ''', [startStr, endStr]);

    double totalRecaudado = 0;
    double totalEfectivo = 0;
    double totalQr = 0;
    double totalTransferencia = 0;
    double capitalRecuperado = 0;
    double gananciaBruta = 0;

    final allClients = <int>{};
    final collectorTotals = <String, double>{};
    final collectorEf = <String, double>{};
    final collectorQr = <String, double>{};
    final collectorTr = <String, double>{};
    final collectorCounts = <String, int>{};
    final collectorClients = <String, Set<int>>{};

    for (final row in pagosRows) {
      final monto = ((row['monto_pagado'] as num?) ?? 0).toDouble();
      final medio = (row['medio_pago'] as String? ?? 'efectivo').toLowerCase();
      final cobrador = (row['cobrador_nombre'] as String? ?? 'Cobrador').trim();
      final clienteId = ((row['cliente_id'] as num?) ?? 0).toInt();
      final capital = ((row['capital'] as num?) ?? 0).toDouble();
      final totalPactado = ((row['total_a_pagar'] as num?) ?? 0).toDouble();

      totalRecaudado += monto;
      if (medio == 'qr') {
        totalQr += monto;
        collectorQr[cobrador] = (collectorQr[cobrador] ?? 0) + monto;
      } else if (medio == 'transferencia') {
        totalTransferencia += monto;
        collectorTr[cobrador] = (collectorTr[cobrador] ?? 0) + monto;
      } else {
        totalEfectivo += monto;
        collectorEf[cobrador] = (collectorEf[cobrador] ?? 0) + monto;
      }

      final ratioCap = totalPactado > 0 ? (capital / totalPactado).clamp(0.0, 1.0) : 1.0;
      final capParte = monto * ratioCap;
      capitalRecuperado += capParte;
      gananciaBruta += (monto - capParte);

      if (clienteId > 0) allClients.add(clienteId);

      collectorTotals[cobrador] = (collectorTotals[cobrador] ?? 0) + monto;
      collectorCounts[cobrador] = (collectorCounts[cobrador] ?? 0) + 1;
      collectorClients.putIfAbsent(cobrador, () => <int>{});
      if (clienteId > 0) collectorClients[cobrador]!.add(clienteId);
    }

    final gastosRows = await db.query(
      'gastos_operativos',
      where: 'fecha_local >= ? AND fecha_local <= ?',
      whereArgs: [startStr, endStr],
      orderBy: 'id DESC',
    );
    double totalGastos = 0;
    for (final g in gastosRows) {
      totalGastos += ((g['monto'] as num?) ?? 0).toDouble();
    }

    final receiptsRows = await getReceiptsHistory(
      fechaInicio: startStr,
      fechaFin: endStr,
    );

    final porCobrador = collectorTotals.entries
        .map(
          (e) => CollectorSummary(
            cobradorNombre: e.key,
            totalRecaudado: e.value,
            totalEfectivo: collectorEf[e.key] ?? 0,
            totalQr: collectorQr[e.key] ?? 0,
            totalTransferencia: collectorTr[e.key] ?? 0,
            clientesAtendidos: collectorClients[e.key]?.length ?? 0,
            cantidadCobros: collectorCounts[e.key] ?? 0,
          ),
        )
        .toList()
      ..sort((a, b) => b.totalRecaudado.compareTo(a.totalRecaudado));

    return AccountingReport(
      periodo: periodo,
      fechaInicio: startStr,
      fechaFin: endStr,
      moneda: moneda,
      totalRecaudado: totalRecaudado,
      totalEfectivo: totalEfectivo,
      totalQr: totalQr,
      totalTransferencia: totalTransferencia,
      capitalRecuperado: capitalRecuperado,
      gananciaBruta: gananciaBruta,
      totalGastos: totalGastos,
      gananciaNeta: gananciaBruta - totalGastos,
      totalCobros: pagosRows.length,
      totalClientesAtendidos: allClients.length,
      porCobrador: porCobrador,
      gastos: List<DbRow>.from(gastosRows),
      comprobantes: receiptsRows,
    );
  }
}
