import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/motion.dart';
import '../../data/sync.dart';
import '../../data/vault.dart';
import '../../ui/common.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  Future<String?> _askPassword(BuildContext context, String title) async {
    final ctl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: TextField(controller: ctl, obscureText: true, autofocus: true, decoration: const InputDecoration(hintText: 'Master password')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, ctl.text), child: const Text('OK')),
        ],
      ),
    );
  }

  Future<void> _export(BuildContext context, Vault v) async {
    try {
      final path = await v.exportBackup();
      if (context.mounted && path != null) toast(context, 'Encrypted backup saved');
    } catch (_) {
      if (context.mounted) toast(context, 'Backup failed. Check free storage.');
    }
  }

  Future<void> _restore(BuildContext context, Vault v) async {
    final ok = await confirm(
      context,
      'Restore from backup?',
      'Records from the backup are merged into your vault. Existing records are only replaced when the backup copy is newer. Nothing is deleted. Files are not part of backups.',
      action: 'Choose file',
    );
    if (!ok) return;
    final res = await FilePicker.platform.pickFiles(withData: true);
    final bytes = res?.files.single.bytes;
    if (bytes == null || !context.mounted) return;
    final pw = await _askPassword(context, 'Backup master password');
    if (pw == null || pw.isEmpty) return;
    try {
      final n = await v.mergeBackup(bytes, pw);
      if (context.mounted) toast(context, 'Restored $n record${n == 1 ? '' : 's'}');
    } on BackupException catch (e) {
      if (context.mounted) toast(context, e.message);
    }
  }

  Future<void> _changePw(BuildContext context, Vault v) async {
    final o = TextEditingController(), n = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Change master password'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: o, obscureText: true, decoration: const InputDecoration(hintText: 'Current password')),
          const SizedBox(height: 10),
          TextField(controller: n, obscureText: true, decoration: const InputDecoration(hintText: 'New password (10+ chars)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Change')),
        ],
      ),
    );
    if (go != true || !context.mounted) return;
    if (n.text.length < 10) {
      toast(context, 'New password must be at least 10 characters');
      return;
    }
    final ok = await v.changeMasterPassword(o.text, n.text);
    if (context.mounted) toast(context, ok ? 'Master password changed' : 'Current password is incorrect');
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final sync = context.read<SyncService>();
    var i = 0;
    Widget group(String title, List<Widget> kids) => StaggerIn(
          index: i++,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SectionLabel(title),
            Card(child: Column(children: [
              for (var k = 0; k < kids.length; k++) ...[if (k > 0) const Divider(indent: 56), kids[k]],
            ])),
          ]),
        );
    return ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 32), children: [
      Text('Settings', style: Theme.of(context).textTheme.headlineMedium),
      group('Security', [
        SwitchListTile(
          secondary: const Icon(Icons.fingerprint_rounded),
          title: const Text('Biometric unlock'),
          subtitle: const Text('Convenience unlock; master password still required after restart'),
          value: v.biometric,
          onChanged: (on) async {
            final ok = await v.setBiometric(on);
            if (!ok && context.mounted) toast(context, 'Biometrics unavailable or cancelled');
          },
        ),
        ListTile(
          leading: const Icon(Icons.timer_outlined),
          title: const Text('Auto-lock'),
          trailing: DropdownButton<int>(
            value: v.autoLockSec,
            underline: const SizedBox.shrink(),
            items: const [
              DropdownMenuItem(value: 0, child: Text('On leaving app')),
              DropdownMenuItem(value: 30, child: Text('30 seconds')),
              DropdownMenuItem(value: 60, child: Text('1 minute')),
              DropdownMenuItem(value: 300, child: Text('5 minutes')),
              DropdownMenuItem(value: 900, child: Text('15 minutes')),
            ],
            onChanged: (s) => v.setAutoLock(s ?? 60),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.content_paste_off_rounded),
          title: const Text('Clear clipboard'),
          trailing: DropdownButton<int>(
            value: v.clipSec,
            underline: const SizedBox.shrink(),
            items: const [
              DropdownMenuItem(value: 0, child: Text('Never')),
              DropdownMenuItem(value: 15, child: Text('15 seconds')),
              DropdownMenuItem(value: 30, child: Text('30 seconds')),
              DropdownMenuItem(value: 60, child: Text('1 minute')),
            ],
            onChanged: (s) => v.setClipSec(s ?? 30),
          ),
        ),
        ListTile(leading: const Icon(Icons.password_rounded), title: const Text('Change master password'), onTap: () => _changePw(context, v)),
        ListTile(leading: const Icon(Icons.lock_rounded), title: const Text('Lock now'), onTap: v.lock),
      ]),
      group('Appearance', [
        Padding(
          padding: const EdgeInsets.all(14),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('System')),
                ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
              ],
              selected: {v.themeMode},
              onSelectionChanged: (s) => v.setTheme(s.first),
            ),
          ),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.grid_view_rounded),
          title: const Text('Grid layout for apps'),
          value: v.gridLayout,
          onChanged: v.setGrid,
        ),
      ]),
      group('Backup', [
        ListTile(
          leading: const Icon(Icons.download_rounded),
          title: const Text('Export encrypted backup'),
          subtitle: const Text('Apps, logins and file info. File contents and images are not included.'),
          onTap: () => _export(context, v),
        ),
        ListTile(leading: const Icon(Icons.restore_rounded), title: const Text('Restore from backup'), onTap: () => _restore(context, v)),
      ]),
      group('Cloud backup (optional)', [
        ListTile(
          leading: const Icon(Icons.cloud_outlined),
          title: Text(!sync.configured ? 'Not configured' : sync.user == null ? 'Off · sign in to enable' : 'On · ${sync.user!.email}'),
          subtitle: const Text('Only encrypted data is uploaded'),
          onTap: sync.configured ? () => showSheet(context, (_) => const _CloudSheet()) : null,
        ),
      ]),
      group('About', [
        ListTile(leading: const Icon(Icons.shield_outlined), title: const Text('Privacy & security'), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const _SecurityPage()))),
        ListTile(leading: const Icon(Icons.info_outline_rounded), title: const Text('AppVault 1.0.0'), subtitle: const Text('Open-source licenses'), onTap: () => showLicensePage(context: context, applicationName: 'AppVault', applicationVersion: '1.0.0')),
      ]),
    ]);
  }
}

