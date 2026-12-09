import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/socket_service.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../settings/data/sound_service.dart';
import '../../data/models/message.dart';
import 'chat_provider.dart';

/// The single shared socket client. Reused everywhere — never create a
/// second socket connection.
final socketServiceProvider = Provider<SocketService>((ref) {
  return SocketService();
});

final realtimeChatProvider = Provider<RealtimeChatService>((ref) {
  return RealtimeChatService(ref);
});

/// The socket's connection state, for the connection banner (item 6).
/// Starts `disconnected` (never attempted) — the banner stays hidden
/// until a connection has actually been tried.
final socketConnectionStateProvider =
    StateProvider<SocketConnectionState>((ref) {
  return SocketConnectionState.disconnected;
});

/// True while the REST polling fallback is running (socket down). The
/// banner uses it to tell "never attempted" apart from "dropped".
final socketPollingProvider = StateProvider<bool>((ref) => false);

/// Wires the realtime socket to the chat providers (Phase 1 batch A #6):
///
/// - sends `typing` `{conversationId, typing}` while the user types in
///   the composer (debounced: `true` on first keystroke, `false` after
///   ~3 s idle and on send);
/// - listens for `typing` events and updates [typingUsersProvider],
///   clearing a user after 5 s without a refresh;
/// - listens for `presence` events and updates [presenceProvider];
/// - applies live `message:new` / `message:edited` / `message:deleted` /
///   `message:reaction` events to the open conversation's [ChatNotifier].
///
/// The service is global (one socket), while the chat screen tells it
/// which conversation is currently open via [openConversation] so
/// `typing` events that carry no `conversationId` can still be routed.
/// Whether an incoming message should play the received ding (fix
/// round, 2026-12-09). Pure so it can be unit-tested without a socket
/// or a container:
///
/// - never when the message's conversation is open on screen (the
///   message already appears live there);
/// - never when the signed-in user is unknown/empty — an unknown user
///   id must not be read as "someone else sent it";
/// - never for the user's own messages (e.g. a socket echo of a send
///   from this device).
bool shouldPlayReceivedDing({
  required String conversationId,
  required String? openConversationId,
  required String currentUserId,
  required String senderId,
}) {
  if (conversationId == openConversationId) return false;
  if (currentUserId.isEmpty) return false;
  return senderId != currentUserId;
}

class RealtimeChatService {
  RealtimeChatService(this._ref,
      {this.pollInterval = const Duration(seconds: 5)});

  final Ref _ref;

  /// REST polling cadence while the socket is down (item 6). Five
  /// seconds in production; tests override it with a short interval.
  final Duration pollInterval;

  SocketService get _socket => _ref.read(socketServiceProvider);

  /// True once the connection-state stream listener is attached.
  /// Only the *stream* listener is once-only: it must attach before
  /// connecting, because the broadcast stream drops events emitted
  /// before a listener attaches. The socket event handlers below are
  /// NOT once-only — see [_subscribeSocketEvents].
  bool _listeningToConnectionState = false;
  String? _openConversationId;

  /// The conversation currently open on screen, if any. Null once the
  /// chat is closed — the reconnect handler below must only ever
  /// re-join this conversation, never a stale one.
  String? get openConversationId => _openConversationId;

  /// The conversation whose room the socket has joined on the *current*
  /// connection. Socket.IO rooms are per-connection: a reconnect drops
  /// membership, so the room must be re-joined on every connect.
  String? _joinedConversationId;

  /// The room joined on the current connection, if any. Null when the
  /// socket is not in a room (never joined, left, or disconnected).
  String? get joinedConversationId => _joinedConversationId;
  String _currentUserId = '';

  /// Timers that clear a typing user after 5 s without a refresh,
  /// keyed by "$conversationId:$userId".
  final Map<String, Timer> _typingExpiryTimers = <String, Timer>{};

  /// Timer that sends `typing: false` after ~3 s of no keystrokes.
  Timer? _typingIdleTimer;

  /// Whether a `typing: true` is currently outstanding for the open
  /// conversation, so we only emit `true` on the transition.
  bool _typingSent = false;

