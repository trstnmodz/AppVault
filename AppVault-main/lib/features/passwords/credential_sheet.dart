import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/motion.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../ui/common.dart';
import 'credential_editor.dart';

class CredentialTile extends StatelessWidget {
  final Credential cred;
  final bool showApp;
  const CredentialTile({super.key, required this.cred, this.showApp = true});

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final app = v.apps.where((a) => a.id == cred.appEntryId).firstOrNull;
    final reused = v.reusedIds.contains(cred.id);
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Pressable(
        onTap: () => showSheet(context, (_) => CredentialSheet(credId: cred.id)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            AppIconTile(name: app?.name ?? cred.label, imagePath: app?.imagePath, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(cred.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium),
                Text(cred.identity, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: cs.onSurface.withOpacity(0.6))),
              ]),
            ),
            if (reused)
              Tooltip(message: 'Password reused', child: Icon(Icons.warning_amber_rounded, size: 20, color: Colors.orange.shade400)),
            if (cred.isFavorite) Icon(Icons.star_rounded, size: 20, color: cs.primary),
          ]),
        ),
      ),
    );
  }
}

class CredentialSheet extends StatefulWidget {
  final String credId;
  const CredentialSheet({super.key, required this.credId});
  @override
  State<CredentialSheet> createState() => _CredentialSheetState();
}

class _CredentialSheetState extends State<CredentialSheet> {
  bool _reveal = false;
  Timer? _hide;

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  void _toggle() {
    setState(() => _reveal = !_reveal);
    _hide?.cancel();
    if (_reveal) _hide = Timer(const Duration(seconds: 15), () => mounted ? setState(() => _reveal = false) : null);
  }

  Future<void> _copy(Vault v, String label, String value) async {
    await v.copySecret(value);
    if (mounted) toast(context, v.clipSec > 0 ? '$label copied · clears in ${v.clipSec}s' : '$label copied');
  }

  Widget _row(Vault v, String label, String value, {bool secret = false}) {
    if (value.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 12, color: cs.onSurface.withOpacity(0.55))),
            const SizedBox(height: 3),
            if (secret)
              AnimatedSwitcher(
                duration: Motion.base,
                transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(a), child: c)),
                child: Text(
                  _reveal ? value : '••••••••••••',
                  key: ValueKey(_reveal),
                  style: TextStyle(fontSize: 16, fontFamily: _reveal ? 'monospace' : null, letterSpacing: _reveal ? 0.4 : 2),
                ),
              )
            else
              SelectableText(value, style: const TextStyle(fontSize: 16)),
          ]),
        ),
        if (secret)
          IconButton(
            tooltip: _reveal ? 'Hide password' : 'Reveal password',
            onPressed: _toggle,
            icon: Icon(_reveal ? Icons.visibility_off_rounded : Icons.visibility_rounded),
          ),
        if (label != 'Notes' && label != 'Recovery')
          IconButton(tooltip: 'Copy $label', onPressed: () => _copy(v, label, value), icon: const Icon(Icons.copy_rounded, size: 20)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final c = v.creds.where((x) => x.id == widget.credId).firstOrNull;
    if (c == null) return const SizedBox(height: 120);
    final app = v.apps.where((a) => a.id == c.appEntryId).firstOrNull;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          AppIconTile(name: app?.name ?? c.label, imagePath: app?.imagePath, size: 52),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.label, style: Theme.of(context).textTheme.titleLarge),
              if (app != null) Text(app.name, style: TextStyle(color: Theme.of(context).hintColor)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        _row(v, 'Username', c.username),
        _row(v, 'Email', c.email),
        _row(v, 'Password', c.password, secret: true),
        _row(v, 'Phone', c.phone),
        _row(v, 'Website', c.website),
        _row(v, 'Recovery', c.recovery),
        _row(v, 'Notes', c.notes),
        if (c.tags.isNotEmpty) Wrap(spacing: 6, children: [for (final t in c.tags) Chip(label: Text(t), visualDensity: VisualDensity.compact)]),
        const SizedBox(height: 8),
        Text('Updated ${formatDate(c.updatedAt)}', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: () {
                Navigator.pop(context);
                showCredentialEditor(context, cred: c);
              },
              icon: const Icon(Icons.edit_rounded, size: 18),
              label: const Text('Edit'),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.outlined(
            tooltip: 'Duplicate',
            onPressed: () async {
              await v.duplicateCredential(c);
              if (context.mounted) {
                Navigator.pop(context);
                toast(context, 'Duplicated');
              }
            },
            icon: const Icon(Icons.copy_all_rounded),
          ),
          const SizedBox(width: 8),
          IconButton.outlined(
            tooltip: 'Delete',
            onPressed: () async {
              if (await confirm(context, 'Delete login?', 'This permanently removes “${c.label}”.')) {
                await v.deleteCredential(c);
                if (context.mounted) Navigator.pop(context);
              }
            },
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ]),
      ]),
    );
  }
}
