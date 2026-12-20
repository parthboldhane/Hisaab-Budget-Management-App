import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_theme.dart';
import 'router.dart';
import 'theme_mode_controller.dart';
import '../core/data/backend_providers.dart';
import '../features/shared/presentation/finance_providers.dart';

class HisaabApp extends ConsumerStatefulWidget {
  const HisaabApp({super.key});

  @override
  ConsumerState<HisaabApp> createState() => _HisaabAppState();
}

class _HisaabAppState extends ConsumerState<HisaabApp>
    with WidgetsBindingObserver {
  bool _unlocked = false;
  bool _settingsInitialized = false;
  bool _lockWasEnabled = false;
  DateTime? _pausedAt;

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
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_relockAfterTimeout());
    }
  }

  Future<void> _relockAfterTimeout() async {
    final pausedAt = _pausedAt;
    _pausedAt = null;
    if (pausedAt == null) return;

    try {
      final settings = await ref.read(localSettingsProvider.future);
      if (settings['app_lock_mode'] != 'pin') return;
      final configuredTimeout = settings['app_lock_timeout_minutes'];
      final timeoutMinutes = configuredTimeout is int && configuredTimeout >= 0
          ? configuredTimeout
          : 5;
      if (DateTime.now().difference(pausedAt) >=
              Duration(minutes: timeoutMinutes) &&
          mounted &&
          _unlocked) {
        setState(() => _unlocked = false);
      }
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'HISAAB app lock',
          context: ErrorDescription('while checking the app lock timeout'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode =
        ref.watch(themeModeProvider).asData?.value ?? ThemeMode.system;
    final router = ref.watch(appRouterProvider);
    final settings = ref.watch(localSettingsProvider);
    final values = settings.asData?.value;
    if (values != null) {
      final lockEnabled = values['app_lock_mode'] == 'pin';
      if (!_settingsInitialized) {
        _settingsInitialized = true;
        _lockWasEnabled = lockEnabled;
        if (!lockEnabled) _unlocked = true;
      } else if (_lockWasEnabled != lockEnabled) {
        _lockWasEnabled = lockEnabled;
        _unlocked = true;
      }
    }

    return MaterialApp.router(
      title: 'HISAAB',
      debugShowCheckedModeBanner: false,
      theme: HisaabAppTheme.light,
      darkTheme: HisaabAppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        if (values == null) {
          return settings.hasError
              ? _SettingsErrorScreen(
                  error: settings.error!,
                  onRetry: () => ref.invalidate(localSettingsProvider),
                )
              : const _SettingsLoadingScreen();
        }
        if (values['app_lock_mode'] == 'pin' && !_unlocked) {
          return Overlay(
            initialEntries: <OverlayEntry>[
              OverlayEntry(
                builder: (context) => _PinGate(
                  onUnlocked: () => setState(() => _unlocked = true),
                ),
              ),
            ],
          );
        }
        return child ?? const SizedBox.shrink();
      },
    );
  }
}

class _SettingsLoadingScreen extends StatelessWidget {
  const _SettingsLoadingScreen();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.account_balance_wallet_rounded,
            size: 42,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 20),
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            'Opening your local ledger...',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    ),
  );
}

class _SettingsErrorScreen extends StatelessWidget {
  const _SettingsErrorScreen({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.error_outline_rounded,
                size: 40,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 16),
              Text(
                'Your local settings could not be loaded.',
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(error.toString(), textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PinGate extends ConsumerStatefulWidget {
  const _PinGate({required this.onUnlocked});

  final VoidCallback onUnlocked;

  @override
  ConsumerState<_PinGate> createState() => _PinGateState();
}

class _PinGateState extends ConsumerState<_PinGate> {
  final _controller = TextEditingController();
  bool _checking = false;
  bool _canUseBiometrics = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadBiometrics();
  }

  Future<void> _loadBiometrics() async {
    final services = await ref.read(hisaabServicesProvider.future);
    final canUse = await services.localSecurity.canUseBiometrics();
    if (mounted) setState(() => _canUseBiometrics = canUse);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(Icons.lock_outline_rounded, size: 48),
                const SizedBox(height: 16),
                Text(
                  'Unlock HISAAB',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _controller,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  autofillHints: const <String>[AutofillHints.password],
                  decoration: InputDecoration(
                    labelText: 'PIN',
                    errorText: _error,
                  ),
                  onSubmitted: (_) => _unlock(),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _checking ? null : _unlock,
                  child: _checking
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Unlock'),
                ),
                if (_canUseBiometrics) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _unlockWithBiometrics,
                    icon: const Icon(Icons.fingerprint_rounded),
                    label: const Text('Unlock with biometrics'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _unlock() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      final valid = await services.localSecurity.authenticate(_controller.text);
      if (!mounted) return;
      if (valid) {
        widget.onUnlocked();
      } else {
        setState(() => _error = 'Incorrect PIN');
      }
    } catch (error) {
      if (mounted) setState(() => _error = 'PIN verification failed: $error');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _unlockWithBiometrics() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      final valid = await services.localSecurity.authenticateWithBiometrics();
      if (!mounted) return;
      if (valid) {
        widget.onUnlocked();
      } else {
        setState(() => _error = 'Biometric unlock was not successful');
      }
    } catch (error) {
      if (mounted) setState(() => _error = 'Biometric unlock failed: $error');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }
}