  /// Connects the socket and registers the event handlers. Safe to call
  /// on every chat open.
  ///
  /// The two subscriptions have OPPOSITE ordering requirements — mixing
  /// them up was the live-refresh bug (fix round 2, item 1):
  ///
  /// - the connection-state *stream* listener attaches BEFORE
  ///   connecting: [SocketService.connect] returns before the handshake
  ///   completes, and the broadcast connectionState stream drops events
  ///   emitted before a listener attaches. Subscribing after connect()
  ///   loses a fast 'connected' event — then the room is never joined
  ///   and polling never starts, and an open chat silently stops
  ///   receiving live messages until it is reopened.
  /// - the socket *event* handlers (`message:new`, …) attach AFTER
  ///   connecting: [SocketService.on] is `_socket?.on(…)` — a silent
  ///   no-op while no socket exists yet — and [SocketService.connect]
  ///   is what creates the socket. The old code registered the handlers
  ///   before connect(), when `_socket` was still null, so every one
  ///   of them was dropped; a once-only flag then prevented any later
  ///   re-registration. The room join still worked (it runs after
  ///   connect, when the socket exists), so the server treated the user
  ///   as "viewing" the chat and suppressed its pushes — while the
  ///   client had no listener for the `message:new` events the server
  ///   kept sending into the room. An incoming message therefore never
  ///   rendered until exit/re-enter refetched via REST. The polling
  ///   fallback never saved it either: it only runs while the socket
  ///   is down, and the socket was connected.
  Future<void> ensureConnected() async {
    if (!_listeningToConnectionState) {
      _listeningToConnectionState = true;
      _socket.connectionState.listen(_onConnectionState);
    }
    await _socket.connect();
    // The socket exists from here on (unless misconfigured, in which
    // case `on`/`off` stay silent no-ops and polling takes over).
    _subscribeSocketEvents();
    _ref.read(socketConnectedProvider.notifier).state = _socket.isConnected;
    // Reconcile: if the socket is already connected (fast handshake,
    // or a previous screen connected it), the 'connected' event fired
    // before anyone could listen — drive the connected branch from
    // the current state instead of trusting the event.
    if (_socket.isConnected) {
      _ref.read(socketConnectionStateProvider.notifier).state =
          SocketConnectionState.connected;
      _stopPolling();
      _emitJoin();
    }
  }

  /// (Re-)attaches the socket event handlers to the CURRENT socket
  /// ([SocketService.connect] creates the socket, and a later connect
  /// after a drop creates a new one — handlers registered on a previous
  /// socket instance never carry over). Idempotent: each `off` first
  /// removes any previous registration, so a second attach (reconnect,
  /// re-open) can never double-fire a handler — socket.io's `on`
  /// appends without dedup, and a doubled `message:new` handler would
  /// append every incoming message twice. Called after every connect
  /// (see [ensureConnected]) and on every 'connected' event (see
  /// [_onConnectionState]), so a socket that is (re)created at any
  /// point always ends up with its handlers.
  void _subscribeSocketEvents() {
    _socket.off('message:new');
    _socket.on('message:new', _onMessageNew);
    _socket.off('message:edited');
    _socket.on('message:edited', _onMessageEdited);
    _socket.off('message:deleted');
    _socket.on('message:deleted', _onMessageDeleted);
    _socket.off('message:reaction');
    _socket.on('message:reaction', _onMessageReaction);
    _socket.off('messages:offline');
    _socket.on('messages:offline', _onMessagesOffline);
    _socket.off('typing');
    _socket.on('typing', _onTyping);
    _socket.off('presence');
    _socket.on('presence', _onPresence);
  }

  /// Socket state changes, from the listener registered in
  /// [ensureConnected]: mirrors the state to the providers the UI
  /// reads, re-joins the open room on (re)connect, and runs the REST
  /// polling fallback (item 6) while the socket is down.
  void _onConnectionState(SocketConnectionState state) {
    if (_disposed) return;
    _ref.read(socketConnectedProvider.notifier).state =
        state == SocketConnectionState.connected;
    _ref.read(socketConnectionStateProvider.notifier).state = state;
    if (state == SocketConnectionState.connected) {
      _stopPolling();
      // A (re)connect may have (re)created the socket — re-attach the
      // event handlers to the current instance (idempotent: off then
      // on, see [_subscribeSocketEvents]).
      _subscribeSocketEvents();
      // (Re-)join the open room: rooms are per-connection, so a
      // reconnect silently drops membership otherwise.
      _emitJoin();
    } else if (state == SocketConnectionState.disconnected ||
        state == SocketConnectionState.error ||
        state == SocketConnectionState.misconfigured) {
      _joinedConversationId = null;
      _startPolling();
    }
    // connecting / reconnecting: the handshake is in flight — neither
    // join (no connection yet) nor poll (the socket may connect any
    // moment; the connected event that follows does the join).
  }

