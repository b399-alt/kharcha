import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:kharcha2/core/storage/hive_setup.dart';
import 'package:kharcha2/features/geofence/data/quick_log_handler.dart';
import 'package:kharcha2/shared/models/transaction.dart';

void main() {
  setUpAll(() {
    final tempDir = Directory.systemTemp.createTempSync('kharcha_quicklog_test_');
    Hive.init(tempDir.path);
  });

  tearDownAll(() async {
    await Hive.close();
  });

  testWidgets(
    'saveQuickLogTransaction saves a real transaction from the notification '
    'reply, without any app UI',
    (WidgetTester tester) async {
      // Hive.registerAdapter/openBox go through real (non-mocked) I/O on
      // the genuine event loop, same as the rest of this suite's Hive
      // tests - runAsync() steps outside flutter_test's FakeAsync clock so
      // that actually completes rather than racing it.
      await tester.runAsync(() async {
        Hive.registerAdapter(TransactionAdapter());
        await Hive.openBox<Transaction>(HiveBoxes.transactions);

        final payload = jsonEncode({
          'lat': 27.7172,
          'lng': 85.3240,
          'visitMinutes': 22,
          'placeName': 'Himalayan Java',
          'area': 'Thamel, Kathmandu',
        });

        await saveQuickLogTransaction(payload, '450');

        final box = Hive.box<Transaction>(HiveBoxes.transactions);
        expect(box.length, 1);

        final saved = box.values.single;
        expect(saved.amount, 450);
        expect(saved.placeName, 'Himalayan Java');
        expect(saved.area, 'Thamel, Kathmandu');
        expect(saved.category, 'other');
        expect(saved.expenseType, 'personal');
        expect(saved.paymentMethod, 'cash');
        expect(saved.latitude, 27.7172);
        expect(saved.longitude, 85.3240);
      });
    },
  );

  testWidgets(
    'saveQuickLogTransaction ignores a non-numeric or zero reply instead of '
    'saving garbage',
    (WidgetTester tester) async {
      await tester.runAsync(() async {
        final box = Hive.box<Transaction>(HiveBoxes.transactions);
        final before = box.length;

        final payload = jsonEncode({
          'lat': 27.7,
          'lng': 85.3,
          'visitMinutes': 5,
          'placeName': 'Somewhere',
          'area': 'Kathmandu',
        });

        await saveQuickLogTransaction(payload, 'not a number');
        await saveQuickLogTransaction(payload, '0');

        expect(box.length, before);
      });
    },
  );
}
