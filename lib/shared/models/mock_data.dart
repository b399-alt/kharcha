import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../../core/constants/colors.dart';
import 'transaction.dart';

class CategoryInfo {
  final String key;
  final String label;
  final IconData icon;

  const CategoryInfo({
    required this.key,
    required this.label,
    required this.icon,
  });
}

const kCategories = [
  CategoryInfo(key: 'grocery', label: 'Grocery', icon: FeatherIcons.shoppingCart),
  CategoryInfo(key: 'food', label: 'Food', icon: FeatherIcons.coffee),
  CategoryInfo(key: 'transport', label: 'Transport', icon: FeatherIcons.navigation),
  CategoryInfo(key: 'shopping', label: 'Shopping', icon: FeatherIcons.shoppingBag),
  CategoryInfo(key: 'other', label: 'Other', icon: FeatherIcons.moreHorizontal),
];

IconData iconForCategory(String category) {
  for (final c in kCategories) {
    if (c.key == category) return c.icon;
  }
  return FeatherIcons.moreHorizontal;
}

const _categoryColors = {
  'grocery': KharchaColors.success,
  'food': KharchaColors.warning,
  'transport': KharchaColors.primary,
  'shopping': KharchaColors.danger,
  'other': KharchaColors.textSecondary,
};

Color colorForCategory(String category) {
  return _categoryColors[category] ?? KharchaColors.textSecondary;
}

DateTime daysAgo(int days) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day - days);
}

final mockTransactions = [
  Transaction(
    id: '1',
    placeName: 'Civil Mall',
    area: 'Sundhara, Kathmandu',
    category: 'shopping',
    amount: 1850,
    timeStamp: '5:30 PM',
    expenseType: 'personal',
    paymentMethod: 'digital',
    date: daysAgo(0),
  ),
  Transaction(
    id: '2',
    placeName: 'Roadhouse Cafe',
    area: 'Thamel, Kathmandu',
    category: 'food',
    amount: 920,
    timeStamp: '8:00 PM',
    expenseType: 'business',
    paymentMethod: 'digital',
    clientTag: 'Arjun Sharma – ITC Meeting',
    date: daysAgo(0),
  ),
  Transaction(
    id: '3',
    placeName: 'Bhatbhateni Supermarket',
    area: 'Kupandole, Lalitpur',
    category: 'grocery',
    amount: 680,
    timeStamp: '2:45 PM',
    expenseType: 'personal',
    paymentMethod: 'cash',
    date: daysAgo(1),
  ),
  Transaction(
    id: '4',
    placeName: 'Salesberry',
    area: 'Hattisar, Kathmandu',
    category: 'grocery',
    amount: 450,
    timeStamp: '1:15 PM',
    expenseType: 'work',
    paymentMethod: 'digital',
    date: daysAgo(1),
  ),
  Transaction(
    id: '5',
    placeName: 'Himalayan Java',
    area: 'Thamel, Kathmandu',
    category: 'cafe',
    amount: 320,
    timeStamp: '11:20 AM',
    expenseType: 'work',
    paymentMethod: 'digital',
    date: daysAgo(3),
  ),
  Transaction(
    id: '6',
    placeName: 'Kalimati Vegetable Market',
    area: 'Kalimati, Kathmandu',
    category: 'market',
    amount: 360,
    timeStamp: '7:30 AM',
    expenseType: 'personal',
    paymentMethod: 'cash',
    date: daysAgo(8),
  ),
  Transaction(
    id: '7',
    placeName: 'Pathao Ride',
    area: 'Baneshwor → Thamel',
    category: 'transport',
    amount: 240,
    timeStamp: '9:05 AM',
    expenseType: 'personal',
    paymentMethod: 'digital',
    date: daysAgo(20),
  ),
];

class HistoryEntry {
  final Transaction transaction;
  final bool isPersisted;

  const HistoryEntry({required this.transaction, this.isPersisted = false});

  DateTime get date => transaction.date;
}

