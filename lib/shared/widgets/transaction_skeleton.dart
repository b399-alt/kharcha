import 'package:flutter/material.dart';
import '../../core/constants/colors.dart';

class TransactionSkeleton extends StatelessWidget {
  final int count;

  const TransactionSkeleton({super.key, this.count = 5});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading expenses',
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: count,
        separatorBuilder: (_, _) => const SizedBox(height: 6),
        itemBuilder: (context, index) => Container(
          height: 68,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: KharchaColors.surfaceBright,
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _bar(width: 112),
                    const SizedBox(height: 8),
                    _bar(width: 76, height: 10),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _bar(width: 60),
                  const SizedBox(height: 8),
                  _bar(width: 44, height: 10),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bar({required double width, double height = 14}) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: KharchaColors.surfaceBright,
        borderRadius: BorderRadius.circular(8),
      ),
    );
  }
}
