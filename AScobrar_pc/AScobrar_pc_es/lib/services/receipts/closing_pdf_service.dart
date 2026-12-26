import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../core/constants/app_constants.dart';
import '../../data/repositories/operations_repository.dart';

class ClosingPdfService {
  ClosingPdfService._();
  static final ClosingPdfService instance = ClosingPdfService._();

  bool _isThermal(PdfPageFormat format) => format.width <= 100 * PdfPageFormat.mm;

  PdfPageFormat _thermalExactFormat(PdfPageFormat base, int lineCount, double fontSize) {
    final is58 = base.width <= 65 * PdfPageFormat.mm;
    final width = is58 ? 58 * PdfPageFormat.mm : 80 * PdfPageFormat.mm;
    final sideMargin = is58 ? 2 * PdfPageFormat.mm : 2.5 * PdfPageFormat.mm;
    final topBottom = 3 * PdfPageFormat.mm;
    final lineHeightPt = fontSize * 1.32;
    final contentHeight = (lineCount * lineHeightPt) + (topBottom * 2) + 18;
    final finalHeight = contentHeight < 70 * PdfPageFormat.mm ? 70 * PdfPageFormat.mm : contentHeight;

    return PdfPageFormat(
      width,
      finalHeight,
      marginLeft: sideMargin,
      marginRight: sideMargin,
      marginTop: topBottom,
      marginBottom: topBottom,
    );
  }

  String buildFinalSettlementText(DbRow data) {
    final empresa = (data['empresa_nombre'] as String? ?? 'Mi Negocio');
    final moneda = (data['moneda_simbolo'] as String? ?? 'Bs.');
    final cliente = (data['cliente_nombre'] as String? ?? 'Cliente');
    final ci = (data['cliente_documento'] as String? ?? '-');
    final codigo = (data['codigo_prestamo'] as String? ?? '-');
    final capital = ((data['capital'] as num?) ?? 0).toDouble();
    final totalPagado = ((data['total_pagado'] as num?) ?? 0).toDouble();
    final numCuotas = ((data['num_cuotas'] as num?) ?? 0).toInt();
    final fechaDesembolso = (data['fecha_desembolso'] as String? ?? '-');
    final fechaCancelacion = (data['fecha_ultimo_pago'] as String?) ??
        DateFormat('yyyy-MM-dd').format(DateTime.now());

    return 'CERTIFICADO DE CANCELACION TOTAL (PAZ Y SALVO)\n'
        'Empresa: $empresa\n'
        'Cliente: $cliente (CI: $ci)\n'
        'Prestamo: $codigo\n'
        'Desembolso: $fechaDesembolso | Cancelacion: $fechaCancelacion\n'
        'Capital: $moneda ${capital.toStringAsFixed(2)} | Total Pagado: $moneda ${totalPagado.toStringAsFixed(2)}\n'
        'Cuotas cumplidas: $numCuotas / $numCuotas\n'
        'SALDO ACTUAL: $moneda 0.00 (CREDITO CANCELADO)\n'
        'Se certifica que el cliente no mantiene deuda pendiente por este credito.\n'
        'Emitido por ${AppConstants.brandName}';
  }

  Future<Uint8List> buildFinalSettlementPdf({
    required DbRow data,
    required PdfPageFormat format,
  }) async {
    final empresa = (data['empresa_nombre'] as String? ?? 'Mi Negocio');
    final empDir = (data['empresa_direccion'] as String? ?? '');
    final empTel = (data['empresa_telefono'] as String? ?? '');
    final moneda = (data['moneda_simbolo'] as String? ?? 'Bs.');
    final cliente = (data['cliente_nombre'] as String? ?? 'Cliente');
    final ci = (data['cliente_documento'] as String? ?? '-');
    final codCliente = (data['codigo_cliente'] as String? ?? '-');
    final codigo = (data['codigo_prestamo'] as String? ?? '-');
    final capital = ((data['capital'] as num?) ?? 0).toDouble();
    final tasa = ((data['tasa_interes'] as num?) ?? 0).toDouble();
    final totalPactado = ((data['total_a_pagar'] as num?) ?? 0).toDouble();
    final totalPagado = ((data['total_pagado'] as num?) ?? 0).toDouble();
    final numCuotas = ((data['num_cuotas'] as num?) ?? 0).toInt();
    final cuotasPagadas = ((data['cuotas_pagadas'] as num?) ?? numCuotas).toInt();
    final fechaDesembolso = (data['fecha_desembolso'] as String? ?? '-');
    final fechaCancelacion = (data['fecha_ultimo_pago'] as String?) ??
        DateFormat('yyyy-MM-dd').format(DateTime.now());
    final nowStr = DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now());

