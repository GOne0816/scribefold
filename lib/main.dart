import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'features/settings/preferences.dart';
import 'features/settings/account_controller.dart';
import 'features/settings/welcome_screen.dart';
import 'app/theme.dart';
import 'features/security/application/vault_manager.dart';
import 'features/security/presentation/privacy_guard.dart';
import 'features/notes/application/notes_controller.dart';
import 'features/notes/application/trash_expiry.dart';
import 'features/notes/data/local_store.dart';
import 'features/notes/presentation/home_screen.dart';
import 'features/sharing/presentation/share_receiver.dart';
import 'features/reminders/presentation/reminder_receiver.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = LocalStore(await getApplicationSupportDirectory());
  await VaultManager.cleanAbandoned(store.directory);
  final firebaseReady = await initializeFirebase();
  final preferences = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      localStoreProvider.overrideWithValue(store),
      preferencesProvider.overrideWithValue(preferences),
      firebaseReadyProvider.overrideWithValue(firebaseReady),
    ],
  );
  await container.read(accountProvider.notifier).start();
  runApp(
    UncontrolledProviderScope(container: container, child: const NexaApp()),
  );
}

class NexaApp extends ConsumerStatefulWidget {
  const NexaApp({super.key});
  @override
  ConsumerState<NexaApp> createState() => _NexaAppState();
}

class _NexaAppState extends ConsumerState<NexaApp> {
  final navigatorKey = GlobalKey<NavigatorState>();
  final privacyRoutes = PrivacyRoutes();
  @override
  Widget build(BuildContext context) {
    final accent = ref.watch(accentColorProvider);
    return MaterialApp(
      navigatorKey: navigatorKey,
      navigatorObservers: [privacyRoutes],
      title: 'Scribefold',
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        FlutterQuillLocalizations.delegate,
      ],
      theme: nexaTheme(Brightness.light, accent: accent),
      darkTheme: nexaTheme(
        Brightness.dark,
        amoled: ref.watch(amoledProvider),
        accent: accent,
      ),
      themeMode: ref.watch(themeModeProvider),
      builder: (_, child) => PrivacyGuard(
        routes: privacyRoutes,
        navigatorKey: navigatorKey,
        child: ReminderReceiver(
          navigatorKey: navigatorKey,
          child: ShareReceiver(navigatorKey: navigatorKey, child: child!),
        ),
      ),
      home: const AppGate(),
    );
  }
}

class AppGate extends ConsumerStatefulWidget {
  const AppGate({super.key});
  @override
  ConsumerState<AppGate> createState() => _AppGateState();
}

class _AppGateState extends ConsumerState<AppGate> with WidgetsBindingObserver {
  Timer? _trashTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(nextTrashWakeProvider, (_, next) {
      _trashTimer?.cancel();
      if (next == null) return;
      _trashTimer = Timer(
        Duration(milliseconds: next - clock.now().millisecondsSinceEpoch),
        _expireTrash,
      );
    }, fireImmediately: true);
  }

  Future<void> _expireTrash() async {
    try {
      await ref.read(notesProvider.notifier).purgeExpired();
    } catch (_) {
      // The existing save issue and retry flow handles a failed disk write.
    } finally {
      if (mounted) {
        ref.read(trashClockProvider.notifier).state = clock
            .now()
            .millisecondsSinceEpoch;
      }
    }
  }

  @override
  void dispose() {
    _trashTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(trashClockProvider.notifier).state = clock
          .now()
          .millisecondsSinceEpoch;
      ref.read(accountProvider.notifier).resumeSync();
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(accountProvider);
    final welcomed = ref.read(preferencesProvider).getBool('welcomed') ?? false;
    return Stack(
      children: [
        welcomed || account.user != null
            ? HomeScreen(key: ValueKey(account.user?.uid ?? 'guest'))
            : WelcomeScreen(
                onContinue: () {
                  if (mounted) setState(() {});
                  ref.read(welcomeRevisionProvider.notifier).state++;
                },
              ),
        if (account.busy)
          const Positioned.fill(
            child: AbsorbPointer(
              child: ColoredBox(
                color: Color(0x8810121d),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
          ),
      ],
    );
  }
}
