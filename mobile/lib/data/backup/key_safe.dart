import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';

import 'backup_lock.dart';

/// The backup key and spare code as the phone keeps them for one account.
class StoredKey {
  const StoredKey({
    required this.dataKey,
    required this.code,
    required this.kind,
  });

  static Future<StoredKey?> fromBytes(List<int>? bytes) async {
    if (bytes == null || bytes.isEmpty) return null;
    try {
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      return StoredKey(
        dataKey: SecretKey(base64Decode(json['key'] as String)),
        code: json['code'] as String,
        kind: CodeKind.values.byName(json['kind'] as String),
      );
    } catch (_) {
      return null;
    }
  }

  final SecretKey dataKey;
  final String code;
  final CodeKind kind;

  Future<List<int>> toBytes() async => utf8.encode(
    jsonEncode({
      'v': 1,
      'key': base64Encode(await dataKey.extractBytes()),
      'code': code,
      'kind': kind.name,
    }),
  );
}

/// Where the phone keeps the backup key under exsy's own lock.
abstract class KeySafe {
  /// Whether what's kept is end-to-end encrypted in the user's Google
  /// backup - a screen lock is set - so it survives a reinstall and moves
  /// to a restored new phone.
  Future<bool> isEndToEndEncrypted();

  Future<StoredKey?> read(String account);

  Future<void> write(String account, StoredKey key);
}

/// Android's Block Store (KeySafe.kt), one entry per Google account.
class BlockStoreKeySafe implements KeySafe {
  static const _channel = MethodChannel('com.shajith.exsy/key_safe');

  bool get _supported => Platform.isAndroid;

  @override
  Future<bool> isEndToEndEncrypted() async =>
      _supported &&
      (await _channel.invokeMethod<bool>('isEndToEndEncryptionAvailable') ??
          false);

  @override
  Future<StoredKey?> read(String account) async {
    if (!_supported) return null;
    return StoredKey.fromBytes(
      await _channel.invokeMethod<Uint8List>('retrieve', {
        'key': await _entry(account),
      }),
    );
  }

  @override
  Future<void> write(String account, StoredKey key) async {
    if (!_supported) return;
    await _channel.invokeMethod<bool>('store', {
      'key': await _entry(account),
      'bytes': Uint8List.fromList(await key.toBytes()),
      // Only into the Google backup when it's end-to-end encrypted there.
      'backUp': await isEndToEndEncrypted(),
    });
  }

  /// "exsy-key-1f3a…": the account's entry, without its address.
  static Future<String> _entry(String account) async {
    final hash = await Sha256().hash(utf8.encode(account.trim().toLowerCase()));
    return 'exsy-key-${hash.bytes.take(8).map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
  }
}