    if (_isThermal(format)) {
      final lines = [
        '==============================',
        '  CERTIFICADO DE PAGO TOTAL   ',
        '         PAZ Y SALVO          ',
        '==============================',
        empresa,
        if (empTel.isNotEmpty) 'Tel: $empTel',
        'Emision: $nowStr',
        '------------------------------',
        'Cliente : $cliente',
        'CI/Doc  : $ci',
        'Credito : $codigo',
        'Inicio  : $fechaDesembolso',
        'Cierre  : $fechaCancelacion',
        '------------------------------',
        'Capital : $moneda ${capital.toStringAsFixed(2)}',
        'Total   : $moneda ${totalPagado.toStringAsFixed(2)}',
        'Cuotas  : $cuotasPagadas / $numCuotas',
        '==============================',
        'SALDO ACTUAL: $moneda 0.00',
        'ESTADO: CREDITO CANCELADO',
        '==============================',
        'El cliente queda libre de toda',
        'deuda por el credito indicado.',
        '',
        'Firma Empresa: _______________',
        '',
        'Firma Cliente: _______________',
        '',
        AppConstants.brandName,
      ].join('\n');
      return buildTicketPdfFromText(textoTicket: lines, format: format);
    }

    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: format,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            _officeHeader(
              title: 'CERTIFICADO DE CANCELACIÓN TOTAL',
              subtitle: 'DOCUMENTO FINAL DE PAZ Y SALVO  |  Emisión: $nowStr',
            ),
            pw.SizedBox(height: 14),
            pw.Text(
              empresa.toUpperCase(),
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13),
              textAlign: pw.TextAlign.center,
            ),
            if (empDir.isNotEmpty || empTel.isNotEmpty)
              pw.Text(
                [if (empDir.isNotEmpty) empDir, if (empTel.isNotEmpty) 'Tel: $empTel'].join('  ·  '),
                style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700),
                textAlign: pw.TextAlign.center,
              ),
            pw.SizedBox(height: 16),
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: PdfColors.grey300),
              ),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        _kvLine('Cliente:', cliente),
                        pw.SizedBox(height: 5),
                        _kvLine('CI / Documento:', ci),
                        pw.SizedBox(height: 5),
                        _kvLine('Código Cliente:', codCliente),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 20),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        _kvLine('Código de Préstamo:', codigo),
                        pw.SizedBox(height: 5),
                        _kvLine('Fecha de Desembolso:', fechaDesembolso),
                        pw.SizedBox(height: 5),
                        _kvLine('Fecha de Cancelación:', fechaCancelacion),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 16),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 11),
              headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0A2A4A)),
              cellStyle: const pw.TextStyle(fontSize: 11),
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              border: pw.TableBorder.all(color: PdfColors.grey300),
              columnWidths: {
                0: const pw.FlexColumnWidth(3),
                1: const pw.FlexColumnWidth(1.5),
              },
              headers: ['Concepto de Liquidación', 'Importe / Estado'],
              data: [
                ['Capital otorgado', '$moneda ${capital.toStringAsFixed(2)}'],
                ['Interés pactado (${tasa.toStringAsFixed(1)}%)', '$moneda ${(totalPactado - capital).toStringAsFixed(2)}'],
                ['Total pactado del crédito', '$moneda ${totalPactado.toStringAsFixed(2)}'],
                ['Total pagado por el cliente', '$moneda ${totalPagado.toStringAsFixed(2)}'],
                ['Cuotas cumplidas', '$cuotasPagadas de $numCuotas cuotas'],
                ['SALDO PENDIENTE ACTUAL', '$moneda 0.00 (CANCELADO)'],
              ],
            ),
            pw.SizedBox(height: 18),
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                color: const PdfColor.fromInt(0xFFEAF7F0),
                border: pw.Border.all(color: const PdfColor.fromInt(0xFF1F9D55), width: 1.5),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'CONSTANCIA DE PAZ Y SALVO',
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      fontSize: 12,
                      color: const PdfColor.fromInt(0xFF0E6B38),
                    ),
                  ),
                  pw.SizedBox(height: 6),
                  pw.Text(
                    'Por medio del presente documento se certifica que $cliente, con documento $ci, ha cancelado en su totalidad el crédito $codigo, encontrándose al día y sin deuda pendiente alguna respecto a la obligación financiera detallada.',
                    style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 2.5),
                  ),
                ],
              ),
            ),
            pw.Spacer(),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                _signatureBox('Firma y Sello — Administración'),
                _signatureBox('Firma del Cliente'),
              ],
            ),
            pw.SizedBox(height: 18),
            _officeFooter(),
          ],
        ),
      ),
    );
    return doc.save();
  }

  Future<Uint8List> buildTicketPdfFromText({
    required String textoTicket,
    required PdfPageFormat format,
  }) async {
    final doc = pw.Document();
    final lines = textoTicket.split('\n');

    if (_isThermal(format)) {
      final is58 = format.width <= 65 * PdfPageFormat.mm;
      final fontSize = is58 ? 7.2 : 8.8;
      final exactFormat = _thermalExactFormat(format, lines.length, fontSize);

      doc.addPage(
        pw.Page(
          pageFormat: exactFormat,
          build: (_) => pw.Text(
            textoTicket,
            style: pw.TextStyle(
              font: pw.Font.courier(),
              fontSize: fontSize,
              lineSpacing: 1.5,
            ),
          ),
        ),
      );
      return doc.save();
    }

    doc.addPage(
      pw.Page(
        pageFormat: format,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            _officeHeader(
              title: 'COMPROBANTE DE PAGO',
              subtitle: 'Documento oficial emitido por AScobrar',
            ),
            pw.SizedBox(height: 16),
            pw.Container(
              padding: const pw.EdgeInsets.all(16),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey400),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Text(
                textoTicket,
                style: pw.TextStyle(
                  font: pw.Font.courier(),
                  fontSize: 11.5,
                  lineSpacing: 3,
                ),
              ),
            ),
            pw.Spacer(),
            _officeFooter(),
          ],
        ),
      ),
    );
    return doc.save();
  }

  Future<Uint8List> buildReceiptPdfFromRow({
    required DbRow row,
    required PdfPageFormat format,
  }) async {
    final textoTicket = (row['texto_ticket'] as String? ?? '');
    if (_isThermal(format)) {
      return buildTicketPdfFromText(textoTicket: textoTicket, format: format);
    }

    final folio = (row['folio_recibo'] as String? ?? 'REC');
    final cliente = (row['cliente_nombre'] as String? ?? 'Cliente');
    final prestamo = (row['codigo_prestamo'] as String? ?? '-');
    final cobrador = (row['cobrador_nombre'] as String? ?? 'Cobrador');
    final fecha = (row['fecha_pago_local'] as String? ?? '');
    final hora = (row['hora_pago_local'] as String? ?? '');
    final medio = (row['medio_pago'] as String? ?? 'efectivo').toUpperCase();
    final monto = ((row['monto_pagado'] as num?) ?? 0).toDouble();
    final pagadoGeneral = ((row['total_pagado_general'] as num?) ?? 0).toDouble();
    final saldoRestante = ((row['saldo_restante'] as num?) ?? 0).toDouble();
    final cuotasPagadas = ((row['cuotas_pagadas'] as num?) ?? 0).toInt();
    final cuotasFaltantes = ((row['cuotas_faltantes'] as num?) ?? 0).toInt();

    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: format,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            _officeHeader(
              title: 'COMPROBANTE DE PAGO',
              subtitle: 'Folio: $folio  |  Fecha: $fecha $hora',
            ),
            pw.SizedBox(height: 18),
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: PdfColors.grey300),
              ),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        _kvLine('Cliente:', cliente),
                        pw.SizedBox(height: 5),
                        _kvLine('Préstamo:', prestamo),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 20),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        _kvLine('Cobrador:', cobrador),
                        pw.SizedBox(height: 5),
                        _kvLine('Medio de pago:', medio),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 18),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 11),
              headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0A2A4A)),
              cellStyle: const pw.TextStyle(fontSize: 11),
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              border: pw.TableBorder.all(color: PdfColors.grey300),
              columnWidths: {
                0: const pw.FlexColumnWidth(3),
                1: const pw.FlexColumnWidth(1.5),
              },
              headers: ['Concepto', 'Detalle / Monto'],
              data: [
                ['Monto abonado en este pago', monto.toStringAsFixed(2)],
                ['Total acumulado pagado', pagadoGeneral.toStringAsFixed(2)],
                ['Cuotas pagadas / faltantes', '$cuotasPagadas pagadas / $cuotasFaltantes faltantes'],
                ['Saldo restante del préstamo', saldoRestante.toStringAsFixed(2)],
              ],
            ),
            pw.SizedBox(height: 18),
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                color: const PdfColor.fromInt(0xFFEAF7F0),
                border: pw.Border.all(color: const PdfColor.fromInt(0xFF1F9D55)),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'TOTAL RECIBIDO EN ESTE COMPROBANTE:',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12),
                  ),
                  pw.Text(
                    monto.toStringAsFixed(2),
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      fontSize: 16,
                      color: const PdfColor.fromInt(0xFF0E6B38),
                    ),
                  ),
                ],
              ),
            ),
            pw.Spacer(),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                _signatureBox('Firma del Cobrador'),
                _signatureBox('Firma del Cliente'),
              ],
            ),
            pw.SizedBox(height: 18),
            _officeFooter(),
          ],
        ),
      ),
    );

    return doc.save();
  }

  Future<Uint8List> buildCollectorClosingPdf({
    required CollectorSummary collector,
    required AccountingReport report,
    required PdfPageFormat format,
  }) async {
    final nowStr = DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now());
    final m = report.moneda;

    if (_isThermal(format)) {
      final lines = [
        '==============================',
        '  CIERRE DE CAJA COBRADOR     ',
        '  AScobrar - Avrora Soft      ',
        '  Vibola LLC                  ',
        '==============================',
        'Emision : $nowStr',
        'Rango   : ${report.fechaInicio}',
        '      a : ${report.fechaFin}',
        'Cobrador: ${collector.cobradorNombre}',
        '------------------------------',
        'Cobros realizados : ${collector.cantidadCobros}',
        'Clientes atendidos: ${collector.clientesAtendidos}',
        '------------------------------',
        'Efectivo      : $m ${collector.totalEfectivo.toStringAsFixed(2)}',
        'QR            : $m ${collector.totalQr.toStringAsFixed(2)}',
        'Transferencia : $m ${collector.totalTransferencia.toStringAsFixed(2)}',
        '==============================',
        'TOTAL A RENDIR: $m ${collector.totalRecaudado.toStringAsFixed(2)}',
        '==============================',
        '',
        'Firma Cobrador: ______________',
        '',
        'Firma Admin   : ______________',
        '',
        AppConstants.brandName,
      ].join('\n');
      return buildTicketPdfFromText(textoTicket: lines, format: format);
    }

    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: format,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            _officeHeader(
              title: 'CIERRE DE CAJA POR COBRADOR',
              subtitle: 'Emisión: $nowStr  |  Período: ${report.fechaInicio} al ${report.fechaFin}',
            ),
            pw.SizedBox(height: 18),
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: PdfColors.grey300),
              ),
              child: pw.Row(
                children: [
                  pw.Expanded(child: _kvLine('Cobrador:', collector.cobradorNombre)),
                  pw.Expanded(child: _kvLine('Cobros realizados:', '${collector.cantidadCobros}')),
                  pw.Expanded(child: _kvLine('Clientes atendidos:', '${collector.clientesAtendidos}')),
                ],
              ),
            ),
            pw.SizedBox(height: 18),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 11),
              headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0A2A4A)),
              cellStyle: const pw.TextStyle(fontSize: 11),
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              border: pw.TableBorder.all(color: PdfColors.grey300),
              headers: ['Medio de Pago', 'Monto Recaudado'],
              data: [
                ['Efectivo', '$m ${collector.totalEfectivo.toStringAsFixed(2)}'],
                ['QR', '$m ${collector.totalQr.toStringAsFixed(2)}'],
                ['Transferencia Bancaria', '$m ${collector.totalTransferencia.toStringAsFixed(2)}'],
              ],
            ),
            pw.SizedBox(height: 18),
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                color: const PdfColor.fromInt(0xFFEAF7F0),
                border: pw.Border.all(color: const PdfColor.fromInt(0xFF1F9D55)),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('TOTAL A RENDIR EN CAJA:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13)),
                  pw.Text(
                    '$m ${collector.totalRecaudado.toStringAsFixed(2)}',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 17, color: const PdfColor.fromInt(0xFF0E6B38)),
                  ),
                ],
              ),
            ),
            pw.Spacer(),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                _signatureBox('Entregué Conforme (Cobrador)'),
                _signatureBox('Recibí Conforme (Administrador)'),
              ],
            ),
            pw.SizedBox(height: 18),
            _officeFooter(),
          ],
        ),
      ),
    );
    return doc.save();
  }

  Future<Uint8List> buildGeneralClosingPdf({
    required AccountingReport report,
    required PdfPageFormat format,
  }) async {
    final nowStr = DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now());
    final m = report.moneda;

    if (_isThermal(format)) {
      final buffer = StringBuffer()
        ..writeln('==============================')
        ..writeln('     CIERRE GENERAL CAJA      ')
        ..writeln('     AScobrar - Avrora Soft   ')
        ..writeln('     Vibola LLC               ')
        ..writeln('==============================')
        ..writeln('Emision : $nowStr')
        ..writeln('Periodo : ${report.periodo.toUpperCase()}')
        ..writeln('Rango   : ${report.fechaInicio}')
        ..writeln('      a : ${report.fechaFin}')
        ..writeln('------------------------------')
        ..writeln('Cobros   : ${report.totalCobros}')
        ..writeln('Clientes : ${report.totalClientesAtendidos}')
        ..writeln('------------------------------')
        ..writeln('Efectivo : $m ${report.totalEfectivo.toStringAsFixed(2)}')
        ..writeln('QR       : $m ${report.totalQr.toStringAsFixed(2)}')
        ..writeln('Transf   : $m ${report.totalTransferencia.toStringAsFixed(2)}')
        ..writeln('TOTAL    : $m ${report.totalRecaudado.toStringAsFixed(2)}')
        ..writeln('------------------------------')
        ..writeln('Capital  : $m ${report.capitalRecuperado.toStringAsFixed(2)}')
        ..writeln('Gan.Bruta: $m ${report.gananciaBruta.toStringAsFixed(2)}')
        ..writeln('Gastos   : $m ${report.totalGastos.toStringAsFixed(2)}')
        ..writeln('GAN.NETA : $m ${report.gananciaNeta.toStringAsFixed(2)}')
        ..writeln('==============================')
        ..writeln('POR COBRADOR:');

      if (report.porCobrador.isEmpty) {
        buffer.writeln('Sin cobros en este periodo.');
      } else {
        for (final c in report.porCobrador) {
          buffer.writeln('- ${c.cobradorNombre}');
          buffer.writeln('  $m ${c.totalRecaudado.toStringAsFixed(2)} (${c.cantidadCobros} cobros)');
        }
      }
      buffer
        ..writeln('==============================')
        ..writeln(AppConstants.brandName);
      return buildTicketPdfFromText(textoTicket: buffer.toString(), format: format);
    }

    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: format,
        build: (_) => [
          _officeHeader(
            title: 'CIERRE GENERAL DE CAJA Y CONTABILIDAD',
            subtitle: 'Período: ${report.periodo.toUpperCase()} (${report.fechaInicio} al ${report.fechaFin})  |  Emisión: $nowStr',
          ),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10.5),
            headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0A2A4A)),
            cellStyle: const pw.TextStyle(fontSize: 10.5),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            border: pw.TableBorder.all(color: PdfColors.grey300),
            headers: ['Indicador Contable', 'Importe / Cantidad'],
            data: [
              ['Total Cobros Realizados', '${report.totalCobros} cobros (${report.totalClientesAtendidos} clientes)'],
              ['Recaudación Efectivo', '$m ${report.totalEfectivo.toStringAsFixed(2)}'],
              ['Recaudación QR', '$m ${report.totalQr.toStringAsFixed(2)}'],
              ['Recaudación Transferencia', '$m ${report.totalTransferencia.toStringAsFixed(2)}'],
              ['TOTAL RECAUDADO', '$m ${report.totalRecaudado.toStringAsFixed(2)}'],
              ['Capital Recuperado', '$m ${report.capitalRecuperado.toStringAsFixed(2)}'],
              ['Ganancia Bruta (Intereses)', '$m ${report.gananciaBruta.toStringAsFixed(2)}'],
              ['Gastos Operativos', '$m ${report.totalGastos.toStringAsFixed(2)}'],
              ['GANANCIA NETA DEL PERÍODO', '$m ${report.gananciaNeta.toStringAsFixed(2)}'],
            ],
          ),
          pw.SizedBox(height: 20),
          pw.Text(
            'Desglose de Rendición por Cobrador',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13),
          ),
          pw.SizedBox(height: 8),
          if (report.porCobrador.isEmpty)
            pw.Text('No se registraron cobros en este período.')
          else
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10),
              headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF154360)),
              cellStyle: const pw.TextStyle(fontSize: 10),
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              border: pw.TableBorder.all(color: PdfColors.grey300),
              headers: ['Cobrador', 'Cobros', 'Efectivo', 'QR', 'Transf.', 'Total'],
              data: report.porCobrador
                  .map((c) => [
                        c.cobradorNombre,
                        '${c.cantidadCobros}',
                        '$m ${c.totalEfectivo.toStringAsFixed(2)}',
                        '$m ${c.totalQr.toStringAsFixed(2)}',
                        '$m ${c.totalTransferencia.toStringAsFixed(2)}',
                        '$m ${c.totalRecaudado.toStringAsFixed(2)}',
                      ])
                  .toList(),
            ),
          pw.SizedBox(height: 26),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
            children: [
              _signatureBox('Responsable de Caja'),
              _signatureBox('Visto Bueno Administrador'),
            ],
          ),
          pw.SizedBox(height: 16),
          _officeFooter(),
        ],
      ),
    );
    return doc.save();
  }

  pw.Widget _officeHeader({required String title, required String subtitle}) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: const PdfColor.fromInt(0xFF0A1A2F),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'AScobrar - Avrora Soft',
                style: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 16),
              ),
              pw.Text(
                'Vibola LLC',
                style: const pw.TextStyle(color: PdfColors.amber200, fontSize: 11),
              ),
            ],
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                title,
                style: pw.TextStyle(color: PdfColors.cyan200, fontWeight: pw.FontWeight.bold, fontSize: 13),
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                subtitle,
                style: const pw.TextStyle(color: PdfColors.white, fontSize: 9.5),
              ),
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget _kvLine(String label, String value) {
    return pw.RichText(
      text: pw.TextSpan(
        children: [
          pw.TextSpan(text: '$label ', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10.5)),
          pw.TextSpan(text: value, style: const pw.TextStyle(fontSize: 10.5)),
        ],
      ),
    );
  }

  pw.Widget _signatureBox(String caption) {
    return pw.Column(
      children: [
        pw.Container(width: 170, height: 1, color: PdfColors.grey700),
        pw.SizedBox(height: 5),
        pw.Text(caption, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800)),
      ],
    );
  }

  pw.Widget _officeFooter() {
    return pw.Column(
      children: [
        pw.Divider(color: PdfColors.grey400),
        pw.Text(
          'Documento generado por ${AppConstants.brandName} · Conserve este comprobante para cualquier aclaración.',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          textAlign: pw.TextAlign.center,
        ),
      ],
    );
  }
}
