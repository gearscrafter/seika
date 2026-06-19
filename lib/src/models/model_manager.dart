import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../exceptions.dart';
import 'model_info.dart';
import 'download_progress.dart';

/// Manages the lifecycle of a downloadable ONNX model on-device.
///
/// Example:
/// ```dart
/// final manager = SeikaModelManager();
///
/// if (!await manager.isAvailable()) {
///   await for (final p in manager.download()) {
///     print('${(p.fraction * 100).toStringAsFixed(0)}%');
///   }
/// }
/// final path = await manager.localPath();
/// ```
class SeikaModelManager {
  final SeikaModelInfo info;

  const SeikaModelManager({this.info = SeikaModelInfo.lama});

  Future<String> localPath() async {
    final dir = await getApplicationDocumentsDirectory();
    return '${dir.path}/seika/${info.version}.onnx';
  }

  Future<bool> isAvailable() async {
    final path = await localPath();
    final file = File(path);
    if (!await file.exists()) return false;
    return _verifyChecksum(file);
  }

  /// Returns file size in bytes, or 0 if the model is not downloaded.
  Future<int> localFileSize() async {
    final path = await localPath();
    final file = File(path);
    if (!await file.exists()) return 0;
    return file.length();
  }

  // ---------------------------------------------------------------
  // Download
  // ---------------------------------------------------------------

  /// Downloads the model and yields [SeikaDownloadProgress] events.
  ///
  /// Throws:
  /// - [SeikaModelDownloadException] on HTTP errors.
  /// - [SeikaModelCorruptException] if checksum verification fails.
  ///
  /// The stream completes with a final [SeikaDownloadProgress.complete]
  /// event once the file is verified and ready.
  Stream<SeikaDownloadProgress> download() async* {
    final path = await localPath();
    final file = File(path);
    await file.parent.create(recursive: true);

    final tempFile = File('$path.tmp');

    try {
      final request = http.Request('GET', Uri.parse(info.url));
      final response = await request.send();

      if (response.statusCode != 200) {
        throw SeikaModelDownloadException(response.statusCode);
      }

      final total = response.contentLength ?? 0;
      int received = 0;
      final sink = tempFile.openWrite();

      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        yield SeikaDownloadProgress(bytesReceived: received, bytesTotal: total);
      }
      await sink.close();

      if (!await _verifyChecksum(tempFile)) {
        await tempFile.delete();
        throw const SeikaModelCorruptException();
      }

      await tempFile.rename(path);
      yield const SeikaDownloadProgress.complete();
    } catch (_) {
      if (await tempFile.exists()) await tempFile.delete();
      rethrow;
    }
  }

  /// Deletes the local model file to reclaim storage.
  Future<void> delete() async {
    final path = await localPath();
    final file = File(path);
    if (await file.exists()) await file.delete();
  }

  Future<bool> _verifyChecksum(File file) async {
    final bytes = await file.readAsBytes();
    final digest = sha256.convert(bytes);
    return digest.toString() == info.sha256;
  }
}
