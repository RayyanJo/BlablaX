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

  /// No real websocket URL is configured (`BLABLAX_WS_URL` missing or
  /// still the `api.blablax.example` placeholder). The socket is never
  /// dialled in this state — the UI shows an honest "not set up"
  /// banner and the realtime service falls back to REST polling
  /// instead of silently pretending to be live.
  misconfigured,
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
  ///
  /// The auth is a *function*, not a snapshot: socket.io calls it on
  /// every handshake, including automatic reconnects, so a token that
  /// was refreshed (see [TokenRefresh]) is picked up instead of the
  /// stale token captured when the socket was created — otherwise a
  /// reconnect after the 15-minute access-token expiry would fail auth
  /// forever. A storage failure resolves to an empty token; the server
  /// then rejects the handshake and the socket reports an error.
  Future<void> connect() async {
    if (_socket?.connected ?? false) return;
    // Never dial the placeholder host: a missing or dummy
    // `BLABLAX_WS_URL` reports `misconfigured` so the UI can say so
    // honestly (and the realtime service can poll REST instead).
    if (!ApiConfig.wsConfigured) {
      _setState(SocketConnectionState.misconfigured);
      return;
    }
    _setState(SocketConnectionState.connecting);
    _socket = io.io(
      ApiConfig.wsUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .enableAutoConnect()
          .enableReconnection()
          .setAuthFn((callback) async {
            try {
              final String? token =
                  await _secureStorage.readAccessToken();
              callback(<String, dynamic>{'token': token ?? ''});
            } catch (_) {
              callback(<String, dynamic>{'token': ''});
            }
          })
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
