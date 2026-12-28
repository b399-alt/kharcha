import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/transaction_store.dart';
import '../../../../shared/models/mock_data.dart';
import '../../../../shared/models/transaction.dart';
import '../../../../shared/utils/date_format.dart';
import '../../../../shared/utils/format.dart';
import '../../../../shared/widgets/export_preview_table.dart';

Future<void> showExportScreen(
  BuildContext context, {
  String initialTypeFilter = 'All',
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (context) => ExportScreen(initialTypeFilter: initialTypeFilter),
    ),
  );
}

const _dateRangeOptions = ['This Month', 'Last Month', 'Custom'];
const _groupByOptions = ['Date', 'Location', 'Category', 'Type'];
const _filterOptions = [
  'All',
  'Personal',
  'Work',
  'Official',
  'Business',
  'Family',
];

class ExportScreen extends StatefulWidget {
  final String initialTypeFilter;

  const ExportScreen({super.key, this.initialTypeFilter = 'All'});

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> {
  String _dateRange = 'This Month';
  String _groupBy = 'Date';
  late String _typeFilter = widget.initialTypeFilter;
  DateTimeRange? _customRange;

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 1),
      lastDate: now,
      initialDateRange:
          _customRange ??
          DateTimeRange(start: now.subtract(const Duration(days: 7)), end: now),
    );
    if (picked == null) return;
    setState(() {
      _dateRange = 'Custom';
      _customRange = picked;
    });
  }

  List<Transaction> _filtered(List<Transaction> all) {
    final now = DateTime.now();
    return all.where((t) {
      final matchesDate = switch (_dateRange) {
        'This Month' => isSameMonth(t.date, now),
        'Last Month' => isSameMonth(t.date, DateTime(now.year, now.month - 1)),
        'Custom' =>
          _customRange == null
              ? true
              : !t.date.isBefore(_customRange!.start) &&
                    !t.date.isAfter(
                      _customRange!.end.add(const Duration(days: 1)),
                    ),
        _ => true,
      };
      final matchesType =
          _typeFilter == 'All' ||
          t.expenseType.toLowerCase() == _typeFilter.toLowerCase();
      return matchesDate && matchesType;
    }).toList();
  }

  List<ExportRow> _grouped(List<Transaction> filtered) {
    final totals = <String, double>{};
    final counts = <String, int>{};

    for (final t in filtered) {
      final key = switch (_groupBy) {
        'Date' => groupLabelForDate(t.date),
        'Location' => t.placeName,
        'Category' =>
          kCategories
              .firstWhere(
                (c) => c.key == t.category,
                orElse: () => kCategories.last,
              )
              .label,
        'Type' => t.expenseType[0].toUpperCase() + t.expenseType.substring(1),
        _ => 'All',
      };
      totals[key] = (totals[key] ?? 0) + t.amount;
      counts[key] = (counts[key] ?? 0) + 1;
    }

    final rows =
        totals.entries
            .map(
              (e) => ExportRow(
                label: e.key,
                total: e.value,
                count: counts[e.key]!,
              ),
            )
            .toList()
          ..sort((a, b) => b.total.compareTo(a.total));
    return rows;
  }

  Future<Uint8List> _buildPdf(List<ExportRow> rows, double total) async {
    final doc = pw.Document();
    doc.addPage(
      // Long reports continue on further pages instead of being cut off.
      pw.MultiPage(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        build: (context) => [
          pw.Text(
            'Kharcha Expense Report',
            style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          pw.Text('$_dateRange · Grouped by $_groupBy · $_typeFilter'),
          pw.SizedBox(height: 16),
          pw.Table(
            border: pw.TableBorder.all(
              color: const PdfColor.fromInt(0xFFCCCCCC),
            ),
            columnWidths: const {
              0: pw.FlexColumnWidth(3),
              1: pw.FlexColumnWidth(1),
              2: pw.FlexColumnWidth(2),
            },
            children: [
              pw.TableRow(
                children: [
                  _pdfCell('Group', bold: true),
                  _pdfCell('Count', bold: true),
                  _pdfCell('Total', bold: true),
                ],
              ),
              for (final row in rows)
                pw.TableRow(
                  children: [
                    _pdfCell(row.label),
                    _pdfCell('${row.count}'),
                    _pdfCell(formatRs(row.total)),
                  ],
                ),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Total: ${formatRs(total)}',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    );
    return doc.save();
  }

  pw.Widget _pdfCell(String text, {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(6),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KharchaColors.background,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: TransactionStore.instance,
          builder: (context, _) {
            final combined = TransactionStore.instance.transactions;
            final filtered = _filtered(combined);
            final rows = _grouped(filtered);
            final total = filtered.fold<double>(0, (s, t) => s + t.amount);

            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          FeatherIcons.arrowLeft,
                          color: KharchaColors.textPrimary,
                        ),
                      ),
                      const Text('Export', style: KharchaTypography.title),
                    ],
                  ),
                  Expanded(
                    child: ListView(
                      children: [
                        _label('Date range'),
                        _pillRow(
                          _dateRangeOptions,
                          _dateRange,
                          (v) => v == 'Custom'
                              ? _pickCustomRange()
                              : setState(() => _dateRange = v),
                        ),
                        if (_dateRange == 'Custom' && _customRange != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              '${groupLabelForDate(_customRange!.start)} – ${groupLabelForDate(_customRange!.end)}',
                              style: KharchaTypography.caption,
                            ),
                          ),
                        const SizedBox(height: 16),
                        _label('Group by'),
                        _pillRow(
                          _groupByOptions,
                          _groupBy,
                          (v) => setState(() => _groupBy = v),
                        ),
                        const SizedBox(height: 16),
                        _label('Filter'),
                        _pillRow(
                          _filterOptions,
                          _typeFilter,
                          (v) => setState(() => _typeFilter = v),
                        ),
                        const SizedBox(height: 20),
                        _label('Preview'),
                        const SizedBox(height: 8),
                        ExportPreviewTable(rows: rows),
                        const SizedBox(height: 12),
                        Text(
                          'Tip: group by "Type" and filter to Business to hand a clean sheet to your accountant.',
                          style: KharchaTypography.caption.copyWith(
                            color: KharchaColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: rows.isEmpty
                          ? null
                          : () async {
                              final bytes = await _buildPdf(rows, total);
                              if (!context.mounted) return;
                              await Printing.layoutPdf(
                                onLayout: (_) async => bytes,
                                name: 'kharcha_export.pdf',
                              );
                            },
                      child: const Text('Export as PDF'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: rows.isEmpty
                          ? null
                          : () async {
                              final bytes = await _buildPdf(rows, total);
                              await Printing.sharePdf(
                                bytes: bytes,
                                filename: 'kharcha_export.pdf',
                              );
                            },
                      child: const Text('Share'),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _label(String text) => Text(text, style: KharchaTypography.tagLabel);

  Widget _pillRow(
    List<String> options,
    String selected,
    ValueChanged<String> onTap,
  ) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((option) {
        final isSelected = option == selected;
        return InkWell(
          onTap: () => onTap(option),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: isSelected ? KharchaColors.primary : KharchaColors.surface,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              option,
              style: KharchaTypography.caption.copyWith(
                color: isSelected ? Colors.white : KharchaColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
