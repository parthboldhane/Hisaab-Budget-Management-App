import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/theme_mode_controller.dart';
import '../../../core/data/backend_providers.dart';
import '../../../core/design/hisaab_spacing.dart';
import '../../../core/domain/backend_errors.dart';
import '../../../core/domain/ledger_models.dart';
import '../../../core/domain/money_formatter.dart';
import '../../../core/domain/repository_contracts.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/loading_state.dart';
import '../../../core/widgets/page_heading.dart';
import '../../shared/presentation/finance_providers.dart';
import '../../shared/presentation/presentation_utils.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  static const themeSelectorKey = Key('theme-mode-selector');

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen>
    with WidgetsBindingObserver {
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
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(notificationPermissionProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ref = this.ref;
    final themeMode = ref.watch(themeModeProvider);
    final settings = ref.watch(localSettingsProvider);
    return ListView(
      padding: const EdgeInsets.all(HisaabSpacing.page),
      children: <Widget>[
        const PageHeading(
          title: 'Profile',
          description:
              'Manage local accounts, preferences, and your on-device data.',
        ),
        const SizedBox(height: HisaabSpacing.lg),
        SurfaceGroup(
          title: 'Appearance',
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: themeMode.when(
                loading: () => const LoadingState(label: 'Loading theme'),
                error: (error, stack) => ErrorState(
                  message: 'Theme preference could not be loaded. $error',
                  onRetry: () => ref.invalidate(themeModeProvider),
                ),
                data: (mode) => SegmentedButton<ThemeMode>(
                  key: ProfileScreen.themeSelectorKey,
                  showSelectedIcon: false,
                  segments: const <ButtonSegment<ThemeMode>>[
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('System'),
                      icon: Icon(Icons.brightness_auto_outlined),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text('Light'),
                      icon: Icon(Icons.light_mode_outlined),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text('Dark'),
                      icon: Icon(Icons.dark_mode_outlined),
                    ),
                  ],
                  selected: <ThemeMode>{mode},
                  onSelectionChanged: (selection) async {
                    if (selection.isEmpty) return;
                    try {
                      await ref
                          .read(themeModeProvider.notifier)
                          .setMode(selection.first);
                    } on BackendException catch (error) {
                      if (context.mounted) showActionError(context, error);
                    } catch (error) {
                      if (context.mounted) showActionError(context, error);
                    }
                  },
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: HisaabSpacing.md),
        SurfaceGroup(
          title: 'Accounts, categories, and payment methods',
          children: <Widget>[
            _ProfileAction(
              icon: Icons.account_balance_outlined,
              title: 'Accounts',
              subtitle: 'Create, edit, and archive accounts',
              onPressed: () => _openManager(context, const _AccountsDialog()),
            ),
            const Divider(height: 1, indent: 56),
            _ProfileAction(
              icon: Icons.category_outlined,
              title: 'Categories and subcategories',
              subtitle: 'Manage expense and income classifications',
              onPressed: () => _openManager(context, const _CategoriesDialog()),
            ),
            const Divider(height: 1, indent: 56),
            _ProfileAction(
              icon: Icons.credit_card_outlined,
              title: 'Payment methods',
              subtitle: 'Historical references are preserved when archived',
              onPressed: () =>
                  _openManager(context, const _PaymentMethodsDialog()),
            ),
          ],
        ),
        const SizedBox(height: HisaabSpacing.md),
        SurfaceGroup(
          title: 'Preferences',
          children: <Widget>[
            _DefaultCurrencyPreference(settings: settings),
            const Divider(height: 1, indent: 56),
            _DashboardPrivacyPreference(settings: settings),
            const Divider(height: 1, indent: 56),
            _NotificationPreferences(settings: settings),
            const Divider(height: 1, indent: 56),
            _TrackingSettings(settings: settings),
            const Divider(height: 1, indent: 56),
            _AppLockPreferences(settings: settings),
          ],
        ),
        const SizedBox(height: HisaabSpacing.md),
        SurfaceGroup(
          title: 'Local data',
          children: <Widget>[
            _ProfileAction(
              icon: Icons.file_download_outlined,
              title: 'Export transactions to CSV',
              subtitle: 'Creates a local, unencrypted file on this device',
              onPressed: () => _exportCsv(context, ref),
            ),
            const Divider(height: 1, indent: 56),
            _ProfileAction(
              icon: Icons.backup_outlined,
              title: 'Create local backup',
              subtitle: 'Backup files contain sensitive finance data',
              onPressed: () => _createBackup(context, ref),
            ),
            const Divider(height: 1, indent: 56),
            _ProfileAction(
              icon: Icons.restore_outlined,
              title: 'Restore local backup',
              subtitle:
                  'Requires validation and explicit replacement confirmation',
              onPressed: () => _restoreBackup(context, ref),
            ),
          ],
        ),
        const SizedBox(height: HisaabSpacing.md),
        const _LocalOnlyStatement(),
        const SizedBox(height: HisaabSpacing.xxl),
      ],
    );
  }

  Future<void> _openManager(BuildContext context, Widget child) async {
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: SizedBox(
          width: 560,
          height: MediaQuery.sizeOf(context).height * 0.82,
          child: child,
        ),
      ),
    );
  }

  Future<void> _exportCsv(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirmAction(
      context,
      title: 'Create a local CSV export?',
      message: 'The file contains sensitive financial data and is not encrypted. Save or share it only where you trust.',
      confirmLabel: 'Create export',
    );
    if (!confirmed || !context.mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      final file = await services.csv.exportTransactions(
        const TransactionFilter(),
      );
      if (!context.mounted) return;
      ref.read(financeRevisionProvider.notifier).refresh();
      await _showLocalFile(context, file.fileName, file.filePath, file.sha256);
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }

  Future<void> _createBackup(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirmAction(
      context,
      title: 'Create a local backup?',
      message: 'The backup contains sensitive finance data. You can password-encrypt it or create a legacy plaintext backup.',
      confirmLabel: 'Create backup',
    );
    if (!confirmed || !context.mounted) return;
    final password = await _promptBackupPassword(context);
    if (!context.mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      final backup = await services.backups.createBackup(
        label: 'Created from Profile',
        password: password,
      );
      if (!context.mounted) return;
      await _showLocalFile(
        context,
        backup.fileName,
        backup.filePath,
        backup.sha256,
      );
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }

  Future<String?> _promptBackupPassword(BuildContext context) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Encrypt backup'),
        content: TextField(
          controller: controller,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Password (8+ characters)',
            helperText: 'Leave empty to keep plaintext backup.',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              dialogContext,
              controller.text.isEmpty ? null : controller.text,
            ),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<String?> _promptRestorePassword(BuildContext context) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Encrypted backup'),
        content: TextField(
          controller: controller,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Backup password'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Validate'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _restoreBackup(BuildContext context, WidgetRef ref) async {
    String? contents;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const <String>['json'],
        withReadStream: true,
        allowMultiple: false,
      );
      if (result == null || result.files.isEmpty) return;
      final stream = result.files.single.readStream;
      if (stream == null) {
        throw StateError('The selected backup could not be read locally.');
      }
      contents = await utf8.decoder.bind(stream).join();
    } on FormatException catch (error) {
      if (context.mounted) {
        showActionError(
          context,
          InvalidBackupException('Backup file is not valid UTF-8: $error'),
        );
      }
      return;
    } catch (error) {
      if (context.mounted) showActionError(context, error);
      return;
    }
    if (!context.mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      if (!context.mounted) return;
      String? password;
      try {
        final envelope = jsonDecode(contents);
        if (envelope is Map &&
            envelope['encryptedFormat'] == 'hisaab-aes256-cbc-hmac-sha256-v1') {
          password = await _promptRestorePassword(context);
          if (password == null || !context.mounted) return;
        }
      } on FormatException {
        password = null;
      }
      final validation = await services.backups.validateBackup(
        contents,
        password: password,
      );
      if (!context.mounted) return;
      if (!validation.valid) {
        if (context.mounted) {
          showActionError(
            context,
            InvalidBackupException(
              validation.error ?? 'Backup could not be validated.',
            ),
          );
        }
        return;
      }
      final rowCount = validation.tableRowCounts.values.fold<int>(
        0,
        (sum, count) => sum + count,
      );
      final confirmed = await confirmAction(
        context,
        title: 'Replace local data?',
        message:
            'Restore will replace the current local database with the validated backup '
            '(schema ${validation.schemaVersion}, $rowCount stored rows). '
            'Create a backup of current data first if you may need it.',
        confirmLabel: 'Replace local data',
        destructive: true,
      );
      if (!confirmed || !context.mounted) return;
      await services.backups.restoreBackup(
        contents,
        confirmed: true,
        password: password,
      );
      ref.read(financeRevisionProvider.notifier).refresh();
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Local backup restored.')));
      }
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }

  Future<void> _showLocalFile(
    BuildContext context,
    String name,
    String path,
    String hash,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Local file created'),
        content: SelectableText('$name\n$path\nSHA-256: $hash'),
        actions: <Widget>[
          TextButton.icon(
            onPressed: () async {
              try {
                await Share.shareXFiles(<XFile>[
                  XFile(path),
                ], text: 'HISAAB local data file: $name');
              } catch (error) {
                if (context.mounted) showActionError(context, error);
              }
            },
            icon: const Icon(Icons.share_outlined),
            label: const Text('Save or share'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}

class _ProfileAction extends StatelessWidget {
  const _ProfileAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ListTile(
    minTileHeight: HisaabSpacing.minTouchTarget,
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: onPressed,
  );
}

class _LocalOnlyStatement extends StatelessWidget {
  const _LocalOnlyStatement();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(HisaabSpacing.lg),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(HisaabSpacing.radius),
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(Icons.phonelink_lock_outlined),
        SizedBox(width: HisaabSpacing.md),
        Expanded(
          child: Text(
            'HISAAB stores finance data locally. It has no login, cloud sync, or runtime network service.',
          ),
        ),
      ],
    ),
  );
}

class _AppLockPreferences extends ConsumerWidget {
  const _AppLockPreferences({required this.settings});

  final AsyncValue<Map<String, Object?>> settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = settings.asData?.value['app_lock_mode'] == 'pin';
    final storedTimeout = settings.asData?.value['app_lock_timeout_minutes'];
    final timeout =
        storedTimeout is int &&
            const <int>[1, 5, 15, 30].contains(storedTimeout)
        ? storedTimeout
        : 5;
    return Column(
      children: <Widget>[
        ListTile(
          leading: const Icon(Icons.lock_outline_rounded),
          title: const Text('App lock'),
          subtitle: Text(
            enabled
                ? 'PIN protection locks after the selected background timeout.'
                : 'PIN protection is off.',
          ),
          trailing: Switch(
            value: enabled,
            onChanged: (value) async {
              if (value) {
                await _setPin(context, ref);
              } else {
                await _clearPin(context, ref);
              }
            },
          ),
        ),
        if (enabled)
          ListTile(
            key: const Key('app-lock-timeout-setting'),
            contentPadding: const EdgeInsets.only(left: 56, right: 16),
            leading: const Icon(Icons.timer_outlined),
            title: const Text('Lock after'),
            trailing: DropdownButton<int>(
              key: const Key('app-lock-timeout-selector'),
              value: timeout,
              items: const <int>[1, 5, 15, 30]
                  .map(
                    (minutes) => DropdownMenuItem<int>(
                      value: minutes,
                      child: Text('$minutes min'),
                    ),
                  )
                  .toList(growable: false),
              onChanged: (minutes) async {
                if (minutes == null) return;
                try {
                  final services = await ref.read(
                    hisaabServicesProvider.future,
                  );
                  await services.settings.setSetting<int>(
                    'app_lock_timeout_minutes',
                    minutes,
                  );
                  ref.invalidate(localSettingsProvider);
                } on BackendException catch (error) {
                  if (context.mounted) showActionError(context, error);
                } catch (error) {
                  if (context.mounted) showActionError(context, error);
                }
              },
            ),
          ),
      ],
    );
  }

  Future<void> _setPin(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    String? validationError;
    final pin = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Set a PIN'),
          content: TextField(
            controller: controller,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 8,
            decoration: InputDecoration(
              labelText: '4 to 8 digits',
              errorText: validationError,
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (!RegExp(r'^\d{4,8}$').hasMatch(controller.text)) {
                  setDialogState(
                    () => validationError = 'Enter 4 to 8 digits.',
                  );
                  return;
                }
                Navigator.pop(dialogContext, controller.text);
              },
              child: const Text('Save PIN'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (pin == null || !context.mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      await services.localSecurity.setPin(pin);
      ref.invalidate(localSettingsProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('App lock enabled.')));
      }
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }

  Future<void> _clearPin(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirmAction(
      context,
      title: 'Turn off app lock?',
      message: 'The PIN will be removed and app data will open directly.',
      confirmLabel: 'Turn off',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      await services.localSecurity.clearPin();
      ref.invalidate(localSettingsProvider);
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }
}

class _NotificationPreferences extends ConsumerWidget {
  const _NotificationPreferences({required this.settings});

  final AsyncValue<Map<String, Object?>> settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = settings.asData?.value['budget_alerts_enabled'] == true;
    return ListTile(
      leading: const Icon(Icons.notifications_outlined),
      title: const Text('Notification preferences'),
      subtitle: const Text(
        'Show local budget alerts when spending reaches a threshold or limit.',
      ),
      trailing: Switch(
        value: enabled,
        onChanged: (value) async {
          try {
            final services = await ref.read(hisaabServicesProvider.future);
            await services.settings.setSetting<bool>(
              'budget_alerts_enabled',
              value,
            );
            ref.invalidate(localSettingsProvider);
          } on BackendException catch (error) {
            if (context.mounted) showActionError(context, error);
          } catch (error) {
            if (context.mounted) showActionError(context, error);
          }
        },
      ),
    );
  }
}

class _DefaultCurrencyPreference extends ConsumerWidget {
  const _DefaultCurrencyPreference({required this.settings});

  static const _currencies = <String, String>{
    'INR': 'Indian rupee · ₹',
    'USD': 'US dollar · \$',
    'EUR': 'Euro · €',
    'GBP': 'Pound sterling · £',
  };

  final AsyncValue<Map<String, Object?>> settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final values = settings.asData?.value;
    final savedCode = values?['default_currency'];
    final currency = savedCode is String && _currencies.containsKey(savedCode)
        ? savedCode
        : 'INR';
    return ListTile(
      leading: const Icon(Icons.currency_exchange_rounded),
      title: const Text('Default currency'),
      subtitle: const Text(
        'Used for new accounts. Existing accounts keep their currency.',
      ),
      trailing: DropdownButton<String>(
        key: const Key('default-currency-selector'),
        value: currency,
        items: _currencies.entries
            .map(
              (entry) => DropdownMenuItem<String>(
                value: entry.key,
                child: Text(entry.key),
              ),
            )
            .toList(growable: false),
        onChanged: values == null
            ? null
            : (value) async {
                if (value == null) return;
                try {
                  final services = await ref.read(
                    hisaabServicesProvider.future,
                  );
                  await services.settings.setSetting<String>(
                    'default_currency',
                    value,
                  );
                  ref.invalidate(localSettingsProvider);
                } on BackendException catch (error) {
                  if (context.mounted) showActionError(context, error);
                } catch (error) {
                  if (context.mounted) showActionError(context, error);
                }
              },
      ),
    );
  }
}

