import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../core/crypto.dart';
import 'models.dart';

enum VaultState { loading, needsSetup, locked, unlocked }

class BackupException implements Exception {
  final String message;
  BackupException(this.message);
  @override
  String toString() => message;
}

/// App-wide state + all vault operations. Secrets only ever live in memory
/// while unlocked; the data key is wrapped by the master password (Argon2id)
/// and kept in Android Keystore-backed secure storage.
class Vault extends ChangeNotifier {
  static const _uuid = Uuid();
  final _ss = const FlutterSecureStorage(aOptions: AndroidOptions(encryptedSharedPreferences: true));
  final _auth = LocalAuthentication();
  late SharedPreferences prefs;
  late Database _db;
  late String _docsDir;

  VaultState state = VaultState.loading;
  SecretKey? _dek;
  List<AppEntry> apps = [];
  List<Credential> creds = [];
  List<VaultFile> files = [];

  // Settings (non-secret)
  ThemeMode themeMode = ThemeMode.system;
  bool gridLayout = true;
  int autoLockSec = 60; // 0 = lock as soon as backgrounded
  int clipSec = 30;
  bool biometric = false;

  Timer? _lockTimer;
  Timer? _clipTimer;
  Future<void> Function(String kind, String id)? onRecordDeleted;

  static String newId() => _uuid.v4();

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    themeMode = ThemeMode.values[prefs.getInt('theme') ?? 0];
    gridLayout = prefs.getBool('grid') ?? true;
    autoLockSec = prefs.getInt('autolock') ?? 60;
    clipSec = prefs.getInt('clip') ?? 30;
    biometric = prefs.getBool('biometric') ?? false;
    _docsDir = (await getApplicationDocumentsDirectory()).path;
    _db = await openDatabase(
      p.join(await getDatabasesPath(), 'appvault.db'),
      version: 1,
      onCreate: (d, v) async {
        await d.execute('''CREATE TABLE app_entries(
          id TEXT PRIMARY KEY, name TEXT NOT NULL, image_path TEXT, category TEXT, developer TEXT,
          package_name TEXT, website TEXT, notes TEXT, is_favorite INTEGER DEFAULT 0,
          created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)''');
        await d.execute('''CREATE TABLE credentials(
          id TEXT PRIMARY KEY, app_entry_id TEXT, is_favorite INTEGER DEFAULT 0,
          created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, payload TEXT NOT NULL)''');
        await d.execute('''CREATE TABLE vault_files(
          id TEXT PRIMARY KEY, app_entry_id TEXT, display_name TEXT NOT NULL, stored_path TEXT NOT NULL,
          mime_type TEXT, size INTEGER, extension TEXT, description TEXT, is_favorite INTEGER DEFAULT 0,
          created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)''');
      },
    );
    state = (await _ss.read(key: 'wrapped_dek')) == null ? VaultState.needsSetup : VaultState.locked;
    notifyListeners();
  }

  // ───────────── Setup / unlock / lock ─────────────

  Future<void> setup(String password) async {
    final salt = VaultCrypto.randomBytes(16);
    final dek = VaultCrypto.randomBytes(32);
    final kek = await VaultCrypto.deriveKek(password, salt);
    await _ss.write(key: 'salt', value: base64Encode(salt));
    await _ss.write(key: 'wrapped_dek', value: await VaultCrypto.seal(kek, dek));
    _dek = SecretKey(dek);
    await _enter();
  }

  Future<bool> unlock(String password) async {
    try {
      final salt = base64Decode((await _ss.read(key: 'salt'))!);
      final wrapped = (await _ss.read(key: 'wrapped_dek'))!;
      final kek = await VaultCrypto.deriveKek(password, salt);
      _dek = SecretKey(await VaultCrypto.open(kek, wrapped));
      await _enter();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> unlockWithBiometrics() async {
    if (!biometric) return false;
    try {
      final ok = await _auth.authenticate(
          localizedReason: 'Unlock AppVault', options: const AuthenticationOptions(biometricOnly: true));
      if (!ok) return false;
      final raw = await _ss.read(key: 'bio_dek');
      if (raw == null) return false;
      _dek = SecretKey(base64Decode(raw));
      await _enter();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> setBiometric(bool on) async {
    if (_dek == null) return false;
    if (on) {
      try {
        if (!await _auth.canCheckBiometrics) return false;
        final ok = await _auth.authenticate(
            localizedReason: 'Enable biometric unlock', options: const AuthenticationOptions(biometricOnly: true));
        if (!ok) return false;
      } catch (_) {
        return false;
      }
      await _ss.write(key: 'bio_dek', value: base64Encode(await _dek!.extractBytes()));
    } else {
      await _ss.delete(key: 'bio_dek');
    }
    biometric = on;
    await prefs.setBool('biometric', on);
    notifyListeners();
    return true;
  }

  Future<bool> changeMasterPassword(String oldPw, String newPw) async {
    try {
      final salt = base64Decode((await _ss.read(key: 'salt'))!);
      final wrapped = (await _ss.read(key: 'wrapped_dek'))!;
      await VaultCrypto.open(await VaultCrypto.deriveKek(oldPw, salt), wrapped); // verify
      final newSalt = VaultCrypto.randomBytes(16);
      final newKek = await VaultCrypto.deriveKek(newPw, newSalt);
      await _ss.write(key: 'salt', value: base64Encode(newSalt));
      await _ss.write(key: 'wrapped_dek', value: await VaultCrypto.seal(newKek, await _dek!.extractBytes()));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _enter() async {
    await loadAll();
    state = VaultState.unlocked;
    _armLock();
    notifyListeners();
  }

  void lock() {
    _lockTimer?.cancel();
    _dek = null;
    apps = [];
    creds = [];
    files = [];
    state = VaultState.locked;
    notifyListeners();
  }

  void touch() => _armLock();
  void onBackground() {
    if (state != VaultState.unlocked) return;
    if (autoLockSec == 0) {
      lock();
    } else {
      _armLock();
    }
  }

  void onForeground() => _armLock();

  void _armLock() {
    _lockTimer?.cancel();
    if (state != VaultState.unlocked || autoLockSec == 0) return;
    _lockTimer = Timer(Duration(seconds: autoLockSec), lock);
  }

  // ───────────── Settings ─────────────

  Future<void> setTheme(ThemeMode m) async {
    themeMode = m;
    await prefs.setInt('theme', m.index);
    notifyListeners();
  }

  Future<void> setGrid(bool v) async {
    gridLayout = v;
    await prefs.setBool('grid', v);
    notifyListeners();
  }

  Future<void> setAutoLock(int s) async {
    autoLockSec = s;
    await prefs.setInt('autolock', s);
    _armLock();
    notifyListeners();
  }

  Future<void> setClipSec(int s) async {
    clipSec = s;
    await prefs.setInt('clip', s);
    notifyListeners();
  }

  // ───────────── Loading ─────────────

  Future<void> loadAll() async {
    apps = (await _db.query('app_entries', orderBy: 'name COLLATE NOCASE')).map(AppEntry.fromMap).toList();
    files = (await _db.query('vault_files', orderBy: 'created_at DESC')).map(VaultFile.fromMap).toList();
    final rows = await _db.query('credentials', orderBy: 'updated_at DESC');
    final out = <Credential>[];
    for (final r in rows) {
      try {
        out.add(Credential.fromJson(jsonDecode(await VaultCrypto.openText(_dek!, r['payload'] as String))));
      } catch (e) {
        debugPrint('Skipped unreadable credential row'); // never log contents
      }
    }
    creds = out;
    notifyListeners();
  }

  // ───────────── Apps ─────────────

  Future<void> saveApp(AppEntry a) async {
    a.updatedAt = nowMs();
    await _db.insert('app_entries', a.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    await loadAll();
  }

  Future<void> toggleAppFavorite(AppEntry a) async {
    a.isFavorite = !a.isFavorite;
    await saveApp(a);
  }

  /// [deleteLinked] false = unlink (linked logins/files are kept), true = delete them too.
  Future<void> deleteApp(AppEntry a, {required bool deleteLinked}) async {
    final linkedCreds = creds.where((c) => c.appEntryId == a.id).toList();
    final linkedFiles = files.where((f) => f.appEntryId == a.id).toList();
    if (deleteLinked) {
      for (final c in linkedCreds) {
        await deleteCredential(c, reload: false);
      }
      for (final f in linkedFiles) {
        await deleteFile(f, reload: false);
      }
    } else {
      for (final c in linkedCreds) {
        c.appEntryId = null;
        await saveCredential(c, reload: false);
      }
      await _db.update('vault_files', {'app_entry_id': null}, where: 'app_entry_id = ?', whereArgs: [a.id]);
    }
    if (a.imagePath != null) {
      try {
        await File(a.imagePath!).delete();
      } catch (_) {}
    }
    await _db.delete('app_entries', where: 'id = ?', whereArgs: [a.id]);
    await onRecordDeleted?.call('app_entry', a.id);
    await loadAll();
  }

  /// Picks an image, resizes it, and copies it into private storage.
  Future<String?> pickAppImage(ImageSource source) async {
    final x = await ImagePicker().pickImage(source: source, maxWidth: 768, maxHeight: 768, imageQuality: 88);
    if (x == null) return null;
    final dir = Directory(p.join(_docsDir, 'app_images'))..createSync(recursive: true);
    final dest = p.join(dir.path, '${newId()}${p.extension(x.path).isEmpty ? '.jpg' : p.extension(x.path)}');
    await File(x.path).copy(dest);
    return dest;
  }

  // ───────────── Credentials ─────────────

  Future<void> saveCredential(Credential c, {bool reload = true}) async {
    c.updatedAt = nowMs();
    await _db.insert(
      'credentials',
      {
        'id': c.id,
        'app_entry_id': c.appEntryId,
        'is_favorite': c.isFavorite ? 1 : 0,
        'created_at': c.createdAt,
        'updated_at': c.updatedAt,
        'payload': await VaultCrypto.sealText(_dek!, c.encode()),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    if (reload) await loadAll();
  }

  Future<void> duplicateCredential(Credential c) async {
    final copy = Credential.fromJson({...c.toJson(), 'id': newId(), 'label': '${c.label} (copy)'});
    copy.createdAt = nowMs();
    await saveCredential(copy);
  }

  Future<void> deleteCredential(Credential c, {bool reload = true}) async {
    await _db.delete('credentials', where: 'id = ?', whereArgs: [c.id]);
    await onRecordDeleted?.call('credential', c.id);
    if (reload) await loadAll();
  }

  Set<String> get reusedIds {
    final byPw = <String, List<String>>{};
    for (final c in creds.where((c) => c.password.isNotEmpty)) {
      byPw.putIfAbsent(c.password, () => []).add(c.id);
    }
    return {for (final l in byPw.values.where((l) => l.length > 1)) ...l};
  }

  // ───────────── Clipboard ─────────────

  Future<void> copySecret(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    HapticFeedback.lightImpact();
    _clipTimer?.cancel();
    if (clipSec > 0) {
      _clipTimer = Timer(Duration(seconds: clipSec), () async {
        final cur = await Clipboard.getData(Clipboard.kTextPlain);
        if (cur?.text == value) await Clipboard.setData(const ClipboardData(text: ''));
      });
    }
  }

  // ───────────── Files ─────────────

  Future<int> importFiles(List<PlatformFile> picked, {String? linkTo}) async {
    final dir = Directory(p.join(_docsDir, 'vault_files'))..createSync(recursive: true);
    var n = 0;
    for (final pf in picked) {
      if (pf.path == null) continue;
      final ext = p.extension(pf.name).replaceFirst('.', '');
      final id = newId();
      final dest = p.join(dir.path, '$id${ext.isEmpty ? '' : '.$ext'}'); // sanitized: name never used as a path
      await File(pf.path!).copy(dest);
      await saveFileRecord(VaultFile(
        id: id,
        displayName: p.basename(pf.name),
        storedPath: dest,
        size: await File(dest).length(),
        extension: ext,
        appEntryId: linkTo,
      ));
      n++;
    }
    return n;
  }

  Future<void> saveFileRecord(VaultFile f) async {
    f.updatedAt = nowMs();
    await _db.insert('vault_files', f.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    await loadAll();
  }

  Future<void> deleteFile(VaultFile f, {bool reload = true}) async {
    try {
      await File(f.storedPath).delete();
    } catch (_) {}
    await _db.delete('vault_files', where: 'id = ?', whereArgs: [f.id]);
    await onRecordDeleted?.call('vault_file', f.id);
    if (reload) await loadAll();
  }

  /// Checks magic bytes: APK/XAPK/APKS are ZIP containers ("PK\x03\x04").
  Future<bool> looksLikeZip(VaultFile f) async {
    try {
      final raf = await File(f.storedPath).open();
      final b = await raf.read(4);
      await raf.close();
      return b.length == 4 && b[0] == 0x50 && b[1] == 0x4B && b[2] == 3 && b[3] == 4;
    } catch (_) {
      return false;
    }
  }

  Future<int> localStorageBytes() async {
    var t = 0;
    for (final f in files) {
      t += f.size;
    }
    return t;
  }

  // ───────────── Encrypted backup / restore ─────────────

  Future<String> sealText(String s) => VaultCrypto.sealText(_dek!, s);
  Future<String> openText(String s) => VaultCrypto.openText(_dek!, s);

  Map<String, dynamic> snapshot() => {
        'apps': apps.map((a) => a.toPortable()).toList(),
        'credentials': creds.map((c) => c.toJson()).toList(),
        'files': files.map((f) => f.toPortable()).toList(), // metadata only
      };

  Future<String?> exportBackup() async {
    final inner = await VaultCrypto.sealText(_dek!, jsonEncode(snapshot()));
    final outer = jsonEncode({
      'format': 'appvault-backup',
      'v': 1,
      'salt': await _ss.read(key: 'salt'),
      'wrapped_dek': await _ss.read(key: 'wrapped_dek'),
      'data': inner,
    });
    final stamp = DateTime.now().toIso8601String().substring(0, 10);
    return FilePicker.platform.saveFile(
      dialogTitle: 'Save encrypted backup',
      fileName: 'appvault-$stamp.avbackup',
      bytes: Uint8List.fromList(utf8.encode(outer)),
    );
  }

  /// Decrypts + verifies a backup (AES-GCM MAC = integrity check). Throws [BackupException].
  Future<({Map<String, dynamic> data, String salt, String wrapped})> _readBackup(
      Uint8List bytes, String password) async {
    try {
      final o = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      if (o['format'] != 'appvault-backup') throw BackupException('Not an AppVault backup.');
      final kek = await VaultCrypto.deriveKek(password, base64Decode(o['salt'] as String));
      final dek = SecretKey(await VaultCrypto.open(kek, o['wrapped_dek'] as String));
      final data = jsonDecode(await VaultCrypto.openText(dek, o['data'] as String)) as Map<String, dynamic>;
      return (data: data, salt: o['salt'] as String, wrapped: o['wrapped_dek'] as String);
    } on BackupException {
      rethrow;
    } catch (_) {
      throw BackupException('Wrong password, or the backup file is damaged.');
    }
  }

  /// First-launch restore: adopt the backup's keys so the same master password works.
  Future<void> restoreAsNewVault(Uint8List bytes, String password) async {
    final r = await _readBackup(bytes, password);
    final salt = base64Decode(r.salt);
    final kek = await VaultCrypto.deriveKek(password, salt);
    _dek = SecretKey(await VaultCrypto.open(kek, r.wrapped));
    await _applyRecords(r.data);
    await _ss.write(key: 'salt', value: r.salt);
    await _ss.write(key: 'wrapped_dek', value: r.wrapped);
    await _enter();
  }

  /// Restore into an existing vault: merge only, newer record wins, single transaction.
  Future<int> mergeBackup(Uint8List bytes, String password) async {
    final r = await _readBackup(bytes, password);
    final n = await _applyRecords(r.data);
    await loadAll();
    return n;
  }

  Future<int> _applyRecords(Map<String, dynamic> data) async {
    final sealed = <String, String>{};
    for (final c in (data['credentials'] as List? ?? [])) {
      final cred = Credential.fromJson(Map<String, dynamic>.from(c as Map));
      sealed[cred.id] = await VaultCrypto.sealText(_dek!, cred.encode());
    }
    var changed = 0;
    await _db.transaction((txn) async {
      for (final m in (data['apps'] as List? ?? [])) {
        final a = AppEntry.fromMap(Map<String, Object?>.from(m as Map));
        final ex = await txn.query('app_entries', columns: ['updated_at'], where: 'id = ?', whereArgs: [a.id]);
        if (ex.isEmpty || (ex.first['updated_at'] as int) < a.updatedAt) {
          await txn.insert('app_entries', a.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
          changed++;
        }
      }
      for (final c in (data['credentials'] as List? ?? [])) {
        final cred = Credential.fromJson(Map<String, dynamic>.from(c as Map));
        final ex = await txn.query('credentials', columns: ['updated_at'], where: 'id = ?', whereArgs: [cred.id]);
        if (ex.isEmpty || (ex.first['updated_at'] as int) < cred.updatedAt) {
          await txn.insert(
              'credentials',
              {
                'id': cred.id,
                'app_entry_id': cred.appEntryId,
                'is_favorite': cred.isFavorite ? 1 : 0,
                'created_at': cred.createdAt,
                'updated_at': cred.updatedAt,
                'payload': sealed[cred.id]!,
              },
              conflictAlgorithm: ConflictAlgorithm.replace);
          changed++;
        }
      }
    });
    return changed;
  }

  // ───────────── Sync hooks (used by SyncService) ─────────────

  List<({String kind, String id, int updatedAt, String json})> syncItems() => [
        for (final a in apps) (kind: 'app_entry', id: a.id, updatedAt: a.updatedAt, json: jsonEncode(a.toPortable())),
        for (final c in creds) (kind: 'credential', id: c.id, updatedAt: c.updatedAt, json: c.encode()),
        for (final f in files) (kind: 'vault_file', id: f.id, updatedAt: f.updatedAt, json: jsonEncode(f.toPortable())),
      ];

  Future<bool> applyRemote(String kind, String id, String json) async {
    final j = Map<String, dynamic>.from(jsonDecode(json) as Map);
    switch (kind) {
      case 'app_entry':
        final a = AppEntry.fromMap(Map<String, Object?>.from(j));
        final local = apps.where((x) => x.id == id).firstOrNull;
        if (local != null && local.updatedAt >= a.updatedAt) return false;
        a.imagePath ??= local?.imagePath;
        await _db.insert('app_entries', a.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      case 'credential':
        final c = Credential.fromJson(j);
        final local = creds.where((x) => x.id == id).firstOrNull;
        if (local != null && local.updatedAt >= c.updatedAt) return false;
        await _db.insert(
            'credentials',
            {
              'id': c.id,
              'app_entry_id': c.appEntryId,
              'is_favorite': c.isFavorite ? 1 : 0,
              'created_at': c.createdAt,
              'updated_at': c.updatedAt,
              'payload': await VaultCrypto.sealText(_dek!, c.encode()),
            },
            conflictAlgorithm: ConflictAlgorithm.replace);
      default:
        return false; // file contents are not synced; metadata-only records are ignored on pull
    }
    return true;
  }

  Future<void> applyRemoteDelete(String kind, String id) async {
    final table = {'app_entry': 'app_entries', 'credential': 'credentials'}[kind];
    if (table != null) await _db.delete(table, where: 'id = ?', whereArgs: [id]);
  }
}
