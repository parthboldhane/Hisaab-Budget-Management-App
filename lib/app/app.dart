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
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      setState(() => _unlocked = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode =
        ref.watch(themeModeProvider).asData?.value ?? ThemeMode.system;
    final router = ref.watch(appRouterProvider);
    final settings = ref.watch(localSettingsProvider);

    return MaterialApp.router(
      title: 'HISAAB',
      debugShowCheckedModeBanner: false,
      theme: HisaabAppTheme.light,
      darkTheme: HisaabAppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) => settings.when(
        loading: () => child ?? const SizedBox.shrink(),
        error: (error, stack) => child ?? const SizedBox.shrink(),
        data: (values) => values['app_lock_mode'] == 'pin' && !_unlocked
            ? _PinGate(onUnlocked: () => setState(() => _unlocked = true))
            : (child ?? const SizedBox.shrink()),
      ),
    );
  }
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
    final services = await ref.read(hisaabServicesProvider.future);
    final valid = await services.localSecurity.authenticate(_controller.text);
    if (!mounted) return;
    setState(() => _checking = false);
    if (valid) {
      widget.onUnlocked();
    } else {
      setState(() => _error = 'Incorrect PIN');
    }
  }

  Future<void> _unlockWithBiometrics() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    final services = await ref.read(hisaabServicesProvider.future);
    final valid = await services.localSecurity.authenticateWithBiometrics();
    if (!mounted) return;
    setState(() => _checking = false);
    if (valid) {
      widget.onUnlocked();
    } else {
      setState(() => _error = 'Biometric unlock was not successful');
    }
  }
}
