import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import '../core/theme/app_theme.dart';
import '../data/repositories/operations_repository.dart';

Future<void> showRealSizePdfDialog({
  required BuildContext context,
  required String title,
  required String pdfFileName,
  required LayoutCallback buildPdf,
  int? initialPaperMm,
  void Function(BuildContext)? onPrinted,
}) async {
  final defaultMm = initialPaperMm ?? await OperationsRepository.instance.getDefaultPaperMm();
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (_) => _RealSizePdfDialog(
      title: title,
      pdfFileName: pdfFileName,
      buildPdf: buildPdf,
      initialPaperMm: defaultMm,
      onPrinted: onPrinted,
    ),
  );
}

class _PaperOption {
  final String keyName;
  final String label;
  final PdfPageFormat format;
  final double realWidthPx;
  final String mmLabel;

  const _PaperOption({
    required this.keyName,
    required this.label,
    required this.format,
    required this.realWidthPx,
    required this.mmLabel,
  });
}

class _RealSizePdfDialog extends StatefulWidget {
  final String title;
  final String pdfFileName;
  final LayoutCallback buildPdf;
  final int initialPaperMm;
  final void Function(BuildContext)? onPrinted;

  const _RealSizePdfDialog({
    required this.title,
    required this.pdfFileName,
    required this.buildPdf,
    required this.initialPaperMm,
    this.onPrinted,
  });

  @override
  State<_RealSizePdfDialog> createState() => _RealSizePdfDialogState();
}

class _RealSizePdfDialogState extends State<_RealSizePdfDialog> {
  static final List<_PaperOption> _options = [
    const _PaperOption(
      keyName: '58',
      label: 'Térmica 58 mm',
      format: PdfPageFormat(
        58 * PdfPageFormat.mm,
        200 * PdfPageFormat.mm,
        marginLeft: 2 * PdfPageFormat.mm,
        marginRight: 2 * PdfPageFormat.mm,
        marginTop: 3 * PdfPageFormat.mm,
        marginBottom: 3 * PdfPageFormat.mm,
      ),
      realWidthPx: 220,
      mmLabel: '58 mm reales',
    ),
    const _PaperOption(
      keyName: '80',
      label: 'Térmica 80 mm',
      format: PdfPageFormat(
        80 * PdfPageFormat.mm,
        220 * PdfPageFormat.mm,
        marginLeft: 2.5 * PdfPageFormat.mm,
        marginRight: 2.5 * PdfPageFormat.mm,
        marginTop: 3 * PdfPageFormat.mm,
        marginBottom: 3 * PdfPageFormat.mm,
      ),
      realWidthPx: 302,
      mmLabel: '80 mm reales',
    ),
    _PaperOption(
      keyName: 'letter',
      label: 'Carta',
      format: PdfPageFormat.letter.copyWith(
        marginLeft: 18 * PdfPageFormat.mm,
        marginRight: 18 * PdfPageFormat.mm,
        marginTop: 16 * PdfPageFormat.mm,
        marginBottom: 16 * PdfPageFormat.mm,
      ),
      realWidthPx: 816,
      mmLabel: '215.9 × 279.4 mm',
    ),
    _PaperOption(
      keyName: 'a4',
      label: 'A4',
      format: PdfPageFormat.a4.copyWith(
        marginLeft: 18 * PdfPageFormat.mm,
        marginRight: 18 * PdfPageFormat.mm,
        marginTop: 16 * PdfPageFormat.mm,
        marginBottom: 16 * PdfPageFormat.mm,
      ),
      realWidthPx: 794,
      mmLabel: '210 × 297 mm',
    ),
  ];

  late _PaperOption _selected;

  @override
  void initState() {
    super.initState();
    if (widget.initialPaperMm >= 200) {
      _selected = _options[3]; // A4
    } else if (widget.initialPaperMm >= 80) {
      _selected = _options[1]; // 80 mm
    } else {
      _selected = _options[0]; // 58 mm
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.of(context).size;
    final dialogW = (screen.width * 0.94).clamp(320.0, 940.0);
    final dialogH = (screen.height * 0.92).clamp(440.0, 820.0);

    return Dialog(
      backgroundColor: AppTheme.bgCard,
      insetPadding: const EdgeInsets.all(12),
      child: SizedBox(
        width: dialogW,
        height: dialogH,
        child: Column(
          children: [
            AppBar(
              backgroundColor: const Color(0xFF0A1120),
              title: Text(
                '${widget.title} (${_selected.mmLabel})',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Container(
              width: double.infinity,
              color: const Color(0xFF0E1729),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: _options.map((opt) {
                  final active = opt.keyName == _selected.keyName;
                  return ChoiceChip(
                    label: Text(opt.label),
                    selected: active,
                    selectedColor: AppTheme.accentCyan,
                    labelStyle: TextStyle(
                      color: active ? Colors.black : Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                    onSelected: (_) => setState(() => _selected = opt),
                  );
                }).toList(),
              ),
            ),
            Expanded(
              child: PdfPreview(
                key: ValueKey(_selected.keyName),
                build: (_) => widget.buildPdf(_selected.format),
                initialPageFormat: _selected.format,
                maxPageWidth: _selected.realWidthPx,
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                scrollViewDecoration: const BoxDecoration(color: Color(0xFF070C17)),
                canChangePageFormat: false,
                canChangeOrientation: false,
                canDebug: false,
                allowSharing: true,
                allowPrinting: true,
                pdfFileName: widget.pdfFileName,
                onPrinted: widget.onPrinted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
