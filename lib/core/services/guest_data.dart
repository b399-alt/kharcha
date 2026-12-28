import 'package:flutter/foundation.dart';

import 'auth_service.dart';
import 'local_expense_store.dart';

/// What someone recorded on this phone without an account, and moving it
/// into one. It is never touched unless the user has said it is theirs.
class GuestData {
  const GuestData({required this.expenseCount, required this.budget});

  final int expenseCount;
  final double budget;

  static Future<GuestData> read() async {
    final expenses = await LocalExpenseStore.instance.readPending(guestUserId);
    final profile = await AuthController.instance.readGuestProfile();
    return GuestData(
      expenseCount: expenses.length,
      budget: profile?.monthlyBudget ?? 0,
    );
  }

  /// Hands the guest's expenses to the signed-in account's upload queue, and
  /// the guest's budget too if the account has none. Safe to repeat after an
  /// interruption. Returns false if only the budget couldn't be copied.
  static Future<bool> addToAccount() async {
    final auth = AuthController.instance;
    final user = auth.currentUser;
    if (user == null || user.isGuest) {
      throw StateError('Sign in before adding expenses to an account.');
    }
    await LocalExpenseStore.instance.movePending(
      from: guestUserId,
      to: user.id,
    );

    final guest = await auth.readGuestProfile();
    if (guest != null && guest.monthlyBudget > 0 && user.monthlyBudget == 0) {
      try {
        await auth.updateBudget(
          guest.monthlyBudget,
          alertWhenExceeded: guest.alertWhenExceeded,
          minDwellMinutes: guest.minDwellMinutes,
        );
      } on AuthException catch (error) {
        debugPrint('Could not copy the budget: ${error.message}');
        return false;
      }
    }
    await auth.forgetGuestProfile();
    return true;
  }
}
