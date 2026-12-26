import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database/app_database.dart';
import '../../data/repositories/operations_repository.dart';
import '../../services/receipts/closing_pdf_service.dart';
import '../../widgets/real_size_pdf_dialog.dart';

class AccountingPanel extends StatefulWidget {
  final String licenseScope;
  final String currentUserName;
  final VoidCallback onOpenSettings;

  const AccountingPanel({
    super.key,
    required this.licenseScope,
    required this.currentUserName,
    required this.onOpenSettings,
  });

  @override
  State<AccountingPanel> createState() => _AccountingPanelState();
}

class _AccountingPanelState extends State<AccountingPanel> {
  String _periodo = 'diaria';
  AccountingReport? _report;
  bool _unlocked = true;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final db = await AppDatabase.instance.database;
    final licRows = await db.query(
      'licencias_asserial',
      where: 'ambito = ?',
      whereArgs: [widget.licenseScope],
      limit: 1,
    );

    bool allowed = true;
    if (licRows.isNotEmpty) {
      final bitmask = ((licRows.first['bitmask_modulos'] as num?) ?? 0).toInt();
      final firmaValida = ((licRows.first['firma_valida'] as num?) ?? 0).toInt() == 1;
      if (firmaValida && bitmask > 0) {
        allowed = (bitmask & 2) != 0;
      }
    }

