// Transaction model
import 'package:hive/hive.dart';

part 'transaction.g.dart';

@HiveType(typeId: 0)
class Transaction extends HiveObject {
  @HiveField(0) final String id;
  @HiveField(1) final String placeName;
  @HiveField(2) final String area;
  @HiveField(3) final String category;
  @HiveField(4) final double amount;
  @HiveField(5) final String timeStamp;
  @HiveField(6) final String expenseType; // personal, work, official, business
  @HiveField(7) final String paymentMethod; // cash, digital
  @HiveField(8) final String? clientTag;
  @HiveField(9) final DateTime date;
  @HiveField(10) final double? latitude;
  @HiveField(11) final double? longitude;

  Transaction({
    required this.id,
    required this.placeName,
    required this.area,
    required this.category,
    required this.amount,
    required this.timeStamp,
    required this.expenseType,
    required this.paymentMethod,
    this.clientTag,
    required this.date,
    this.latitude,
    this.longitude,
  });

  bool get hasGpsStamp => latitude != null && longitude != null;

  String get gpsStampLabel => hasGpsStamp
      ? '${latitude!.toStringAsFixed(4)}, ${longitude!.toStringAsFixed(4)}'
      : '';
}