  /// REST polling fallback (item 6): while the socket is down, the
  /// open conversation's messages and the conversation list are
  /// re-fetched from REST every [pollInterval] so the UI keeps moving
  /// instead of freezing with no signal. Stops the moment the socket
  /// reconnects.
  Timer? _pollTimer;

  /// True once [dispose] ran: timers and listeners stop touching the
  /// (possibly disposed) container after this.
  bool _disposed = false;

  /// Whether the polling fallback is currently running.
  bool get isPolling => _pollTimer != null;

  void _startPolling() {
    if (_pollTimer != null || _disposed) return;
    _ref.read(socketPollingProvider.notifier).state = true;
    _pollTimer = Timer.periodic(pollInterval, (_) => unawaited(_pollOnce()));
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    if (!_disposed) {
      _ref.read(socketPollingProvider.notifier).state = false;
    }
  }

  /// One poll tick: silently refresh the open conversation (if any)
  /// and the conversation list. Silent refreshes never flash a
  /// loading state and never throw — a dead server just leaves the
  /// last good data on screen until the next tick.
  Future<void> _pollOnce() async {
    if (_disposed || _socket.isConnected) return;
    try {
      final String? openId = _openConversationId;
      if (openId != null) {
        await _ref
            .read(messagesProvider(openId).notifier)
            .refreshSilently();
      }
      await _ref.read(conversationsProvider.notifier).refreshSilently();
    } catch (_) {
      // The container may be gone (tests) or a provider read failed:
      // polling is best-effort and must never crash the app.
    }
  }

  /// Stops polling and cancels typing timers. Call when the owning
  /// container is disposed (tests); the app-wide provider lives for
  /// the app's lifetime, where a reconnect stops polling instead.
  void dispose() {
    _disposed = true;
    _stopPolling();
    _typingIdleTimer?.cancel();
    _typingIdleTimer = null;
    for (final Timer timer in _typingExpiryTimers.values) {
      timer.cancel();
    }
    _typingExpiryTimers.clear();
  }

  /// Joins the open conversation's room on the current connection
  /// (`conversation:join`). No-op when nothing is open, the socket is
  /// not connected yet, or this connection already joined it.
  void _emitJoin() {
    final String? conversationId = _openConversationId;
    if (conversationId == null ||
        !_socket.isConnected ||
        _joinedConversationId == conversationId) {
      return;
    }
    _socket.emit(
      'conversation:join',
      <String, dynamic>{'conversationId': conversationId},
    );
    _joinedConversationId = conversationId;
  }

  /// Leaves a joined room (`conversation:leave`). No-op when the socket
  /// is not connected or this connection never joined that room — after
  /// a disconnect the server already dropped the membership, so there
  /// is nothing to leave. Clears [_joinedConversationId] on emit so a
  /// later reconnect can never re-join a room that was left.
  void _emitLeave(String conversationId) {
    if (!_socket.isConnected || _joinedConversationId != conversationId) {
      return;
    }
    _socket.emit(
      'conversation:leave',
      <String, dynamic>{'conversationId': conversationId},
    );
    _joinedConversationId = null;
  }

  /// Marks a conversation as open (and connects the socket). Call from
  /// the chat screen's initState; call [closeConversation] on dispose.
  ///
  /// Switching conversations leaves the previous room FIRST: without
  /// the leave the server keeps treating this user as "in" the old
  /// conversation and keeps suppressing its pushes after the chat is
  /// closed. Re-opening the same conversation (e.g. the signed-in user
  /// only just became known) leaves nothing and re-joins nothing.
  Future<void> openConversation(
    String conversationId, {
    required String currentUserId,
  }) async {
    final String? previousId = _openConversationId;
    if (previousId != null && previousId != conversationId) {
      sendTyping(previousId, false);
      _emitLeave(previousId);
    }
    _openConversationId = conversationId;
    _currentUserId = currentUserId;
    await ensureConnected();
    // Join immediately when already connected; otherwise the connect
    // listener above joins as soon as the handshake completes.
    _emitJoin();
  }

