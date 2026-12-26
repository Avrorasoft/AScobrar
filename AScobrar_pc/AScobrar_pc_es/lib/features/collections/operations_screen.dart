import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/operations_repository.dart';
import '../../services/asserial/asserial_service.dart';
import '../../services/demo/demo_seed_service.dart';
import '../../services/receipts/closing_pdf_service.dart';
import '../../services/receipts/receipt_service.dart';
import '../../services/sound/payment_sound_service.dart';
import '../../widgets/real_size_pdf_dialog.dart';
import '../../widgets/sync_server_button.dart';
import '../accounting/accounting_panel.dart';
import '../backup/backup_panel.dart';
import '../license/license_screen.dart';
import '../receipts/receipts_panel.dart';
import '../settings/settings_screen.dart';

class OperationsScreen extends StatefulWidget {
  final int? cobradorId;
  final String cobradorNombre;
  final String currentUserRole;
  final String origenDispositivo;
  final bool isAdmin;
  final VoidCallback onLogout;

  const OperationsScreen({
    super.key,
    required this.cobradorId,
    required this.cobradorNombre,
    required this.currentUserRole,
    required this.origenDispositivo,
    required this.isAdmin,
    required this.onLogout,
  });

  @override
  State<OperationsScreen> createState() => _OperationsScreenState();
}

class _OperationsScreenState extends State<OperationsScreen> {
  // 0:Cobros 1:Préstamos 2:Clientes 3:Comprobantes 4:Autorizaciones 5:Contabilidad 6:Configuración
  int _selectedIndex = 0;
  List<DbRow> _clients = [];
  List<DbRow> _loans = [];
  List<DbRow> _requests = [];
  List<DbRow> _collectors = [];
  bool _loading = true;

  bool _strobeOn = false;
  bool _alarmMuted = false;
  Timer? _strobeTimer;

  @override
  void initState() {
    super.initState();
    _strobeTimer = Timer.periodic(const Duration(milliseconds: 450), (_) {
      if (mounted) setState(() => _strobeOn = !_strobeOn);
    });
    _bootAndRefresh();
  }

  @override
  void dispose() {
    _strobeTimer?.cancel();
    PaymentSoundService.instance.stopAlarm();
    super.dispose();
  }

  Future<void> _bootAndRefresh() async {
    await DemoSeedService.instance.checkInstallerDemoFlag(
      origenDispositivo: widget.origenDispositivo,
    );
    await _refreshAll(triggerAlarmIfOverdue: true);
  }

  Future<void> _refreshAll({bool triggerAlarmIfOverdue = false}) async {
    setState(() => _loading = true);
    final clients = await OperationsRepository.instance.getClients();
    final loans = await OperationsRepository.instance.getLoansWithSummary();
    final requests = await OperationsRepository.instance.getAuthorizationRequests();
    final collectors = await OperationsRepository.instance.getCollectors();
    if (!mounted) return;
    setState(() {
      _clients = clients;
      _loans = loans;
      _requests = requests;
      _collectors = collectors;
      _loading = false;
    });

    if (triggerAlarmIfOverdue && !_alarmMuted && _selectedIndex == 0) {
      final hasOverdue = _getVisibleActiveLoans().any(_isOverdue);
      if (hasOverdue) {
        await PaymentSoundService.instance.playOverdueAlarm();
      }
    }
  }

  bool _isOverdue(DbRow loan) => (((loan['cuotas_vencidas'] as num?) ?? 0).toInt()) > 0;

  int _overdueDays(DbRow loan) {
    final firstStr = loan['primera_vencida'] as String?;
    if (firstStr == null || firstStr.isEmpty) return 0;
    final dt = DateTime.tryParse(firstStr);
    if (dt == null) return 0;
    final diff = DateTime.now().difference(dt).inDays;
    return diff < 1 ? 1 : diff;
  }

  List<DbRow> _getVisibleActiveLoans() {
    return _loans.where((l) {
      if (l['estado'] != 'activo') return false;
      if (widget.isAdmin) return true;
      final assigned = (l['cobrador_id'] as num?)?.toInt();
      return assigned == null || assigned == widget.cobradorId;
    }).toList();
  }

  String _sectionTitle() {
    switch (_selectedIndex) {
      case 0:
        return 'Cobros';
      case 1:
        return 'Préstamos';
      case 2:
        return 'Clientes';
      case 3:
        return 'Comprobantes / Notas';
      case 4:
        return widget.isAdmin ? 'Autorizaciones' : 'Mis Solicitudes';
      case 5:
        return 'Contabilidad';
      case 6:
        return 'Configuración';
      default:
        return 'AScobrar PC';
    }
  }

