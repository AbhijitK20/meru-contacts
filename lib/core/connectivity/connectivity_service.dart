import 'package:connectivity_plus/connectivity_plus.dart';

class ConnectivityService {
  const ConnectivityService();

  Future<bool> isOnline() async {
    final results = await Connectivity().checkConnectivity();
    return results.any((result) => result != ConnectivityResult.none);
  }

  Stream<bool> get onlineChanges {
    return Connectivity().onConnectivityChanged.map(
          (results) => results.any((result) => result != ConnectivityResult.none),
        );
  }
}
