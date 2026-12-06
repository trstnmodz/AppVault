import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/motion.dart';
import '../apps/apps_page.dart';
import '../files/files_page.dart';
import '../home/home_page.dart';
import '../passwords/passwords_page.dart';
import '../settings/settings_page.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _i = 0;
  int _prev = 0;

  void _go(int i) {
    if (i == _i) return;
    HapticFeedback.selectionClick();
    setState(() {
      _prev = _i;
      _i = i;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(onGo: _go),
      const AppsPage(),
      const PasswordsPage(),
      const FilesPage(),
      const SettingsPage(),
    ];
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: PageTransitionSwitcher(
          duration: Motion.base,
          reverse: _i < _prev,
          transitionBuilder: (c, a, sa) => SharedAxisTransition(
            animation: a,
            secondaryAnimation: sa,
            transitionType: SharedAxisTransitionType.horizontal,
            fillColor: Colors.transparent,
            child: c,
          ),
          child: KeyedSubtree(key: ValueKey(_i), child: pages[_i]),
        ),
      ),
      bottomNavigationBar: _NavBar(index: _i, onTap: _go),
    );
  }
}

class _NavBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  const _NavBar({required this.index, required this.onTap});

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.apps_outlined, Icons.apps_rounded, 'Apps'),
    (Icons.key_outlined, Icons.key_rounded, 'Passwords'),
    (Icons.folder_outlined, Icons.folder_rounded, 'Files'),
    (Icons.tune_outlined, Icons.tune_rounded, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        height: 68,
        decoration: BoxDecoration(
          color: cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth / _items.length;
          return Stack(children: [
            AnimatedPositioned(
              duration: Motion.base,
              curve: Motion.ease,
              left: index * w + 6,
              top: 6,
              width: w - 12,
              height: 56,
              child: DecoratedBox(
                decoration: BoxDecoration(color: cs.primary.withOpacity(0.14), borderRadius: BorderRadius.circular(20)),
              ),
            ),
            Row(children: [
              for (var i = 0; i < _items.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == index,
                    label: _items[i].$3,
                    child: Pressable(
                      onTap: () => onTap(i),
                      scale: 0.9,
                      child: SizedBox(
                        height: 68,
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          AnimatedSwitcher(
                            duration: Motion.fast,
                            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                            child: Icon(
                              i == index ? _items[i].$2 : _items[i].$1,
                              key: ValueKey(i == index),
                              size: 24,
                              color: i == index ? cs.primary : cs.onSurface.withOpacity(0.6),
                            ),
                          ),
                          const SizedBox(height: 3),
                          AnimatedDefaultTextStyle(
                            duration: Motion.base,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: i == index ? FontWeight.w700 : FontWeight.w500,
                              color: i == index ? cs.primary : cs.onSurface.withOpacity(0.6),
                            ),
                            child: Text(_items[i].$3),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          ]);
        }),
      ),
    );
  }
}
