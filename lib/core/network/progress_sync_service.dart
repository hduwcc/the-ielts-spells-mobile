import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import '../services/auth_service.dart';
import 'api_client.dart';

/// No HTTP when the outbox is empty; retries persisted work on reconnect/resume.
class ProgressSyncService with WidgetsBindingObserver {
  ProgressSyncService._();
  static final instance = ProgressSyncService._();
  Timer? _timer;
  StreamSubscription<List<ConnectivityResult>>? _connectivity;
  bool _started = false;
  bool _active = true;

  void start() {
    if (_started || AuthService.isTestEnvironment) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _connectivity = Connectivity().onConnectivityChanged.listen((results) {
      if (!results.contains(ConnectivityResult.none)) _sync();
    });
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _sync());
    _sync();
  }

  void _sync() {
    if (_started && _active && AuthService.isAuthenticated) {
      unawaited(ApiClient.syncPendingOfflineProgress().catchError((Object _) {
        // Storage errors retain the outbox; the next event retries it.
      }));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (_active) _sync();
  }

  void stop() {
    if (!_started) return;
    _started = false;
    _timer?.cancel();
    unawaited(_connectivity?.cancel());
    WidgetsBinding.instance.removeObserver(this);
  }
}
