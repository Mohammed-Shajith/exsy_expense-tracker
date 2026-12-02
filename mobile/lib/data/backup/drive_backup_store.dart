import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// The backup file as Drive has it.
class RemoteBackup {
  const RemoteBackup({
    required this.id,
    required this.modifiedAt,
    required this.sizeBytes,
  });

  final String id;
  final DateTime modifiedAt;
  final int sizeBytes;
}

/// Something went wrong talking to where backups are kept.
class BackupStoreException implements Exception {
  const BackupStoreException(this.message, {this.statusCode});

  final String message;

  /// The HTTP status Drive answered with, if it answered.
  final int? statusCode;

  @override
  String toString() => message;
}

/// Where the backup file lives: one file, replaced each time.
abstract class BackupStore {
  Future<RemoteBackup?> find();

  Future<Uint8List> download(String id);

  /// Uploads [bytes] over the file [replacing], or as a new file.
  Future<RemoteBackup> upload(Uint8List bytes, {String? replacing});
}

/// The backup in the user's own Google Drive, in exsy's app folder - hidden
/// from the Drive app, and the only part of Drive exsy can see. Talks to
/// Drive's REST API with the signed-in user's access token.
class DriveBackupStore implements BackupStore {
  DriveBackupStore({required this.accessToken, http.Client? client})
    : _http = client ?? http.Client();

  /// A token for the Drive app-folder scope; given `refresh: true`, a new
  /// one (the old one was refused).
  final Future<String> Function({bool refresh}) accessToken;
  final http.Client _http;

  static const fileName = 'exsy-backup.json.gz';
  static const _fields = 'id,modifiedTime,size';

  @override
  Future<RemoteBackup?> find() async {
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files', {
      'spaces': 'appDataFolder',
      'q': "name = '$fileName' and trashed = false",
      'fields': 'files($_fields)',
      'orderBy': 'modifiedTime desc',
      'pageSize': '1',
    });
    final response = await _send(
      (token) => _http.get(uri, headers: _auth(token)),
    );
    final files =
        (jsonDecode(response.body) as Map<String, dynamic>)['files']
            as List<dynamic>? ??
        const [];
    return files.isEmpty ? null : _parse(files.first as Map<String, dynamic>);
  }

  /// The account owner's name as Google has it - for the greeting. Drive's
  /// account info needs no more permission than the app folder.
  Future<String?> displayName() async {
    final uri = Uri.https('www.googleapis.com', '/drive/v3/about', {
      'fields': 'user(displayName)',
    });
    final response = await _send(
      (token) => _http.get(uri, headers: _auth(token)),
    );
    final user =
        (jsonDecode(response.body) as Map<String, dynamic>)['user']
            as Map<String, dynamic>?;
    final name = (user?['displayName'] as String?)?.trim();
    return name == null || name.isEmpty ? null : name;
  }

  @override
  Future<Uint8List> download(String id) async {
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files/$id', {
      'alt': 'media',
    });
    final response = await _send(
      (token) => _http.get(uri, headers: _auth(token)),
    );
    return response.bodyBytes;
  }

  @override
  Future<RemoteBackup> upload(Uint8List bytes, {String? replacing}) async {
    final http.Response response;
    if (replacing != null) {
      final uri = Uri.https(
        'www.googleapis.com',
        '/upload/drive/v3/files/$replacing',
        {'uploadType': 'media', 'fields': _fields},
      );
      response = await _send(
        (token) => _http.patch(
          uri,
          headers: {..._auth(token), 'Content-Type': 'application/gzip'},
          body: bytes,
        ),
      );
    } else {
      final uri = Uri.https('www.googleapis.com', '/upload/drive/v3/files', {
        'uploadType': 'multipart',
        'fields': _fields,
      });
      const boundary = 'exsy-backup-boundary';
      final metadata = jsonEncode({
        'name': fileName,
        'parents': ['appDataFolder'],
        'mimeType': 'application/gzip',
      });
      final body = BytesBuilder()
        ..add(
          utf8.encode(
            '--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$metadata\r\n',
          ),
        )
        ..add(
          utf8.encode('--$boundary\r\nContent-Type: application/gzip\r\n\r\n'),
        )
        ..add(bytes)
        ..add(utf8.encode('\r\n--$boundary--'));
      final payload = body.toBytes();
      response = await _send(
        (token) => _http.post(
          uri,
          headers: {
            ..._auth(token),
            'Content-Type': 'multipart/related; boundary=$boundary',
          },
          body: payload,
        ),
      );
    }
    return _parse(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// Sends [request]; when Drive refuses the token (expired), once more with
  /// a fresh one.
  Future<http.Response> _send(
    Future<http.Response> Function(String token) request,
  ) async {
    var response = await request(await accessToken());
    if (response.statusCode == 401)
      response = await request(await accessToken(refresh: true));
    if (response.statusCode >= 300) {
      throw BackupStoreException(
        'Google Drive answered ${response.statusCode}: ${_reason(response.body)}',
        statusCode: response.statusCode,
      );
    }
    return response;
  }

  static Map<String, String> _auth(String token) => {
    'Authorization': 'Bearer $token',
  };

  static String _reason(String body) {
    try {
      final error = (jsonDecode(body) as Map<String, dynamic>)['error'];
      if (error is Map<String, dynamic>) return '${error['message']}';
    } catch (_) {}
    return body.length > 200 ? body.substring(0, 200) : body;
  }

  static RemoteBackup _parse(Map<String, dynamic> file) => RemoteBackup(
    id: file['id'] as String,
    modifiedAt:
        DateTime.tryParse(file['modifiedTime'] as String? ?? '') ??
        DateTime.now(),
    sizeBytes: int.tryParse('${file['size'] ?? ''}') ?? 0,
  );
}