  Widget _loanDetailChip(String label, String value, {Color valueColor = Colors.white}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1221),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white12),
      ),
      child: RichText(
        text: TextSpan(
          children: [
            TextSpan(text: '$label: ', style: const TextStyle(color: Colors.white60, fontSize: 11.5)),
            TextSpan(text: value, style: TextStyle(color: valueColor, fontWeight: FontWeight.bold, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _buildLoanBreakdown(DbRow l) {
    final capital = ((l['capital'] as num?) ?? 0).toDouble();
    final tasa = ((l['tasa_interes'] as num?) ?? 0).toDouble();
    final total = ((l['total_a_pagar'] as num?) ?? 0).toDouble();
    final pagado = ((l['total_pagado'] as num?) ?? 0).toDouble();
    final saldo = (total - pagado) < 0 ? 0.0 : (total - pagado);
    final cuota = ((l['monto_cuota'] as num?) ?? 0).toDouble();
    final freq = (l['frecuencia'] as String? ?? 'diario').toUpperCase();
    final desembolso = (l['fecha_desembolso'] as String? ?? '-');
    final pagadas = ((l['cuotas_pagadas'] as num?) ?? 0).toInt();
    final faltantes = ((l['cuotas_faltantes'] as num?) ?? 0).toInt();
    final totalCuotas = ((l['num_cuotas'] as num?) ?? 0).toInt();

    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        _loanDetailChip('Capital', capital.toStringAsFixed(2)),
        _loanDetailChip('Interés', '${tasa.toStringAsFixed(1)}%'),
        _loanDetailChip('Total', total.toStringAsFixed(2), valueColor: AppTheme.accentCyan),
        _loanDetailChip('Pagado', pagado.toStringAsFixed(2), valueColor: AppTheme.accentGreen),
        _loanDetailChip('Saldo', saldo.toStringAsFixed(2), valueColor: AppTheme.accentYellow),
        _loanDetailChip('Cuota ($freq)', cuota.toStringAsFixed(2)),
        _loanDetailChip('Cuotas', '$pagadas/$totalCuotas (faltan $faltantes)'),
        _loanDetailChip('Desembolso', desembolso),
        _loanDetailChip('Cobrador', (l['cobrador_asignado_nombre'] as String? ?? 'Sin asignar'), valueColor: AppTheme.accentCyan),
      ],
    );
  }

  Future<void> _showClientHistoryDialog(DbRow client) async {
    final clientId = client['id'] as int;
    final history = await OperationsRepository.instance.getClientCreditHistory(clientId);
    if (!mounted) return;

    final activeLoans = history.where((h) => (h['estado'] as String? ?? '') == 'activo').toList();
    final paidLoans = history.where((h) {
      final st = (h['estado'] as String? ?? '');
      return st == 'cancelado' || st == 'archivado';
    }).toList();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        title: Text('Historial del Cliente — ${client['nombre_completo']}'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Código: ${client['codigo_cliente']} | CI: ${client['documento']} | Tel: ${client['telefono']}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
                const Divider(height: 20, color: Colors.white12),
                const Text(
                  'CRÉDITO ACTUAL EN PAGO',
                  style: TextStyle(color: AppTheme.accentCyan, fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 8),
                if (activeLoans.isEmpty)
                  const Text('Sin crédito activo actualmente.', style: TextStyle(color: Colors.white60))
                else
                  ...activeLoans.map((a) {
                    final total = ((a['total_a_pagar'] as num?) ?? 0).toDouble();
                    final pagado = ((a['total_pagado'] as num?) ?? 0).toDouble();
                    final saldo = (total - pagado) < 0 ? 0.0 : (total - pagado);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A1628),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppTheme.accentCyan.withOpacity(0.5)),
                      ),
                      child: Text(
                        '${a['codigo_prestamo']} · Total: ${total.toStringAsFixed(2)} · Pagado: ${pagado.toStringAsFixed(2)} · Saldo: ${saldo.toStringAsFixed(2)} · Cuotas: ${a['cuotas_pagadas']}/${a['num_cuotas']}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                      ),
                    );
                  }),
                const SizedBox(height: 16),
                Text(
                  'CRÉDITOS HISTÓRICOS YA PAGADOS (${paidLoans.length})',
                  style: const TextStyle(color: AppTheme.accentGreen, fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 8),
                if (paidLoans.isEmpty)
                  const Text('Aún no tiene créditos históricos cancelados.', style: TextStyle(color: Colors.white60))
                else
                  ...paidLoans.map((p) {
                    final total = ((p['total_a_pagar'] as num?) ?? 0).toDouble();
                    final inicio = (p['fecha_desembolso'] as String? ?? '-');
                    final fin = (p['fecha_ultimo_pago'] as String? ?? '-');
                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0E1F18),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppTheme.accentGreen.withOpacity(0.4)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle, color: AppTheme.accentGreen, size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${p['codigo_prestamo']} | Monto: ${total.toStringAsFixed(2)} | $inicio → $fin',
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          const Text(
                            'PAGADO',
                            style: TextStyle(color: AppTheme.accentGreen, fontWeight: FontWeight.bold, fontSize: 11.5),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
        ],
      ),
    );
  }

  String _describeMapSource(String raw, String fallbackAddress) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return fallbackAddress.trim().isNotEmpty
          ? 'Dirección: ${fallbackAddress.trim()}'
          : 'Sin ubicación registrada';
    }
    if (trimmed.contains('<') && trimmed.contains('>')) return 'Mapa HTML / iframe embebido';
    if (trimmed.toLowerCase().endsWith('.html') || trimmed.toLowerCase().endsWith('.htm')) {
      return 'Mapa HTML local';
    }
    return trimmed;
  }

  Widget _buildClickableMapCard({
    required String clienteNombre,
    required String direccion,
    required String mapaUrl,
    required Object? clientId,
    bool compact = false,
  }) {
    final hasHtml = mapaUrl.contains('<') && mapaUrl.contains('>');
    final subtitle = _describeMapSource(mapaUrl, direccion);

    return InkWell(
      onTap: () => OperationsRepository.instance.openClientMapGuide(
        mapaUrl: mapaUrl,
        direccion: direccion,
        clienteNombre: clienteNombre,
        clientId: clientId,
      ),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: compact ? 64 : 92,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.accentCyan.withOpacity(0.55)),
          gradient: const LinearGradient(
            colors: [Color(0xFF0A1B30), Color(0xFF0E2942)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _MiniMapPainter())),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.accentGreen.withOpacity(0.18),
                        shape: BoxShape.circle,
                        border: Border.all(color: AppTheme.accentGreen),
                      ),
                      child: const Icon(Icons.location_on, color: AppTheme.accentGreen, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hasHtml
                                ? 'Mapa HTML de la casa — Clic para abrir'
                                : 'Mapa de la casa — Clic para guía "Cómo llegar"',
                            style: const TextStyle(
                              color: AppTheme.accentCyan,
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppTheme.accentGreen,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.directions, color: Colors.black, size: 16),
                          SizedBox(width: 4),
                          Text(
                            'Cómo llegar',
                            style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showFinalSettlementDialog(int prestamoId) async {
    final data = await OperationsRepository.instance.getLoanSettlementData(prestamoId);
    if (data == null || !mounted) return;

    final codigo = (data['codigo_prestamo'] as String? ?? 'CREDITO');
    final cliente = (data['cliente_nombre'] as String? ?? 'Cliente');
    final phoneCtrl = TextEditingController(text: (data['cliente_telefono'] as String? ?? ''));
    final emailCtrl = TextEditingController(text: (data['cliente_correo'] as String? ?? ''));
    final plainText = ClosingPdfService.instance.buildFinalSettlementText(data);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        title: Text('Documento Final (Paz y Salvo) — $codigo'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E291C),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.accentGreen),
                  ),
                  child: SelectableText(
                    plainText,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'WhatsApp cliente')),
                TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Correo cliente')),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentCyan, foregroundColor: Colors.black),
                      onPressed: () => showRealSizePdfDialog(
                        context: ctx,
                        title: 'Documento Final — $codigo',
                        pdfFileName: 'Paz_y_Salvo_${codigo}_${cliente.replaceAll(' ', '_')}.pdf',
                        initialPaperMm: 210,
                        buildPdf: (format) => ClosingPdfService.instance.buildFinalSettlementPdf(
                          data: data,
                          format: format,
                        ),
                      ),
                      icon: const Icon(Icons.picture_as_pdf),
                      label: const Text('Previsualizar / Imprimir PDF'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.accentGreen,
                        side: const BorderSide(color: AppTheme.accentGreen),
                      ),
                      onPressed: () async {
                        final phone = phoneCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
                        final uri = Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(plainText)}');
                        await launchUrl(uri, mode: LaunchMode.externalApplication);
                      },
                      icon: const Icon(Icons.chat),
                      label: const Text('WhatsApp'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final uri = Uri(
                          scheme: 'mailto',
                          path: emailCtrl.text.trim(),
                          queryParameters: {
                            'subject': 'Certificado de Cancelación Total $codigo — AScobrar',
                            'body': plainText,
                          },
                        );
                        await launchUrl(uri, mode: LaunchMode.externalApplication);
                      },
                      icon: const Icon(Icons.email),
                      label: const Text('Correo'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
        ],
      ),
    );
    phoneCtrl.dispose();
    emailCtrl.dispose();
  }

  Future<void> _showAuthorizationSentDialog({
    required String tipoEntidad,
    required String resumen,
  }) async {
    final msg = OperationsRepository.instance.buildAuthorizationMessage(
      tipoEntidad: tipoEntidad,
      resumen: resumen,
      cobradorNombre: widget.cobradorNombre,
    );
    final phoneCtrl = TextEditingController(text: '591');

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        title: const Text('Solicitud enviada a validación'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Tu registro quedó pendiente. Recién ingresará al sistema cuando el Administrador lo apruebe.',
                style: TextStyle(color: AppTheme.accentYellow),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.bgPrimary,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.accentCyan),
                ),
                child: SelectableText(msg, style: const TextStyle(fontSize: 12)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                decoration: const InputDecoration(labelText: 'WhatsApp del Administrador (sin +)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: msg));
              if (!ctx.mounted) return;
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(content: Text('Mensaje de autorización copiado.')),
              );
            },
            icon: const Icon(Icons.copy),
            label: const Text('Copiar'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentGreen, foregroundColor: Colors.black),
            onPressed: () => OperationsRepository.instance.sendAuthorizationWhatsApp(
              adminPhoneDigits: phoneCtrl.text,
              message: msg,
            ),
            icon: const Icon(Icons.chat),
            label: const Text('Enviar al Admin'),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
        ],
      ),
    );
    phoneCtrl.dispose();
  }

  Future<void> _showAddClientDialog() async {
    final nameCtrl = TextEditingController();
    final docCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final addrCtrl = TextEditingController();
    final mapaCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        title: Text(widget.isAdmin ? 'Nuevo cliente' : 'Proponer nuevo cliente (requiere autorización)'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Nombre completo')),
                TextField(controller: docCtrl, decoration: const InputDecoration(labelText: 'CI / Documento')),
                TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'WhatsApp / Teléfono')),
                TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Correo electrónico')),
                TextField(controller: addrCtrl, decoration: const InputDecoration(labelText: 'Dirección de la casa')),
                const SizedBox(height: 10),
                TextField(
                  controller: mapaCtrl,
                  minLines: 3,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Ubicación de la casa (Link Google Maps, HTML / <iframe> o .html)',
                    hintText: 'https://maps.app.goo.gl/... o <iframe src="..."></iframe>',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(widget.isAdmin ? 'Guardar' : 'Enviar a autorización'),
          ),
        ],
      ),
    );

    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      if (widget.isAdmin) {
        await OperationsRepository.instance.createClient(
          nombreCompleto: nameCtrl.text,
          documento: docCtrl.text,
          telefono: phoneCtrl.text,
          correo: emailCtrl.text,
          direccion: addrCtrl.text,
          mapaUrl: mapaCtrl.text,
          rutaId: null,
          origenDispositivo: widget.origenDispositivo,
        );
      } else {
        final mapInfo = _describeMapSource(mapaCtrl.text, addrCtrl.text);
        final resumen = 'Cliente: ${nameCtrl.text.trim()} | Tel: ${phoneCtrl.text.trim()} | $mapInfo';
        await OperationsRepository.instance.createAuthorizationRequest(
          tipoEntidad: 'cliente',
          payload: {
            'nombre_completo': nameCtrl.text.trim(),
            'documento': docCtrl.text.trim(),
            'telefono': phoneCtrl.text.trim(),
            'correo': emailCtrl.text.trim(),
            'direccion': addrCtrl.text.trim(),
            'mapa_url': mapaCtrl.text.trim(),
            'ruta_id': null,
          },
          resumen: resumen,
          solicitadoPorId: widget.cobradorId,
          solicitadoPorNombre: widget.cobradorNombre,
          origenDispositivo: widget.origenDispositivo,
        );
        if (mounted) {
          await _showAuthorizationSentDialog(tipoEntidad: 'cliente', resumen: resumen);
        }
      }
      await _refreshAll();
    }
    for (final c in [nameCtrl, docCtrl, phoneCtrl, emailCtrl, addrCtrl, mapaCtrl]) {
      c.dispose();
    }
  }

  Future<void> _showAddLoanDialog() async {
    if (_clients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Primero debe existir al menos un cliente autorizado.')),
      );
      return;
    }
    int selectedClientId = _clients.first['id'] as int;
    int? selectedCollectorId = widget.isAdmin
        ? (_collectors.isNotEmpty ? _collectors.first['id'] as int? : null)
        : widget.cobradorId;
    final capitalCtrl = TextEditingController(text: '1000');
    final rateCtrl = TextEditingController(text: '20');
    final cuotasCtrl = TextEditingController(text: '20');
    String freq = 'diario';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppTheme.bgCard,
          title: Text(widget.isAdmin ? 'Nuevo préstamo' : 'Proponer préstamo (requiere autorización)'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    value: selectedClientId,
                    decoration: const InputDecoration(labelText: 'Cliente'),
                    items: _clients
                        .map((c) => DropdownMenuItem<int>(
                              value: c['id'] as int,
                              child: Text(c['nombre_completo'] as String? ?? 'Cliente'),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setLocal(() => selectedClientId = v);
                    },
                  ),
                  if (widget.isAdmin) ...[
                    const SizedBox(height: 8),
                    DropdownButtonFormField<int?>(
                      isExpanded: true,
                      value: selectedCollectorId,
                      decoration: const InputDecoration(labelText: 'Cobrador asignado'),
                      items: [
                        const DropdownMenuItem<int?>(value: null, child: Text('Sin asignar')),
                        ..._collectors.map(
                          (u) => DropdownMenuItem<int?>(
                            value: u['id'] as int,
                            child: Text('${u['nombre_completo']} (${u['rol']})'),
                          ),
                        ),
                      ],
                      onChanged: (v) => setLocal(() => selectedCollectorId = v),
                    ),
                  ],
                  TextField(controller: capitalCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Capital')),
                  TextField(controller: rateCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Interés (%)')),
                  TextField(controller: cuotasCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Cantidad de cuotas')),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    value: freq,
                    decoration: const InputDecoration(labelText: 'Frecuencia'),
                    items: const [
                      DropdownMenuItem(value: 'diario', child: Text('Diario')),
                      DropdownMenuItem(value: 'semanal', child: Text('Semanal')),
                      DropdownMenuItem(value: 'quincenal', child: Text('Quincenal')),
                      DropdownMenuItem(value: 'mensual', child: Text('Mensual')),
                    ],
                    onChanged: (v) => setLocal(() => freq = v ?? 'diario'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(widget.isAdmin ? 'Crear préstamo' : 'Enviar a autorización'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      final capital = double.tryParse(capitalCtrl.text.trim()) ?? 0;
      final rate = double.tryParse(rateCtrl.text.trim()) ?? 0;
      final cuotas = int.tryParse(cuotasCtrl.text.trim()) ?? 1;
      if (capital > 0 && cuotas > 0) {
        final clientRow = _clients.firstWhere((c) => c['id'] == selectedClientId);
        if (widget.isAdmin) {
          await OperationsRepository.instance.createLoanWithInstallments(
            clienteId: selectedClientId,
            rutaId: null,
            cobradorId: selectedCollectorId,
            capital: capital,
            tasaInteres: rate,
            frecuencia: freq,
            numCuotas: cuotas,
            creadoPorId: widget.cobradorId,
            origenDispositivo: widget.origenDispositivo,
          );
        } else {
          final resumen = 'Préstamo a ${clientRow['nombre_completo']}: Capital $capital, $rate%, $cuotas cuotas ($freq)';
          await OperationsRepository.instance.createAuthorizationRequest(
            tipoEntidad: 'prestamo',
            payload: {
              'cliente_id': selectedClientId,
              'ruta_id': null,
              'cobrador_id': widget.cobradorId,
              'capital': capital,
              'tasa_interes': rate,
              'frecuencia': freq,
              'num_cuotas': cuotas,
            },
            resumen: resumen,
            solicitadoPorId: widget.cobradorId,
            solicitadoPorNombre: widget.cobradorNombre,
            origenDispositivo: widget.origenDispositivo,
          );
          if (mounted) {
            await _showAuthorizationSentDialog(tipoEntidad: 'prestamo', resumen: resumen);
          }
        }
        await _refreshAll();
      }
    }
    capitalCtrl.dispose();
    rateCtrl.dispose();
    cuotasCtrl.dispose();
  }

  Future<void> _showChangeCollectorDialog(DbRow loan) async {
    int? selectedId = (loan['cobrador_id'] as num?)?.toInt();
    final validIds = _collectors.map((u) => u['id'] as int).toSet();
    if (selectedId != null && !validIds.contains(selectedId)) {
      selectedId = null;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppTheme.bgCard,
          title: Text('Cambiar cobrador — ${loan['codigo_prestamo']}'),
          content: SizedBox(
            width: 400,
            child: DropdownButtonFormField<int?>(
              isExpanded: true,
              value: selectedId,
              decoration: const InputDecoration(labelText: 'Selecciona el cobrador asignado'),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('Sin asignar')),
                ..._collectors.map(
                  (u) => DropdownMenuItem<int?>(
                    value: u['id'] as int,
                    child: Text('${u['nombre_completo']} (${u['rol']})'),
                  ),
                ),
              ],
              onChanged: (v) => setLocal(() => selectedId = v),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentCyan, foregroundColor: Colors.black),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Guardar cambio'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      await OperationsRepository.instance.assignLoanCollector(
        prestamoId: loan['id'] as int,
        cobradorId: selectedId,
      );
      await _refreshAll();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cobrador del préstamo actualizado.')),
      );
    }
  }

  Future<void> _showCollectDialog(DbRow loan) async {
    final montoSugerido = ((loan['monto_cuota'] as num?) ?? 0).toDouble();
    final amountCtrl = TextEditingController(text: montoSugerido.toStringAsFixed(2));
    String method = 'efectivo';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AppTheme.bgCard,
          title: Text('Registrar cobro — ${loan['cliente_nombre']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Cobrador: ${widget.cobradorNombre}', style: const TextStyle(color: AppTheme.accentCyan)),
              const SizedBox(height: 8),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Monto recibido', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              DropdownButton<String>(
                isExpanded: true,
                value: method,
                items: const [
                  DropdownMenuItem(value: 'efectivo', child: Text('Efectivo')),
                  DropdownMenuItem(value: 'qr', child: Text('QR')),
                  DropdownMenuItem(value: 'transferencia', child: Text('Transferencia')),
                ],
                onChanged: (v) => setLocal(() => method = v ?? 'efectivo'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentGreen, foregroundColor: Colors.black),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Cobrar y generar recibo'),
            ),
          ],
        ),
      ),
    );

    final amount = double.tryParse(amountCtrl.text.trim()) ?? 0;
    amountCtrl.dispose();

    if (ok == true && amount > 0) {
      final prestamoId = loan['id'] as int;
      final uid = await AsserialService.instance.getHardwareUid();
      final receipt = await OperationsRepository.instance.registerPayment(
        prestamoId: prestamoId,
        cobradorId: widget.cobradorId,
        cobradorNombre: widget.cobradorNombre,
        montoPagado: amount,
        medioPago: method,
        deviceId: uid,
        origenDispositivo: widget.origenDispositivo,
      );
      await PaymentSoundService.instance.playPaymentSuccess();
      await _refreshAll();
      if (!mounted) return;
      await _showReceiptPreviewDialog(
        receipt,
        prestamoId: prestamoId,
        defaultPhone: (loan['cliente_telefono'] as String? ?? ''),
        defaultEmail: (loan['cliente_correo'] as String? ?? ''),
      );
    }
  }

  Future<void> _showPrintPreviewDialog(ReceiptData receipt) async {
    await showRealSizePdfDialog(
      context: context,
      title: 'Previsualización — ${receipt.folioRecibo}',
      pdfFileName: 'Comprobante_${receipt.folioRecibo}.pdf',
      initialPaperMm: receipt.papelMm,
      buildPdf: (format) => ReceiptService.instance.buildPdfBytes(receipt, format: format),
      onPrinted: (_) => ReceiptService.instance.markPrintedUsb(receipt.comprobanteId),
    );
  }

  Future<void> _showReceiptPreviewDialog(
    ReceiptData receipt, {
    required int prestamoId,
    required String defaultPhone,
    required String defaultEmail,
  }) async {
    final phoneCtrl = TextEditingController(text: defaultPhone);
    final emailCtrl = TextEditingController(text: defaultEmail);
    final isFullyPaid = receipt.saldoRestante <= 0.009;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        title: Text('Comprobante ${receipt.folioRecibo}'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isFullyPaid) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0E291C),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.accentGreen, width: 1.5),
                    ),
                    child: const Text(
                      'CRÉDITO CANCELADO EN SU TOTALIDAD (SALDO 0.00). Ya puedes emitir el Documento Final de Paz y Salvo.',
                      style: TextStyle(color: AppTheme.accentGreen, fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                ],
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.bgPrimary,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.accentCyan),
                  ),
                  child: SelectableText(
                    receipt.textoTicket,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'WhatsApp cliente')),
                TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Correo cliente')),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentGreen, foregroundColor: Colors.black),
                      onPressed: () => ReceiptService.instance.sendWhatsApp(receipt, phoneDigits: phoneCtrl.text),
                      icon: const Icon(Icons.chat),
                      label: const Text('WhatsApp'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => ReceiptService.instance.sendEmail(receipt, emailTo: emailCtrl.text),
                      icon: const Icon(Icons.email),
                      label: const Text('Correo'),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentCyan, foregroundColor: Colors.black),
                      onPressed: () => _showPrintPreviewDialog(receipt),
                      icon: const Icon(Icons.print),
                      label: const Text('Previsualizar (Tamaño Real)'),
                    ),
                    if (isFullyPaid)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentYellow, foregroundColor: Colors.black),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showFinalSettlementDialog(prestamoId);
                        },
                        icon: const Icon(Icons.verified),
                        label: const Text('Documento Final (Paz y Salvo)'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
        ],
      ),
    );

    phoneCtrl.dispose();
    emailCtrl.dispose();
  }

  Widget _sidebarButton({
    required IconData icon,
    required String label,
    required int index,
  }) {
    final active = _selectedIndex == index;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () {
          setState(() => _selectedIndex = index);
          if (index == 0 && !_alarmMuted && _getVisibleActiveLoans().any(_isOverdue)) {
            PaymentSoundService.instance.playOverdueAlarm();
          }
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: active ? AppTheme.accentCyan : const Color(0xFF0E1626),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? AppTheme.accentCyan : AppTheme.accentCyan.withOpacity(0.35),
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: active ? Colors.black : Colors.white),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: active ? Colors.black : Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSidebar(int pendingCount) {
    return Container(
      width: 245,
      color: const Color(0xFF0A1120),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF0E182B),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.accentCyan.withOpacity(0.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'AScobrar - Avrora Soft',
                  style: TextStyle(
                    color: AppTheme.accentCyan,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Vibola LLC',
                  style: TextStyle(
                    color: AppTheme.accentYellow,
                    fontWeight: FontWeight.bold,
                    fontSize: 11.5,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${widget.cobradorNombre} (${widget.currentUserRole})',
                  style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Expanded(
            child: ListView(
              children: [
                _sidebarButton(icon: Icons.payments, label: 'Cobros', index: 0),
                _sidebarButton(icon: Icons.request_quote, label: 'Préstamos', index: 1),
                _sidebarButton(icon: Icons.people, label: 'Clientes', index: 2),
                _sidebarButton(icon: Icons.receipt_long, label: 'Comprobantes', index: 3),
                _sidebarButton(
                  icon: Icons.approval,
                  label: widget.isAdmin
                      ? 'Autorizaciones ($pendingCount)'
                      : 'Mis Solicitudes ($pendingCount)',
                  index: 4,
                ),
                if (widget.isAdmin) ...[
                  const Divider(height: 20, color: Colors.white12),
                  _sidebarButton(icon: Icons.account_balance, label: 'Contabilidad', index: 5),
                  _sidebarButton(icon: Icons.settings, label: 'Configuración', index: 6),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.accentFuchsia,
              side: const BorderSide(color: AppTheme.accentFuchsia),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            onPressed: widget.onLogout,
            icon: const Icon(Icons.logout, size: 18),
            label: const Text('Salir al Login', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildOverdueBanner(int overdueCount) {
    final bgColor = _strobeOn
        ? const Color(0xFF4A0A26)
        : const Color(0xFF3A2800);
    final borderColor = _strobeOn ? AppTheme.accentFuchsia : AppTheme.accentYellow;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 2),
      ),
      child: Row(
        children: [
          Icon(
            Icons.warning_amber_rounded,
            color: borderColor,
            size: 28,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'ALERTA DE MOROSOS: $overdueCount ${overdueCount == 1 ? "deudor tiene" : "deudores tienen"} cuotas vencidas.',
              style: TextStyle(
                color: _strobeOn ? Colors.white : AppTheme.accentYellow,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: BorderSide(color: borderColor),
            ),
            onPressed: () {
              setState(() => _alarmMuted = !_alarmMuted);
              if (_alarmMuted) {
                PaymentSoundService.instance.stopAlarm();
              } else {
                PaymentSoundService.instance.playOverdueAlarm();
              }
            },
            icon: Icon(_alarmMuted ? Icons.volume_off : Icons.volume_up, size: 18),
            label: Text(_alarmMuted ? 'Alarma silenciada' : 'Silenciar alarma'),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (_selectedIndex == 3) {
      return const ReceiptsPanel();
    }
    if (_selectedIndex == 5 && widget.isAdmin) {
      return AccountingPanel(
        licenseScope: AppConstants.scopePc,
        currentUserName: widget.cobradorNombre,
        onOpenSettings: () => setState(() => _selectedIndex = 6),
      );
    }
    if (_selectedIndex == 6 && widget.isAdmin) {
      return SettingsPanel(
        onDataReset: () => _refreshAll(triggerAlarmIfOverdue: true),
        onOpenLicense: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const LicenseScreen(scope: AppConstants.scopePc)),
          );
          if (mounted) setState(() {});
        },
        onOpenBackup: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => Scaffold(
                backgroundColor: const Color(0xFF070C17),
                appBar: AppBar(
                  backgroundColor: const Color(0xFF0A1120),
                  title: const Text('Respaldo y Restauración'),
                ),
                body: BackupPanel(onDatabaseRestored: () => _refreshAll(triggerAlarmIfOverdue: true)),
              ),
            ),
          );
          await _refreshAll();
        },
      );
    }

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_selectedIndex == 0) {
      final activeLoans = _getVisibleActiveLoans();
      if (activeLoans.isEmpty) {
        return const Center(child: Text('No hay préstamos activos asignados para cobrar.'));
      }
      final overdueCount = activeLoans.where(_isOverdue).length;

      return Column(
        children: [
          if (overdueCount > 0) _buildOverdueBanner(overdueCount),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(20),
              itemCount: activeLoans.length,
              itemBuilder: (_, i) {
                final l = activeLoans[i];
                final mapaUrl = (l['cliente_mapa_url'] as String? ?? '').trim();
                final dir = (l['cliente_direccion'] as String? ?? '').trim();
                final overdue = _isOverdue(l);
                final overdueCuotas = ((l['cuotas_vencidas'] as num?) ?? 0).toInt();
                final daysLate = _overdueDays(l);

                final cardBorderColor = overdue
                    ? (_strobeOn ? AppTheme.accentFuchsia : AppTheme.accentYellow)
                    : AppTheme.accentCyan.withOpacity(0.35);
                final cardBgColor = overdue
                    ? (_strobeOn ? const Color(0xFF280B19) : const Color(0xFF1F1909))
                    : const Color(0xFF0E1729);

                return AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: cardBgColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: cardBorderColor,
                      width: overdue ? 2.2 : 1,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${l['cliente_nombre']} · ${l['codigo_prestamo']}',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
                              ),
                            ),
                            if (overdue) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: _strobeOn ? AppTheme.accentFuchsia : AppTheme.accentYellow,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'MOROSO · $overdueCuotas venc. (${daysLate}d)',
                                  style: TextStyle(
                                    color: _strobeOn ? Colors.white : Colors.black,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                            ],
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentGreen, foregroundColor: Colors.black),
                              onPressed: () => _showCollectDialog(l),
                              child: const Text('Cobrar', style: TextStyle(fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _buildLoanBreakdown(l),
                        if (mapaUrl.isNotEmpty || dir.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          _buildClickableMapCard(
                            clienteNombre: (l['cliente_nombre'] as String? ?? 'Cliente'),
                            direccion: dir,
                            mapaUrl: mapaUrl,
                            clientId: l['cliente_id'],
                            compact: true,
                          ),
                        ],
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

    if (_selectedIndex == 1) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentCyan, foregroundColor: Colors.black),
                onPressed: _showAddLoanDialog,
                icon: const Icon(Icons.add),
                label: Text(widget.isAdmin ? 'Nuevo préstamo' : 'Proponer préstamo'),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              itemCount: _loans.length,
              itemBuilder: (_, i) {
                final l = _loans[i];
                final overdue = _isOverdue(l);
                final isCanceled = (l['estado'] as String? ?? '') == 'cancelado';
                return Card(
                  color: const Color(0xFF0E1729),
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: isCanceled
                          ? AppTheme.accentGreen
                          : (overdue
                              ? (_strobeOn ? AppTheme.accentFuchsia : AppTheme.accentYellow)
                              : AppTheme.accentCyan.withOpacity(0.35)),
                      width: (overdue || isCanceled) ? 1.8 : 1,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${l['codigo_prestamo']} — ${l['cliente_nombre']} (${(l['estado'] as String? ?? '').toUpperCase()})',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                            ),
                            Wrap(
                              spacing: 8,
                              children: [
                                if (isCanceled)
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppTheme.accentGreen,
                                      foregroundColor: Colors.black,
                                    ),
                                    onPressed: () => _showFinalSettlementDialog(l['id'] as int),
                                    icon: const Icon(Icons.verified, size: 16),
                                    label: const Text('Documento Final'),
                                  ),
                                if (widget.isAdmin && !isCanceled)
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppTheme.accentYellow,
                                      side: const BorderSide(color: AppTheme.accentYellow),
                                    ),
                                    onPressed: () => _showChangeCollectorDialog(l),
                                    icon: const Icon(Icons.swap_horiz, size: 16),
                                    label: const Text('Cambiar cobrador'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _buildLoanBreakdown(l),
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

    if (_selectedIndex == 2) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentCyan, foregroundColor: Colors.black),
                onPressed: _showAddClientDialog,
                icon: const Icon(Icons.person_add),
                label: Text(widget.isAdmin ? 'Nuevo cliente' : 'Proponer cliente'),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              itemCount: _clients.length,
              itemBuilder: (_, i) {
                final c = _clients[i];
                final mapaUrl = (c['mapa_url'] as String? ?? '').trim();
                final dir = (c['direccion'] as String? ?? '').trim();
                return Card(
                  color: const Color(0xFF0E1729),
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: AppTheme.accentCyan.withOpacity(0.35)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        InkWell(
                          onTap: () => _showClientHistoryDialog(c),
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                            child: Row(
                              children: [
                                const Icon(Icons.person, color: AppTheme.accentCyan),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${c['nombre_completo']} (${c['codigo_cliente']})',
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Tel: ${c['telefono']} | CI: ${c['documento']}${dir.isNotEmpty ? " | Dir: $dir" : ""}',
                                        style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                                      ),
                                      const SizedBox(height: 2),
                                      const Text(
                                        'Clic aquí para ver historial de créditos',
                                        style: TextStyle(color: AppTheme.accentCyan, fontSize: 11.5),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.history, color: AppTheme.accentCyan, size: 20),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _buildClickableMapCard(
                          clienteNombre: (c['nombre_completo'] as String? ?? 'Cliente'),
                          direccion: dir,
                          mapaUrl: mapaUrl,
                          clientId: c['id'],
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

    if (_requests.isEmpty) {
      return const Center(child: Text('No hay solicitudes de autorización registradas.'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: _requests.length,
      itemBuilder: (_, i) {
        final req = _requests[i];
        final estado = (req['estado'] as String? ?? 'pendiente');
        final isPending = estado == 'pendiente';
        final color = estado == 'aprobada'
            ? AppTheme.accentGreen
            : (estado == 'rechazada' ? AppTheme.accentFuchsia : AppTheme.accentYellow);
        return Card(
          color: const Color(0xFF0E1729),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: color.withOpacity(0.55)),
          ),
          child: ListTile(
            title: Text('[${(req['tipo_entidad'] as String).toUpperCase()}] ${req['resumen']}'),
            subtitle: Text(
              'Solicitado por: ${req['solicitado_por_nombre']} | Estado: ${estado.toUpperCase()}',
              style: TextStyle(color: color),
            ),
            trailing: widget.isAdmin && isPending
                ? Wrap(
                    spacing: 8,
                    children: [
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentGreen, foregroundColor: Colors.black),
                        onPressed: () async {
                          await OperationsRepository.instance.approveAuthorizationRequest(
                            requestId: req['id'] as int,
                            adminNombre: widget.cobradorNombre,
                          );
                          await _refreshAll();
                        },
                        child: const Text('Aprobar'),
                      ),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.accentFuchsia,
                          side: const BorderSide(color: AppTheme.accentFuchsia),
                        ),
                        onPressed: () async {
                          await OperationsRepository.instance.rejectAuthorizationRequest(
                            requestId: req['id'] as int,
                            adminNombre: widget.cobradorNombre,
                          );
                          await _refreshAll();
                        },
                        child: const Text('Rechazar'),
                      ),
                    ],
                  )
                : null,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = _requests.where((r) => r['estado'] == 'pendiente').length;
    return Scaffold(
      backgroundColor: const Color(0xFF070C17),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A1120),
        title: Text(_sectionTitle(), style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppTheme.accentCyan),
            ),
            child: const Center(
              child: Text(
                'AScobrar - Cobranzas',
                style: TextStyle(color: AppTheme.accentCyan, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          SyncServerButton(onSyncRefresh: () => _refreshAll(triggerAlarmIfOverdue: true)),
          IconButton(onPressed: () => _refreshAll(triggerAlarmIfOverdue: true), icon: const Icon(Icons.refresh)),
        ],
      ),
      body: Row(
        children: [
          _buildSidebar(pendingCount),
          Expanded(child: _buildContent()),
        ],
      ),
    );
  }
}

class _MiniMapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFF1F4E75).withOpacity(0.35)
      ..strokeWidth = 1;

    for (double x = 0; x < size.width; x += 28) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += 22) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final roadPaint = Paint()
      ..color = const Color(0xFF00E5FF).withOpacity(0.22)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..moveTo(0, size.height * 0.78)
      ..quadraticBezierTo(size.width * 0.35, size.height * 0.25, size.width * 0.65, size.height * 0.6)
      ..quadraticBezierTo(size.width * 0.85, size.height * 0.85, size.width, size.height * 0.3);
    canvas.drawPath(path, roadPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
