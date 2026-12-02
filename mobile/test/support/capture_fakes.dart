import 'dart:async';

import 'package:exsy/data/capture/capture_inbox.dart';
import 'package:exsy/data/sms/sms_bridge.dart';

/// An SMS inbox holding whatever a test puts in it. A read can be held
/// open to see what happens while it's under way.
class FakeSms extends SmsBridge {
  final inbox = <BusinessSms>[];
  Completer<void>? hold;
  Completer<void>? readStarted;

  @override
  bool get isSupported => true;

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<List<BusinessSms>> readSince(DateTime since) async {
    if (readStarted?.isCompleted == false) readStarted!.complete();
    await hold?.future;
    return [for (final m in inbox) if (!m.receivedAt.isBefore(since)) m];
  }
}

/// The phone's capture inbox: what the notification listener and the SMS
/// receiver caught, kept until acknowledged.
class FakeCaptureInbox extends CaptureInboxBridge {
  final items = <CapturedItem>[];
  var _next = 0;

  @override
  bool get isSupported => true;

  void notification(String packageName, String title, String text, DateTime at) => items.add(
        CapturedItem(id: 'n${_next++}', source: 'notification', packageName: packageName, sender: title, body: text, at: at),
      );

  void smsArrived(String sender, String body, DateTime at) =>
      items.add(CapturedItem(id: 's${_next++}', source: 'sms', packageName: null, sender: sender, body: body, at: at));

  void screen(String packageName, String lines, DateTime at) =>
      items.add(CapturedItem(id: 'p${_next++}', source: 'screen', packageName: packageName, sender: '', body: lines, at: at));

  @override
  Future<List<CapturedItem>> pending() async => [...items];

  @override
  Future<void> acknowledge(List<String> ids) async => items.removeWhere((i) => ids.contains(i.id));
}
