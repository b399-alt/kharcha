import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../../core/constants/colors.dart';
import '../../core/constants/typography.dart';

const _rows = [
  ['1', '2', '3'],
  ['4', '5', '6'],
  ['7', '8', '9'],
  ['', '0', '<'],
];

class NumericKeypad extends StatelessWidget {
  final ValueChanged<String> onKeyTap;

  const NumericKeypad({super.key, required this.onKeyTap});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: _rows.map((row) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: row.map((key) {
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: key.isEmpty
                      ? const SizedBox(height: 44)
                      : _KeypadButton(
                          keyLabel: key,
                          onTap: () => onKeyTap(key),
                        ),
                ),
              );
            }).toList(),
          ),
        );
      }).toList(),
    );
  }
}

class _KeypadButton extends StatelessWidget {
  final String keyLabel;
  final VoidCallback onTap;

  const _KeypadButton({required this.keyLabel, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: KharchaColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: 44,
          child: Center(
            child: keyLabel == '<'
                ? const Icon(
                    FeatherIcons.delete,
                    size: 20,
                    color: KharchaColors.textSecondary,
                  )
                : Text(keyLabel, style: KharchaTypography.title),
          ),
        ),
      ),
    );
  }
}
