import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

class BusinessSms {
  BusinessSms({
    required this.sender,
    required this.body,
    required this.receivedAt,
  });

  factory BusinessSms.fromJson(Map<String, dynamic> json) {
    return BusinessSms(
      sender: json['address'] as String? ?? '',
      body: json['body'] as String? ?? '',
      receivedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['date'] as num?)?.toInt() ?? 0,
      ),
    );
  }

  final String sender;
  final String body;
  final DateTime receivedAt;
}

/// Reads the SMS inbox on Android. The native side only returns messages
/// from business sender IDs (never personal numbers) and drops promotional
/// ones; iOS has no SMS access at all, so there it's a no-op.
class SmsBridge {
  static const _channel = MethodChannel('com.shajith.exsy/sms');

  bool get isSupported => Platform.isAndroid;

  Future<bool> hasPermission() async {
    if (!isSupported) return false;
    return await _channel.invokeMethod<bool>('hasSmsPermission') ?? false;
  }

  Future<bool> requestPermission() async {
    if (!isSupported) return false;
    return await _channel.invokeMethod<bool>('requestSmsPermission') ?? false;
  }

  /// Also lets exsy catch SMS as they arrive, for users who allowed reading
  /// them before it did; Android grants it without asking, as the two share
  /// a permission group. Returns whether it's allowed.
  Future<bool> ensureReceiveSms() async {
    if (!isSupported) return false;
    return await _channel.invokeMethod<bool>('ensureReceiveSms') ?? false;
  }

  Future<void> openAppSettings() async {
    if (!isSupported) return;
    await _channel.invokeMethod('openAppSettings');
  }

  Future<List<BusinessSms>> readSince(DateTime since) async {
    if (!isSupported) return [];
    final raw = await _channel.invokeMethod<String>('readSmsSince', {
      'sinceMillis': since.millisecondsSinceEpoch,
    });
    if (raw == null || raw.isEmpty) return [];
    return (jsonDecode(raw) as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(BusinessSms.fromJson)
        .toList();
  }
}
