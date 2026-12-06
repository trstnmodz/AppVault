import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/motion.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../ui/common.dart';
import '../files/files_page.dart';
import '../passwords/credential_editor.dart';
import '../passwords/credential_sheet.dart';
import 'app_editor.dart';

class AppDetailPage extends StatelessWidget {
  final String appId;
  const AppDetailPage({super.key, required this.appId});

  Future<void> _delete(BuildContext context, Vault v, AppEntry a) async {
    final nC = v.creds.where((c) => c.appEntryId == a.id).length;
    final nF = v.files.where((f) => f.appEntryId == a.id).length;
    final choice = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Delete ${a.name}?'),
        content: Text(nC + nF == 0
            ? 'This app entry will be removed.'
            : 'It has $nC linked login${nC == 1 ? '' : 's'} and $nF file${nF == 1 ? '' : 's'}. What should happen to them?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          if (nC + nF > 0) TextButton(onPressed: () => Navigator.pop(c, 'unlink'), child: const Text('Keep & unlink')),
          FilledButton(onPressed: () => Navigator.pop(c, 'all'), child: Text(nC + nF > 0 ? 'Delete all' : 'Delete')),
        ],
      ),
    );
    if (choice == null) return;
    await v.deleteApp(a, deleteLinked: choice == 'all');
    if (context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final a = v.apps.where((x) => x.id == appId).firstOrNull;
    if (a == null) return const Scaffold();
    final cs = Theme.of(context).colorScheme;
    final creds = v.creds.where((c) => c.appEntryId == a.id).toList();
    final files = v.files.where((f) => f.appEntryId == a.id).toList();
    var i = 0;
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: a.isFavorite ? 'Unpin' : 'Pin',
            onPressed: () => v.toggleAppFavorite(a),
            icon: AnimatedSwitcher(
              duration: Motion.base,
              transitionBuilder: (c, an) => ScaleTransition(scale: an, child: c),
              child: Icon(a.isFavorite ? Icons.star_rounded : Icons.star_outline_rounded, key: ValueKey(a.isFavorite), color: a.isFavorite ? cs.primary : null),
            ),
          ),
          IconButton(tooltip: 'Edit', onPressed: () => showAppEditor(context, entry: a), icon: const Icon(Icons.edit_outlined)),
          IconButton(tooltip: 'Delete', onPressed: () => _delete(context, v, a), icon: const Icon(Icons.delete_outline_rounded)),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 40), children: [
        StaggerIn(
          index: i++,
          child: Row(children: [
            AppIconTile(name: a.name, imagePath: a.imagePath, size: 84),
            const SizedBox(width: 18),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(a.name, style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 6),
                Wrap(spacing: 8, children: [
                  Chip(label: Text(a.category), visualDensity: VisualDensity.compact),
                  if (a.developer != null) Chip(label: Text(a.developer!), visualDensity: VisualDensity.compact),
                ]),
              ]),
            ),
          ]),
        ),
        StaggerIn(
          index: i++,
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Added ${formatDate(a.createdAt)} · Updated ${formatDate(a.updatedAt)}',
                style: TextStyle(fontSize: 12, color: cs.onSurface.withOpacity(0.5))),
          ),
        ),
        StaggerIn(
          index: i++,
          child: SectionLabel('Accounts (${creds.length})',
              trailing: TextButton.icon(
                  onPressed: () => showCredentialEditor(context, appId: a.id, label: a.name),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add'))),
        ),
        if (creds.isEmpty)
          Text('No accounts linked yet.', style: TextStyle(color: cs.onSurface.withOpacity(0.55)))
        else
          for (final c in creds)
            StaggerIn(index: i++, child: Padding(padding: const EdgeInsets.only(bottom: 8), child: CredentialTile(cred: c, showApp: false))),
        StaggerIn(
          index: i++,
          child: SectionLabel('Files (${files.length})',
              trailing: TextButton.icon(
                  onPressed: () => importFilesFlow(context, linkTo: a.id),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Import'))),
        ),
        if (files.isEmpty)
          Text('No files or APKs linked.', style: TextStyle(color: cs.onSurface.withOpacity(0.55)))
        else
          for (final f in files) StaggerIn(index: i++, child: Padding(padding: const EdgeInsets.only(bottom: 8), child: FileTile(file: f))),
        if (a.website != null || a.packageName != null || (a.notes ?? '').isNotEmpty) ...[
          StaggerIn(index: i++, child: const SectionLabel('Details')),
          StaggerIn(
            index: i++,
            child: Card(
              child: Column(children: [
                if (a.website != null)
                  ListTile(
                    leading: const Icon(Icons.link_rounded),
                    title: Text(a.website!, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                    onTap: () async {
                      final u = Uri.tryParse(a.website!.startsWith('http') ? a.website! : 'https://${a.website}');
                      if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);
                    },
                  ),
                if (a.packageName != null)
                  ListTile(
                    leading: const Icon(Icons.inventory_2_outlined),
                    title: Text(a.packageName!),
                    trailing: IconButton(
                        tooltip: 'Copy package name',
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        onPressed: () async {
                          await v.copySecret(a.packageName!);
                          if (context.mounted) toast(context, 'Package name copied');
                        }),
                  ),
                if ((a.notes ?? '').isNotEmpty) ListTile(leading: const Icon(Icons.notes_rounded), title: Text(a.notes!)),
              ]),
            ),
          ),
        ],
      ]),
    );
  }
}
