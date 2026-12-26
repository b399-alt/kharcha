import 'package:flutter/material.dart';
import '../../core/constants/colors.dart';
import '../../core/constants/typography.dart';
import '../utils/format.dart';

class ExportRow {
  final String label;
  final double total;
  final int count;

  const ExportRow({
    required this.label,
    required this.total,
    required this.count,
  });
}

class ExportPreviewTable extends StatelessWidget {
  final List<ExportRow> rows;

  const ExportPreviewTable({super.key, required this.rows});

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Text(
          'No expenses match this filter.',
          style: KharchaTypography.caption,
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: KharchaColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text('Group', style: KharchaTypography.tagLabel),
                ),
                Expanded(
                  child: Text(
                    'Count',
                    textAlign: TextAlign.right,
                    style: KharchaTypography.tagLabel,
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Total',
                    textAlign: TextAlign.right,
                    style: KharchaTypography.tagLabel,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: KharchaColors.border),
          ...rows.map(
            (row) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Text(
                      row.label,
                      style: KharchaTypography.body,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '${row.count}',
                      textAlign: TextAlign.right,
                      style: KharchaTypography.caption,
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      formatRs(row.total),
                      textAlign: TextAlign.right,
                      style: KharchaTypography.body.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
