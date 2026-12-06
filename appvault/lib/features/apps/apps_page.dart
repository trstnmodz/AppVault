import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/motion.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../ui/common.dart';
import 'app_detail_page.dart';
import 'app_editor.dart';

enum _Sort { name, added, updated }

class AppsPage extends StatefulWidget {
  const AppsPage({super.key});
  @override
  State<AppsPage> createState() => _AppsPageState();
}

class _AppsPageState extends State<AppsPage> {
  String _q = '';
  String? _cat;
  bool _favs = false;
  _Sort _sort = _Sort.name;

  List<AppEntry> _filtered(Vault v) {
    var l = v.apps.where((a) {
      if (_favs && !a.isFavorite) return false;
      if (_cat != null && a.category != _cat) return false;
      if (_q.isNotEmpty && !a.name.toLowerCase().contains(_q.toLowerCase())) return false;
      return true;
    }).toList();
    switch (_sort) {
      case _Sort.name:
        l.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      case _Sort.added:
        l.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case _Sort.updated:
        l.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }
    return l;
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final cs = Theme.of(context).colorScheme;
    final list = _filtered(v);
    final cats = v.apps.map((a) => a.category).toSet().toList()..sort();
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showAppEditor(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add app'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Row(children: [
            Expanded(child: Text('Apps & Games', style: Theme.of(context).textTheme.headlineMedium)),
            IconButton(
              tooltip: v.gridLayout ? 'Switch to list' : 'Switch to grid',
              onPressed: () => v.setGrid(!v.gridLayout),
              icon: AnimatedSwitcher(
                duration: Motion.fast,
                child: Icon(v.gridLayout ? Icons.view_list_rounded : Icons.grid_view_rounded, key: ValueKey(v.gridLayout)),
              ),
            ),
            PopupMenuButton<_Sort>(
              tooltip: 'Sort',
              icon: const Icon(Icons.sort_rounded),
              onSelected: (s) => setState(() => _sort = s),
              itemBuilder: (_) => const [
                PopupMenuItem(value: _Sort.name, child: Text('Alphabetical')),
                PopupMenuItem(value: _Sort.added, child: Text('Recently added')),
                PopupMenuItem(value: _Sort.updated, child: Text('Recently updated')),
              ],
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: SearchField(hint: 'Search apps & games', onChanged: (s) => setState(() => _q = s)),
        ),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: [
              FilterChip(
                  label: const Text('★ Favorites'),
                  selected: _favs,
                  onSelected: (s) => setState(() => _favs = s)),
              for (final c in cats) ...[
                const SizedBox(width: 8),
                FilterChip(
                    label: Text(c), selected: _cat == c, onSelected: (s) => setState(() => _cat = s ? c : null)),
              ],
            ],
          ),
        ),
        Expanded(
          child: v.apps.isEmpty
              ? EmptyState(
                  icon: Icons.apps_rounded,
                  title: 'No apps yet',
                  subtitle: 'Add an app or game with its icon, then attach logins and files to it.',
                  actionLabel: 'Add your first app',
                  onAction: () => showAppEditor(context),
                )
              : list.isEmpty
                  ? const EmptyState(icon: Icons.search_off_rounded, title: 'No matches', subtitle: 'Try a different search or filter.')
                  : AnimatedSwitcher(
                      duration: Motion.base,
                      child: v.gridLayout
                          ? GridView.builder(
                              key: const ValueKey('grid'),
                              padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: 180, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.92),
                              itemCount: list.length,
                              itemBuilder: (_, i) => StaggerIn(index: i, child: _AppCard(app: list[i], v: v)),
                            )
                          : ListView.separated(
                              key: const ValueKey('list'),
                              padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                              itemCount: list.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 8),
                              itemBuilder: (_, i) => StaggerIn(index: i, child: _AppRow(app: list[i], v: v)),
                            ),
                    ),
        ),
      ]),
    );
  }
}

OpenContainer<void> _open(BuildContext context, AppEntry a, double radius, Widget Function(VoidCallback open) closed) {
  final cs = Theme.of(context).colorScheme;
  return OpenContainer<void>(
    transitionDuration: Motion.slow,
    transitionType: ContainerTransitionType.fade,
    closedElevation: 0,
    openElevation: 0,
    closedColor: cs.surfaceContainerLow,
    openColor: cs.surface,
    middleColor: cs.surface,
    closedShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius), side: BorderSide(color: cs.outlineVariant)),
    closedBuilder: (_, open) => closed(open),
    openBuilder: (_, __) => AppDetailPage(appId: a.id),
  );
}

class _AppCard extends StatelessWidget {
  final AppEntry app;
  final Vault v;
  const _AppCard({required this.app, required this.v});
  @override
  Widget build(BuildContext context) {
    final n = v.creds.where((c) => c.appEntryId == app.id).length;
    return _open(
      context,
      app,
      22,
      (open) => Pressable(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              AppIconTile(name: app.name, imagePath: app.imagePath, size: 56),
              const Spacer(),
              if (app.isFavorite) Icon(Icons.star_rounded, size: 20, color: Theme.of(context).colorScheme.primary),
            ]),
            const Spacer(),
            Text(app.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 2),
            Text('${app.category} · $n ${n == 1 ? 'login' : 'logins'}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
          ]),
        ),
      ),
    );
  }
}

class _AppRow extends StatelessWidget {
  final AppEntry app;
  final Vault v;
  const _AppRow({required this.app, required this.v});
  @override
  Widget build(BuildContext context) {
    final n = v.creds.where((c) => c.appEntryId == app.id).length;
    return _open(
      context,
      app,
      18,
      (open) => Pressable(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            AppIconTile(name: app.name, imagePath: app.imagePath, size: 48),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(app.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium),
                Text('${app.category} · $n ${n == 1 ? 'login' : 'logins'}',
                    style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
              ]),
            ),
            if (app.isFavorite) Icon(Icons.star_rounded, color: Theme.of(context).colorScheme.primary),
          ]),
        ),
      ),
    );
  }
}
