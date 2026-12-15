import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../db/app_database.dart';
import '../engine/pos_calculator.dart';
import '../models/models.dart';

class DriveBackupItem {
  final String id;
  final String name;
  final String createdTime;
  final int sizeBytes;

  const DriveBackupItem({
    required this.id,
    required this.name,
    required this.createdTime,
    required this.sizeBytes,
  });
}

class GDriveBackupService {
  // ponytail: direct Drive REST v3 + dart:io gzip avoids heavy googleapis codegen package bloat.
  static const _driveAppDataScope = 'https://www.googleapis.com/auth/drive.appdata';

  final GoogleSignIn _googleSignIn = GoogleSignIn(scopes: [_driveAppDataScope]);

  Future<Map<String, String>> _authHeaders() async {
    var account = _googleSignIn.currentUser ?? await _googleSignIn.signInSilently();
    account ??= await _googleSignIn.signIn();
    if (account == null) {
      throw Exception('Login Google dibatalkan.');
    }
    return account.authHeaders;
  }

  Future<void> signOut() => _googleSignIn.signOut();

  Future<DriveBackupItem> uploadBackup() async {
    final headers = await _authHeaders();
    final jsonStr = await AppDatabase.instance.exportJsonSnapshot();
    final gzBytes = gzip.encode(utf8.encode(jsonStr));
    final stamp = DateTime.now().toIso8601String().replaceAll(RegExp(r'[:.]'), '-');
    final fileName = 'kasir-retail-backup-$stamp.json.gz';

    const boundary = 'kasir_retail_boundary_9911';
    final metaPart = jsonEncode({
      'name': fileName,
      'parents': ['appDataFolder'],
      'mimeType': 'application/gzip',
    });

    final body = <int>[
      ...utf8.encode('--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$metaPart\r\n'),
      ...utf8.encode('--$boundary\r\nContent-Type: application/gzip\r\n\r\n'),
      ...gzBytes,
      ...utf8.encode('\r\n--$boundary--'),
    ];

    final res = await http.post(
      Uri.parse('https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart&fields=id,name,createdTime,size'),
      headers: {
        ...headers,
        'Content-Type': 'multipart/related; boundary=$boundary',
      },
      body: body,
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Gagal mengunggah backup (${res.statusCode}): ${res.body}');
    }

    final parsed = jsonDecode(res.body) as Map<String, dynamic>;
    final cur = await AppDatabase.instance.getSettings();
    await AppDatabase.instance.saveSettings(
      cur.copyWith(lastBackupAt: DateTime.now().millisecondsSinceEpoch),
    );

    return DriveBackupItem(
      id: parsed['id'] as String,
      name: parsed['name'] as String,
      createdTime: (parsed['createdTime'] as String?) ?? '',
      sizeBytes: int.tryParse((parsed['size'] ?? '0').toString()) ?? gzBytes.length,
    );
  }

  Future<List<DriveBackupItem>> listBackups() async {
    final headers = await _authHeaders();
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files', {
      'spaces': 'appDataFolder',
      'orderBy': 'createdTime desc',
      'pageSize': '20',
      'fields': 'files(id,name,createdTime,size)',
    });

    final res = await http.get(uri, headers: headers);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Gagal mengambil daftar backup (${res.statusCode}).');
    }

    final parsed = jsonDecode(res.body) as Map<String, dynamic>;
    final files = (parsed['files'] as List? ?? []).cast<Map<String, dynamic>>();
    return files
        .map((f) => DriveBackupItem(
              id: f['id'] as String,
              name: f['name'] as String,
              createdTime: (f['createdTime'] as String?) ?? '',
              sizeBytes: int.tryParse((f['size'] ?? '0').toString()) ?? 0,
            ))
        .toList();
  }

  Future<void> restoreBackup(String fileId) async {
    final headers = await _authHeaders();
    final res = await http.get(
      Uri.parse('https://www.googleapis.com/drive/v3/files/$fileId?alt=media'),
      headers: headers,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Gagal mengunduh snapshot (${res.statusCode}).');
    }
    String rawJson;
    try {
      rawJson = utf8.decode(gzip.decode(res.bodyBytes));
    } catch (_) {
      rawJson = utf8.decode(res.bodyBytes);
    }
    await AppDatabase.instance.restoreJsonSnapshot(rawJson);
  }

  // --- Offline Fallbacks: Local JSON Backup & CSV Sales Export ---
  Future<void> exportLocalJsonBackup() async {
    final jsonStr = await AppDatabase.instance.exportJsonSnapshot();
    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now().toIso8601String().substring(0, 19).replaceAll(RegExp(r'[:T]'), '-');
    final file = File(p.join(dir.path, 'kasir-retail-backup-$stamp.json'));
    await file.writeAsString(jsonStr, flush: true);
    await Share.shareXFiles([XFile(file.path)], text: 'Backup Lokal KasirRetail POS');
  }

  Future<bool> importLocalJsonBackup() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (result == null || result.files.single.path == null) return false;
    final raw = await File(result.files.single.path!).readAsString();
    await AppDatabase.instance.restoreJsonSnapshot(raw);
    return true;
  }

  Future<void> shareSalesCsv(List<TransactionRecord> txs) async {
    final csv = buildSalesCsv(txs);
    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now().toIso8601String().substring(0, 10);
    final file = File(p.join(dir.path, 'laporan-penjualan-$stamp.csv'));
    await file.writeAsString(csv, flush: true);
    await Share.shareXFiles([XFile(file.path)], text: 'Laporan Penjualan KasirRetail');
  }
}
