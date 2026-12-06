import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/motion.dart';

Color colorFor(String s) => HSLColor.fromAHSL(1, (s.hashCode % 360).abs().toDouble(), 0.42, 0.5).toColor();

String formatBytes(int b) {
  if (b < 1024) return '$b B';
  const u = ['KB', 'MB', 'GB'];
  final i = min((log(b) / log(1024)).floor(), 3);
  return '${(b / pow(1024, i)).toStringAsFixed(i == 1 ? 0 : 1)} ${u[i - 1]}';
}

String formatDate(int ms) => DateFormat.yMMMd().format(DateTime.fromMillisecondsSinceEpoch(ms));

void toast(BuildContext c, String msg) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 2)));
}

Future<T?> showSheet<T>(BuildContext c, WidgetBuilder b) => showModalBottomSheet<T>(
      context: c,
      isScrollControlled: true,
      useSafeArea: true,
      builder: b,
    );

Future<bool> confirm(BuildContext c, String title, String body, {String action = 'Delete'}) async {
  final r = await showDialog<bool>(
    context: c,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(action)),
      ],
    ),
  );
  return r ?? false;
}

/// App icon / cover with a deterministic placeholder when no image exists.
class AppIconTile extends StatelessWidget {
  final String name;
  final String? imagePath;
  final double size;
  const AppIconTile({super.key, required this.name, this.imagePath, this.size = 48});

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(size * 0.26);
    final hasImg = imagePath != null && File(imagePath!).existsSync();
    return Semantics(
      label: '$name icon',
      child: ClipRRect(
        borderRadius: r,
        child: SizedBox(
          width: size,
          height: size,
          child: hasImg
              ? Image.file(File(imagePath!), fit: BoxFit.cover, cacheWidth: (size * 3).round())
              : ColoredBox(
                  color: colorFor(name).withOpacity(0.2),
                  child: Center(
                    child: Text(
                      name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                      style: TextStyle(fontSize: size * 0.42, fontWeight: FontWeight.w700, color: colorFor(name)),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  const EmptyState(
      {super.key, required this.icon, required this.title, required this.subtitle, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: Motion.slow,
          curve: Motion.ease,
          builder: (_, t, c) => Opacity(opacity: t.clamp(0.0, 1.0), child: Transform.scale(scale: 0.88 + 0.12 * t, child: c)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(color: cs.primary.withOpacity(0.12), shape: BoxShape.circle),
              child: Icon(icon, size: 34, color: cs.primary),
            ),
            const SizedBox(height: 20),
            Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(subtitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: cs.onSurface.withOpacity(0.6))),
            if (actionLabel != null) ...[
              const SizedBox(height: 20),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ]),
        ),
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionLabel(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
        child: Row(children: [
          Expanded(
              child: Text(text.toUpperCase(),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      letterSpacing: 1.1,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.55)))),
          if (trailing != null) trailing!,
        ]),
      );
}

class SearchField extends StatelessWidget {
  final String hint;
  final ValueChanged<String> onChanged;
  const SearchField({super.key, required this.hint, required this.onChanged});
  @override
  Widget build(BuildContext context) => TextField(
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(hintText: hint, prefixIcon: const Icon(Icons.search_rounded)),
      );
}

/// Local-only password strength estimate (entropy heuristic).
({double score, String label, Color color}) strengthOf(String pw) {
  if (pw.isEmpty) return (score: 0, label: '', color: Colors.grey);
  var pool = 0;
  if (RegExp('[a-z]').hasMatch(pw)) pool += 26;
  if (RegExp('[A-Z]').hasMatch(pw)) pool += 26;
  if (RegExp('[0-9]').hasMatch(pw)) pool += 10;
  if (RegExp(r'[^A-Za-z0-9]').hasMatch(pw)) pool += 32;
  final bits = pw.length * (log(max(pool, 2)) / log(2));
  if (bits < 40) return (score: 0.25, label: 'Weak', color: const Color(0xFFE5484D));
  if (bits < 60) return (score: 0.5, label: 'Fair', color: const Color(0xFFF5A524));
  if (bits < 80) return (score: 0.75, label: 'Good', color: const Color(0xFF3FB950));
  return (score: 1, label: 'Strong', color: const Color(0xFF2EA043));
}

class StrengthBar extends StatelessWidget {
  final String password;
  const StrengthBar(this.password, {super.key});
  @override
  Widget build(BuildContext context) {
    final s = strengthOf(password);
    return Row(children: [
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: s.score),
            duration: Motion.base,
            curve: Motion.ease,
            builder: (_, v, __) => LinearProgressIndicator(
                value: v, minHeight: 6, color: s.color, backgroundColor: s.color.withOpacity(0.15)),
          ),
        ),
      ),
      const SizedBox(width: 10),
      SizedBox(width: 52, child: Text(s.label, style: TextStyle(color: s.color, fontWeight: FontWeight.w600, fontSize: 12))),
    ]);
  }
}
