import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../../core/constants/colors.dart';
import '../../core/constants/typography.dart';
import '../models/mock_data.dart';
import '../models/transaction.dart';
import '../utils/format.dart';

(Color, Color, String) _tagStyle(String expenseType) {
  switch (expenseType) {
    case 'work':
      return (KharchaColors.tagWorkBg, KharchaColors.tagWorkText, 'WORK');
    case 'official':
      return (
        KharchaColors.tagOfficialBg,
        KharchaColors.tagOfficialText,
        'OFFICIAL',
      );
    case 'business':
      return (
        KharchaColors.tagBusinessBg,
        KharchaColors.tagBusinessText,
        'BUSINESS',
      );
    case 'family':
      return (KharchaColors.tagFamilyBg, KharchaColors.tagFamilyText, 'FAMILY');
    default:
      return (
        KharchaColors.tagPersonalBg,
        KharchaColors.tagPersonalText,
        'PERSONAL',
      );
  }
}

class ExpenseTypeTag extends StatelessWidget {
  final String expenseType;

  const ExpenseTypeTag({super.key, required this.expenseType});

  @override
  Widget build(BuildContext context) {
    final (bg, fg, label) = _tagStyle(expenseType);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label, style: KharchaTypography.tagLabel.copyWith(color: fg)),
    );
  }
}

class TransactionRow extends StatelessWidget {
  final Transaction transaction;
  final VoidCallback? onTap;

  const TransactionRow({super.key, required this.transaction, this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: colorForCategory(
                  transaction.category,
                ).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                iconForCategory(transaction.category),
                size: 18,
                color: colorForCategory(transaction.category),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    transaction.placeName,
                    style: KharchaTypography.body.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          transaction.area.isEmpty
                              ? transaction.timeStamp
                              : '${transaction.area} · ${transaction.timeStamp}',
                          style: KharchaTypography.caption,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (transaction.hasGpsStamp) ...[
                        const SizedBox(width: 4),
                        const Icon(
                          FeatherIcons.mapPin,
                          size: 10,
                          color: KharchaColors.textMuted,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatRs(transaction.amount),
                  style: KharchaTypography.body.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 4),
                if (transaction.isPending)
                  Text(
                    transaction.syncError == null
                        ? 'WAITING TO UPLOAD'
                        : 'NOT UPLOADED',
                    style: KharchaTypography.tagLabel.copyWith(
                      color: transaction.syncError == null
                          ? KharchaColors.textSecondary
                          : KharchaColors.danger,
                    ),
                  )
                else
                  ExpenseTypeTag(expenseType: transaction.expenseType),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
