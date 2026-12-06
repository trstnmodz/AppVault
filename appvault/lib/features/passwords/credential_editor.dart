import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/vault.dart';
import '../../ui/common.dart';

Future<void> showCredentialEditor(BuildContext context, {Credential? cred, String? appId, String? label}) =>
    showSheet(context, (_) => _Editor(cred: cred, appId: appId, label: label));

String generatePassword({int length = 20, bool upper = true, bool lower = true, bool digits = true, bool symbols = true}) {
  final sets = [
    if (lower) 'abcdefghijkmnopqrstuvwxyz',
    if (upper) 'ABCDEFGHJKLMNPQRSTUVWXYZ',
    if (digits) '23456789',
    if (symbols) r'!@#$%^&*()-_=+[]{}?',
  ];
  if (sets.isEmpty) return '';
  final r = Random.secure();
  final all = sets.join();
  final chars = [for (final s in sets) s[r.nextInt(s.length)], ...List.generate(max(0, length - sets.length), (_) => all[r.nextInt(all.length)])]
    ..shuffle(r);
  return chars.join();
}

class _Editor extends StatefulWidget {
  final Credential? cred;
  final String? appId, label;
  const _Editor({this.cred, this.appId, this.label});
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final c = widget.cred;
  late final _label = TextEditingController(text: c?.label ?? widget.label);
  late final _user = TextEditingController(text: c?.username);
  late final _email = TextEditingController(text: c?.email);
  late final _pw = TextEditingController(text: c?.password);
  late final _phone = TextEditingController(text: c?.phone);
  late final _web = TextEditingController(text: c?.website);
  late final _rec = TextEditingController(text: c?.recovery);
  late final _notes = TextEditingController(text: c?.notes);
  late final _tags = TextEditingController(text: c?.tags.join(', '));
  late String? _appId = c?.appEntryId ?? widget.appId;
  late bool _fav = c?.isFavorite ?? false;
  bool _show = false;
  String? _err;

  Future<void> _save() async {
    if (_label.text.trim().isEmpty) {
      setState(() => _err = 'Give this login a name');
      return;
    }
    final e = c ?? Credential(id: Vault.newId(), label: '');
    e
      ..label = _label.text.trim()
      ..appEntryId = _appId
      ..username = _user.text.trim()
      ..email = _email.text.trim()
      ..password = _pw.text
      ..phone = _phone.text.trim()
      ..website = _web.text.trim()
      ..recovery = _rec.text.trim()
      ..notes = _notes.text.trim()
      ..tags = _tags.text.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList()
      ..isFavorite = _fav;
    await context.read<Vault>().saveCredential(e);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _generate() async {
    final pw = await showSheet<String>(context, (_) => const _Generator());
    if (pw != null) setState(() {
      _pw.text = pw;
      _show = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final apps = context.watch<Vault>().apps;
    Widget gap() => const SizedBox(height: 10);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(c == null ? 'New login' : 'Edit login', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(controller: _label, textCapitalization: TextCapitalization.words, onChanged: (_) => setState(() => _err = null), decoration: InputDecoration(hintText: 'Name (e.g. Netflix – personal)', errorText: _err)),
          gap(),
          DropdownButtonFormField<String?>(
            value: apps.any((a) => a.id == _appId) ? _appId : null,
            decoration: const InputDecoration(hintText: 'Linked app (optional)'),
            hint: const Text('Linked app (optional)'),
            items: [
              const DropdownMenuItem(value: null, child: Text('None')),
              for (final a in apps) DropdownMenuItem(value: a.id, child: Text(a.name)),
            ],
            onChanged: (v) => setState(() => _appId = v),
          ),
          gap(),
          TextField(controller: _user, autocorrect: false, decoration: const InputDecoration(hintText: 'Username')),
          gap(),
          TextField(controller: _email, keyboardType: TextInputType.emailAddress, autocorrect: false, decoration: const InputDecoration(hintText: 'Email')),
          gap(),
          TextField(
            controller: _pw,
            obscureText: !_show,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Password',
              suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(tooltip: 'Generate', icon: const Icon(Icons.auto_awesome_rounded), onPressed: _generate),
                IconButton(tooltip: _show ? 'Hide' : 'Show', icon: Icon(_show ? Icons.visibility_off_rounded : Icons.visibility_rounded), onPressed: () => setState(() => _show = !_show)),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          StrengthBar(_pw.text),
          gap(),
          TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(hintText: 'Phone (optional)')),
          gap(),
          TextField(controller: _web, keyboardType: TextInputType.url, decoration: const InputDecoration(hintText: 'Login URL (optional)')),
          gap(),
          TextField(controller: _rec, decoration: const InputDecoration(hintText: 'Recovery email / notes (optional)')),
          gap(),
          TextField(controller: _tags, decoration: const InputDecoration(hintText: 'Tags, comma separated')),
          gap(),
          TextField(controller: _notes, maxLines: 3, decoration: const InputDecoration(hintText: 'Notes')),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Favorite'), value: _fav, onChanged: (v) => setState(() => _fav = v)),
          const SizedBox(height: 6),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: _save, child: const Text('Save'))),
        ]),
      ),
    );
  }
}

class _Generator extends StatefulWidget {
  const _Generator();
  @override
  State<_Generator> createState() => _GeneratorState();
}

class _GeneratorState extends State<_Generator> {
  double _len = 20;
  bool _u = true, _l = true, _d = true, _s = true;
  late String _pw = _gen();
  String _gen() => generatePassword(length: _len.round(), upper: _u, lower: _l, digits: _d, symbols: _s);
  void _regen() => setState(() => _pw = _gen());

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Password generator', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Expanded(child: AnimatedSwitcher(duration: const Duration(milliseconds: 180), child: SelectableText(_pw, key: ValueKey(_pw), style: const TextStyle(fontFamily: 'monospace', fontSize: 16)))),
            IconButton(tooltip: 'Regenerate', onPressed: _regen, icon: const Icon(Icons.refresh_rounded)),
          ]),
        ),
        const SizedBox(height: 8),
        StrengthBar(_pw),
        const SizedBox(height: 8),
        Row(children: [
          Text('Length ${_len.round()}'),
          Expanded(child: Slider(value: _len, min: 8, max: 64, divisions: 56, onChanged: (v) { _len = v; _regen(); })),
        ]),
        Wrap(spacing: 8, children: [
          FilterChip(label: const Text('A–Z'), selected: _u, onSelected: (v) { _u = v; _regen(); }),
          FilterChip(label: const Text('a–z'), selected: _l, onSelected: (v) { _l = v; _regen(); }),
          FilterChip(label: const Text('0–9'), selected: _d, onSelected: (v) { _d = v; _regen(); }),
          FilterChip(label: const Text('!@#'), selected: _s, onSelected: (v) { _s = v; _regen(); }),
        ]),
        const SizedBox(height: 16),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: _pw.isEmpty ? null : () => Navigator.pop(context, _pw), child: const Text('Use this password'))),
      ]),
    );
  }
}
