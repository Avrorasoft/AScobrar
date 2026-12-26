import 'dart:typed_data';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants/app_constants.dart';
import '../../data/database/app_database.dart';

class ReceiptData {
  final int comprobanteId;
  final int pagoId;
  final String paymentUuid;
  final String folioRecibo;
  final bool esCopia;
  final String empresaNombre;
  final String empresaDireccion;
  final String empresaTelefono;
  final String empresaCorreo;
  final String moneda;
  final int decimales;
  final String fechaHora;
  final String clienteNombre;
  final String cobradorNombre;
  final String codigoPrestamo;
  final String medioPago;
  final double montoPagoActual;
  final double totalPagadoDia;
  final double totalPagadoGeneral;
  final double saldoRestante;
  final int cuotasPagadas;
  final int cuotasFaltantes;
  final String pieGracias;
  final String pieReclamo;
  final int papelMm;
  final String impresoraUsbNombre;
  final String textoWhatsapp;
  final String textoTicket;

  const ReceiptData({
    required this.comprobanteId,
    required this.pagoId,
    required this.paymentUuid,
    required this.folioRecibo,
    required this.esCopia,
    required this.empresaNombre,
    required this.empresaDireccion,
    required this.empresaTelefono,
    required this.empresaCorreo,
    required this.moneda,
    required this.decimales,
    required this.fechaHora,
    required this.clienteNombre,
    required this.cobradorNombre,
    required this.codigoPrestamo,
    required this.medioPago,
    required this.montoPagoActual,
    required this.totalPagadoDia,
    required this.totalPagadoGeneral,
    required this.saldoRestante,
    required this.cuotasPagadas,
    required this.cuotasFaltantes,
    required this.pieGracias,
    required this.pieReclamo,
    required this.papelMm,
    required this.impresoraUsbNombre,
    required this.textoWhatsapp,
    required this.textoTicket,
  });
}

class ReceiptService {
  ReceiptService._();
  static final ReceiptService instance = ReceiptService._();

  String _fmtMoney(double value, String symbol, int decimals) {
    final pattern = decimals <= 0 ? '#,##0' : '#,##0.${'0' * decimals}';
    return '$symbol ${NumberFormat(pattern, 'en_US').format(value)}';
  }

  List<String> _wrapText(String text, int maxChars) {
    final clean = text.trim();
    if (clean.isEmpty) return const [];
    final words = clean.split(RegExp(r'\s+'));
    final lines = <String>[];
    var current = '';

    for (final w in words) {
      if (current.isEmpty) {
        current = w;
      } else if (current.length + 1 + w.length <= maxChars) {
        current = '$current $w';
      } else {
        lines.add(current);
        current = w;
      }
    }
    if (current.isNotEmpty) {
      lines.add(current);
    }
    return lines;
  }

