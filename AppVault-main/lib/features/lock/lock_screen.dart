import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/motion.dart';
import '../../data/vault.dart';
import '../../ui/common.dart';

class _LockHero extends StatelessWidget {
  final IconData icon;
  const _LockHero(this.icon);
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.7, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Curves.elasticOut,
      builder: (_, s, c) => Transform.scale(scale: s, child: c),
      child: Container(
        width: 88,
        height: 88,
        decoration: BoxDecoration(
          color: cs.primary.withOpacity(0.12),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: cs.primary.withOpacity(0.25)),
        ),
        child: Icon(icon, size: 40, color: cs.primary),
      ),
    );
  }
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _pw = TextEditingController();
  bool _busy = false, _show = false;
  int _shake = 0;
  String? _err;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final v = context.read<Vault>();
      if (v.biometric) v.unlockWithBiometrics();
    });
  }

  @override
  void dispose() {
    _pw.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    if (_pw.text.isEmpty) return;
    final v = context.read<Vault>();
    setState(() {
      _busy = true;
      _err = null;
    });
    await Future.delayed(const Duration(milliseconds: 60)); // let the spinner paint before key derivation
    final ok = await v.unlock(_pw.text);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _shake++;
        _err = 'Incorrect master password';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const _LockHero(Icons.lock_rounded),
                const SizedBox(height: 28),
                Text('AppVault', style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 6),
                Text('Enter your master password', style: TextStyle(color: Theme.of(context).hintColor)),
                const SizedBox(height: 28),
                Shake(
                  trigger: _shake,
                  child: TextField(
                    controller: _pw,
                    obscureText: !_show,
                    autofocus: !v.biometric,
                    onSubmitted: (_) => _unlock(),
                    decoration: InputDecoration(
                      hintText: 'Master password',
                      errorText: _err,
                      prefixIcon: const Icon(Icons.key_rounded),
                      suffixIcon: IconButton(
                        tooltip: _show ? 'Hide password' : 'Show password',
                        icon: Icon(_show ? Icons.visibility_off_rounded : Icons.visibility_rounded),
                        onPressed: () => setState(() => _show = !_show),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _busy ? null : _unlock,
                    child: AnimatedSwitcher(
                      duration: Motion.fast,
                      child: _busy
                          ? const SizedBox(key: ValueKey('b'), width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
                          : const Text('Unlock', key: ValueKey('t')),
                    ),
                  ),
                ),
                if (v.biometric) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => v.unlockWithBiometrics(),
                      icon: const Icon(Icons.fingerprint_rounded),
                      label: const Text('Use biometrics'),
                    ),
                  ),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});
  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _pw = TextEditingController(), _pw2 = TextEditingController();
  bool _ack = false, _busy = false, _show = false;

  @override
  void dispose() {
    _pw.dispose();
    _pw2.dispose();
    super.dispose();
  }

  bool get _valid => _pw.text.length >= 10 && _pw.text == _pw2.text && _ack;

  Future<void> _create() async {
    setState(() => _busy = true);
    await Future.delayed(const Duration(milliseconds: 60));
    if (mounted) await context.read<Vault>().setup(_pw.text);
  }

  Future<void> _restore() async {
    final vault = context.read<Vault>();
    final res = await FilePicker.platform.pickFiles(withData: true);
    final bytes = res?.files.single.bytes;
    if (bytes == null || !mounted) return;
    final ctl = TextEditingController();
    final pw = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Backup password'),
        content: TextField(controller: ctl, obscureText: true, decoration: const InputDecoration(hintText: 'Master password of that vault')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, ctl.text), child: const Text('Restore')),
        ],
      ),
    );
    if (pw == null || pw.isEmpty) return;
    setState(() => _busy = true);
    try {
      await Future.delayed(const Duration(milliseconds: 60));
      await vault.restoreAsNewVault(bytes, pw);
    } on BackupException catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        toast(context, e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Center(child: _LockHero(Icons.shield_moon_rounded)),
                const SizedBox(height: 28),
                Text('Create your vault', style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 8),
                Text('Your master password encrypts everything on this device. It is never uploaded.',
                    style: TextStyle(color: Theme.of(context).hintColor)),
                const SizedBox(height: 24),
                TextField(
                  controller: _pw,
                  obscureText: !_show,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Master password (10+ characters)',
                    suffixIcon: IconButton(
                      tooltip: 'Toggle visibility',
                      icon: Icon(_show ? Icons.visibility_off_rounded : Icons.visibility_rounded),
                      onPressed: () => setState(() => _show = !_show),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                StrengthBar(_pw.text),
                const SizedBox(height: 14),
                TextField(
                  controller: _pw2,
                  obscureText: !_show,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(hintText: 'Confirm master password'),
                ),
                const SizedBox(height: 14),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _ack,
                  onChanged: (v) => setState(() => _ack = v ?? false),
                  title: const Text(
                    'I understand that if I lose this password, my data cannot be recovered by anyone.',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: (_valid && !_busy) ? _create : null,
                    child: _busy
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
                        : const Text('Create vault'),
                  ),
                ),
                Center(child: TextButton(onPressed: _busy ? null : _restore, child: const Text('Restore from encrypted backup'))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
