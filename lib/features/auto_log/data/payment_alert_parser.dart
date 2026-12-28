import '../../../shared/models/transaction.dart';

/// Reads eSewa and Khalti payment notifications and turns the ones that are
/// clearly money going out into expense candidates.
///
/// The wording patterns below are GUESSES. They have not been checked against
/// real eSewa or Khalti notifications yet. Anything that does not match is
/// skipped rather than guessed, so a wrong pattern loses an auto-log instead
/// of saving a wrong expense. Replace the guessed samples in
/// test/payment_alert_parser_test.dart with real alert texts before relying
/// on this.
///
/// Pure Dart: no plugins, no I/O. The notification listener, consent screen
/// and Settings toggle that feed it are not built yet.

/// Android package names. Taken from app-tracking listings, still to be
/// confirmed on a real phone.
const esewaPackage = 'com.f1soft.esewa';
const khaltiPackage = 'com.khalti';

const _sources = {esewaPackage: 'esewa', khaltiPackage: 'khalti'};

/// Matches Transaction.paymentMethod values the server already accepts.
String? paymentSourceFor(String packageName) => _sources[packageName];

class PaymentAlert {
  const PaymentAlert({
    required this.source,
    required this.amount,
    required this.merchant,
    required this.postedAt,
    required this.dedupeKey,
  });

  /// 'esewa' or 'khalti'.
  final String source;
  final double amount;

  /// Who was paid, if the alert names them.
  final String? merchant;
  final DateTime postedAt;

  /// Same alert, same key. Meant to be used as the expense id, which
  /// TransactionStore sends as the Idempotency-Key, so a re-posted
  /// notification cannot create a second expense.
  final String dedupeKey;
}

enum AlertSkipReason {
  notAPaymentApp,
  securityCode,
  moneyIn,
  notAPayment,
  noAmount,
  ambiguousAmount,
}

class AlertParseResult {
  const AlertParseResult.parsed(PaymentAlert this.alert) : skipReason = null;
  const AlertParseResult.skipped(AlertSkipReason this.skipReason)
    : alert = null;

  final PaymentAlert? alert;
  final AlertSkipReason? skipReason;

  bool get isParsed => alert != null;
}

const _devanagariDigits = '०१२३४५६७८९';

String _normalise(String text) {
  final buffer = StringBuffer();
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    final digit = _devanagariDigits.indexOf(char);
    buffer.write(digit >= 0 ? '$digit' : char);
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

final _securityCode = RegExp(
  r'\b(otp|one[- ]time|verification code|security code)\b',
  caseSensitive: false,
);

final _moneyIn = RegExp(
  r'\b(received|credited|cash ?back|refund(ed)?|reward(s)?|load(ed)?|'
  r'top[- ]?up|deposited|requested)\b',
  caseSensitive: false,
);

final _moneyOut = RegExp(
  r'\b(paid|payment|sent|transferred|debited|purchased?|deducted)\b',
  caseSensitive: false,
);

const _currency = r'(?:NPR|Rs\.?|रु\.?)';

final _balance = RegExp(
  '(?:available |remaining |current )?balance(?: is| of)?:? ?$_currency ?'
  r'[0-9][0-9,]*(?:\.[0-9]{1,2})?',
  caseSensitive: false,
);

final _amount = RegExp(
  '$_currency ?([0-9][0-9,]*(?:\\.[0-9]{1,2})?)',
  caseSensitive: false,
);

final _merchant = RegExp(
  r"\b(?:to|at)\s+([A-Za-z0-9][A-Za-z0-9&'.\- ]{1,39}?)"
  r'(?=\s+(?:is|was|has|have|on|via|using|from|of|successful|successfully|'
  r'completed|done)\b|[.,!(]|$)',
  caseSensitive: false,
);

double? _readAmount(String raw) {
  if (!RegExp(r'^(?:\d+|\d{1,3}(?:,\d{3})+|\d{1,2}(?:,\d{2})*,\d{3})'
          r'(?:\.\d{1,2})?$')
      .hasMatch(raw)) {
    return null;
  }
  final value = double.tryParse(raw.replaceAll(',', ''));
  if (value == null || !value.isFinite || value <= 0 || value > 10000000) {
    return null;
  }
  return value;
}

String? _readMerchant(String text) {
  final match = _merchant.firstMatch(text);
  if (match == null) return null;
  final name = match.group(1)!.trim();
  if (RegExp('^$_currency', caseSensitive: false).hasMatch(name)) return null;
  return name.isEmpty ? null : name;
}

/// Small stable hash (FNV-1a, 32-bit) so the key is the same on every run
/// on Android, where the listener runs.
String _hash(String input) {
  var hash = 0x811c9dc5;
  for (final unit in input.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

AlertParseResult parsePaymentAlert({
  required String packageName,
  required String title,
  required String text,
  required DateTime postedAt,
  String? notificationKey,
}) {
  final source = paymentSourceFor(packageName);
  if (source == null) {
    return const AlertParseResult.skipped(AlertSkipReason.notAPaymentApp);
  }

  final body = _normalise('$title. $text');
  if (_securityCode.hasMatch(body)) {
    return const AlertParseResult.skipped(AlertSkipReason.securityCode);
  }
  if (_moneyIn.hasMatch(body)) {
    return const AlertParseResult.skipped(AlertSkipReason.moneyIn);
  }
  if (!_moneyOut.hasMatch(body)) {
    return const AlertParseResult.skipped(AlertSkipReason.notAPayment);
  }

  final withoutBalance = body.replaceAll(_balance, ' ');
  final amounts = {
    for (final m in _amount.allMatches(withoutBalance)) _readAmount(m.group(1)!),
  };
  if (amounts.isEmpty || amounts.contains(null)) {
    return const AlertParseResult.skipped(AlertSkipReason.noAmount);
  }
  if (amounts.length > 1) {
    return const AlertParseResult.skipped(AlertSkipReason.ambiguousAmount);
  }
  final amount = amounts.single!;

  final keySource = notificationKey ?? '${postedAt.millisecondsSinceEpoch}';
  final dedupeKey =
      'autolog-$source-${_hash('$packageName|$keySource|$amount|$body')}';

  return AlertParseResult.parsed(
    PaymentAlert(
      source: source,
      amount: amount,
      merchant: _readMerchant(withoutBalance),
      postedAt: postedAt,
      dedupeKey: dedupeKey,
    ),
  );
}

/// True when the user already logged this payment by hand: same amount,
/// within [window] of the alert. The auto-log should then stay quiet.
bool matchesExistingExpense(
  PaymentAlert alert,
  Iterable<Transaction> existing, {
  Duration window = const Duration(minutes: 10),
}) {
  for (final expense in existing) {
    if ((expense.amount - alert.amount).abs() >= 0.005) continue;
    if (expense.date.difference(alert.postedAt).abs() <= window) return true;
  }
  return false;
}