  Future<ReceiptData> buildAndPersistReceipt({
    required int pagoId,
    bool esCopia = false,
  }) async {
    final db = await AppDatabase.instance.database;

    final cfgRows = await db.query('configuracion_negocio', where: 'id = 1', limit: 1);
    final cfg = cfgRows.isNotEmpty ? cfgRows.first : <String, Object?>{};

    final pagoRows = await db.query('pagos', where: 'id = ?', whereArgs: [pagoId], limit: 1);
    if (pagoRows.isEmpty) {
      throw StateError('Pago no encontrado: $pagoId');
    }
    final pago = pagoRows.first;

    final prestamoId = pago['prestamo_id'] as int;
    final prestamoRows = await db.query('prestamos', where: 'id = ?', whereArgs: [prestamoId], limit: 1);
    final prestamo = prestamoRows.isNotEmpty ? prestamoRows.first : <String, Object?>{};

    final clienteId = (prestamo['cliente_id'] as int?) ?? 0;
    final clienteRows = await db.query('clientes', where: 'id = ?', whereArgs: [clienteId], limit: 1);
    final cliente = clienteRows.isNotEmpty ? clienteRows.first : <String, Object?>{};

    final existing = await db.query(
      'comprobantes',
      where: 'pago_id = ?',
      whereArgs: [pagoId],
      orderBy: 'id ASC',
      limit: 1,
    );

    final empresaNombre = (cfg['nombre_empresa'] as String? ?? 'Mi Negocio').trim();
    final empresaDireccion = (cfg['direccion'] as String? ?? '').trim();
    final empresaTelefono = (cfg['telefono'] as String? ?? '').trim();
    final empresaCorreo = (cfg['correo'] as String? ?? '').trim();
    final moneda = (cfg['moneda_simbolo'] as String? ?? 'Bs.').trim();
    final decimales = (cfg['decimales'] as int?) ?? 2;
    final pieGracias = (cfg['ticket_pie_gracias'] as String? ?? AppConstants.defaultThanks).trim();
    final pieReclamo = (cfg['ticket_pie_reclamo'] as String? ?? AppConstants.defaultClaimFooter).trim();
    final papelMm = (cfg['papel_mm'] as int?) ?? 58;
    final impresoraUsb = (cfg['impresora_usb_nombre'] as String? ?? '').trim();

    final paymentUuid = pago['payment_uuid'] as String;
    final fechaPago = pago['fecha_pago_local'] as String;
    final horaPago = pago['hora_pago_local'] as String;
    final cobradorNombre = (pago['cobrador_nombre'] as String? ?? 'Cobrador').trim();
    final clienteNombre = (cliente['nombre_completo'] as String? ?? 'Cliente').trim();
    final codigoPrestamo = (prestamo['codigo_prestamo'] as String? ?? 'PR-$prestamoId').trim();
    final medioPago = (pago['medio_pago'] as String? ?? 'efectivo').trim();
    final montoActual = ((pago['monto_pagado'] as num?) ?? 0).toDouble();

    final totalPagadoDiaRow = await db.rawQuery('''
      SELECT COALESCE(SUM(monto_pagado), 0) AS total
      FROM pagos
      WHERE prestamo_id = ? AND fecha_pago_local = ? AND estado = 'valido'
    ''', [prestamoId, fechaPago]);
    final totalPagadoDia = ((totalPagadoDiaRow.first['total'] as num?) ?? 0).toDouble();

    final totalPagadoGeneralRow = await db.rawQuery('''
      SELECT COALESCE(SUM(monto_pagado), 0) AS total
      FROM pagos
      WHERE prestamo_id = ? AND estado = 'valido'
    ''', [prestamoId]);
    final totalPagadoGeneral = ((totalPagadoGeneralRow.first['total'] as num?) ?? 0).toDouble();

    final totalPactado = ((prestamo['total_a_pagar'] as num?) ?? 0).toDouble();
    final saldoRestante = (totalPactado - totalPagadoGeneral) < 0 ? 0.0 : (totalPactado - totalPagadoGeneral);

    final cuotasRows = await db.query(
      'cuotas',
      columns: ['estado'],
      where: 'prestamo_id = ?',
      whereArgs: [prestamoId],
    );
    var cuotasPagadas = 0;
    var cuotasFaltantes = 0;
    for (final c in cuotasRows) {
      if ((c['estado'] as String?) == 'pagada') {
        cuotasPagadas++;
      } else {
        cuotasFaltantes++;
      }
    }

    final folio = existing.isNotEmpty
        ? (existing.first['folio_recibo'] as String)
        : 'REC-${pagoId.toString().padLeft(6, '0')}';
    final copiaTag = esCopia ? ' [COPIA]' : '';

    final maxChars = papelMm >= 80 ? 42 : 30;
    final lineSep = '-' * maxChars;
    final buf = StringBuffer()..writeln(lineSep);

    for (final l in _wrapText(empresaNombre.toUpperCase(), maxChars)) {
      buf.writeln(l);
    }
    if (empresaDireccion.isNotEmpty) {
      for (final l in _wrapText(empresaDireccion, maxChars)) {
        buf.writeln(l);
      }
    }
    if (empresaTelefono.isNotEmpty) {
      buf.writeln('Tel: $empresaTelefono');
    }

    buf
      ..writeln(lineSep)
      ..writeln('COMPROBANTE $folio$copiaTag')
      ..writeln('Fecha: $fechaPago $horaPago');

    for (final l in _wrapText('Cliente: $clienteNombre', maxChars)) {
      buf.writeln(l);
    }
    for (final l in _wrapText('Cobrador: $cobradorNombre', maxChars)) {
      buf.writeln(l);
    }

    buf
      ..writeln('Préstamo: $codigoPrestamo')
      ..writeln('Método: ${medioPago.toUpperCase()}')
      ..writeln(lineSep)
      ..writeln('Pago actual: ${_fmtMoney(montoActual, moneda, decimales)}')
      ..writeln('Pagado hoy:  ${_fmtMoney(totalPagadoDia, moneda, decimales)}')
      ..writeln(lineSep)
      ..writeln('Total deuda: ${_fmtMoney(totalPactado, moneda, decimales)}')
      ..writeln('Pagado gral: ${_fmtMoney(totalPagadoGeneral, moneda, decimales)}')
      ..writeln('Saldo rest.: ${_fmtMoney(saldoRestante, moneda, decimales)}')
      ..writeln('Cuotas pagadas:   $cuotasPagadas')
      ..writeln('Cuotas faltantes: $cuotasFaltantes')
      ..writeln(lineSep);

    for (final l in _wrapText(pieGracias, maxChars)) {
      buf.writeln(l);
    }
    for (final l in _wrapText(pieReclamo, maxChars)) {
      buf.writeln(l);
    }
    for (final l in _wrapText(AppConstants.brandName, maxChars)) {
      buf.writeln(l);
    }
    buf.writeln(lineSep);

    final textoTicket = buf.toString().trimRight();
    final textoWhatsapp = '*$empresaNombre* — Comprobante *$folio*$copiaTag\n'
        'Fecha/Hora: $fechaPago $horaPago\n'
        'Cliente: $clienteNombre\n'
        'Cobrador: *$cobradorNombre*\n'
        'Préstamo: $codigoPrestamo | Método: ${medioPago.toUpperCase()}\n'
        '------------------\n'
        'Pago actual: *${_fmtMoney(montoActual, moneda, decimales)}*\n'
        'Total pagado hoy: *${_fmtMoney(totalPagadoDia, moneda, decimales)}*\n'
        'Total pagado general: *${_fmtMoney(totalPagadoGeneral, moneda, decimales)}*\n'
        'Saldo restante: *${_fmtMoney(saldoRestante, moneda, decimales)}*\n'
        'Cuotas pagadas: *$cuotasPagadas* | Faltantes: *$cuotasFaltantes*\n'
        '------------------\n'
        '$pieGracias\n'
        '$pieReclamo\n'
        '_${AppConstants.brandName}_';

    int comprobanteId;
    if (existing.isEmpty) {
      comprobanteId = await db.insert('comprobantes', {
        'pago_id': pagoId,
        'payment_uuid': paymentUuid,
        'folio_recibo': folio,
        'es_copia': esCopia ? 1 : 0,
        'total_pagado_dia': totalPagadoDia,
        'total_pagado_general': totalPagadoGeneral,
        'saldo_restante': saldoRestante,
        'cuotas_pagadas': cuotasPagadas,
        'cuotas_faltantes': cuotasFaltantes,
        'cobrador_nombre': cobradorNombre,
        'texto_whatsapp': textoWhatsapp,
        'texto_ticket': textoTicket,
        'enviado_whatsapp': 0,
        'enviado_correo': 0,
        'impreso_usb': 0,
        'impreso_bt': 0,
        'creado_en': DateTime.now().toUtc().toIso8601String(),
      });
    } else {
      comprobanteId = existing.first['id'] as int;
    }

    return ReceiptData(
      comprobanteId: comprobanteId,
      pagoId: pagoId,
      paymentUuid: paymentUuid,
      folioRecibo: folio,
      esCopia: esCopia,
      empresaNombre: empresaNombre,
      empresaDireccion: empresaDireccion,
      empresaTelefono: empresaTelefono,
      empresaCorreo: empresaCorreo,
      moneda: moneda,
      decimales: decimales,
      fechaHora: '$fechaPago $horaPago',
      clienteNombre: clienteNombre,
      cobradorNombre: cobradorNombre,
      codigoPrestamo: codigoPrestamo,
      medioPago: medioPago,
      montoPagoActual: montoActual,
      totalPagadoDia: totalPagadoDia,
      totalPagadoGeneral: totalPagadoGeneral,
      saldoRestante: saldoRestante,
      cuotasPagadas: cuotasPagadas,
      cuotasFaltantes: cuotasFaltantes,
      pieGracias: pieGracias,
      pieReclamo: pieReclamo,
      papelMm: papelMm,
      impresoraUsbNombre: impresoraUsb,
      textoWhatsapp: textoWhatsapp,
      textoTicket: textoTicket,
    );
  }

