import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../shared/widgets/split_calculator.dart';

/// Returns the user's own share (or null if dismissed without saving).
Future<double?> showSplitExpenseScreen(
  BuildContext context, {
  required double totalBill,
}) {
  return Navigator.of(context).push<double>(
    MaterialPageRoute(
      builder: (context) => SplitExpenseScreen(totalBill: totalBill),
    ),
  );
}

class SplitExpenseScreen extends StatefulWidget {
  final double totalBill;

  const SplitExpenseScreen({super.key, required this.totalBill});

  @override
  State<SplitExpenseScreen> createState() => _SplitExpenseScreenState();
}

class _SplitExpenseScreenState extends State<SplitExpenseScreen> {
  double _yourShare = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KharchaColors.background,
      body: SafeArea(
        child: Padding(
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
                  const Text('Split expense', style: KharchaTypography.title),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: SplitCalculator(
                    totalBill: widget.totalBill,
                    onYourShareChanged: (share) {
                      if (mounted) setState(() => _yourShare = share);
                    },
                  ),
                ),
              ),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _yourShare > 0
                      ? () => Navigator.of(context).pop(_yourShare)
                      : null,
                  child: const Text('Save my share'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
