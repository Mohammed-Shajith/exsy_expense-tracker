import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'backup_snapshot.dart';

/// Who made a spare code: exsy (random, typed back forgivingly) or the user
/// (kept exactly as they typed it, but for the ends).
enum CodeKind { exsy, own }

enum CodeStrength { tooShort, weak, okay, strong }

/// The spare code that opens a backup under exsy's own lock.
class SpareCode {
  SpareCode._();

  /// Crockford's base 32: no I, L, O or U, so nothing reads as something else.
  static const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

  /// A new code from exsy: 25 random characters (125 bits) in fives -
  /// "K7Q2M-4XD9P-LB3TF-8WNVR-Q2JHC".
  static String generate([Random? random]) {
    final r = random ?? Random.secure();
    final chars = [
      for (var i = 0; i < 25; i++) _alphabet[r.nextInt(_alphabet.length)],
    ];
    return [for (var g = 0; g < 5; g++) chars.sublist(g * 5, g * 5 + 5).join()]
        .join('-');
  }

  /// What a code is matched by: exsy's ignoring case, spaces and dashes,
  /// and reading O as 0 and I or L as 1; the user's own as typed.
  static String normalize(String code, CodeKind kind) {
    if (kind == CodeKind.own) return code.trim();
    return code
        .toUpperCase()
        .replaceAll(RegExp(r'[\s\-]'), '')
        .replaceAll('O', '0')
        .replaceAll(RegExp('[IL]'), '1');
  }

  static final _repeats = RegExp(r'(.)\1{3,}');
  static const _sequences = [
    '0123456789',
    'abcdefghijklmnopqrstuvwxyz',
    'qwertyuiop',
    'asdfghjkl',
    'zxcvbnm',
  ];
  static const _common = [
    'password',
    'passw0rd',
    'iloveyou',
    'welcome',
    'letmein',
    'admin',
    'exsy',
  ];

  /// How hard a code the user made is to guess. Twelve characters with
  /// letters and numbers is enough; four words, or sixteen characters of
  /// three kinds, is strong.
  static CodeStrength strengthOf(String code) {
    final c = code.trim();
    if (c.length < 12) return CodeStrength.tooShort;
    final lower = c.toLowerCase();
    final predictable =
        _repeats.hasMatch(c) ||
        _common.any(lower.contains) ||
        _sequences.any((s) => _hasRun(lower, s, 5));
    if (predictable) return CodeStrength.weak;
    final words = c
        .split(RegExp(r'[\s\-_.,]+'))
        .where((w) => w.length >= 3)
        .length;
    final kinds = [
      RegExp('[a-z]').hasMatch(c),
      RegExp('[A-Z]').hasMatch(c),
      RegExp(r'\d').hasMatch(c),
      RegExp(r'[^A-Za-z0-9]').hasMatch(c),
    ].where((k) => k).length;
    final letters = RegExp('[A-Za-z]').hasMatch(c);
    final digits = RegExp(r'\d').hasMatch(c);
    if ((words >= 4 && c.length >= 16) || (c.length >= 16 && kinds >= 3))
      return CodeStrength.strong;
    if ((letters && digits) || words >= 3) return CodeStrength.okay;
    return CodeStrength.weak;
  }

  static bool isStrongEnough(String code) =>
      strengthOf(code).index >= CodeStrength.okay.index;

  static bool _hasRun(String text, String sequence, int length) {
    for (var i = 0; i + length <= sequence.length; i++) {
      if (text.contains(sequence.substring(i, i + length))) return true;
    }
    return false;
  }
}

/// The spare code didn't open the backup.
class WrongSpareCode implements Exception {
  const WrongSpareCode();
}

/// The backup's data key, locked with the spare code: a salt and the slow
/// derivation's settings, and the key sealed with what it derived. Goes in
/// every locked backup file; worthless without the code.
class LockEnvelope {
  const LockEnvelope({
    required this.kind,
    required this.salt,
    required this.nonce,
    required this.cipherText,
    required this.mac,
    this.memory = 19456,
    this.iterations = 2,
    this.parallelism = 1,
  });

  factory LockEnvelope.fromJson(Map<String, dynamic> json) => LockEnvelope(
    kind: CodeKind.values.byName(json['kind'] as String),
    salt: base64Decode(json['salt'] as String),
    nonce: base64Decode(json['nonce'] as String),
    cipherText: base64Decode(json['key'] as String),
    mac: base64Decode(json['mac'] as String),
    memory: json['memory'] as int,
    iterations: json['iterations'] as int,
    parallelism: json['parallelism'] as int,
  );

  final CodeKind kind;
  final List<int> salt;
  final List<int> nonce;
  final List<int> cipherText;
  final List<int> mac;

  /// Argon2id's cost: 19 MiB, two passes - OWASP's minimum; about a second
  /// on a phone, so guessing a code is slow.
  final int memory;
  final int iterations;
  final int parallelism;

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'kdf': 'argon2id',
    'memory': memory,
    'iterations': iterations,
    'parallelism': parallelism,
    'salt': base64Encode(salt),
    'nonce': base64Encode(nonce),
    'key': base64Encode(cipherText),
    'mac': base64Encode(mac),
  };
}