  /// Leaves the conversation's room and forgets it as the open one, so
  /// a later reconnect never re-joins it and its pushes resume. A
  /// `typing: false` goes first so the room still hears typing stop.
  /// Closing any other id leaves the currently open conversation
  /// untouched.
  void closeConversation(String conversationId) {
    if (_openConversationId == conversationId) {
      sendTyping(conversationId, false);
      _emitLeave(conversationId);
      _openConversationId = null;
    } else if (_joinedConversationId == conversationId) {
      // Defensive: a joined room for a conversation that is no longer
      // the open one (e.g. a switch that raced a disconnect) still
      // needs its leave, or its pushes stay suppressed.
      _emitLeave(conversationId);
    }
    _typingIdleTimer?.cancel();
    _typingIdleTimer = null;
    _typingSent = false;
  }

  // ---- Sending typing ----

  /// Call on every composer text change. Emits `typing: true` on the
  /// first keystroke and restarts the ~3 s idle timer; when the timer
  /// fires (or the text is cleared) `typing: false` is sent.
  void onComposerChanged(String conversationId, String text) {
    // Key-click (polish round, item 54): the chat composer lives in
    // chat_screen.dart, so the click is wired here, on the hook the
    // composer already calls per keystroke. Throttled inside the
    // service; empty text (cleared composer) plays nothing.
    if (text.trim().isNotEmpty) {
      unawaited(_ref.read(soundServiceProvider).playKeyClick());
    }
    if (text.trim().isEmpty) {
      sendTyping(conversationId, false);
      return;
    }
    sendTyping(conversationId, true);
    _typingIdleTimer?.cancel();
    _typingIdleTimer = Timer(const Duration(seconds: 3), () {
      sendTyping(conversationId, false);
    });
  }

  /// Sends a `typing` event, but only on a transition: repeated `true`
  /// calls while already typing emit nothing. `false` cancels the idle
  /// timer and is a no-op when nothing was sent.
  void sendTyping(String conversationId, bool typing) {
    _typingIdleTimer?.cancel();
    _typingIdleTimer = null;
    if (typing == _typingSent) return;
    _socket.emit('typing', <String, dynamic>{
      'conversationId': conversationId,
      'typing': typing,
    });
    _typingSent = typing;
  }

  // ---- Presence ----

  /// Fetches `GET /users/:id/presence` and stores it, unless a value is
  /// already known for that user. Best-effort: a failure leaves the
  /// previous value (or null) in place.
  Future<void> fetchPresenceIfNeeded(String userId) async {
    if (userId.isEmpty) return;
    if (_ref.read(presenceProvider(userId)) != null) return;
    try {
      final UserPresence presence =
          await _ref.read(chatRepositoryProvider).getPresence(userId);
      _ref.read(presenceProvider(userId).notifier).state = presence;
    } catch (_) {
      // Presence is best-effort; the header simply shows no status line.
    }
  }

  // ---- Incoming events ----

