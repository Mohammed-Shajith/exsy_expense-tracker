import 'dart:io';

import 'package:flutter/services.dart';

class UpiApp {
  const UpiApp({required this.package, required this.name});

  final String package;
  final String name;
}

/// The phone's UPI apps (GPay, PhonePe, Paytm, BHIM, bank apps): which are
/// installed - each one's received money needs an account - and their
/// icons, shown on what exsy read from them.
class UpiBridge {
  static const _channel = MethodChannel('com.shajith.exsy/upi');

  bool get isSupported => Platform.isAndroid;

  Future<List<UpiApp>> installedApps() async {
    if (!isSupported) return [];
    final apps =
        await _channel.invokeListMethod<Map<Object?, Object?>>('listUpiApps') ??
        [];
    return [
      for (final app in apps)
        UpiApp(
          package: app['package']! as String,
          name: app['name']! as String,
        ),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  /// [package]'s launcher icon as PNG bytes; null if it isn't installed.
  Future<Uint8List?> appIcon(String package) async {
    if (!isSupported) return null;
    return _channel.invokeMethod<Uint8List>('appIcon', {'package': package});
  }
}
