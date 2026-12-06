import 'package:supabase_flutter/supabase_flutter.dart';

import 'vault.dart';

/// Opt-in cloud copy. Every record is encrypted on-device with the vault key
/// before upload; Supabase only ever stores ciphertext (RLS: one user = own rows).
class SyncService {
  final Vault vault;
  SyncService(this.vault);

  bool get configured {
    try {
      Supabase.instance.client;
      return true;
    } catch (_) {
      return false;
    }
  }

  SupabaseClient get _c => Supabase.instance.client;
  User? get user => configured ? _c.auth.currentUser : null;

  Future<void> signIn(String email, String password) =>
      _c.auth.signInWithPassword(email: email, password: password);

  Future<void> signUp(String email, String password) => _c.auth.signUp(email: email, password: password);
  Future<void> signOut() => _c.auth.signOut();

  /// Returns number of records uploaded.
  Future<int> push() async {
    final uid = user?.id;
    if (uid == null) throw StateError('Not signed in');
    final rows = <Map<String, Object?>>[];
    for (final it in vault.syncItems().where((i) => i.kind != 'vault_file')) {
      rows.add({
        'user_id': uid,
        'kind': it.kind,
        'record_id': it.id,
        'ciphertext': await vault.sealText(it.json),
        'is_deleted': false,
        'updated_at': DateTime.fromMillisecondsSinceEpoch(it.updatedAt, isUtc: true).toIso8601String(),
      });
    }
    if (rows.isNotEmpty) await _c.from('sync_records').upsert(rows, onConflict: 'user_id,kind,record_id');
    return rows.length;
  }

  /// Merges remote into local (newer record wins). Returns number applied.
  Future<int> pull() async {
    if (user == null) throw StateError('Not signed in');
    final rows = await _c.from('sync_records').select();
    var n = 0;
    for (final r in rows) {
      final kind = r['kind'] as String;
      final id = r['record_id'] as String;
      if (r['is_deleted'] == true) {
        await vault.applyRemoteDelete(kind, id);
        n++;
        continue;
      }
      try {
        final json = await vault.openText(r['ciphertext'] as String);
        if (await vault.applyRemote(kind, id, json)) n++;
      } catch (_) {
        // Wrong key / tampered row: skip silently, never log contents.
      }
    }
    await vault.loadAll();
    return n;
  }

  Future<void> markDeleted(String kind, String id) async {
    final uid = user?.id;
    if (uid == null || kind == 'vault_file') return;
    try {
      await _c.from('sync_records').upsert({
        'user_id': uid,
        'kind': kind,
        'record_id': id,
        'ciphertext': 'deleted',
        'is_deleted': true,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id,kind,record_id');
    } catch (_) {/* offline: next push will not resurrect it because the record is gone locally */}
  }
}
