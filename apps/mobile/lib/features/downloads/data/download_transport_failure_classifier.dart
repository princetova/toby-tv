import 'download_transport_failure.dart';
import 'download_transport_failure_classifier_stub.dart'
    if (dart.library.io) 'download_transport_failure_classifier_io.dart'
    as platform;

DownloadTransportFailure classifyDownloadTransportFailure(
  Object error, {
  required DownloadTransferPhase phase,
}) => platform.classifyDownloadTransportFailure(error, phase: phase);
