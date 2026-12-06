import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/vault.dart';
import '../../ui/common.dart';

Future<void> showAppEditor(BuildContext context, {AppEntry? entry}) =>
    showSheet(context, (_) => _AppEditor(entry: entry));

class _AppEditor extends StatefulWidget {
  final AppEntry? entry;
  const _AppEditor({this.entry});
  @override
  State<_AppEditor> createState() => _AppEditorState();
}

class _AppEditorState extends State<_AppEditor> {
  late final _name = TextEditingController(text: widget.entry?.name);
  late final _dev = TextEditingController(text: widget.entry?.developer);
  late final _pkg = TextEditingController(text: widget.entry?.packageName);
  late final _web = TextEditingController(text: widget.entry?.website);
  late final _notes = TextEditingController(text: widget.entry?.notes);
  late String _cat = widget.entry?.category ?? 'Other';
  late String? _img = widget.entry?.imagePath;
  bool _fav = false;
  String? _nameErr;

  @override
  void initState() {
    super.initState();
    _fav = widget.entry?.isFavorite ?? false;
  }

  @override
  void dispose() {
    _name.dispose();
    _dev.dispose();
    _pkg.dispose();
    _web.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final v = context.read<Vault>();
    final choice = await showSheet<String>(
      context,
      (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_library_rounded), title: const Text('Choose from gallery'), onTap: () => Navigator.pop(c, 'g')),
          ListTile(leading: const Icon(Icons.photo_camera_rounded), title: const Text('Take a photo'), onTap: () => Navigator.pop(c, 'c')),
          if (_img != null) ListTile(leading: const Icon(Icons.delete_outline_rounded), title: const Text('Remove image'), onTap: () => Navigator.pop(c, 'r')),
        ]),
      ),
    );
    if (choice == null) return;
    if (choice == 'r') {
      setState(() => _img = null);
      return;
    }
    try {
      final path = await v.pickAppImage(choice == 'g' ? ImageSource.gallery : ImageSource.camera);
      if (path != null) setState(() => _img = path);
    } catch (_) {
      if (mounted) toast(context, 'Could not access that image source.');
    }
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _nameErr = 'Name is required');
      return;
    }
    String? n(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final e = widget.entry ?? AppEntry(id: Vault.newId(), name: '');
    e
      ..name = _name.text.trim()
      ..imagePath = _img
      ..category = _cat
      ..developer = n(_dev)
      ..packageName = n(_pkg)
      ..website = n(_web)
      ..notes = n(_notes)
      ..isFavorite = _fav;
    await context.read<Vault>().saveApp(e);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.entry == null ? 'New app or game' : 'Edit app', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 18),
          Center(
            child: InkWell(
              onTap: _pickImage,
              borderRadius: BorderRadius.circular(16),
              child: Stack(children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: AppIconTile(key: ValueKey(_img), name: _name.text, imagePath: _img, size: 96),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    child: Icon(Icons.edit_rounded, size: 16, color: Theme.of(context).colorScheme.onPrimary),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() => _nameErr = null),
            decoration: InputDecoration(hintText: 'Name', errorText: _nameErr),
          ),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in kCategories) ChoiceChip(label: Text(c), selected: _cat == c, onSelected: (_) => setState(() => _cat = c)),
          ]),
          const SizedBox(height: 14),
          TextField(controller: _dev, decoration: const InputDecoration(hintText: 'Developer / publisher (optional)')),
          const SizedBox(height: 10),
          TextField(controller: _pkg, decoration: const InputDecoration(hintText: 'Package name (optional)')),
          const SizedBox(height: 10),
          TextField(controller: _web, keyboardType: TextInputType.url, decoration: const InputDecoration(hintText: 'Website / login URL (optional)')),
          const SizedBox(height: 10),
          TextField(controller: _notes, maxLines: 3, decoration: const InputDecoration(hintText: 'Notes')),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Pin to favorites'),
            value: _fav,
            onChanged: (v) => setState(() => _fav = v),
          ),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: _save, child: const Text('Save'))),
        ]),
      ),
    );
  }
}