  Map<String, dynamic>? _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) {
      return data.map(
        (dynamic k, dynamic v) => MapEntry<String, dynamic>(k.toString(), v),
      );
    }
    return null;
  }

  Message? _messageFrom(dynamic data) {
    final Map<String, dynamic>? map = _asMap(data);
    if (map == null) return null;
    // Payloads arrive either as the message itself or wrapped in
    // `{conversationId, message}`.
    final Map<String, dynamic>? wrapped =
        map['message'] is Map ? _asMap(map['message']) : map;
    if (wrapped == null || wrapped['id'] == null) return null;
    try {
      return Message.fromJson(wrapped);
    } catch (_) {
      return null;
    }
  }

  void _onMessageNew(dynamic data) {
    final Message? message = _messageFrom(data);
    if (message == null) return;
    _ref
        .read(messagesProvider(message.conversationId).notifier)
        .applyRealtimeNew(message);
    // Received ding (polish round, item 54; fix round, 2026-12-09):
    // same suppression rule as the foreground push banner — no ding
    // when this conversation is open on screen (the message already
    // appears live there), and never for the user's own messages.
    // When the signed-in user is not known yet, NO ding either: an
    // unknown user id must not be treated as "someone else sent it"
    // (the old code dinged then, and could sound for an own-message
    // echo). Queued offline messages do not ding: they arrive via
    // _onMessagesOffline, not here.
    final String currentUserId =
        _ref.read(authProvider).user?.id ?? _currentUserId;
    if (shouldPlayReceivedDing(
      conversationId: message.conversationId,
      openConversationId: _openConversationId,
      currentUserId: currentUserId,
      senderId: message.senderId,
    )) {
      unawaited(_ref.read(soundServiceProvider).playReceived());
    }
  }

  void _onMessageEdited(dynamic data) {
    final Message? message = _messageFrom(data);
    if (message == null) return;
    _ref
        .read(messagesProvider(message.conversationId).notifier)
        .applyRealtimeEdited(message);
  }

  void _onMessageDeleted(dynamic data) {
    final Map<String, dynamic>? map = _asMap(data);
    final String? messageId = map?['messageId'] as String? ??
        (data is String ? data : null);
    final String? conversationId = map?['conversationId'] as String? ??
        _openConversationId;
    if (messageId == null || conversationId == null) return;
    _ref
        .read(messagesProvider(conversationId).notifier)
        .applyRealtimeDeleted(messageId);
  }

  void _onMessageReaction(dynamic data) {
    final Map<String, dynamic>? map = _asMap(data);
    if (map == null) return;
    final String? messageId = map['messageId'] as String?;
    final String? conversationId =
        map['conversationId'] as String? ?? _openConversationId;
    if (messageId == null || conversationId == null) return;
    _ref.read(messagesProvider(conversationId).notifier).applyRealtimeReaction(
          messageId,
          parseReactions(map['reactions']),
        );
  }

  /// Queued messages drained by the server on (re)connect
  /// (`messages:offline`, a list of message JSON). Each one goes through
  /// the same path as a live `message:new` — deduped by id, and the
  /// conversation preview updates — so messages sent while this client
  /// was disconnected still land in the right chats.
  void _onMessagesOffline(dynamic data) {
    final List<dynamic>? list = data is List<dynamic>
        ? data
        : (data is Map ? <dynamic>[data] : null);
    if (list == null) return;
    for (final dynamic item in list) {
      final Message? message = _messageFrom(item);
      if (message == null) continue;
      _ref
          .read(messagesProvider(message.conversationId).notifier)
          .applyRealtimeNew(message);
    }
  }

  void _onTyping(dynamic data) {
    final Map<String, dynamic>? map = _asMap(data);
    if (map == null) return;
    final String? userId = map['userId'] as String?;
    if (userId == null ||
        userId.isEmpty ||
        userId == _currentUserId) {
      return;
    }
    final String? conversationId =
        map['conversationId'] as String? ?? _openConversationId;
    if (conversationId == null) return;
    final bool typing = map['typing'] as bool? ?? false;
    final StateController<Set<String>> controller =
        _ref.read(typingUsersProvider(conversationId).notifier);
    final Set<String> current = Set<String>.of(controller.state);
    final String timerKey = '$conversationId:$userId';
    _typingExpiryTimers[timerKey]?.cancel();
    if (typing) {
      current.add(userId);
      controller.state = current;
      // Clear the user if no refresh arrives within 5 s.
      _typingExpiryTimers[timerKey] = Timer(const Duration(seconds: 5), () {
        final Set<String> latest =
            Set<String>.of(_ref.read(typingUsersProvider(conversationId)));
        latest.remove(userId);
        _ref.read(typingUsersProvider(conversationId).notifier).state =
            latest;
      });
    } else {
      current.remove(userId);
      controller.state = current;
    }
  }

  void _onPresence(dynamic data) {
    final Map<String, dynamic>? map = _asMap(data);
    if (map == null) return;
    final String? userId = map['userId'] as String?;
    if (userId == null || userId.isEmpty) return;
    final bool online = map['online'] as bool? ?? false;
    final UserPresence? previous = _ref.read(presenceProvider(userId));
    DateTime? lastSeenAt = map['lastSeenAt'] == null
        ? null
        : DateTime.tryParse(map['lastSeenAt'] as String);
    lastSeenAt ??= previous?.lastSeenAt;
    // The server broadcasts `presence` on disconnect, so when a user goes
    // offline with no `lastSeenAt` in the event, "now" is the best
    // available estimate of when they were last seen.
    if (!online && lastSeenAt == null) lastSeenAt = DateTime.now();
    _ref.read(presenceProvider(userId).notifier).state = UserPresence(
      userId: userId,
      online: online,
      lastSeenAt: lastSeenAt,
    );
  }
}
