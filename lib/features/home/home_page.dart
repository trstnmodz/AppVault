import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/motion.dart';
import '../../data/vault.dart';
import '../../ui/common.dart';
import '../apps/app_detail_page.dart';
import '../apps/app_editor.dart';
import '../files/files_page.dart';
import '../passwords/credential_editor.dart';
import '../passwords/credential_sheet.dart';

class HomePage extends StatelessWidget {
  final ValueChanged<int> onGo;
  const HomePage({super.key, required this.onGo});

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final cs = Theme.of(context).colorScheme;
    final pinned = v.apps.where((a) => a.isFavorite).toList();
    final recent = v.creds.take(4).toList();
    var i = 0;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        StaggerIn(
          index: i++,
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Your vault', style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 2),
                Text('Encrypted on this device', style: TextStyle(color: cs.onSurface.withOpacity(0.55))),
              ]),
            ),
            IconButton.filledTonal(
              tooltip: 'Lock vault',
              onPressed: v.lock,
              icon: const Icon(Icons.lock_rounded),
            ),
          ]),
        ),
        const SizedBox(height: 20),
        StaggerIn(
          index: i++,
          child: Row(children: [
            _Quick(Icons.add_to_photos_rounded, 'App', () => showAppEditor(context)),
            const SizedBox(width: 10),
            _Quick(Icons.person_add_alt_1_rounded, 'Login', () => showCredentialEditor(context)),
            const SizedBox(width: 10),
            _Quick(Icons.upload_file_rounded, 'File', () => importFilesFlow(context)),
          ]),
        ),
        const SizedBox(height: 14),
        StaggerIn(
          index: i++,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(children: [
                _Stat('${v.apps.length}', 'Apps', () => onGo(1)),
                _Stat('${v.creds.length}', 'Logins', () => onGo(2)),
                _Stat('${v.files.length}', 'Files', () => onGo(3)),
              ]),
            ),
          ),
        ),
        StaggerIn(index: i++, child: const SectionLabel('Pinned')),
        StaggerIn(
          index: i++,
          child: pinned.isEmpty
              ? Text('Star an app to pin it here.', style: TextStyle(color: cs.onSurface.withOpacity(0.55)))
              : SizedBox(
                  height: 96,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: pinned.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 14),
                    itemBuilder: (_, k) {
                      final a = pinned[k];
                      return Pressable(
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AppDetailPage(appId: a.id))),
                        child: SizedBox(
                          width: 68,
                          child: Column(children: [
                            AppIconTile(name: a.name, imagePath: a.imagePath, size: 60),
                            const SizedBox(height: 6),
                            Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                          ]),
                        ),
                      );
                    },
                  ),
                ),
        ),
        StaggerIn(index: i++, child: SectionLabel('Recent logins', trailing: TextButton(onPressed: () => onGo(2), child: const Text('See all')))),
        if (recent.isEmpty)
          StaggerIn(index: i++, child: Text('No logins yet.', style: TextStyle(color: cs.onSurface.withOpacity(0.55))))
        else
          for (final c in recent)
            StaggerIn(
              index: i++,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: CredentialTile(cred: c),
              ),
            ),
      ],
    );
  }
}

class _Quick extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Quick(this.icon, this.label, this.onTap);
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Pressable(
        onTap: onTap,
        child: Semantics(
          button: true,
          label: 'Add $label',
          child: Container(
            height: 76,
            decoration: BoxDecoration(
              color: cs.primary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: cs.primary),
              const SizedBox(height: 6),
              Text(label, style: TextStyle(color: cs.primary, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String n, label;
  final VoidCallback onTap;
  const _Stat(this.n, this.label, this.onTap);
  @override
  Widget build(BuildContext context) => Expanded(
        child: Pressable(
          onTap: onTap,
          child: Column(children: [
            Text(n, style: Theme.of(context).textTheme.titleLarge),
            Text(label, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
          ]),
        ),
      );
}
