import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';

import '../../core/motion.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../ui/common.dart';

Future<void> importFilesFlow(BuildContext context, {String? linkTo}) async {
  final v = context.read<Vault>();
  final res = await FilePicker.platform.pickFiles(allowMultiple: true, withData: false);
  if (res == null || res.files.isEmpty || !context.mounted) return;
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => const AlertDialog(
      content: Row(children: [CircularProgressIndicator(), SizedBox(width: 20), Expanded(child: Text('Copying into your vault…'))]),
    ),
  );
  try {
    final n = await v.importFiles(res.files, linkTo: linkTo);
    if (context.mounted) {
      Navigator.pop(context);
      toast(context, 'Imported $n file${n == 1 ? '' : 's'}');
    }
  } catch (_) {
    if (context.mounted) {
      Navigator.pop(context);
      toast(context, 'Import failed. Check free storage and try again.');
    }
  }
}

IconData _iconFor(VaultFile f) => switch (f.kind) {
      'APK' => Icons.android_rounded,
      'Docs' => Icons.description_rounded,
      'Images' => Icons.image_rounded,
      'Video' => Icons.movie_rounded,
      'Archives' => Icons.folder_zip_rounded,
      _ => Icons.insert_drive_file_rounded,
    };

class FileTile extends StatelessWidget {
  final VaultFile file;
  const FileTile({super.key, required this.file});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isImg = file.kind == 'Images' && File(file.storedPath).existsSync();
    return Card(
      child: Pressable(
        onTap: () => showSheet(context, (_) => FileSheet(fileId: file.id)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 44,
                height: 44,
                child: isImg
                    ? Image.file(File(file.storedPath), fit: BoxFit.cover, cacheWidth: 132)
                    : ColoredBox(color: cs.primary.withOpacity(0.12), child: Icon(_iconFor(file), color: cs.primary)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(file.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium),
                Text('${file.kind} · ${formatBytes(file.size)} · ${formatDate(file.createdAt)}', style: TextStyle(fontSize: 12, color: cs.onSurface.withOpacity(0.6))),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class FilesPage extends StatefulWidget {
  const FilesPage({super.key});
  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  String _q = '';
  String? _kind;

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final list = v.files.where((f) => (_kind == null || f.kind == _kind) && (_q.isEmpty || f.displayName.toLowerCase().contains(_q.toLowerCase()))).toList();
    final total = v.files.fold<int>(0, (a, f) => a + f.size);
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => importFilesFlow(context),
        icon: const Icon(Icons.upload_file_rounded),
        label: const Text('Import'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Row(children: [
            Expanded(child: Text('Files', style: Theme.of(context).textTheme.headlineMedium)),
            Text(formatBytes(total), style: TextStyle(color: Theme.of(context).hintColor)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: SearchField(hint: 'Search files', onChanged: (s) => setState(() => _q = s)),
        ),
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
            for (final k in kFileKinds) ...[
              FilterChip(label: Text(k), selected: _kind == k, onSelected: (s) => setState(() => _kind = s ? k : null)),
              const SizedBox(width: 8),
            ],
          ]),
        ),
        Expanded(
          child: v.files.isEmpty
              ? EmptyState(
                  icon: Icons.folder_open_rounded,
                  title: 'No files yet',
                  subtitle: 'Import APKs, documents and images. They are copied into app-private storage.',
                  actionLabel: 'Import files',
                  onAction: () => importFilesFlow(context),
                )
              : list.isEmpty
                  ? const EmptyState(icon: Icons.search_off_rounded, title: 'No matches', subtitle: 'Try a different search or filter.')
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => StaggerIn(index: i, child: FileTile(file: list[i])),
                    ),
        ),
      ]),
    );
  }
}

class FileSheet extends StatefulWidget {
  final String fileId;
  const FileSheet({super.key, required this.fileId});
  @override
  State<FileSheet> createState() => _FileSheetState();
}

class _FileSheetState extends State<FileSheet> {
  bool? _zip;

  @override
  void initState() {
    super.initState();
    final v = context.read<Vault>();
    final f = v.files.where((x) => x.id == widget.fileId).firstOrNull;
    if (f != null && f.isApk) v.looksLikeZip(f).then((ok) => mounted ? setState(() => _zip = ok) : null);
  }

  Future<void> _rename(Vault v, VaultFile f) async {
    final ctl = TextEditingController(text: f.displayName);
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Rename'),
        content: TextField(controller: ctl, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      f.displayName = name;
      await v.saveFileRecord(f);
    }
  }

  Future<void> _install(VaultFile f) async {
    final ok = await confirm(
      context,
      'Install this APK?',
      'APKs from unknown sources can be unsafe. AppVault cannot verify that this file is safe. '
          'Android will show its own installer and ask for your permission.',
      action: 'Continue',
    );
    if (ok) await OpenFilex.open(f.storedPath, type: 'application/vnd.android.package-archive');
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final f = v.files.where((x) => x.id == widget.fileId).firstOrNull;
    if (f == null) return const SizedBox(height: 120);
    final cs = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(f.displayName, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text('${f.kind} · ${formatBytes(f.size)} · imported ${formatDate(f.createdAt)}', style: TextStyle(color: cs.onSurface.withOpacity(0.6))),
        if (f.isApk) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.orange.withOpacity(0.12), borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.orange),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'APKs from unknown sources can be unsafe. ${_zip == null ? '' : _zip! ? 'File structure looks like a valid package, which does not prove it is safe.' : 'This file does not look like a valid APK container.'}',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 16),
        DropdownButtonFormField<String?>(
          value: v.apps.any((a) => a.id == f.appEntryId) ? f.appEntryId : null,
          decoration: const InputDecoration(hintText: 'Linked app'),
          hint: const Text('Link to an app or game'),
          items: [
            const DropdownMenuItem(value: null, child: Text('Not linked')),
            for (final a in v.apps) DropdownMenuItem(value: a.id, child: Text(a.name)),
          ],
          onChanged: (id) {
            f.appEntryId = id;
            v.saveFileRecord(f);
          },
        ),
        const SizedBox(height: 16),
        Row(children: [
          if (f.isApk && f.extension.toLowerCase() == 'apk')
            Expanded(child: FilledButton.icon(onPressed: () => _install(f), icon: const Icon(Icons.system_update_rounded, size: 18), label: const Text('Install')))
          else
            Expanded(child: FilledButton.icon(onPressed: () => OpenFilex.open(f.storedPath), icon: const Icon(Icons.open_in_new_rounded, size: 18), label: const Text('Open'))),
          const SizedBox(width: 8),
          IconButton.outlined(tooltip: 'Rename', onPressed: () => _rename(v, f), icon: const Icon(Icons.drive_file_rename_outline_rounded)),
          const SizedBox(width: 8),
          IconButton.outlined(
            tooltip: 'Delete',
            onPressed: () async {
              if (await confirm(context, 'Delete file?', 'This removes “${f.displayName}” from your vault storage.')) {
                await v.deleteFile(f);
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
