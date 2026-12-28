import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha2/features/auto_log/data/payment_alert_parser.dart';
import 'package:kharcha2/shared/models/transaction.dart';

// Every alert text in this file is a GUESS at how eSewa and Khalti word their
// notifications. None was copied from a real phone yet. Replace them with
// real samples (money sent, money received, wallet load, cashback, OTP) and
// adjust the patterns if they fail.

final _at = DateTime(2026, 12, 28, 14, 30);

AlertParseResult _parse(String package, String title, String text,
        {String? key}) =>
    parsePaymentAlert(
      packageName: package,
      title: title,
      text: text,
      postedAt: _at,
      notificationKey: key,
    );

void main() {
  group('payments out', () {
    test('reads amount and merchant from a guessed eSewa payment alert', () {
      final result = _parse(
        esewaPackage,
        'Payment Successful',
        'You have paid Rs. 1,250.00 to Bhat-Bhateni Supermarket successfully.',
      );
      expect(result.isParsed, isTrue);
      expect(result.alert!.source, 'esewa');
      expect(result.alert!.amount, 1250);
      expect(result.alert!.merchant, 'Bhat-Bhateni Supermarket');
    });

    test('reads a guessed Khalti transfer and ignores the balance', () {
      final result = _parse(
        khaltiPackage,
        'Fund Transfer',
        'NPR 500 sent to Ram Shrestha. Available balance NPR 2,340.50',
      );
      expect(result.isParsed, isTrue);
      expect(result.alert!.source, 'khalti');
      expect(result.alert!.amount, 500);
      expect(result.alert!.merchant, 'Ram Shrestha');
    });

    test('accepts Nepali digits and lakh grouping', () {
      final digits = _parse(esewaPackage, 'Payment', 'रु ३५० paid to Daraz.');
      expect(digits.alert?.amount, 350);
      final lakh = _parse(khaltiPackage, 'Payment', 'Rs 1,00,000 paid at NEA.');
      expect(lakh.alert?.amount, 100000);
      expect(lakh.alert?.merchant, 'NEA');
    });

    test('keeps the expense when no merchant is named', () {
      final result = _parse(esewaPackage, 'Payment', 'Rs. 80 debited.');
      expect(result.alert?.amount, 80);
      expect(result.alert?.merchant, isNull);
    });
  });

  group('skipped alerts', () {
    void expectSkip(AlertParseResult result, AlertSkipReason reason) {
      expect(result.isParsed, isFalse);
      expect(result.skipReason, reason);
    }

    test('other apps are never read', () {
      expectSkip(
        _parse('com.whatsapp', 'Ram', 'Paid Rs 500 to you'),
        AlertSkipReason.notAPaymentApp,
      );
    });

    test('security codes', () {
      expectSkip(
        _parse(esewaPackage, 'eSewa', 'Your OTP for payment of Rs 500 is 4821'),
        AlertSkipReason.securityCode,
      );
    });

    test('money coming in', () {
      for (final text in [
        'You have received Rs. 500 from Sita.',
        'Rs 20 cashback credited for your payment.',
        'Wallet loaded with NPR 1,000 from bank.',
        'Refund of Rs 300 for your payment to Daraz.',
      ]) {
        expectSkip(_parse(khaltiPackage, 'Khalti', text),
            AlertSkipReason.moneyIn);
      }
    });

    test('offers and reminders without a payment word', () {
      expectSkip(
        _parse(esewaPackage, 'Offer', 'Get Rs 100 off on your next bill!'),
        AlertSkipReason.notAPayment,
      );
    });

    test('payment wording without an amount', () {
      expectSkip(
        _parse(esewaPackage, 'Payment', 'Your payment is being processed.'),
        AlertSkipReason.noAmount,
      );
    });

    test('two different amounts are not guessed between', () {
      expectSkip(
        _parse(khaltiPackage, 'Payment', 'Paid Rs 500 and Rs 20 fee to NEA.'),
        AlertSkipReason.ambiguousAmount,
      );
    });
  });

  group('duplicates', () {
    test('the same notification always gives the same key', () {
      final a = _parse(esewaPackage, 'Payment', 'Paid Rs 99 to Foodmandu.',
          key: 'k1');
      final b = _parse(esewaPackage, 'Payment', 'Paid Rs 99 to Foodmandu.',
          key: 'k1');
      final c = _parse(esewaPackage, 'Payment', 'Paid Rs 99 to Foodmandu.',
          key: 'k2');
      expect(a.alert!.dedupeKey, b.alert!.dedupeKey);
      expect(a.alert!.dedupeKey, isNot(c.alert!.dedupeKey));
      // The server accepts this as an Idempotency-Key.
      expect(
        RegExp(r'^[A-Za-z0-9._:-]{8,128}$').hasMatch(a.alert!.dedupeKey),
        isTrue,
      );
    });

    test('spots a manual expense for the same payment', () {
      final alert = _parse(esewaPackage, 'Payment', 'Paid Rs 250 to Cafe.')
          .alert!;
      Transaction manual(double amount, DateTime date) => Transaction(
            id: 'm',
            placeName: 'Cafe',
            area: '',
            category: 'Food',
            amount: amount,
            timeStamp: '',
            expenseType: 'personal',
            paymentMethod: 'cash',
            date: date,
          );
      expect(
        matchesExistingExpense(
            alert, [manual(250, _at.subtract(const Duration(minutes: 4)))]),
        isTrue,
      );
      expect(
        matchesExistingExpense(
            alert, [manual(250, _at.subtract(const Duration(hours: 2)))]),
        isFalse,
      );
      expect(matchesExistingExpense(alert, [manual(260, _at)]), isFalse);
    });
  });
}
