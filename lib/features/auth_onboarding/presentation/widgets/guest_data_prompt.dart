import 'dart:async';

import 'package:flutter/material.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/services/guest_data.dart';
import '../../../../core/services/transaction_store.dart';
import '../../../../shared/utils/format.dart';

String expensesLabel(int count) => count == 1 ? '1 expense' : '$count expenses';

/// Asks whether what was recorded on this phone without an account belongs
/// to the account now signed in, and adds it only if the user says so.
/// Returns true if anything was added.
Future<bool> offerGuestData(BuildContext context) async {
  final user = AuthController.instance.currentUser;
  if (user == null || user.isGuest) return false;
  final messenger = ScaffoldMessenger.of(context);

  final GuestData guest;
  try {
    guest = await GuestData.read();
  } catch (error) {
    debugPrint('Could not read guest data: ${error.runtimeType}');
    return false;
  }
  final usesBudget = guest.budget > 0 && user.monthlyBudget == 0;
  final count = guest.expenseCount;
  if ((count == 0 && !usesBudget) || !context.mounted) return false;

  final budget = formatRs(guest.budget);
  final accepted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: KharchaColors.surfaceElevated,
      title: Text(
        count == 0
            ? 'Use the budget from this phone?'
            : 'Add ${expensesLabel(count)} to your account?',
        style: KharchaTypography.title,
      ),
      content: SingleChildScrollView(
        child: Text(
          [
            if (count > 0)
              '${count == 1 ? 'It was' : 'They were'} saved on this phone '
                  'without an account. Only add '
                  '${count == 1 ? 'it if it is' : 'them if they are'} yours: '
                  '${count == 1 ? 'it' : 'they'} will go into ${user.email}.',
            if (usesBudget)
              'Your monthly budget of $budget will be used for your account.'
            else if (guest.budget > 0)
              'Your account keeps its own budget.',
          ].join('\n\n'),
          style: KharchaTypography.body.copyWith(
            color: KharchaColors.textSecondary,
            height: 1.5,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Not now'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(count == 0 ? 'Use it' : 'Add to account'),
        ),
      ],
    ),
  );

  if (accepted != true) {
    if (count == 0) {
      // Only a budget, and it isn't wanted: don't ask at every login.
      await AuthController.instance.forgetGuestProfile();
    } else {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'They stay on this phone. You can add them later in Profile.',
          ),
        ),
      );
    }
    return false;
  }

  try {
    final complete = await GuestData.addToAccount();
    if (!complete) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            "Your budget couldn't be copied. Set it again in Profile.",
          ),
        ),
      );
    }
  } catch (error) {
    debugPrint('Could not add guest data: ${error.runtimeType}');
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          "Couldn't add everything. The rest is safe on this phone; try "
          'again in Profile.',
        ),
      ),
    );
  }
  // Show them at once; the upload carries on in the background.
  await TransactionStore.instance.restoreLocal();
  unawaited(TransactionStore.instance.loadForCurrentUser());
  return true;
}
