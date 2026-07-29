import 'package:flutter/material.dart';
import '../../core/constants/colors.dart';
import '../../core/constants/typography.dart';
import '../utils/format.dart';

enum SplitMode { equal, custom }

class SplitPerson {
  final TextEditingController nameController;
  final TextEditingController amountController;

  SplitPerson({String name = '', String amount = ''})
      : nameController = TextEditingController(text: name),
        amountController = TextEditingController(text: amount);

  void dispose() {
    nameController.dispose();
    amountController.dispose();
  }
}

/// Bill-split widget: people stepper, equal/custom toggle, optional names,
/// and a live "your share" readout. [onYourShareChanged] fires whenever the
/// computed share for the first ("You") row changes.
class SplitCalculator extends StatefulWidget {
  final double totalBill;
  final ValueChanged<double> onYourShareChanged;

  const SplitCalculator({
    super.key,
    required this.totalBill,
    required this.onYourShareChanged,
  });

  @override
  State<SplitCalculator> createState() => _SplitCalculatorState();
}

class _SplitCalculatorState extends State<SplitCalculator> {
  int _peopleCount = 2;
  SplitMode _mode = SplitMode.equal;
  final List<SplitPerson> _people = [];

  @override
  void initState() {
    super.initState();
    _syncPeopleCount();
  }

  @override
  void didUpdateWidget(covariant SplitCalculator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.totalBill != widget.totalBill) {
      setState(() {});
      _notify();
    }
  }

  void _syncPeopleCount() {
    while (_people.length < _peopleCount) {
      _people.add(SplitPerson(name: _people.isEmpty ? 'You' : ''));
    }
    while (_people.length > _peopleCount) {
      _people.removeLast().dispose();
    }
    _notify();
  }

  double get _equalShare =>
      _peopleCount == 0 ? 0 : widget.totalBill / _peopleCount;

  double get _yourShare {
    if (_mode == SplitMode.equal) return _equalShare;
    return double.tryParse(_people.first.amountController.text) ?? 0;
  }

  void _notify() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onYourShareChanged(_yourShare);
    });
  }

  void _setPeopleCount(int count) {
    if (count < 2) return;
    setState(() {
      _peopleCount = count;
      _syncPeopleCount();
    });
  }

  @override
  void dispose() {
    for (final p in _people) {
      p.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Split between', style: KharchaTypography.body),
            Row(
              children: [
                _stepperButton(
                  Icons.remove,
                  () => _setPeopleCount(_peopleCount - 1),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    '$_peopleCount people',
                    style: KharchaTypography.body.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                _stepperButton(
                  Icons.add,
                  () => _setPeopleCount(_peopleCount + 1),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            _modeChip('Equal split', SplitMode.equal),
            const SizedBox(width: 8),
            _modeChip('Custom amounts', SplitMode.custom),
          ],
        ),
        const SizedBox(height: 20),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: KharchaColors.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Your share', style: KharchaTypography.caption),
              const SizedBox(height: 4),
              Text(
                formatRs(_yourShare),
                style: KharchaTypography.displayAmount.copyWith(
                  color: KharchaColors.success,
                  fontSize: 32,
                ),
              ),
            ],
          ),
        ),
        if (_mode == SplitMode.custom) ...[
          const SizedBox(height: 20),
          const Text('Amounts', style: KharchaTypography.tagLabel),
          const SizedBox(height: 8),
          ..._people.asMap().entries.map((entry) {
            final index = entry.key;
            final person = entry.value;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: person.nameController,
                      enabled: index != 0,
                      style: KharchaTypography.body,
                      decoration: InputDecoration(
                        hintText: index == 0 ? 'You' : 'Name (optional)',
                        hintStyle: KharchaTypography.caption,
                        filled: true,
                        fillColor: KharchaColors.surface,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: person.amountController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: KharchaTypography.body,
                      onChanged: (_) => setState(() => _notify()),
                      decoration: InputDecoration(
                        hintText: 'Rs.',
                        hintStyle: KharchaTypography.caption,
                        filled: true,
                        fillColor: KharchaColors.surface,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _stepperButton(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 32,
        height: 32,
        decoration: const BoxDecoration(
          color: KharchaColors.surface,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 16, color: KharchaColors.textPrimary),
      ),
    );
  }

  Widget _modeChip(String label, SplitMode mode) {
    final selected = _mode == mode;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() {
          _mode = mode;
          _notify();
        }),
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? KharchaColors.primary : KharchaColors.surface,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: KharchaTypography.caption.copyWith(
              color: selected ? Colors.white : KharchaColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
