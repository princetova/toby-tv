import 'download_transport_failure.dart';
import 'download_transport_failure_classifier_base.dart';

DownloadTransportFailure classifyDownloadTransportFailure(
  Object error, {
  required DownloadTransferPhase phase,
}) => classifyCommonDownloadTransportFailure(error, phase: phase);