class _DashboardPrivacyPreference extends ConsumerWidget {
  const _DashboardPrivacyPreference({required this.settings});

  final AsyncValue<Map<String, Object?>> settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final values = settings.asData?.value;
    return SwitchListTile(
      secondary: const Icon(Icons.visibility_off_outlined),
      title: const Text('Hide dashboard amounts'),
      subtitle: const Text('Mask balances and transaction amounts on Home.'),
      value: values?['hide_balances'] == true,
      onChanged: values == null
          ? null
          : (hidden) async {
              try {
                final services = await ref.read(hisaabServicesProvider.future);
                await services.settings.setSetting<bool>(
                  'hide_balances',
                  hidden,
                );
                ref.invalidate(localSettingsProvider);
              } on BackendException catch (error) {
                if (context.mounted) showActionError(context, error);
              } catch (error) {
                if (context.mounted) showActionError(context, error);
              }
            },
    );
  }
}

class _TrackingSettings extends ConsumerWidget {
  const _TrackingSettings({required this.settings});

  final AsyncValue<Map<String, Object?>> settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = this.settings;
    final permission = ref.watch(notificationPermissionProvider);
    final enabled =
        settings.asData?.value['notification_tracking_enabled'] == true;
    final smsEligible = settings.asData?.value['sms_policy_eligible'] == true;
    return Column(
      children: <Widget>[
        permission.when(
          loading: () => const ListTile(
            leading: Icon(Icons.notifications_active_outlined),
            title: Text('Notification tracking'),
            subtitle: Text('Checking Android availability…'),
          ),
          error: (error, stack) => ListTile(
            leading: const Icon(Icons.error_outline),
            title: const Text('Notification tracking unavailable'),
            subtitle: Text('Permission state could not be checked. $error'),
            trailing: IconButton(
              tooltip: 'Retry permission check',
              onPressed: () => ref.invalidate(notificationPermissionProvider),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ),
          data: (state) => ListTile(
            key: const Key('notification-permission-state'),
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text('Notification tracking'),
            subtitle: Text(_permissionMessage(state)),
            trailing: Switch(
              value: enabled,
              onChanged: state == TrackingPermissionState.granted
                  ? (value) => _setNotificationTracking(context, ref, value)
                  : null,
            ),
          ),
        ),
        if (permission.asData?.value != TrackingPermissionState.granted)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => _openNotificationSettings(context, ref),
                icon: const Icon(Icons.settings_outlined),
                label: const Text('Open Android notification settings'),
              ),
            ),
          ),
        if (permission.asData?.value == TrackingPermissionState.granted)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('notification-source-apps'),
                onPressed: () => _selectSourceApps(context, ref),
                icon: const Icon(Icons.apps_outlined),
                label: const Text('Choose notification source apps'),
              ),
            ),
          ),
        ListTile(
          leading: const Icon(Icons.sms_outlined),
          title: const Text('SMS tracking'),
          subtitle: Text(
            smsEligible
                ? 'Policy eligible setting is enabled; SMS adapter remains unavailable.'
                : 'Off: policy eligibility is not enabled. Manual entry and CSV import remain available.',
          ),
          trailing: const Icon(Icons.block_outlined),
        ),
      ],
    );
  }

  String _permissionMessage(TrackingPermissionState state) => switch (state) {
    TrackingPermissionState.granted =>
      'Android access granted. Tracking is opt-in and local.',
    TrackingPermissionState.denied =>
      'Access denied. Manual entry and CSV import still work.',
    TrackingPermissionState.notRequested => 'Optional access has not been granted. Manual entry and CSV import still work.',
    TrackingPermissionState.unavailable => 'Capture adapter is unavailable in this build. Manual entry and CSV import still work.',
    TrackingPermissionState.disabledByPolicy =>
      'Disabled by policy. Manual entry and CSV import still work.',
  };

  Future<void> _setNotificationTracking(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    bool? previousEnabled;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      previousEnabled =
          await services.settings.getSetting<bool>(
            'notification_tracking_enabled',
          ) ??
          false;
      if (value) {
        final allowed = await services.notificationTracking
            .getAllowedSourcePackages();
        if (allowed.isEmpty) {
          throw const ValidationException(
            'Choose at least one notification source app before enabling capture.',
          );
        }
      }
      await services.notificationTracking.setTrackingEnabled(value);
      await services.settings.setSetting<bool>(
        'notification_tracking_enabled',
        value,
      );
      ref.invalidate(localSettingsProvider);
      ref.invalidate(notificationPermissionProvider);
    } catch (error) {
      Object reportableError = error;
      try {
        if (previousEnabled != null) {
          final services = await ref.read(hisaabServicesProvider.future);
          await services.notificationTracking.setTrackingEnabled(
            previousEnabled,
          );
        }
      } catch (rollbackError) {
        reportableError = StateError(
          '$error. Tracking could not be disabled after the settings update failed: $rollbackError',
        );
      }
      if (context.mounted) showActionError(context, reportableError);
    }
  }

  Future<void> _selectSourceApps(BuildContext context, WidgetRef ref) async {
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      final apps = await services.notificationTracking.listSourceApps();
      final allowed = await services.notificationTracking
          .getAllowedSourcePackages();
      if (!context.mounted) return;
      final selection = await showDialog<Set<String>>(
        context: context,
        builder: (dialogContext) {
          final selected = Set<String>.of(allowed);
          return StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title: const Text('Notification source apps'),
              content: SizedBox(
                width: 440,
                height: 420,
                child: apps.isEmpty
                    ? const Center(
                        child: Text('No launchable source apps were found.'),
                      )
                    : ListView(
                        children: <Widget>[
                          const Text(
                            'Only selected apps are checked locally. Notification text is parsed on-device and is not retained.',
                          ),
                          const SizedBox(height: 8),
                          for (final app in apps)
                            CheckboxListTile(
                              value: selected.contains(app.packageName),
                              title: Text(app.label),
                              subtitle: Text(app.packageName),
                              onChanged: (enabled) => setDialogState(() {
                                if (enabled == true) {
                                  selected.add(app.packageName);
                                } else {
                                  selected.remove(app.packageName);
                                }
                              }),
                            ),
                        ],
                      ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(
                    dialogContext,
                    Set<String>.unmodifiable(selected),
                  ),
                  child: const Text('Save selection'),
                ),
              ],
            ),
          );
        },
      );
      if (selection == null || !context.mounted) return;
      await services.notificationTracking.setAllowedSourcePackages(selection);
      if (selection.isEmpty) {
        await services.notificationTracking.setTrackingEnabled(false);
        await services.settings.setSetting<bool>(
          'notification_tracking_enabled',
          false,
        );
      }
      ref.invalidate(localSettingsProvider);
      ref.invalidate(notificationPermissionProvider);
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }

  Future<void> _openNotificationSettings(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final confirmed = await confirmAction(
      context,
      title: 'Open Android settings?',
      message: 'Notification access is optional. HISAAB still works with manual entry and CSV import.',
      confirmLabel: 'Open settings',
    );
    if (!confirmed || !context.mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      await services.notificationTracking.openSettings();
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }
}

