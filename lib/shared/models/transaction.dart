/// A single logged expense. Backed by the server's MongoDB Transaction
/// collection (see server/models/Transaction.js) via TransactionStore -
/// [id] is the backend's real document id once persisted.
class Transaction {
  final String id;
  final String placeName;
  final String area;
  final String category;
  final double amount;
  final String timeStamp;
  final String expenseType; // personal, work, official, business, family
  final String paymentMethod; // cash, digital
  final String? clientTag;
  final DateTime date;
  final double? latitude;
  final double? longitude;

  /// True while this version is only on the phone.
  final bool isPending;

  /// Why the server refused this version, if it did.
  final String? syncError;

  const Transaction({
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
    this.isPending = false,
    this.syncError,
  });

  bool get hasGpsStamp => latitude != null && longitude != null;

  String get gpsStampLabel => hasGpsStamp
      ? '${latitude!.toStringAsFixed(4)}, ${longitude!.toStringAsFixed(4)}'
      : '';

  factory Transaction.fromJson(Map<String, dynamic> json) {
    return Transaction(
      id: json['id'] as String,
      placeName: json['placeName'] as String,
      area: json['area'] as String? ?? '',
      category: json['category'] as String,
      amount: (json['amount'] as num).toDouble(),
      timeStamp: json['timeStamp'] as String,
      expenseType: json['expenseType'] as String,
      paymentMethod: json['paymentMethod'] as String,
      clientTag: json['clientTag'] as String?,
      // Persisted timestamps are ISO/UTC. Convert back to the device timezone
      // before grouping and comparing dates, otherwise a transaction entered
      // today can be reported as yesterday in positive UTC offsets.
      date: DateTime.parse(json['date'] as String).toLocal(),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      isPending: false,
    );
  }

  /// Everything except [id] - the server assigns that on create, and
  /// updates address it via the URL rather than the body.
  Map<String, dynamic> toJson() {
    return {
      'placeName': placeName,
      'area': area,
      'category': category,
      'amount': amount,
      'timeStamp': timeStamp,
      'expenseType': expenseType,
      'paymentMethod': paymentMethod,
      'clientTag': clientTag,
      'date': date.toUtc().toIso8601String(),
      'latitude': latitude,
      'longitude': longitude,
    };
  }

  Transaction copyWithPending(bool pending, {String? syncError}) {
    return Transaction(
      id: id,
      placeName: placeName,
      area: area,
      category: category,
      amount: amount,
      timeStamp: timeStamp,
      expenseType: expenseType,
      paymentMethod: paymentMethod,
      clientTag: clientTag,
      date: date,
      latitude: latitude,
      longitude: longitude,
      isPending: pending,
      syncError: syncError,
    );
  }

  /// Returns a copy with [id] replaced - used after a create/update call
  /// returns the server-assigned id for a locally-built Transaction.
  Transaction copyWithId(String newId) {
    return Transaction(
      id: newId,
      placeName: placeName,
      area: area,
      category: category,
      amount: amount,
      timeStamp: timeStamp,
      expenseType: expenseType,
      paymentMethod: paymentMethod,
      clientTag: clientTag,
      date: date,
      latitude: latitude,
      longitude: longitude,
      isPending: false,
    );
  }
}
