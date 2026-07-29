import '../../core/services/currency_service.dart';

/// Formats an amount that is always stored/entered in NPR, converting to
/// and labeling it in whatever display currency is currently selected
/// (see [CurrencyController]). Defaults to plain NPR formatting when the
/// currency is NPR, so existing "Rs. 1,240"-style output is unaffected.
String formatRs(num amountInNpr) {
  final info = CurrencyController.instance.currencyInfo;
  final converted = amountInNpr * info.perNpr;
  final rounded = converted.round();
  final digits = rounded.abs().toString();
  final buffer = StringBuffer();

  for (int i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }

  final sign = rounded < 0 ? '-' : '';
  final symbol = info.symbol;
  final spacer = symbol.length > 1 ? ' ' : '';
  return '$symbol$spacer$sign$buffer';
}