  Future<bool> sendWhatsApp(ReceiptData receipt, {required String phoneDigits}) async {
    final cleanPhone = phoneDigits.replaceAll(RegExp(r'[^0-9]'), '');
    final uri = Uri.parse(
      'https://wa.me/$cleanPhone?text=${Uri.encodeComponent(receipt.textoWhatsapp)}',
    );
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (ok) {
      final db = await AppDatabase.instance.database;
      await db.update(
        'comprobantes',
        {'enviado_whatsapp': 1},
        where: 'id = ?',
        whereArgs: [receipt.comprobanteId],
      );
    }
    return ok;
  }

  Future<bool> sendEmail(ReceiptData receipt, {required String emailTo}) async {
    final uri = Uri(
      scheme: 'mailto',
      path: emailTo.trim(),
      queryParameters: {
        'subject': 'Comprobante ${receipt.folioRecibo} - ${receipt.empresaNombre}',
        'body': receipt.textoWhatsapp,
      },
    );
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (ok) {
      final db = await AppDatabase.instance.database;
      await db.update(
        'comprobantes',
        {'enviado_correo': 1},
        where: 'id = ?',
        whereArgs: [receipt.comprobanteId],
      );
    }
    return ok;
  }

  Future<void> markPrintedUsb(int comprobanteId) async {
    final db = await AppDatabase.instance.database;
    await db.update(
      'comprobantes',
      {'impreso_usb': 1},
      where: 'id = ?',
      whereArgs: [comprobanteId],
    );
  }

