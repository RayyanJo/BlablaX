import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../constants/app_constants.dart';
import '../storage/secure_storage_service.dart';

/// Connection states exposed to the UI / providers.
enum SocketConnectionState {
  disconnected,
  connecting,
  connected,
  reconnecting,
  error,
}

/// Socket.io wrapper for BlablaX realtime events (messages, presence,
/// typing indicators, AI streaming). No fake data is emitted here — events
/// only arrive from the server.
class SocketService {
  SocketService({SecureStorageService? secureStorage})
      : _secureStorage = secureStorage ?? SecureStorageService();

  final SecureStorageService _secureStorage;
  io.Socket? _socket;
  final _stateController =
      StreamController<SocketConnectionState>.broadcast();
  SocketConnectionState _state = SocketConnectionState.disconnected;

  Stream<SocketConnectionState> get connectionState => _stateController.stream;
  SocketConnectionState get currentState => _state;
  bool get isConnected => _socket?.connected ?? false;

  void _setState(SocketConnectionState next) {
    _state = next;
    if (!_stateController.isClosed) _stateController.add(next);
  }

  /// Connects with the stored access token as auth. Safe to call twice:
  /// an already-connected socket is left alone.
  Future<void> connect() async {
    if (_socket?.connected ?? false) return;
    _setState(SocketConnectionState.connecting);
    final token = await _secureStorage.readAccessToken();
    _socket = io.io(
      ApiConfig.wsUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .enableAutoConnect()
          .enableReconnection()
          .setAuth({'token': token})
          .build(),
    );
    _socket!
      ..onConnect((_) => _setState(SocketConnectionState.connected))
      ..onDisconnect((_) => _setState(SocketConnectionState.disconnected))
      ..onReconnectAttempt(
          (_) => _setState(SocketConnectionState.reconnecting))
      ..onReconnect((_) => _setState(SocketConnectionState.connected))
      ..onConnectError((_) => _setState(SocketConnectionState.error))
      ..onError((_) => _setState(SocketConnectionState.error));
    _socket!.connect();
  }

  void disconnect() {
    _socket?.disconnect();
    _setState(SocketConnectionState.disconnected);
  }

  void emit(String event, [dynamic data]) {
    _socket?.emit(event, data);
  }

  void on(String event, void Function(dynamic data) handler) {
    _socket?.on(event, handler);
  }

  void off(String event, [void Function(dynamic data)? handler]) {
    if (handler == null) {
      _socket?.off(event);
    } else {
      _socket?.off(event, handler);
    }
  }

  void dispose() {
    _socket?.dispose();
    _socket = null;
    _stateController.close();
  }
}
