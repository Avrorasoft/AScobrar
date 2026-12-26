import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/operations_repository.dart';
import '../../services/receipts/closing_pdf_service.dart';
import '../../widgets/real_size_pdf_dialog.dart';

class ReceiptsPanel extends StatefulWidget {
  const ReceiptsPanel({super.key});

  @override
  State<ReceiptsPanel> createState() => _ReceiptsPanelState();
}

class _ReceiptsPanelState extends State<ReceiptsPanel> {
  final _searchCtrl = TextEditingController();
  List<DbRow> _receipts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadReceipts();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadReceipts() async {
    setState(() => _loading = true);
    final rows = await OperationsRepository.instance.getReceiptsHistory(
      searchQuery: _searchCtrl.text,
    );
    if (!mounted) return;
    setState(() {
      _receipts = rows;
      _loading = false;
    });
  }

  Future<void> _openPdfPreview(DbRow row) async {
    final folio = (row['folio_recibo'] as String? ?? 'REC');
    await showRealSizePdfDialog(
      context: context,
      title: 'Ticket / PDF — $folio',
      pdfFileName: 'Comprobante_$folio.pdf',
      buildPdf: (format) => ClosingPdfService.instance.buildReceiptPdfFromRow(
        row: row,
        format: format,
      ),
    );
  }

  Future<void> _sendWhatsApp(DbRow row) async {
    final phone = (row['cliente_telefono'] as String? ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    final msg = (row['texto_whatsapp'] as String? ?? row['texto_ticket'] as String? ?? '');
    final uri = Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(msg)}');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _sendEmail(DbRow row) async {
    final email = (row['cliente_correo'] as String? ?? '').trim();
    final folio = (row['folio_recibo'] as String? ?? 'Comprobante');
    final msg = (row['texto_ticket'] as String? ?? '');
    final uri = Uri(
      scheme: 'mailto',
      path: email,
      queryParameters: {
        'subject': 'Comprobante de Pago $folio — AScobrar',
        'body': msg,
      },
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onSubmitted: (_) => _loadReceipts(),
                  decoration: InputDecoration(
                    hintText: 'Buscar por cliente, folio (REC-...) o cobrador...',
                    prefixIcon: const Icon(Icons.search, color: AppTheme.accentCyan),
                    filled: true,
                    fillColor: const Color(0xFF0E1729),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.accentCyan,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                ),
                onPressed: _loadReceipts,
                icon: const Icon(Icons.search),
                label: const Text('Buscar'),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _receipts.isEmpty
                  ? const Center(
                      child: Text('No hay comprobantes registrados todavía.'),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                      itemCount: _receipts.length,
                      itemBuilder: (_, i) {
                        final r = _receipts[i];
                        final monto = ((r['monto_pagado'] as num?) ?? 0).toDouble();
                        final saldo = ((r['saldo_restante'] as num?) ?? 0).toDouble();
                        return Card(
                          color: const Color(0xFF0E1729),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(color: AppTheme.accentCyan.withOpacity(0.35)),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.receipt_long, color: AppTheme.accentCyan),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        '${r['folio_recibo']} — ${r['cliente_nombre']} (${r['codigo_prestamo']})',
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                      ),
                                    ),
                                    Text(
                                      monto.toStringAsFixed(2),
                                      style: const TextStyle(
                                        color: AppTheme.accentGreen,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Fecha: ${r['fecha_pago_local']} ${r['hora_pago_local']} | Medio: ${r['medio_pago']} | Cobrador: ${r['cobrador_nombre']} | Saldo restante: ${saldo.toStringAsFixed(2)}',
                                  style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppTheme.accentCyan,
                                        foregroundColor: Colors.black,
                                      ),
                                      onPressed: () => _openPdfPreview(r),
                                      icon: const Icon(Icons.print, size: 16),
                                      label: const Text('Previsualizar (Tamaño Real)'),
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppTheme.accentGreen,
                                        side: const BorderSide(color: AppTheme.accentGreen),
                                      ),
                                      onPressed: () => _sendWhatsApp(r),
                                      icon: const Icon(Icons.chat, size: 16),
                                      label: const Text('WhatsApp'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: () => _sendEmail(r),
                                      icon: const Icon(Icons.email, size: 16),
                                      label: const Text('Correo'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