    final report = await OperationsRepository.instance.getAccountingReport(periodo: _periodo);
    if (!mounted) return;
    setState(() {
      _unlocked = allowed;
      _report = report;
      _loading = false;
    });
  }

  Future<void> _addExpenseDialog() async {
    final conceptoCtrl = TextEditingController();
    final montoCtrl = TextEditingController();
    String categoria = 'operativo';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppTheme.bgCard,
          title: const Text('Registrar Pago / Gasto Operativo'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: conceptoCtrl, decoration: const InputDecoration(labelText: 'Concepto')),
              TextField(controller: montoCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Monto')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: categoria,
                decoration: const InputDecoration(labelText: 'Categoría'),
                items: const [
                  DropdownMenuItem(value: 'operativo', child: Text('Operativo')),
                  DropdownMenuItem(value: 'servicios', child: Text('Servicios / Insumos')),
                  DropdownMenuItem(value: 'personal', child: Text('Personal / Comisiones')),
                  DropdownMenuItem(value: 'general', child: Text('General')),
                ],
                onChanged: (v) => setLocal(() => categoria = v ?? 'operativo'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentCyan, foregroundColor: Colors.black),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Guardar gasto'),
            ),
          ],
        ),
      ),
    );

    final monto = double.tryParse(montoCtrl.text.trim()) ?? 0;
    if (ok == true && conceptoCtrl.text.trim().isNotEmpty && monto > 0) {
      await OperationsRepository.instance.addExpense(
        concepto: conceptoCtrl.text,
        categoria: categoria,
        monto: monto,
        registradoPor: widget.currentUserName,
      );
      await _loadData();
    }
    conceptoCtrl.dispose();
    montoCtrl.dispose();
  }

  Future<void> _openPdfDialog({
    required String title,
    required String fileName,
    required LayoutCallback buildPdf,
  }) async {
    await showRealSizePdfDialog(
      context: context,
      title: title,
      pdfFileName: fileName,
      buildPdf: buildPdf,
    );
  }

  Widget _kpiCard(String title, String value, Color color, {required double width}) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1729),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (!_unlocked) {
      return Center(
        child: Card(
          color: const Color(0xFF0E1729),
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock, color: AppTheme.accentYellow, size: 48),
                const SizedBox(height: 12),
                const Text(
                  'Módulo de Contabilidad bloqueado por licencia ASserial',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Activa un serial con el bit 1 (Contabilidad) habilitado.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: widget.onOpenSettings,
                  child: const Text('Ir a Configuración'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final r = _report!;
    final m = r.moneda;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 520;
        final kpiWidth = isNarrow ? (constraints.maxWidth - 40) : 210.0;

        return SingleChildScrollView(
          padding: EdgeInsets.all(isNarrow ? 14 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: ['diaria', 'semanal', 'mensual', 'anual'].map((p) {
                      final sel = _periodo == p;
                      return ChoiceChip(
                        label: Text(p.toUpperCase()),
                        selected: sel,
                        selectedColor: AppTheme.accentCyan,
                        labelStyle: TextStyle(
                          color: sel ? Colors.black : Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                        onSelected: (_) {
                          setState(() => _periodo = p);
                          _loadData();
                        },
                      );
                    }).toList(),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.accentGreen,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: () => _openPdfDialog(
                          title: 'Cierre General (${r.periodo.toUpperCase()})',
                          fileName: 'Cierre_General_${r.fechaFin}.pdf',
                          buildPdf: (fmt) => ClosingPdfService.instance.buildGeneralClosingPdf(
                            report: r,
                            format: fmt,
                          ),
                        ),
                        icon: const Icon(Icons.print, size: 18),
                        label: const Text('Cierre General (Tamaño Real)'),
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.accentFuchsia,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: _addExpenseDialog,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Registrar Pago / Gasto'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _kpiCard('Total Recaudado (${r.totalCobros})', '$m ${r.totalRecaudado.toStringAsFixed(2)}', AppTheme.accentCyan, width: kpiWidth),
                  _kpiCard('Efectivo / QR / Transf', '${r.totalEfectivo.toStringAsFixed(0)} / ${r.totalQr.toStringAsFixed(0)} / ${r.totalTransferencia.toStringAsFixed(0)}', AppTheme.accentYellow, width: kpiWidth),
                  _kpiCard('Capital Recuperado', '$m ${r.capitalRecuperado.toStringAsFixed(2)}', Colors.white, width: kpiWidth),
                  _kpiCard('Ganancia Bruta', '$m ${r.gananciaBruta.toStringAsFixed(2)}', AppTheme.accentGreen, width: kpiWidth),
                  _kpiCard('Gastos Operativos', '$m ${r.totalGastos.toStringAsFixed(2)}', AppTheme.accentFuchsia, width: kpiWidth),
                  _kpiCard('Ganancia Neta', '$m ${r.gananciaNeta.toStringAsFixed(2)}', AppTheme.accentGreen, width: kpiWidth),
                ],
              ),
              const SizedBox(height: 22),
              const Text(
                'Cierre del Día por Cobrador (Rendición de Caja)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.accentCyan),
              ),
              const SizedBox(height: 8),
              if (r.porCobrador.isEmpty)
                const Card(
                  color: Color(0xFF0E1729),
                  child: Padding(
                    padding: EdgeInsets.all(14),
                    child: Text('Sin cobros registrados en este período.'),
                  ),
                )
              else
                ...r.porCobrador.map(
                  (c) => Card(
                    color: const Color(0xFF0E1729),
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: AppTheme.accentGreen.withOpacity(0.45)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.badge, color: AppTheme.accentYellow, size: 22),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  c.cobradorNombre,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                ),
                              ),
                              Text(
                                '$m ${c.totalRecaudado.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  color: AppTheme.accentGreen,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Efectivo: $m ${c.totalEfectivo.toStringAsFixed(2)} | QR: $m ${c.totalQr.toStringAsFixed(2)} | Transf: $m ${c.totalTransferencia.toStringAsFixed(2)}',
                            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Cobros realizados: ${c.cantidadCobros} · Clientes atendidos: ${c.clientesAtendidos}',
                            style: const TextStyle(color: Colors.white60, fontSize: 12),
                          ),
                          const SizedBox(height: 10),
                          Align(
                            alignment: Alignment.centerRight,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.accentCyan,
                                foregroundColor: Colors.black,
                              ),
                              onPressed: () => _openPdfDialog(
                                title: 'Cierre de Caja — ${c.cobradorNombre}',
                                fileName: 'Cierre_${c.cobradorNombre.replaceAll(' ', '_')}_${r.fechaFin}.pdf',
                                buildPdf: (fmt) => ClosingPdfService.instance.buildCollectorClosingPdf(
                                  collector: c,
                                  report: r,
                                  format: fmt,
                                ),
                              ),
                              icon: const Icon(Icons.print, size: 16),
                              label: const Text('Cierre PDF / Ticket'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 22),
              Text(
                'Comprobantes / Notas del Período (${r.comprobantes.length})',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.accentCyan),
              ),
              const SizedBox(height: 8),
              if (r.comprobantes.isEmpty)
                const Card(
                  color: Color(0xFF0E1729),
                  child: Padding(
                    padding: EdgeInsets.all(14),
                    child: Text('No hay comprobantes emitidos en este período.'),
                  ),
                )
              else
                ...r.comprobantes.take(25).map((comp) {
                  final folio = (comp['folio_recibo'] as String? ?? 'REC');
                  final monto = ((comp['monto_pagado'] as num?) ?? 0).toDouble();
                  return Card(
                    color: const Color(0xFF0E1729),
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.receipt_long, color: AppTheme.accentCyan, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '$folio — ${comp['cliente_nombre']}',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                                ),
                              ),
                              Text(
                                '$m ${monto.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  color: AppTheme.accentGreen,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14.5,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${comp['fecha_pago_local']} ${comp['hora_pago_local']} | Cobrador: ${comp['cobrador_nombre']} | ${comp['medio_pago']}',
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppTheme.accentCyan,
                                side: const BorderSide(color: AppTheme.accentCyan),
                              ),
                              onPressed: () => _openPdfDialog(
                                title: 'Comprobante $folio',
                                fileName: 'Comprobante_$folio.pdf',
                                buildPdf: (fmt) => ClosingPdfService.instance.buildReceiptPdfFromRow(
                                  row: comp,
                                  format: fmt,
                                ),
                              ),
                              icon: const Icon(Icons.picture_as_pdf, size: 16),
                              label: const Text('Ticket / PDF'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              const SizedBox(height: 22),
              Text(
                'Gastos Operativos (${r.gastos.length})',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.accentFuchsia),
              ),
              const SizedBox(height: 8),
              if (r.gastos.isEmpty)
                const Card(
                  color: Color(0xFF0E1729),
                  child: Padding(
                    padding: EdgeInsets.all(14),
                    child: Text('Sin gastos registrados en este período.'),
                  ),
                )
              else
                ...r.gastos.map((g) {
                  final monto = ((g['monto'] as num?) ?? 0).toDouble();
                  return Card(
                    color: const Color(0xFF0E1729),
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.money_off, color: AppTheme.accentFuchsia, size: 20),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${g['concepto']} (${g['categoria']})',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                ),
                              ),
                              Text(
                                '- $m ${monto.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  color: AppTheme.accentFuchsia,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14.5,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Fecha: ${g['fecha_local']} | Registrado por: ${g['registrado_por']}',
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }
}
