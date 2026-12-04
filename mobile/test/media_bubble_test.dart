import 'dart:convert';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/presentation/widgets/message_bubble.dart';
import 'package:blablax/features/media/presentation/widgets/video_message_bubble.dart';
import 'package:blablax/features/chat/presentation/widgets/voice_note_bubble.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

Message _message({
  required MessageType type,
  String? text,
  String? mediaId,
  String? mediaUrl,
  int? durationSeconds,
}) {
  return Message(
    id: 'm1',
    conversationId: 'c1',
    senderId: 'u2',
    type: type,
    text: text,
    mediaId: mediaId,
    mediaUrl: mediaUrl,
    durationSeconds: durationSeconds,
    createdAt: DateTime(2026, 12, 2, 10, 0),
  );
}

Future<void> _pumpBubble(WidgetTester tester, Message message) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: MessageBubble(message: message, isMine: false),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('MessageBubble media rendering (batch B)', () {
    testWidgets('image message renders a cached image + caption',
        (WidgetTester tester) async {
      await _pumpBubble(
        tester,
        _message(
          type: MessageType.image,
          text: 'sunset',
          mediaId: 'media-1',
          mediaUrl: 'https://cdn.example.com/photo.jpg',
        ),
      );

      expect(find.byType(CachedNetworkImage), findsOneWidget);
      expect(find.text('sunset'), findsOneWidget);
    });

    testWidgets('image message without a URL says so honestly',
        (WidgetTester tester) async {
      await _pumpBubble(
        tester,
        _message(type: MessageType.image, mediaId: 'media-1'),
      );

      expect(find.text('Could not load this photo.'), findsOneWidget);
      expect(find.byType(CachedNetworkImage), findsNothing);
    });

    testWidgets('tapping an image opens the full-screen viewer',
        (WidgetTester tester) async {
      await _pumpBubble(
        tester,
        _message(
          type: MessageType.image,
          mediaId: 'media-1',
          mediaUrl: 'https://cdn.example.com/photo.jpg',
        ),
      );

      await tester.tap(find.byType(CachedNetworkImage));
      // Bounded pumps, not pumpAndSettle: the viewer's loading
      // spinner animates forever while the network image fails, so
      // pumpAndSettle would never settle.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('View photo'), findsOneWidget);
      // Pinch-to-zoom viewer is present.
      expect(find.byType(InteractiveViewer), findsOneWidget);
    });

    testWidgets('image message from a local file renders from disk',
        (WidgetTester tester) async {
      // A real 1x1 transparent PNG, so Image.file decodes for real.
      // NOTE (sandbox quirk): async dart:io writes never complete
      // inside a widget test here (the file stays 0 bytes) — use
      // the synchronous file APIs in testWidgets.
      const String pngBase64 =
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
      final File file = File(
        '${Directory.systemTemp.path}/blablax_bubble_test.png',
      );
      file.writeAsBytesSync(base64Decode(pngBase64));
      addTearDown(() {
        if (file.existsSync()) file.deleteSync();
      });

      await _pumpBubble(
        tester,
        _message(type: MessageType.image, mediaUrl: file.path),
      );

      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('video message shows a play affordance, not a dead tile',
        (WidgetTester tester) async {
      await _pumpBubble(
        tester,
        _message(
          type: MessageType.video,
          text: 'watch this',
          mediaId: 'media-2',
          mediaUrl: 'https://cdn.example.com/clip.mp4',
        ),
      );

      expect(find.byType(VideoMessageBubble), findsOneWidget);
      expect(find.byIcon(Icons.play_circle_filled), findsOneWidget);
      expect(find.text('Tap to play'), findsOneWidget);
      expect(find.text('watch this'), findsOneWidget);
    });

    testWidgets('video message without a URL says so honestly',
        (WidgetTester tester) async {
      await _pumpBubble(
        tester,
        _message(type: MessageType.video, mediaId: 'media-2'),
      );

      expect(find.text('Could not load this video.'), findsOneWidget);
      expect(find.byType(VideoMessageBubble), findsNothing);
    });

    testWidgets('voice message with a remote URL renders the player',
        (WidgetTester tester) async {
      await _pumpBubble(
        tester,
        _message(
          type: MessageType.voice,
          mediaId: 'media-3',
          mediaUrl: 'https://cdn.example.com/voice.m4a',
          durationSeconds: 5,
        ),
      );

      expect(find.byType(VoiceNoteBubble), findsOneWidget);
    });
  });

  group('Message preview text (batch B)', () {
    testWidgets('media messages without a caption preview their type',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('en'),
          home: _PreviewProbe(),
        ),
      );
      await tester.pump();
      expect(find.text('Photo'), findsOneWidget);
      expect(find.text('Video'), findsOneWidget);
      expect(find.text('Voice note'), findsOneWidget);
    });
  });
}

class _PreviewProbe extends StatelessWidget {
  const _PreviewProbe();

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Scaffold(
      body: Column(
        children: <Widget>[
          Text(_message(type: MessageType.image).previewText(l10n)),
          Text(_message(type: MessageType.video).previewText(l10n)),
          Text(_message(type: MessageType.voice).previewText(l10n)),
        ],
      ),
    );
  }
}
