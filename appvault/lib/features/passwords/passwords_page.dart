import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/motion.dart';
import '../../data/vault.dart';
import '../../ui/common.dart';
import 'credential_editor.dart';
import 'credential_sheet.dart';

class PasswordsPage extends StatefulWidget {
  const PasswordsPage({super.key});
  @override
  State<PasswordsPage> createState() => _PasswordsPageState();
}

class _PasswordsPageState extends State<PasswordsPage> {
  String _q = '';
  bool _favs = false, _reused = false;

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final reused = v.reusedIds;
    final q = _q.toLowerCase();
    final list = v.creds.where((c) {
      if (_favs && !c.isFavorite) return false;
      if (_reused && !reused.contains(c.id)) return false;
      if (q.isEmpty) return true;
      final app = v.apps.where((a) => a.id == c.appEntryId).firstOrNull;
      return [c.label, c.username, c.email, app?.name ?? '', ...c.tags].any((s) => s.toLowerCase().contains(q));
    }).toList();
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showCredentialEditor(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add login'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Align(alignment: Alignment.centerLeft, child: Text('Passwords', style: Theme.of(context).textTheme.headlineMedium)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: SearchField(hint: 'Search name, email, tag', onChanged: (s) => setState(() => _q = s)),
        ),
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
            FilterChip(label: const Text('★ Favorites'), selected: _favs, onSelected: (s) => setState(() => _favs = s)),
            const SizedBox(width: 8),
            FilterChip(label: Text('Reused (${reused.length})'), selected: _reused, onSelected: (s) => setState(() => _reused = s)),
          ]),
        ),
        Expanded(
          child: v.creds.isEmpty
              ? EmptyState(
                  icon: Icons.key_rounded,
                  title: 'No logins yet',
                  subtitle: 'Passwords are encrypted before they touch storage.',
                  actionLabel: 'Add a login',
                  onAction: () => showCredentialEditor(context),
                )
              : list.isEmpty
                  ? const EmptyState(icon: Icons.search_off_rounded, title: 'No matches', subtitle: 'Try a different search or filter.')
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => StaggerIn(index: i, child: CredentialTile(cred: list[i])),
                    ),
        ),
      ]),
    );
  }
}
