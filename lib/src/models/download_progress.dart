/// A snapshot of model download progress emitted by
/// [SeikaModelManager.download].
/// Progress event emitted by [SeikaModelManager.download].
class SeikaDownloadProgress {
  final int bytesReceived;
  final int bytesTotal;
  final bool isComplete;

  const SeikaDownloadProgress({
    required this.bytesReceived,
    required this.bytesTotal,
    this.isComplete = false,
  });

  const SeikaDownloadProgress.complete()
    : bytesReceived = 0,
      bytesTotal = 0,
      isComplete = true;

  double get progress => bytesTotal > 0 ? bytesReceived / bytesTotal : 0.0;
  double get fraction => progress;

  String get mbString {
    final rx = (bytesReceived / 1e6).toStringAsFixed(1);
    final tot = bytesTotal > 0 ? (bytesTotal / 1e6).toStringAsFixed(0) : '?';
    return '$rx / $tot MB';
  }
}
