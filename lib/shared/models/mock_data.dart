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
  CategoryInfo(
    key: 'grocery',
    label: 'Grocery',
    icon: FeatherIcons.shoppingCart,
  ),
  CategoryInfo(key: 'food', label: 'Food', icon: FeatherIcons.coffee),
  CategoryInfo(
    key: 'transport',
    label: 'Transport',
    icon: FeatherIcons.navigation,
  ),
  CategoryInfo(
    key: 'shopping',
    label: 'Shopping',
    icon: FeatherIcons.shoppingBag,
  ),
  CategoryInfo(key: 'other', label: 'Other', icon: FeatherIcons.moreHorizontal),
];

/// [value] if it is one of the app's categories, otherwise 'other'.
String knownCategory(Object? value) =>
    kCategories.any((c) => c.key == value) ? value! as String : 'other';

IconData iconForCategory(String category) {
  for (final c in kCategories) {
    if (c.key == category) return c.icon;
  }
  return FeatherIcons.moreHorizontal;
}

const _categoryColors = {
  'grocery': KharchaColors.categoryGrocery,
  'food': KharchaColors.categoryFood,
  'transport': KharchaColors.categoryTransport,
  'shopping': KharchaColors.categoryShopping,
  'other': KharchaColors.categoryOther,
};

Color colorForCategory(String category) {
  return _categoryColors[category] ?? KharchaColors.textSecondary;
}

List<Color> gradientForCategory(String category) {
  return switch (category) {
    'grocery' => KharchaColors.categoryGroceryGradient,
    'food' => KharchaColors.categoryFoodGradient,
    'transport' => KharchaColors.categoryTransportGradient,
    'shopping' => KharchaColors.categoryShoppingGradient,
    _ => KharchaColors.categoryOtherGradient,
  };
}

/// Pairs a real, server-persisted [Transaction] with a flag so screens that
/// merge multiple sources can tell what's actually deletable/editable.
/// [isPersisted] is always true now that there's no mock data left to mix
/// in, but callers still check it defensively.
class HistoryEntry {
  final Transaction transaction;
  final bool isPersisted;

  const HistoryEntry({required this.transaction, this.isPersisted = true});

  DateTime get date => transaction.date;
}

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

class BadgeInfo {
  final String label;
  final IconData icon;
  final bool earned;

  const BadgeInfo({
    required this.label,
    required this.icon,
    required this.earned,
  });
}
