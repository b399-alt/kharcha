import 'dart:async';

import 'package:flutter/material.dart';
import '../../core/navigation/app_navigator.dart';
import '../../core/services/transaction_store.dart';

/// Runs a change to the user's expenses and says plainly how it went.
///
/// Uses the app's own messenger rather than a screen's, because the screen or
/// sheet that started the change is often gone by the time it finishes.
Future<void> saveWithFeedback(
  Future<SaveOutcome> Function() save, {
  String? successMessage,
  String queuedMessage =
      "Saved on this phone. It will upload when there's a connection.",
  GlobalKey<NavigatorState>? navigatorKey,
}) async {
  final key = navigatorKey ?? appNavigatorKey;
  void show(SnackBar snackBar) {
    final context = key.currentContext;
    if (context == null || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(snackBar);
  }

  void showFailure(String message) => show(
    SnackBar(
      content: Text(message),
      // Nothing holds this change except this message: keep it up until the
      // user retries or closes it.
      persist: true,
      showCloseIcon: true,
      action: SnackBarAction(
        label: 'Retry',
        onPressed: () => unawaited(
          saveWithFeedback(
            save,
            successMessage: successMessage,
            queuedMessage: queuedMessage,
            navigatorKey: navigatorKey,
          ),
        ),
      ),
    ),
  );

  final SaveOutcome outcome;
  try {
    outcome = await save();
  } on TransactionException catch (error) {
    showFailure(error.message);
    return;
  } catch (error) {
    debugPrint('Saving an expense failed: ${error.runtimeType}');
    showFailure("Couldn't save. Try again.");
    return;
  }

  switch (outcome.status) {
    case SaveStatus.synced:
      if (successMessage != null) {
        show(SnackBar(content: Text(successMessage)));
      }
    case SaveStatus.queued:
      show(
        SnackBar(
          content: Text(outcome.message ?? queuedMessage),
          duration: Duration(seconds: outcome.message == null ? 4 : 10),
          persist: false,
          action: SnackBarAction(
            label: 'Retry',
            onPressed: () => unawaited(TransactionStore.instance.syncPending()),
          ),
        ),
      );
    case SaveStatus.rejected:
      show(
        SnackBar(
          content: Text(
            'The server refused this: ${outcome.message} '
            'Open History to fix or delete it.',
          ),
          duration: const Duration(seconds: 10),
          showCloseIcon: true,
        ),
      );
  }
}
