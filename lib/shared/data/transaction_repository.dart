import 'package:hive_flutter/hive_flutter.dart';
import '../../core/storage/hive_setup.dart';
import '../models/transaction.dart';

class TransactionRepository {
  Box<Transaction> get _box => Hive.box<Transaction>(HiveBoxes.transactions);

  List<Transaction> getAll() {
    final all = _box.values.toList();
    all.sort((a, b) => b.date.compareTo(a.date));
    return all;
  }

  Future<void> add(Transaction transaction) {
    return _box.put(transaction.id, transaction);
  }

  Future<void> delete(String id) {
    return _box.delete(id);
  }
}
