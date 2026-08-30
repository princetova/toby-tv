import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

abstract interface class ConnectivityStatusGateway {
  Future<bool> isOnline();
  Stream<bool> watch();
}

class DeviceConnectivityStatusGateway implements ConnectivityStatusGateway {
  DeviceConnectivityStatusGateway(this._connectivity);

  final Connectivity _connectivity;

  bool _hasNetworkInterface(List<ConnectivityResult> results) =>
      results.isNotEmpty && !results.contains(ConnectivityResult.none);

  @override
  Future<bool> isOnline() async =>
      _hasNetworkInterface(await _connectivity.checkConnectivity());

  @override
  Stream<bool> watch() async* {
    try {
      await for (final results in _connectivity.onConnectivityChanged) {
        yield _hasNetworkInterface(results);
      }
    } catch (_) {
      // Authentication still performs its normal Firebase/API check when the
      // platform connectivity channel is unavailable.
    }
  }
}

final connectivityStatusGatewayProvider = Provider<ConnectivityStatusGateway>(
  (_) => DeviceConnectivityStatusGateway(Connectivity()),
);

final onlineStatusProvider = StreamProvider<bool>((ref) async* {
  final gateway = ref.watch(connectivityStatusGatewayProvider);
  yield await gateway.isOnline();
  yield* gateway.watch();
});