class _AccountsDialog extends ConsumerWidget {
  const _AccountsDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider);
    return Column(
      children: <Widget>[
        _ManagerHeader(
          title: 'Accounts',
          onClose: () => Navigator.pop(context),
          onAdd: () => _editAccount(context, ref),
        ),
        Expanded(
          child: accounts.when(
            loading: () => const LoadingState(label: 'Loading accounts'),
            error: (error, stack) => ErrorState(
              message: 'Accounts could not be loaded. $error',
              onRetry: () => ref.invalidate(accountsProvider),
            ),
            data: (items) => items.isEmpty
                ? const Center(
                    child: Text('No accounts yet. Create one to start.'),
                  )
                : ListView(
                    children: <Widget>[
                      for (final account in items)
                        ListTile(
                          title: Text(account.name),
                          subtitle: Text(
                            '${account.currencyCode} · Balance ${formatMoneyMinor(account.balanceMinor, currencyCode: account.currencyCode)}',
                          ),
                          onTap: () =>
                              _showAccountDetail(context, ref, account),
                          trailing: Wrap(
                            children: <Widget>[
                              IconButton(
                                tooltip: 'Edit ${account.name}',
                                onPressed: () =>
                                    _editAccount(context, ref, account),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Archive ${account.name}',
                                onPressed: () =>
                                    _archiveAccount(context, ref, account),
                                icon: const Icon(Icons.archive_outlined),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Future<void> _editAccount(
    BuildContext context,
    WidgetRef ref, [
    AccountBalance? account,
  ]) async {
    final result = await showDialog<(String, String, int)>(
      context: context,
      builder: (_) => _AccountEditDialog(account: account),
    );
    if (result == null || !context.mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      final input = AccountInput(
        name: result.$1,
        kind: result.$2,
        currencyCode: account?.currencyCode ?? 'INR',
        openingBalanceMinor: result.$3,
      );
      if (account == null) {
        await services.accounts.createAccount(input);
      } else {
        await services.accounts.updateAccount(account.accountId, input);
      }
      ref.read(financeRevisionProvider.notifier).refresh();
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }

  Future<void> _archiveAccount(
    BuildContext context,
    WidgetRef ref,
    AccountBalance account,
  ) async {
    final confirmed = await confirmAction(
      context,
      title: 'Archive ${account.name}?',
      message: 'Historical transactions keep their account reference.',
      confirmLabel: 'Archive',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      await services.accounts.archiveAccount(account.accountId);
      ref.read(financeRevisionProvider.notifier).refresh();
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }

  Future<void> _showAccountDetail(
    BuildContext context,
    WidgetRef ref,
    AccountBalance account,
  ) async {
    final services = await ref.read(hisaabServicesProvider.future);
    final transactions = await services.transactions.listTransactions(
      TransactionFilter(accountId: account.accountId),
      page: const PageRequest(limit: 100),
    );
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(account.name),
        content: SizedBox(
          width: 520,
          height: 420,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('Type: ${account.kind}'),
              Text(
                'Opening balance: ${formatMoneyMinor(account.openingBalanceMinor, currencyCode: account.currencyCode)}',
              ),
              Text(
                'Current balance: ${formatMoneyMinor(account.balanceMinor, currencyCode: account.currencyCode)}',
              ),
              const Divider(),
              Expanded(
                child: transactions.isEmpty
                    ? const Center(child: Text('No ledger transactions yet.'))
                    : ListView(
                        children: <Widget>[
                          for (final transaction in transactions)
                            ListTile(
                              dense: true,
                              title: Text(
                                '${transaction.kind.name} · ${formatMoneyMinor(transaction.amountMinor, currencyCode: transaction.currencyCode)}',
                              ),
                              subtitle: Text(
                                '${transaction.localDateKey}${transaction.description == null ? '' : ' · ${transaction.description}'}',
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _CategoriesDialog extends ConsumerStatefulWidget {
  const _CategoriesDialog();

  @override
  ConsumerState<_CategoriesDialog> createState() => _CategoriesDialogState();
}

class _CategoriesDialogState extends ConsumerState<_CategoriesDialog> {
  LedgerKind _kind = LedgerKind.expense;

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider((null, true)));
    return Column(
      children: <Widget>[
        _ManagerHeader(
          title: 'Categories',
          onClose: () => Navigator.pop(context),
          onAdd: () => _editCategory(context, ref),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SegmentedButton<LedgerKind>(
            segments: const <ButtonSegment<LedgerKind>>[
              ButtonSegment(value: LedgerKind.expense, label: Text('Expense')),
              ButtonSegment(value: LedgerKind.income, label: Text('Income')),
            ],
            selected: <LedgerKind>{_kind},
            onSelectionChanged: (values) {
              if (values.isNotEmpty) setState(() => _kind = values.first);
            },
          ),
        ),
        Expanded(
          child: categories.when(
            loading: () => const LoadingState(label: 'Loading categories'),
            error: (error, stack) => ErrorState(
              message: 'Categories could not be loaded. $error',
              onRetry: () => ref.invalidate(categoriesProvider((null, true))),
            ),
            data: (items) {
              final filtered = items.where((item) => item.kind == _kind);
              return ListView(
                children: <Widget>[
                  for (final category in filtered)
                    ListTile(
                      title: Text(category.name),
                      subtitle: Text(
                        '${category.isBuiltin ? 'Built-in' : 'Custom'}'
                        '${category.isArchived ? ' · Archived' : ''}',
                      ),
                      trailing: Wrap(
                        children: <Widget>[
                          IconButton(
                            tooltip: 'Manage subcategories',
                            onPressed: () =>
                                _manageSubcategories(context, ref, category),
                            icon: const Icon(Icons.account_tree_outlined),
                          ),
                          if (!category.isBuiltin && !category.isArchived)
                            IconButton(
                              tooltip: 'Edit ${category.name}',
                              onPressed: () => _editCategory(
                                context,
                                ref,
                                category: category,
                              ),
                              icon: const Icon(Icons.edit_outlined),
                            ),
                          if (!category.isArchived)
                            IconButton(
                              tooltip: 'Archive ${category.name}',
                              onPressed: () =>
                                  _archiveCategory(context, ref, category),
                              icon: const Icon(Icons.archive_outlined),
                            ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _editCategory(
    BuildContext context,
    WidgetRef ref, {
    CategoryRecord? category,
  }) async {
    final nameController = TextEditingController(text: category?.name ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(category == null ? 'Create category' : 'Edit category'),
        content: TextField(
          controller: nameController,
          decoration: const InputDecoration(labelText: 'Category name'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, nameController.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    nameController.dispose();
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      final input = CategoryInput(name: name, kind: category?.kind ?? _kind);
      if (category == null) {
        await services.catalog.createCategory(input);
      } else {
        await services.catalog.updateCategory(category.id, input);
      }
      ref.read(financeRevisionProvider.notifier).refresh();
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }

  Future<void> _archiveCategory(
    BuildContext context,
    WidgetRef ref,
    CategoryRecord category,
  ) async {
    final confirmed = await confirmAction(
      context,
      title: 'Archive ${category.name}?',
      message: 'Past transactions retain this category.',
      confirmLabel: 'Archive',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      await services.catalog.archiveCategory(category.id);
      ref.read(financeRevisionProvider.notifier).refresh();
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }

  Future<void> _manageSubcategories(
    BuildContext context,
    WidgetRef ref,
    CategoryRecord category,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (context) => _SubcategoriesDialog(category: category),
    );
  }
}

class _SubcategoriesDialog extends ConsumerWidget {
  const _SubcategoriesDialog({required this.category});

  final CategoryRecord category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(subcategoriesProvider(category.id));
    return AlertDialog(
      title: Text('${category.name} subcategories'),
      content: SizedBox(
        width: 400,
        child: items.when(
          loading: () => const LoadingState(label: 'Loading subcategories'),
          error: (error, stack) =>
              ErrorState(message: 'Subcategories could not be loaded. $error'),
          data: (values) => ListView(
            shrinkWrap: true,
            children: <Widget>[
              for (final item in values)
                ListTile(
                  title: Text(item.name),
                  trailing: Wrap(
                    children: <Widget>[
                      IconButton(
                        tooltip: 'Edit ${item.name}',
                        onPressed: item.isArchived
                            ? null
                            : () => _rename(context, ref, item),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        tooltip: 'Archive ${item.name}',
                        onPressed: item.isArchived
                            ? null
                            : () => _archive(context, ref, item),
                        icon: const Icon(Icons.archive_outlined),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
        FilledButton.icon(
          onPressed: () => _add(context, ref),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add'),
        ),
      ],
    );
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _TextEntryDialog(
        title: 'New subcategory',
        label: 'Name',
        actionLabel: 'Add',
      ),
    );
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      await services.catalog.createSubcategory(
        categoryId: category.id,
        name: name,
      );
      ref.read(financeRevisionProvider.notifier).refresh();
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }

  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    SubcategoryRecord item,
  ) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _TextEntryDialog(
        title: 'Edit subcategory',
        label: 'Name',
        actionLabel: 'Save',
        initialValue: item.name,
      ),
    );
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      await services.catalog.updateSubcategory(item.id, name);
      ref.read(financeRevisionProvider.notifier).refresh();
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }

  Future<void> _archive(
    BuildContext context,
    WidgetRef ref,
    SubcategoryRecord item,
  ) async {
    final confirmed = await confirmAction(
      context,
      title: 'Archive ${item.name}?',
      message: 'Historical transactions retain this subcategory reference.',
      confirmLabel: 'Archive',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      await services.catalog.archiveSubcategory(item.id);
      ref.read(financeRevisionProvider.notifier).refresh();
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }
}

class _PaymentMethodsDialog extends ConsumerWidget {
  const _PaymentMethodsDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final methods = ref.watch(paymentMethodsProvider);
    final accounts = ref.watch(accountsProvider);
    return Column(
      children: <Widget>[
        _ManagerHeader(
          title: 'Payment methods',
          onClose: () => Navigator.pop(context),
          onAdd: () => _edit(context, ref, accounts),
        ),
        Expanded(
          child: methods.when(
            loading: () => const LoadingState(label: 'Loading payment methods'),
            error: (error, stack) => ErrorState(
              message: 'Payment methods could not be loaded. $error',
              onRetry: () => ref.invalidate(paymentMethodsProvider),
            ),
            data: (items) => items.isEmpty
                ? const Center(child: Text('No active payment methods.'))
                : ListView(
                    children: <Widget>[
                      for (final item in items)
                        ListTile(
                          title: Text(item.name),
                          subtitle: Text(
                            item.accountId == null
                                ? 'Available for any account'
                                : 'Linked account: ${item.accountId}',
                          ),
                          trailing: Wrap(
                            children: <Widget>[
                              IconButton(
                                tooltip: 'Edit ${item.name}',
                                onPressed: () =>
                                    _edit(context, ref, accounts, method: item),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Archive ${item.name}',
                                onPressed: () => _archive(context, ref, item),
                                icon: const Icon(Icons.archive_outlined),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<AccountBalance>> accounts, {
    PaymentMethodRecord? method,
  }) async {
    final controller = TextEditingController(text: method?.name ?? '');
    String? accountId = method?.accountId;
    final result = await showDialog<(String, String?)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            method == null ? 'Add payment method' : 'Edit payment method',
          ),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextField(
                  controller: controller,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                accounts.when(
                  loading: () => const LoadingState(label: 'Loading accounts'),
                  error: (error, stack) => Text('Accounts unavailable: $error'),
                  data: (values) => DropdownButtonFormField<String>(
                    initialValue: accountId ?? '',
                    decoration: const InputDecoration(
                      labelText: 'Linked account (optional)',
                    ),
                    items: <DropdownMenuItem<String>>[
                      const DropdownMenuItem(
                        value: '',
                        child: Text('Any account'),
                      ),
                      for (final value in values)
                        DropdownMenuItem(
                          value: value.accountId,
                          child: Text(value.name),
                        ),
                    ],
                    onChanged: (value) =>
                        setDialogState(() => accountId = value),
                  ),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (controller.text.trim().isEmpty) return;
                Navigator.pop(dialogContext, (
                  controller.text.trim(),
                  accountId == null || accountId!.isEmpty ? null : accountId,
                ));
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (result == null || !context.mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      final input = PaymentMethodInput(
        name: result.$1,
        accountId: result.$2,
        isActive: true,
      );
      if (method == null) {
        await services.catalog.createPaymentMethod(input);
      } else {
        await services.catalog.updatePaymentMethod(method.id, input);
      }
      ref.read(financeRevisionProvider.notifier).refresh();
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }

  Future<void> _archive(
    BuildContext context,
    WidgetRef ref,
    PaymentMethodRecord method,
  ) async {
    final confirmed = await confirmAction(
      context,
      title: 'Archive ${method.name}?',
      message: 'Existing transactions keep their payment-method reference.',
      confirmLabel: 'Archive',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      final services = await ref.read(hisaabServicesProvider.future);
      await services.catalog.archivePaymentMethod(method.id);
      ref.read(financeRevisionProvider.notifier).refresh();
    } on BackendException catch (error) {
      if (context.mounted) showActionError(context, error);
    } catch (error) {
      if (context.mounted) showActionError(context, error);
    }
  }
}

class _ManagerHeader extends StatelessWidget {
  const _ManagerHeader({
    required this.title,
    required this.onClose,
    required this.onAdd,
  });

  final String title;
  final VoidCallback onClose;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
    child: Row(
      children: <Widget>[
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        IconButton(
          tooltip: 'Add $title',
          onPressed: onAdd,
          icon: const Icon(Icons.add_rounded),
        ),
        IconButton(
          tooltip: 'Close',
          onPressed: onClose,
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    ),
  );
}

class _AccountEditDialog extends StatefulWidget {
  const _AccountEditDialog({required this.account});

  final AccountBalance? account;

  @override
  State<_AccountEditDialog> createState() => _AccountEditDialogState();
}

class _AccountEditDialogState extends State<_AccountEditDialog> {
  late final TextEditingController _name;
  late final TextEditingController _kind;
  late final TextEditingController _balance;

  @override
  void initState() {
    super.initState();
    final account = widget.account;
    _name = TextEditingController(text: account?.name);
    _kind = TextEditingController(text: account?.kind ?? 'cash');
    _balance = TextEditingController(
      text: amountInputFromMinor(account?.openingBalanceMinor ?? 0),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _kind.dispose();
    _balance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.account == null ? 'Create account' : 'Edit account'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        TextField(
          controller: _kind,
          decoration: const InputDecoration(
            labelText: 'Type (cash, bank, wallet, other)',
          ),
        ),
        TextField(
          controller: _balance,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Opening balance',
            prefixText: '₹ ',
          ),
        ),
      ],
    ),
    actions: <Widget>[
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          final amount = parseAmountMinor(_balance.text);
          if (_name.text.trim().isEmpty || amount == null || amount < 0) {
            return;
          }
          Navigator.pop(context, (_name.text, _kind.text, amount));
        },
        child: const Text('Save'),
      ),
    ],
  );
}

class _TextEntryDialog extends StatefulWidget {
  const _TextEntryDialog({
    required this.title,
    required this.label,
    required this.actionLabel,
    this.initialValue = '',
  });

  final String title;
  final String label;
  final String actionLabel;
  final String initialValue;

  @override
  State<_TextEntryDialog> createState() => _TextEntryDialogState();
}

class _TextEntryDialogState extends State<_TextEntryDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      decoration: InputDecoration(labelText: widget.label),
    ),
    actions: <Widget>[
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text),
        child: Text(widget.actionLabel),
      ),
    ],
  );
}
