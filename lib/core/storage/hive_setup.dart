import 'package:hive_flutter/hive_flutter.dart';
import '../../shared/models/transaction.dart';

class HiveBoxes {
  static const String transactions = 'transactions_box';
}

class HiveSetup {
  static Future<void> init() async {
    await Hive.initFlutter();
    Hive.registerAdapter(TransactionAdapter());
    await Hive.openBox<Transaction>(HiveBoxes.transactions);
  }
}
