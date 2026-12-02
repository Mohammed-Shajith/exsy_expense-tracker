import 'dart:io';

import 'package:flutter/services.dart';

/// Whether exsy may read notifications (Android's notification listener
/// access), and the way to the setting. What the listener catches goes to
/// the capture inbox - see CaptureInboxBridge. A no-op off Android; iOS has
/// no equivalent.
class NotificationBridge {
  static const _channel = MethodChannel('com.shajith.exsy/notifications');

  bool get isSupported => Platform.isAndroid;

  Future<bool> isAccessGranted() async {
    if (!isSupported) return false;
    return await _channel.invokeMethod<bool>('isNotificationAccessGranted') ??
        false;
  }

  Future<void> openSettings() async {
    if (!isSupported) return;
    await _channel.invokeMethod('openNotificationSettings');
  }
}
