import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../shared/models/mock_data.dart';
import '../../../../shared/widgets/category_picker.dart';
import '../../../../shared/widgets/numeric_keypad.dart';
import '../../../../shared/widgets/offline_banner.dart';
import '../../../../shared/widgets/type_toggle.dart';
import '../pages/split_expense_screen.dart';

/// Whether [name] is only the coordinates used when no name is known.
bool isUnnamedPlace(String name) => name.startsWith('Location near ');

/// Where the user was, as resolved by reverse-geocoding the geofence exit.
class VisitedPlace {
  final String? visitId;
  final DateTime? leftAt;
  final String placeName;
  final String area;

  /// The name wasn't looked up for this visit, so the user can correct it.
  final bool nameIsGuess;
  final String category;
  final String exitTime;
  final int visitMinutes;
  final double? latitude;
  final double? longitude;

  const VisitedPlace({
    this.visitId,
    this.leftAt,
    required this.placeName,
    required this.area,
    this.nameIsGuess = false,
    required this.category,
    required this.exitTime,
    required this.visitMinutes,
    this.latitude,
    this.longitude,
  });
}

class SpendPromptResult {
  final double amount;

  /// The name the user typed, if they were asked for one.
  final String? placeName;
  final String category;
  final String expenseType;
  final String paymentMethod;
  final String? clientTag;

  const SpendPromptResult({
    required this.amount,
    this.placeName,
    required this.category,
    required this.expenseType,
    required this.paymentMethod,
    this.clientTag,
  });
}

const _maxAmountDigits = 7;

String _groupThousands(String digits) {
  final buffer = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

Future<SpendPromptResult?> showSpendPromptSheet(
  BuildContext context, {
  required VisitedPlace place,
  bool isOffline = false,
}) {
  return showModalBottomSheet<SpendPromptResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => SpendPromptSheet(place: place, isOffline: isOffline),
  );
}

class SpendPromptSheet extends StatefulWidget {
  final VisitedPlace place;
  final bool isOffline;

  const SpendPromptSheet({
    super.key,
    required this.place,
    this.isOffline = false,
  });

  @override
  State<SpendPromptSheet> createState() => _SpendPromptSheetState();
}