/// The encryption behind exsy's own lock: a random data key encrypts the
/// backup (AES-256-GCM); the spare code, stretched by Argon2id, locks the
/// data key.
class BackupCrypto {
  BackupCrypto._();

  static final _aes = AesGcm.with256bits();

  static Future<SecretKey> newDataKey() => _aes.newSecretKey();

  static Future<LockEnvelope> lockKey(
    SecretKey dataKey,
    String code,
    CodeKind kind,
  ) async {
    final salt = _aes.newNonce() + _aes.newNonce().sublist(0, 4);
    final template = LockEnvelope(
      kind: kind,
      salt: salt,
      nonce: const [],
      cipherText: const [],
      mac: const [],
    );
    final box = await _aes.encrypt(
      await dataKey.extractBytes(),
      secretKey: await _codeKey(code, template),
    );
    return LockEnvelope(
      kind: kind,
      salt: salt,
      nonce: box.nonce,
      cipherText: box.cipherText,
      mac: box.mac.bytes,
      memory: template.memory,
      iterations: template.iterations,
      parallelism: template.parallelism,
    );
  }

  /// The data key, if [code] is the one it was locked with; else throws
  /// [WrongSpareCode].
  static Future<SecretKey> unlockKey(LockEnvelope envelope, String code) async {
    try {
      final bytes = await _aes.decrypt(
        SecretBox(
          envelope.cipherText,
          nonce: envelope.nonce,
          mac: Mac(envelope.mac),
        ),
        secretKey: await _codeKey(code, envelope),
      );
      return SecretKey(bytes);
    } on SecretBoxAuthenticationError {
      throw const WrongSpareCode();
    }
  }

  static Future<SecretKey> _codeKey(String code, LockEnvelope envelope) {
    return Argon2id(
      memory: envelope.memory,
      iterations: envelope.iterations,
      parallelism: envelope.parallelism,
      hashLength: 32,
    ).deriveKey(
      secretKey: SecretKey(
        utf8.encode(SpareCode.normalize(code, envelope.kind)),
      ),
      nonce: envelope.salt,
    );
  }

  static Future<Map<String, String>> seal(
    SecretKey key,
    List<int> plain,
  ) async {
    final box = await _aes.encrypt(plain, secretKey: key);
    return {
      'nonce': base64Encode(box.nonce),
      'data': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    };
  }

  /// Throws [WrongSpareCode] when [key] isn't the one it was sealed with.
  static Future<List<int>> open(
    SecretKey key,
    Map<String, dynamic> sealed,
  ) async {
    try {
      return await _aes.decrypt(
        SecretBox(
          base64Decode(sealed['data'] as String),
          nonce: base64Decode(sealed['nonce'] as String),
          mac: Mac(base64Decode(sealed['mac'] as String)),
        ),
        secretKey: key,
      );
    } on SecretBoxAuthenticationError {
      throw const WrongSpareCode();
    }
  }
}

/// A backup file as read from Drive: open as it is (Google's lock), or
/// locked with exsy's.
sealed class BackupFile {
  const BackupFile();

  /// The newest layout this exsy reads.
  static const format = 2;

  /// The file for [snapshot]: as it is, or - given exsy's lock's [key] and
  /// [envelope] - sealed, with the envelope beside it.
  static Future<Uint8List> write(
    BackupSnapshot snapshot, {
    SecretKey? key,
    LockEnvelope? envelope,
  }) async {
    final plain = snapshot.encode();
    if (key == null || envelope == null) return plain;
    final json = jsonEncode({
      'app': 'exsy',
      'format': format,
      'lock': 'exsy',
      'exportedAt': snapshot.exportedAt.toUtc().toIso8601String(),
      'envelope': envelope.toJson(),
      'payload': await BackupCrypto.seal(key, plain),
    });
    return Uint8List.fromList(gzip.encode(utf8.encode(json)));
  }

  /// Reads a backup file. Throws [FormatException] for anything that isn't
  /// one, or one from a newer exsy.
  static BackupFile read(List<int> bytes) {
    final map = BackupSnapshot.parse(bytes);
    if (map['lock'] == null) return OpenBackup(BackupSnapshot.fromMap(map));
    final version = map['format'];
    if (map['lock'] != 'exsy' || version is! int || version > format) {
      throw FormatException(
        'Locked in a way this exsy can\'t open (format $version) - update exsy to restore it',
      );
    }
    return LockedBackup(
      envelope: LockEnvelope.fromJson(
        (map['envelope'] as Map).cast<String, dynamic>(),
      ),
      payload: (map['payload'] as Map).cast<String, dynamic>(),
    );
  }
}

class OpenBackup extends BackupFile {
  const OpenBackup(this.snapshot);

  final BackupSnapshot snapshot;
}

class LockedBackup extends BackupFile {
  const LockedBackup({required this.envelope, required this.payload});

  final LockEnvelope envelope;
  final Map<String, dynamic> payload;

  /// The records, with the data key; throws [WrongSpareCode] for another key.
  Future<BackupSnapshot> unlock(SecretKey key) async =>
      BackupSnapshot.decode(await BackupCrypto.open(key, payload));
}
