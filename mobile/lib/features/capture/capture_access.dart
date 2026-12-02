import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/app_providers.dart';

/// What exsy is allowed to do for capture: read bank SMS, read
/// notifications, and keep running with the screen off. Each is null until
/// checked, and always null off Android.
class CaptureAccess {
  const CaptureAccess({
    this.sms,
    this.notifications,
    this.background,
    this.screenReader,
    this.askedForSms = false,
  });

  final bool? sms;
  final bool? notifications;

  /// The GPay payment reader - an accessibility service that reads GPay's
  /// "Paid to" screen, since payments made in GPay leave no other trace.
  final bool? screenReader;

  /// Exempt from battery optimisation, so the phone doesn't freeze exsy -
  /// and its notification listener - when the screen goes off.
  final bool? background;

  /// Android stops showing the SMS permission dialog after one denial, so a
  /// second "Allow" has to go to Settings instead.
  final bool askedForSms;

  CaptureAccess copyWith({
    bool? sms,
    bool? notifications,
    bool? background,
    bool? screenReader,
    bool? askedForSms,
  }) {
    return CaptureAccess(
      sms: sms ?? this.sms,
      notifications: notifications ?? this.notifications,
      background: background ?? this.background,
      screenReader: screenReader ?? this.screenReader,
      askedForSms: askedForSms ?? this.askedForSms,
    );
  }
}

class CaptureAccessController extends Notifier<CaptureAccess> {
  @override
  CaptureAccess build() => const CaptureAccess();

  /// Re-checks access, then saves anything new: bank SMS in the inbox, and
  /// everything the phone caught meanwhile - notifications (including any
  /// still on screen) and SMS caught on arrival. Runs when the app opens
  /// or resumes. Each step runs even if the one before it failed.
  Future<void> refreshAndScan() async {
    final sms = ref.read(smsBridgeProvider);
    if (!sms.isSupported) return;
    final smsGranted = await sms.hasPermission();
    final notificationsGranted = await ref
        .read(notificationBridgeProvider)
        .isAccessGranted();
    final inbox = ref.read(captureInboxProvider);
    final background = await inbox.isIgnoringBatteryOptimizations();
    final screenReader = await inbox.isScreenReaderEnabled();
    state = state.copyWith(
      sms: smsGranted,
      notifications: notificationsGranted,
      background: background,
      screenReader: screenReader,
    );
    if (smsGranted)
      await _guard('SMS receive permission', sms.ensureReceiveSms);
    if (smsGranted)
      await _guard('SMS inbox scan', ref.read(smsCaptureProvider).scanNew);
    await _guard(
      'capture inbox',
      ref.read(captureProcessorProvider).processPending,
    );
  }

  static Future<void> _guard(
    String step,
    Future<Object?> Function() run,
  ) async {
    try {
      await run();
    } catch (e, stack) {
      debugPrint('$step failed: $e\n$stack');
    }
  }

  Future<void> allowBackground() =>
      ref.read(captureInboxProvider).requestIgnoreBatteryOptimizations();

  Future<void> openScreenReaderSettings() =>
      ref.read(captureInboxProvider).openScreenReaderSettings();

  Future<void> enableSms() async {
    final bridge = ref.read(smsBridgeProvider);
    if (state.askedForSms) {
      await bridge.openAppSettings();
      return;
    }
    final granted = await bridge.requestPermission();
    state = state.copyWith(sms: granted, askedForSms: true);
    if (granted) await refreshAndScan();
  }

  Future<void> openNotificationSettings() =>
      ref.read(notificationBridgeProvider).openSettings();
}

final captureAccessProvider =
    NotifierProvider<CaptureAccessController, CaptureAccess>(
      CaptureAccessController.new,
    );