class _CloudSheet extends StatefulWidget {
  const _CloudSheet();
  @override
  State<_CloudSheet> createState() => _CloudSheetState();
}

class _CloudSheetState extends State<_CloudSheet> {
  final _email = TextEditingController(), _pw = TextEditingController();
  bool _busy = false;

  Future<void> _run(Future<String> Function() f) async {
    setState(() => _busy = true);
    try {
      final msg = await f();
      if (mounted) toast(context, msg);
    } catch (e) {
      if (mounted) toast(context, 'Something went wrong. Check your connection and details.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = context.read<SyncService>();
    final signedIn = sync.user != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Cloud backup', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        const Text(
          'Uploads your apps and logins to your private Supabase project after encrypting them on this device with your vault key. '
          'The server never sees passwords or your master password. Files, APKs and images are never uploaded.',
          style: TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 16),
        if (!signedIn) ...[
          TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(hintText: 'Cloud account email')),
          const SizedBox(height: 10),
          TextField(controller: _pw, obscureText: true, decoration: const InputDecoration(hintText: 'Cloud account password (not your master password)')),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: FilledButton(onPressed: _busy ? null : () => _run(() async { await sync.signIn(_email.text.trim(), _pw.text); if (mounted) setState(() {}); return 'Signed in'; }), child: const Text('Sign in'))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _run(() async { await sync.signUp(_email.text.trim(), _pw.text); return 'Check your email to confirm, then sign in'; }), child: const Text('Create account'))),
          ]),
        ] else ...[
          FilledButton.icon(onPressed: _busy ? null : () => _run(() async => 'Uploaded ${await sync.push()} encrypted records'), icon: const Icon(Icons.cloud_upload_rounded), label: const Text('Back up now')),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: _busy ? null : () => _run(() async => 'Merged ${await sync.pull()} records from cloud'), icon: const Icon(Icons.cloud_download_rounded), label: const Text('Restore from cloud (merge)')),
          const SizedBox(height: 8),
          TextButton(onPressed: _busy ? null : () => _run(() async { await sync.signOut(); if (mounted) Navigator.pop(context); return 'Signed out'; }), child: const Text('Sign out')),
        ],
        if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
      ]),
    );
  }
}

class _SecurityPage extends StatelessWidget {
  const _SecurityPage();
  @override
  Widget build(BuildContext context) {
    Widget block(String t, String b) => Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(b, style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.75), height: 1.45)),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy & security')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        block('Stored on this device', 'App entries, encrypted logins, imported files and images live in app-private storage. Login records (username, email, password, notes, recovery info) are encrypted with AES-256-GCM before being written. App names, categories and file names are stored unencrypted in the local database.'),
        block('Your keys', 'A random data key encrypts your vault. It is wrapped with a key derived from your master password (Argon2id) and held in Android Keystore-backed storage. The master password is never stored or transmitted. If you lose it and have no backup, your data cannot be recovered by anyone, including the developer.'),
        block('Cloud backup (off by default)', 'If you opt in, apps and logins are encrypted on-device and uploaded as ciphertext to your Supabase project. Row Level Security limits each account to its own rows. Files, APKs and images never leave the device.'),
        block('Clipboard & screen', 'Copied secrets are cleared after your chosen delay while the app is running. Android may still keep clipboard history on some devices. Screenshots and the recent-apps preview are blocked.'),
        block('Backups', 'Encrypted backups include apps, logins and file metadata. They do not include file contents or images. Anyone with the backup file and your master password can read it, so store it carefully.'),
      ]),
    );
  }
}
