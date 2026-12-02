import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// A candidate payment message the phone caught: a UPI app's notification
/// ([sender] is its title, [body] its text), a bank alert as the Messages
/// app showed it ([sender] is the bank's sender ID), or an SMS caught on
/// arrival.
class CapturedItem {
  const CapturedItem({
    required this.id,
    required this.source,
    required this.packageName,
    required this.sender,
    required this.body,
    required this.at,
    this.meta,
  });

  factory CapturedItem.fromJson(Map<String, dynamic> json) {
    return CapturedItem(
      id: json['id'] as String,
      source: json['source'] as String,
      packageName: json['package'] as String?,
      sender: json['sender'] as String? ?? '',
      body: json['body'] as String? ?? '',
      at: DateTime.fromMillisecondsSinceEpoch((json['at'] as num).toInt()),
      meta: json['meta'] as String?,
    );
  }

  final String id;

  /// "notification", "sms", or "screen" (a UPI app's payment screen, [body]
  /// holding its lines, or a marker of what showed after its PIN screen).
  final String source;
  final String? packageName;
  final String sender;
  final String body;
  final DateTime at;

  /// Where it came from, as JSON - a notification's key and the times the
  /// app and Android gave it - kept in the capture log for working out
  /// repeated alerts. Not part of what it says.
  final String? meta;

  /// A bank's alert (an SMS, or the Messages app or Truecaller showing
  /// one) rather than a UPI app's own notification.
  bool get isBankAlert =>
      source == 'sms' ||
      (source == 'notification' && bankAlertApps.contains(packageName));

  bool get isPaymentScreen => source == 'screen';
}

/// Apps whose notifications repeat bank SMS - kept in step with
/// CaptureFilters.SMS_APPS on the Android side.
const bankAlertApps = {
  'com.android.mms',
  'com.google.android.apps.messaging',
  'com.samsung.android.messaging',
  'com.miui.mms',
  'com.android.messaging',
  'com.truecaller',
};

/// The phone's capture inbox (CaptureInbox on the Android side): items wait
/// there, surviving the app being killed, until [acknowledge]d. Also asks
/// for the battery exemption that keeps the notification listener awake.
class CaptureInboxBridge {
  static const _channel = MethodChannel('com.shajith.exsy/capture');

  bool get isSupported => Platform.isAndroid;

  /// Everything caught and not yet handled, oldest first - including any
  /// notification still on screen that the listener missed.
  Future<List<CapturedItem>> pending() async {
    if (!isSupported) return [];
    final raw = await _channel.invokeMethod<String>('pending');
    if (raw == null || raw.isEmpty) return [];
    return (jsonDecode(raw) as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(CapturedItem.fromJson)
        .toList();
  }

  Future<void> acknowledge(List<String> ids) async {
    if (!isSupported || ids.isEmpty) return;
    await _channel.invokeMethod('acknowledge', {'ids': ids});
  }

  /// Whether the GPay payment reader (an accessibility service) is on.
  Future<bool?> isScreenReaderEnabled() async {
    if (!isSupported) return null;
    return _channel.invokeMethod<bool>('isScreenReaderEnabled');
  }

  Future<void> openScreenReaderSettings() async {
    if (!isSupported) return;
    await _channel.invokeMethod('openScreenReaderSettings');
  }

  /// Whether the phone lets exsy run with the screen off. Null off Android.
  Future<bool?> isIgnoringBatteryOptimizations() async {
    if (!isSupported) return null;
    return _channel.invokeMethod<bool>('isIgnoringBatteryOptimizations');
  }

  Future<void> requestIgnoreBatteryOptimizations() async {
    if (!isSupported) return;
    await _channel.invokeMethod('requestIgnoreBatteryOptimizations');
  }
}