final mockHistoryEntries = [
  for (final t in mockTransactions) HistoryEntry(transaction: t),
];

class WeeklyPoint {
  final String label;
  final double amount;
  final bool isToday;

  const WeeklyPoint({
    required this.label,
    required this.amount,
    this.isToday = false,
  });
}

const mockWeeklyData = [
  WeeklyPoint(label: 'Sun', amount: 540),
  WeeklyPoint(label: 'Mon', amount: 1200),
  WeeklyPoint(label: 'Tue', amount: 320),
  WeeklyPoint(label: 'Wed', amount: 890),
  WeeklyPoint(label: 'Thu', amount: 2100),
  WeeklyPoint(label: 'Fri', amount: 1450),
  WeeklyPoint(label: 'Sat', amount: 1240, isToday: true),
];

const mockLastWeekData = [
  WeeklyPoint(label: 'Sun', amount: 420),
  WeeklyPoint(label: 'Mon', amount: 980),
  WeeklyPoint(label: 'Tue', amount: 610),
  WeeklyPoint(label: 'Wed', amount: 750),
  WeeklyPoint(label: 'Thu', amount: 1340),
  WeeklyPoint(label: 'Fri', amount: 1120),
  WeeklyPoint(label: 'Sat', amount: 980),
];

class MockBudget {
  static const double monthly = 15000;
  static const double spent = 12400;
  static const double weeklyAllowance = 3500;
  static const double weeklyAllowanceSpent = 2380;
  static double get percentUsed => spent / monthly * 100;
}

const mockCategoryTotals = {
  'grocery': 1130.0,
  'food': 920.0,
  'transport': 240.0,
  'shopping': 1850.0,
  'other': 360.0,
};

enum HeatIntensity { high, mediumHigh, medium, lowMedium, low }

class HeatmapSpot {
  final String place;
  final HeatIntensity intensity;
  final double total;
  final double x;
  final double y;

  const HeatmapSpot({
    required this.place,
    required this.intensity,
    required this.total,
    required this.x,
    required this.y,
  });
}

const mockHeatmapSpots = [
  HeatmapSpot(
    place: 'Thamel',
    intensity: HeatIntensity.high,
    total: 4200,
    x: 0.42,
    y: 0.38,
  ),
  HeatmapSpot(
    place: 'Bhatbhateni, Kupandole',
    intensity: HeatIntensity.mediumHigh,
    total: 2800,
    x: 0.30,
    y: 0.62,
  ),
  HeatmapSpot(
    place: 'Civil Mall',
    intensity: HeatIntensity.medium,
    total: 1850,
    x: 0.58,
    y: 0.28,
  ),
  HeatmapSpot(
    place: 'Kalimati Market',
    intensity: HeatIntensity.lowMedium,
    total: 1360,
    x: 0.22,
    y: 0.48,
  ),
  HeatmapSpot(
    place: 'Hattisar',
    intensity: HeatIntensity.low,
    total: 900,
    x: 0.68,
    y: 0.55,
  ),
];

class MockUser {
  static const String initials = 'SD';
  static const String name = 'Sujata Dahal';
  static const String memberSince = 'Member since Mar 2026';
}

class MockStreak {
  static const int currentStreak = 6;
  static const int longestStreak = 14;
}

class BadgeInfo {
  final String label;
  final IconData icon;
  final bool earned;

  const BadgeInfo({required this.label, required this.icon, required this.earned});
}

const mockBadges = [
  BadgeInfo(label: 'First Log', icon: FeatherIcons.checkCircle, earned: true),
  BadgeInfo(label: 'Week Warrior', icon: FeatherIcons.award, earned: true),
  BadgeInfo(label: 'Budget Boss', icon: FeatherIcons.shield, earned: true),
  BadgeInfo(label: 'Century Club', icon: FeatherIcons.star, earned: false),
  BadgeInfo(label: 'Month Master', icon: FeatherIcons.calendar, earned: false),
];
