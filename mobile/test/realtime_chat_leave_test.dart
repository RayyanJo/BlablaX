import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/network/socket_service.dart';
import 'package:blablax/features/chat/presentation/providers/realtime_chat.dart';

/// Records every socket emit instead of talking to a server. Starts
/// connected: the service under test joins/leaves against this fake.
class _FakeSocketService extends SocketService {
  final List<(String, dynamic)> emitted = <(String, dynamic)>[];
  final StreamController<SocketConnectionState> _states =
      StreamController<SocketConnectionState>.broadcast();
  bool _connected = false;

  @override
  bool get isConnected => _connected;

  @override
  Stream<SocketConnectionState> get connectionState => _states.stream;

  @override
  Future<void> connect() async {
    _connected = true;
  }

  @override
  void emit(String event, [dynamic data]) {
    emitted.add((event, data));
  }

  @override
  void on(String event, void Function(dynamic data) handler) {}

  List<String> get eventNames =>
      emitted.map((e) => e.$1).toList(growable: false);

  Map<String, dynamic>? payloadFor(String event) {
    for (final (String name, dynamic data) in emitted) {
      if (name == event) return data as Map<String, dynamic>?;
    }
    return null;
  }

  void simulateDisconnect() {
    _connected = false;
    _states.add(SocketConnectionState.disconnected);
  }

  void simulateReconnect() {
    _connected = true;
    _states.add(SocketConnectionState.connected);
  }

  void disposeFake() {
    unawaited(_states.close());
  }
}

void main() {
  late _FakeSocketService fakeSocket;
  late ProviderContainer container;
  late RealtimeChatService service;

  setUp(() {
    fakeSocket = _FakeSocketService();
    container = ProviderContainer(
      overrides: <Override>[
        socketServiceProvider.overrideWithValue(fakeSocket),
      ],
    );
    service = container.read(realtimeChatProvider);
  });

  tearDown(() {
    fakeSocket.disposeFake();
    container.dispose();
  });

  test('closeConversation emits conversation:leave (dispose path)', () async {
    await service.openConversation('c-1', currentUserId: 'u-1');
    expect(fakeSocket.eventNames, contains('conversation:join'));
    expect(service.openConversationId, 'c-1');
    expect(service.joinedConversationId, 'c-1');

    // ChatScreen.dispose() calls exactly this.
    service.closeConversation('c-1');

    expect(fakeSocket.eventNames, contains('conversation:leave'));
    expect(
      fakeSocket.payloadFor('conversation:leave')?['conversationId'],
      'c-1',
    );
    expect(service.openConversationId, isNull);
    expect(service.joinedConversationId, isNull);
  });

  test('switching conversations leaves the old room before joining the new',
      () async {
    await service.openConversation('c-1', currentUserId: 'u-1');
    await service.openConversation('c-2', currentUserId: 'u-1');

    final List<String> names = fakeSocket.eventNames;
    expect(names, <String>[
      'conversation:join',
      'conversation:leave',
      'conversation:join',
    ]);
    expect(
      fakeSocket.payloadFor('conversation:leave')?['conversationId'],
      'c-1',
    );
    expect(service.openConversationId, 'c-2');
    expect(service.joinedConversationId, 'c-2');
  });

  test('closing another id emits no leave and keeps the open room',
      () async {
    await service.openConversation('c-1', currentUserId: 'u-1');
    service.closeConversation('c-other');

    expect(fakeSocket.eventNames, <String>['conversation:join']);
    expect(service.openConversationId, 'c-1');
    expect(service.joinedConversationId, 'c-1');

    service.closeConversation('c-1');
    expect(fakeSocket.eventNames, contains('conversation:leave'));
  });

  test('re-opening the same conversation emits no leave and no second join',
      () async {
    await service.openConversation('c-1', currentUserId: 'u-1');
    // ChatScreen re-opens when the signed-in user becomes known.
    await service.openConversation('c-1', currentUserId: 'u-1');

    expect(fakeSocket.eventNames, <String>['conversation:join']);
  });

  test('a reconnect after close never re-joins the closed room', () async {
    await service.openConversation('c-1', currentUserId: 'u-1');
    service.closeConversation('c-1');
    final int joinsBefore = fakeSocket.eventNames
        .where((String e) => e == 'conversation:join')
        .length;

    fakeSocket.simulateDisconnect();
    await Future<void>.delayed(Duration.zero);
    fakeSocket.simulateReconnect();
    await Future<void>.delayed(Duration.zero);

    expect(
      fakeSocket.eventNames
          .where((String e) => e == 'conversation:join')
          .length,
      joinsBefore,
      reason: 'no stale room may be re-joined after the chat closed',
    );
    expect(service.openConversationId, isNull);
  });

  test('a reconnect while open re-joins only the currently open room',
      () async {
    await service.openConversation('c-1', currentUserId: 'u-1');
    await service.openConversation('c-2', currentUserId: 'u-1');
    fakeSocket.simulateDisconnect();
    await Future<void>.delayed(Duration.zero);
    expect(service.joinedConversationId, isNull);

    fakeSocket.simulateReconnect();
    await Future<void>.delayed(Duration.zero);

    // Joins: c-1 (open), c-2 (switch), c-2 again (the re-join). c-1 is
    // never joined again after the switch.
    final List<Map<String, dynamic>?> joins = fakeSocket.emitted
        .where((e) => e.$1 == 'conversation:join')
        .map((e) => e.$2 as Map<String, dynamic>?)
        .toList();
    expect(
      joins.map((Map<String, dynamic>? p) => p?['conversationId']).toList(),
      <String?>['c-1', 'c-2', 'c-2'],
    );
    expect(service.joinedConversationId, 'c-2');
  });
}
