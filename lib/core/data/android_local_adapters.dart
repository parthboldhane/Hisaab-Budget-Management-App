import 'dart:io';

import 'package:flutter/services.dart';

import '../domain/backend_errors.dart';
import '../domain/ledger_models.dart';
import '../domain/repository_contracts.dart';
import '../domain/service_contracts.dart';

class MethodChannelNotificationTrackingAdapter
    implements NotificationTrackingAdapter {
  MethodChannelNotificationTrackingAdapter({
    MethodChannel? channel,
    bool? isAndroid,
  }) : _channel =
           channel ?? const MethodChannel('com.hisaab.local/notifications'),
       _isAndroid = isAndroid ?? Platform.isAndroid;

  final MethodChannel _channel;
  final bool _isAndroid;

  @override
  bool get canReceiveNotifications => _isAndroid;

  @override
  Future<TrackingPermissionState> getPermissionState() async {
    if (!_isAndroid) return TrackingPermissionState.unavailable;
    final status = await _channel.invokeMethod<String>('permissionStatus');
    final available = await _channel.invokeMethod<bool>('trackingAvailable');
    if (available != true) return TrackingPermissionState.unavailable;
    if (status == 'granted') return TrackingPermissionState.granted;
    if (status == 'denied') return TrackingPermissionState.denied;
    return TrackingPermissionState.notRequested;
  }

  @override
  Future<void> openSettings() async {
    if (!_isAndroid) {
      throw const BackendException(
        'Notification access settings are Android-only.',
      );
    }
    await _channel.invokeMethod<void>('openSettings');
  }

  @override
  Future<void> setTrackingEnabled(bool enabled) async {
    if (!_isAndroid) return;
    await _channel.invokeMethod<void>('setTrackingEnabled', <String, Object>{
      'enabled': enabled,
    });
  }

  @override
  Future<List<NotificationSourceApp>> listSourceApps() async {
    if (!_isAndroid) return const <NotificationSourceApp>[];
    final result = await _channel.invokeListMethod<Object?>('listSourceApps');
    return (result ?? const <Object?>[])
        .whereType<Map<Object?, Object?>>()
        .map(
          (item) => NotificationSourceApp(
            packageName: item['packageName']! as String,
            label: item['label']! as String,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<Set<String>> getAllowedSourcePackages() async {
    if (!_isAndroid) return const <String>{};
    final result = await _channel.invokeListMethod<String>(
      'getAllowedSourcePackages',
    );
    return (result ?? const <String>[]).toSet();
  }

  @override
  Future<void> setAllowedSourcePackages(Set<String> packageNames) async {
    if (!_isAndroid) return;
    await _channel.invokeMethod<void>(
      'setAllowedSourcePackages',
      <String, Object>{'packageNames': packageNames.toList(growable: false)},
    );
  }

  @override
  Future<List<NormalizedCandidateInput>> drainPendingCandidates() async {
    if (!_isAndroid) return const <NormalizedCandidateInput>[];
    final rows = await _channel.invokeListMethod<Object?>(
      'drainPendingCandidates',
    );
    return (rows ?? const <Object?>[])
        .whereType<Map<Object?, Object?>>()
        .map(_candidateFromPlatform)
        .toList(growable: false);
  }

  @override
  Future<void> acknowledgePendingCandidates(
    Set<String> externalReferences,
  ) async {
    if (!_isAndroid || externalReferences.isEmpty) return;
    await _channel.invokeMethod<void>(
      'acknowledgePendingCandidates',
      <String, Object>{
        'externalReferences': externalReferences.toList(growable: false),
      },
    );
  }

  NormalizedCandidateInput _candidateFromPlatform(Map<Object?, Object?> row) {
    final occurredAt = DateTime.parse(row['occurredAt']! as String).toUtc();
    return NormalizedCandidateInput(
      source: TransactionSource.notification,
      kind: enumFromValue(LedgerKind.values, row['kind']! as String),
      amountMinor: row['amountMinor']! as int,
      currencyCode: row['currencyCode']! as String,
      occurredAtUtc: occurredAt,
      localDateKey: row['localDateKey']! as String,
      status: enumFromValue(TransactionStatus.values, row['status']! as String),
      sourceApp: row['sourceApp'] as String?,
      externalReference: row['externalReference'] as String?,
      partyDetails: row['partyDetails'] as String?,
      sourceContext: row['sourceContext'] as String?,
      confidence: (row['confidence'] as num?)?.toDouble() ?? 0,
      occurredLocalOffsetMinutes: row['occurredLocalOffsetMinutes'] as int?,
      occurredTimezoneId: row['occurredTimezoneId'] as String?,
    );
  }
}

class CandidateOnlyTrackingBridge {
  const CandidateOnlyTrackingBridge({
    required this.candidates,
    required this.settings,
  });

  final CandidateRepository candidates;
  final SettingsRepository settings;

  Future<CandidateReviewItem> submitNotificationCandidate(
    NormalizedCandidateInput input,
  ) async {
    if (input.source != TransactionSource.notification) {
      throw const ValidationException(
        'Notification adapters may submit notification candidates only.',
      );
    }
    final enabled =
        await settings.getSetting<bool>('notification_tracking_enabled') ??
        false;
    if (!enabled) {
      throw const PermissionDeniedException(
        'Notification tracking is disabled in local settings.',
      );
    }
    return candidates.submitCandidate(input);
  }

  Future<CandidateReviewItem> submitPolicyEligibleSmsCandidate(
    NormalizedCandidateInput input,
  ) async {
    if (input.source != TransactionSource.sms) {
      throw const ValidationException(
        'SMS adapters may submit SMS candidates only.',
      );
    }
    final enabled =
        await settings.getSetting<bool>('sms_tracking_enabled') ?? false;
    final eligible =
        await settings.getSetting<bool>('sms_policy_eligible') ?? false;
    if (!enabled || !eligible) {
      throw const PermissionDeniedException(
        'SMS tracking is disabled or not policy-eligible.',
      );
    }
    return candidates.submitCandidate(input);
  }
}

class DeferredLocalSecurityService implements LocalSecurityService {
  const DeferredLocalSecurityService();

  @override
  Future<bool> authenticate() => Future<bool>.error(
    UnsupportedError('Biometric and PIN authentication are deferred.'),
  );

  @override
  Future<void> clearPin() =>
      Future<void>.error(UnsupportedError('PIN management is deferred.'));

  @override
  Future<void> setPin(String pin) =>
      Future<void>.error(UnsupportedError('PIN management is deferred.'));
}
