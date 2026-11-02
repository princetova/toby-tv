import '../domain/download_diagnostics.dart';

enum DownloadTransferPhase { connecting, streaming }

class DownloadTransportFailure {
  const DownloadTransportFailure({required this.code, this.detail});

  final DownloadFailureCode code;
  final String? detail;
}
