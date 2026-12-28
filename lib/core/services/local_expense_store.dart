import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../shared/models/transaction.dart';

enum PendingOp {
  create,
  update,
  delete,

  /// Undo a create that may already have reached the server.
  discard,
}

/// A change the user made that the server has not confirmed yet.
class PendingChange {
  const PendingChange({
    required this.op,
    required this.transaction,
    required this.queuedAt,
    this.sent,
    this.error,
  });

  final PendingOp op;
  final Transaction transaction;
  final DateTime queuedAt;

  /// For creates: the exact version already sent at least once. Retries must
  /// repeat it, because the server ties the idempotency key to its contents;
  /// later edits are then applied as an update.
  final Transaction? sent;

  /// Why the server refused this change. Refused changes are kept for the
  /// user to fix or delete, and are not retried automatically.
  final String? error;

  /// Versions before 28 December 2026 blamed the expense when the server had
  /// refused the account. Those can simply be sent again.
  static const _accountRefusals = {
    'You are not allowed to perform this action.',
    'The server refused this amount (HTTP 403).',
  };

  String get id => transaction.id;
  bool get isNew => op == PendingOp.create || op == PendingOp.discard;

  factory PendingChange.fromJson(Map<String, dynamic> json) => PendingChange(
    op: PendingOp.values.byName(json['op'] as String),
    transaction: Transaction.fromJson(
      json['transaction'] as Map<String, dynamic>,
    ),
    queuedAt: DateTime.parse(json['queuedAt'] as String),
    sent: json['sent'] == null
        ? null
        : Transaction.fromJson(json['sent'] as Map<String, dynamic>),
    error: _accountRefusals.contains(json['error'])
        ? null
        : json['error'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'op': op.name,
    'transaction': {'id': transaction.id, ...transaction.toJson()},
    'queuedAt': queuedAt.toUtc().toIso8601String(),
    'sent': sent == null ? null : {'id': sent!.id, ...sent!.toJson()},
    'error': error,
  };
}

/// Expense data kept on this phone, separately for each account: changes
/// waiting to upload, and a copy of the last list the server returned.
///
/// Each waiting change is its own file, so the app and the background
/// notification isolate can both add and remove changes without overwriting
/// each other. Files live in the app's private storage, which is excluded
/// from device backups in AndroidManifest.xml.
class LocalExpenseStore {
  LocalExpenseStore._();

  static final instance = LocalExpenseStore._();

  @visibleForTesting
  Directory? debugRoot;

  Future<Directory> _userDirectory(String userId) async {
    final root = debugRoot ?? await getApplicationSupportDirectory();
    return Directory('${root.path}/expenses/${Uri.encodeComponent(userId)}');
  }

  Future<File> _pendingFile(String userId, String id) async {
    final directory = await _userDirectory(userId);
    return File('${directory.path}/pending/${Uri.encodeComponent(id)}.json');
  }

  /// Writes to a temporary file first, so a crash can't leave half a file.
  void _writeAtomically(File file, Object json) {
    file.parent.createSync(recursive: true);
    final temporary = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    temporary.writeAsStringSync(jsonEncode(json), flush: true);
    temporary.renameSync(file.path);
  }

  Future<void> putPending(String userId, PendingChange change) async {
    _writeAtomically(await _pendingFile(userId, change.id), change.toJson());
  }

  Future<void> removePending(String userId, String id) async {
    final file = await _pendingFile(userId, id);
    if (file.existsSync()) file.deleteSync();
  }

  /// Moves every waiting change to another account. Each file is renamed, so
  /// an interruption leaves every change in exactly one of the two places.
  Future<void> movePending({required String from, required String to}) async {
    final source = Directory('${(await _userDirectory(from)).path}/pending');
    if (!source.existsSync()) return;
    final target = Directory('${(await _userDirectory(to)).path}/pending')
      ..createSync(recursive: true);
    for (final file in source.listSync().whereType<File>()) {
      if (!file.path.endsWith('.json')) continue;
      file.renameSync('${target.path}/${file.uri.pathSegments.last}');
    }
  }

  Future<List<PendingChange>> readPending(String userId) async {
    final directory = Directory(
      '${(await _userDirectory(userId)).path}/pending',
    );
    if (!directory.existsSync()) return [];
    final changes = <PendingChange>[];
    for (final file in directory.listSync().whereType<File>()) {
      if (!file.path.endsWith('.json')) continue;
      try {
        changes.add(
          PendingChange.fromJson(
            jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
          ),
        );
      } on FileSystemException {
        // Uploaded and removed by the other isolate since it was listed.
      } catch (error) {
        debugPrint('Unreadable pending expense: ${error.runtimeType}');
      }
    }
    return changes..sort((a, b) => a.queuedAt.compareTo(b.queuedAt));
  }

  Future<void> writeCache(String userId, List<Transaction> list) async {
    final directory = await _userDirectory(userId);
    _writeAtomically(File('${directory.path}/cache.json'), [
      for (final item in list) {'id': item.id, ...item.toJson()},
    ]);
  }

  /// The last list loaded from the server, or null if there isn't one.
  Future<List<Transaction>?> readCache(String userId) async {
    final file = File('${(await _userDirectory(userId)).path}/cache.json');
    if (!file.existsSync()) return null;
    try {
      return [
        for (final item in jsonDecode(file.readAsStringSync()) as List)
          Transaction.fromJson(item as Map<String, dynamic>),
      ];
    } catch (_) {
      return null;
    }
  }

  /// Signing out: drops the downloaded copy but keeps unsent changes.
  Future<void> clearCache(String userId) async {
    final file = File('${(await _userDirectory(userId)).path}/cache.json');
    if (file.existsSync()) file.deleteSync();
  }

  /// Deleting the account or all data: drops everything for this account.
  Future<void> clearAll(String userId) async {
    final directory = await _userDirectory(userId);
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  }
}