  Future<Uint8List> buildPdfBytes(ReceiptData receipt, {PdfPageFormat? format}) async {
    final doc = pw.Document();
    final pageFormat = format ??
        (receipt.papelMm >= 80 ? PdfPageFormat.roll80 : PdfPageFormat.roll57);

    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        margin: const pw.EdgeInsets.all(6),
        build: (context) => pw.Text(
          receipt.textoTicket,
          style: pw.TextStyle(
            font: pw.Font.courier(),
            fontSize: receipt.papelMm >= 80 ? 8.5 : 7.5,
            lineSpacing: 1.2,
          ),
        ),
      ),
    );
    return doc.save();
  }

  Future<bool> printUsb(ReceiptData receipt) async {
    final ok = await Printing.layoutPdf(
      name: 'Comprobante_${receipt.folioRecibo}',
      onLayout: (format) async => buildPdfBytes(receipt, format: format),
    );
    if (ok) {
      await markPrintedUsb(receipt.comprobanteId);
    }
    return ok;
  }

  Future<List<int>> buildEscPosBytes(ReceiptData receipt) async {
    final profile = await CapabilityProfile.load();
    final paper = receipt.papelMm >= 80 ? PaperSize.mm80 : PaperSize.mm58;
    final generator = Generator(paper, profile);
    final bytes = <int>[];
    bytes.addAll(generator.text(receipt.textoTicket, styles: const PosStyles()));
    bytes.addAll(generator.cut());
    return bytes;
  }
}