class _SpendPromptSheetState extends State<SpendPromptSheet> {
  String _digits = '';
  late String _category = knownCategory(widget.place.category);
  String _expenseType = 'personal';
  String _paymentMethod = 'cash';
  final _clientTagController = TextEditingController();
  late final _placeController = TextEditingController(
    text: isUnnamedPlace(widget.place.placeName) ? '' : widget.place.placeName,
  );
  bool _showTypeToggle = true;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    const types = ['personal', 'work', 'business', 'family'];
    final defaultIndex = prefs.getInt('kharcha_default_expense_type') ?? 0;
    if (!mounted) return;
    setState(() {
      _expenseType = types[defaultIndex.clamp(0, types.length - 1)];
      _showTypeToggle =
          prefs.getBool('kharcha_show_prompt_type_toggle') ?? true;
    });
  }

  double get _amount => _digits.isEmpty ? 0 : double.parse(_digits);

  void _onKeyTap(String key) {
    setState(() {
      if (key == '<') {
        if (_digits.isNotEmpty) {
          _digits = _digits.substring(0, _digits.length - 1);
        }
      } else if (_digits.length < _maxAmountDigits) {
        if (_digits == '0') {
          _digits = key;
        } else {
          _digits += key;
        }
      }
    });
  }

  void _save() {
    final typedPlace = _placeController.text.trim();
    Navigator.of(context).pop(
      SpendPromptResult(
        amount: _amount,
        placeName: widget.place.nameIsGuess && typedPlace.isNotEmpty
            ? typedPlace
            : null,
        category: _category,
        expenseType: _expenseType,
        paymentMethod: _paymentMethod,
        clientTag:
            _expenseType == 'business' && _clientTagController.text.isNotEmpty
            ? _clientTagController.text
            : null,
      ),
    );
  }

  void _dismiss() => Navigator.of(context).pop();

  Future<void> _openSplitExpense() async {
    final share = await showSplitExpenseScreen(context, totalBill: _amount);
    if (share == null || !mounted) return;
    setState(() => _digits = share.round().toString());
  }

  @override
  void dispose() {
    _clientTagController.dispose();
    _placeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final category = kCategories.firstWhere(
      (c) => c.key == _category,
      orElse: () => kCategories.last,
    );

    return FractionallySizedBox(
      key: const Key('spendPromptSheetRoot'),
      heightFactor: 0.82,
      child: Container(
        decoration: const BoxDecoration(
          color: KharchaColors.surfaceElevated,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: KharchaColors.border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(24, 16, 24, 8 + keyboard),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildPlaceHeader(category),
                      const SizedBox(height: 24),
                      const Center(
                        child: Text(
                          'How much did you spend here?',
                          style: KharchaTypography.body,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 10, right: 4),
                              child: Text(
                                'Rs.',
                                style: KharchaTypography.title.copyWith(
                                  color: KharchaColors.textSecondary,
                                ),
                              ),
                            ),
                            Text(
                              _digits.isEmpty ? '0' : _groupThousands(_digits),
                              style: KharchaTypography.displayAmount,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      CategoryPicker(
                        selected: _category,
                        onChanged: (v) => setState(() => _category = v),
                      ),
                      const SizedBox(height: 16),
                      if (_showTypeToggle)
                        TypeToggle(
                          selected: _expenseType,
                          onChanged: (v) => setState(() => _expenseType = v),
                        ),
                      if (_expenseType == 'business') ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _clientTagController,
                          style: KharchaTypography.body,
                          decoration: InputDecoration(
                            hintText: 'Client name or meeting tag',
                            hintStyle: KharchaTypography.body.copyWith(
                              color: KharchaColors.textMuted,
                            ),
                            filled: true,
                            fillColor: KharchaColors.surface,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ],
                      if (_expenseType == 'work') ...[
                        const SizedBox(height: 10),
                        Text(
                          'Included in your reimbursement report',
                          style: KharchaTypography.caption.copyWith(
                            color: KharchaColors.primary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      InkWell(
                        onTap: _openSplitExpense,
                        child: Row(
                          children: [
                            const Icon(
                              FeatherIcons.users,
                              size: 14,
                              color: KharchaColors.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Splitting with friends?',
                              style: KharchaTypography.caption.copyWith(
                                color: KharchaColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const Icon(
                              FeatherIcons.chevronRight,
                              size: 14,
                              color: KharchaColors.primary,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      _buildPaymentToggle(),
                      if (widget.isOffline) ...[
                        const SizedBox(height: 16),
                        const OfflineBanner(),
                      ],
                      const SizedBox(height: 16),
                      NumericKeypad(onKeyTap: _onKeyTap),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: Column(
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _amount > 0 ? _save : null,
                        child: const Text('Save Expense'),
                      ),
                    ),
                    TextButton(
                      onPressed: _dismiss,
                      child: const Text("I didn't spend here"),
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

  Widget _buildPlaceHeader(CategoryInfo category) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.place.nameIsGuess)
                TextField(
                  key: const Key('spendPromptPlaceName'),
                  controller: _placeController,
                  maxLength: 80,
                  textCapitalization: TextCapitalization.words,
                  style: KharchaTypography.body,
                  decoration: const InputDecoration(
                    labelText: 'Place name',
                    hintText: 'Where were you?',
                    counterText: '',
                  ),
                )
              else
                Text(widget.place.placeName, style: KharchaTypography.title),
              if (widget.place.area.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(widget.place.area, style: KharchaTypography.caption),
              ],
              const SizedBox(height: 8),
              Text(
                'Left ${widget.place.exitTime} · ${widget.place.visitMinutes} min visit',
                style: KharchaTypography.caption.copyWith(
                  color: KharchaColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: KharchaColors.surface,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(category.icon, size: 12, color: KharchaColors.primary),
              const SizedBox(width: 6),
              Text(
                category.label,
                style: KharchaTypography.tagLabel.copyWith(
                  color: KharchaColors.primary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPaymentToggle() {
    return Row(
      children: [
        const Text('Payment', style: KharchaTypography.caption),
        const SizedBox(width: 12),
        _paymentPill('cash', 'Cash', FeatherIcons.dollarSign),
        const SizedBox(width: 8),
        _paymentPill('digital', 'Digital', FeatherIcons.creditCard),
      ],
    );
  }

  Widget _paymentPill(String key, String label, IconData icon) {
    final selected = _paymentMethod == key;
    return InkWell(
      onTap: () => setState(() => _paymentMethod = key),
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? KharchaColors.primary : KharchaColors.surface,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: selected ? Colors.white : KharchaColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: KharchaTypography.caption.copyWith(
                color: selected ? Colors.white : KharchaColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
