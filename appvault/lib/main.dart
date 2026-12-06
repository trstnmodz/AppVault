import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/motion.dart';
import 'core/theme.dart';
import 'data/sync.dart';
import 'data/vault.dart';
import 'features/lock/lock_screen.dart';
import 'features/shell/app_shell.dart';

// Public client settings only (never a service-role key):
//   flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...
const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (_supabaseUrl.isNotEmpty && _supabaseKey.isNotEmpty) {
    await Supabase.initialize(url: _supabaseUrl, anonKey: _supabaseKey);
  }
  final vault = Vault();
  await vault.init();
  final sync = SyncService(vault);
  vault.onRecordDeleted = sync.markDeleted;
  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: vault),
      Provider.value(value: sync),
    ],
    child: const AppVaultApp(),
  ));
}

class AppVaultApp extends StatelessWidget {
  const AppVaultApp({super.key});
  @override
  Widget build(BuildContext context) {
    final mode = context.select<Vault, ThemeMode>((v) => v.themeMode);
    return MaterialApp(
      title: 'AppVault',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: mode,
      home: const Gate(),
    );
  }
}

/// Switches between setup / lock / main shell and handles auto-lock.
class Gate extends StatefulWidget {
  const Gate({super.key});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    final v = context.read<Vault>();
    if (s == AppLifecycleState.paused || s == AppLifecycleState.hidden) {
      v.onBackground();
    } else if (s == AppLifecycleState.resumed) {
      v.onForeground();
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Vault>();
    final Widget child;
    switch (v.state) {
      case VaultState.loading:
        child = const Scaffold(body: Center(child: CircularProgressIndicator()));
      case VaultState.needsSetup:
        child = const SetupScreen();
      case VaultState.locked:
        child = const LockScreen();
      case VaultState.unlocked:
        child = const AppShell();
    }
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => v.touch(),
      child: PageTransitionSwitcher(
        duration: Motion.slow,
        transitionBuilder: (c, a, sa) => FadeThroughTransition(
            animation: a, secondaryAnimation: sa, fillColor: Colors.transparent, child: c),
        child: KeyedSubtree(key: ValueKey(v.state), child: child),
      ),
    );
  }
}
