import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha2/shared/models/transaction.dart';

void main() {
  test('transaction JSON dates are normalized to local device time', () {
    final transaction = Transaction.fromJson({
      'id': 'date-test',
      'placeName': 'Test place',
      'area': '',
      'category': 'food',
      'amount': 11454,
      'timeStamp': '1:30 PM',
      'expenseType': 'personal',
      'paymentMethod': 'cash',
      'date': '2026-12-26T19:45:00.000Z',
    });

    expect(transaction.date.isUtc, isFalse);
  });

  test('today and monthly date helpers compare the same transaction date', () {
    final date = DateTime.now();
    final transaction = Transaction(
      id: 'today-test',
      placeName: 'Test place',
      area: '',
      category: 'food',
      amount: 11454,
      timeStamp: '1:30 PM',
      expenseType: 'personal',
      paymentMethod: 'cash',
      date: date,
    );

    expect(transaction.date.year, date.year);
    expect(transaction.date.month, date.month);
    expect(transaction.date.day, date.day);
  });
}
