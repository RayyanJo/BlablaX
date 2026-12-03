import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/theme/app_theme.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/ai/data/transcription_service.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/presentation/widgets/message_bubble.dart';
import 'package:blablax/features/chat/presentation/widgets/tailed_bubble.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// Light-mode text regression (bug 51 — "writing doesn't show in day
/// mode" after the design-round restyle).
///
/// What the test asserts, and how strongly: for each piece of chat
/// text it resolves the EFFECTIVE colour the widget paints with (the
/// explicit `Text.style.color`, or the `DefaultTextStyle` the bubble
/// installs) and computes its WCAG contrast ratio against the
/// background that text actually sits on. A ratio >= 4.5 is the WCAG
/// AA bar for normal text; the old own-dolphin status text (white on
/// clean light #F8FAFF) scored ~1.1 — effectively invisible — and now
/// scores > 12.
double _luminance(Color color) {
  double lin(int c) {
    final double v = c / 255;
    return v <= 0.04045
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * lin(color.red) +
      0.7152 * lin(color.green) +
      0.0722 * lin(color.blue);
}

double _contrast(Color a, Color b) {
  final double la = _luminance(a);
  final double lb = _luminance(b);
  final double lighter = la > lb ? la : lb;
  final double darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

Message _message({
  String text = 'hello',
  MessageType type = MessageType.text,
}) {
  return Message(
    id: 'm1',
    conversationId: 'c1',
    senderId: 'u2',
    type: type,
    text: type == MessageType.text ? text : null,
    mediaUrl: type == MessageType.voice ? '/tmp/voice.m4a' : null,
    durationSeconds: type == MessageType.voice ? 7 : null,
    createdAt: DateTime(2026, 12, 2, 10, 0),
  );
}

Future<void> _pumpBubble(
  WidgetTester tester,
  Message message, {
  required bool isMine,
  required ThemeData theme,
  TranscriptionResult? transcript,
  String? transcriptLocaleLabel,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: MessageBubble(
          message: message,
          isMine: isMine,
          transcript: transcript,
          transcriptLocaleLabel: transcriptLocaleLabel,
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('light mode (bug 51)', () {
    testWidgets(
        'own dolphin status time contrasts with the bare light '
        'chat background', (WidgetTester tester) async {
      await _pumpBubble(
        tester,
        _message(type: MessageType.dolphin),
        isMine: true,
        theme: AppTheme.lightTheme,
      );
      // The status time is the only Text in a dolphin bubble.
      final Text time = tester.widget<Text>(find.text('10:00'));
      final Color? color = time.style?.color;
      expect(color, isNotNull, reason: 'status time must set its colour');
      expect(
        color,
        BlablaXColors.textPrimaryLight,
        reason: 'own-dolphin status uses theme text on the bare '
            'background, not white (white-on-porcelain was invisible)',
      );
      expect(
        _contrast(color!, BlablaXColors.backgroundLight),
        greaterThanOrEqualTo(4.5),
      );
    });

    testWidgets('incoming text bubble text contrasts with its white fill',
        (WidgetTester tester) async {
      await _pumpBubble(
        tester,
        _message(),
        isMine: false,
        theme: AppTheme.lightTheme,
      );
      // Read the message Text itself, not the first DefaultTextStyle
      // in the tree (ancestors can carry the framework's red
      // fallback colour, 0xD0FF0000).
      final Text body = tester.widget<Text>(find.text('hello'));
      final Color? color = body.style?.color ??
          DefaultTextStyle.of(
            tester.element(find.text('hello')),
          ).style.color;
      expect(color, BlablaXColors.textPrimaryLight);
      expect(
        _contrast(color!, BlablaXColors.incomingBubbleLight),
        greaterThanOrEqualTo(4.5),
      );
    });

    testWidgets('own text bubble text contrasts with the blue gradient',
        (WidgetTester tester) async {
      await _pumpBubble(
        tester,
        _message(),
        isMine: true,
        theme: AppTheme.lightTheme,
      );
      final Text body = tester.widget<Text>(find.text('hello'));
      final Color? color = body.style?.color ??
          DefaultTextStyle.of(
            tester.element(find.text('hello')),
          ).style.color;
      expect(color, Colors.white);
      // Gradient stops: white on EACH stop of the blue outgoing
      // gradient must still clear AA (5.17 / 5.25 / 8.72). The
      // rebrand picked the stops for exactly this: the primary
      // #2B7FFF itself scores only 3.76, so it never sits under
      // white body text — the gradient's deepest stop is the floor.
      expect(
        _contrast(color!, BlablaXColors.blueDeep),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(color, BlablaXColors.blueDark),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(color, BlablaXColors.blueDeepest),
        greaterThanOrEqualTo(4.5),
      );
    });

    test(
        'own bubble fill paint carries the gradient shader with an '
        'opaque colour (item 63)', () {
      // Regression for the screenshot bug: the polish round's tests
      // only asserted the gradient was PASSED to the bubble widget and
      // that white text contrasts with the gradient stops IN THEORY —
      // but the painter set `..color = Colors.transparent` next to the
      // shader, so Skia painted NOTHING and the phone showed white
      // bubbles with white text. A throwaway raster probe proved it:
      // with the old code every interior pixel of the bubble was
      // transparent (alpha 0x03–0x08) and only the white text showed.
      //
      // Why this asserts on the Paint instead of rasterizing: a
      // `RepaintBoundary.toImage` pixel test hangs this sandbox's
      // `flutter test` runner (verified with a minimal repro — the
      // test body completes and prints pixels, then the runner never
      // reports the result and the resident compiler exits), so the
      // shipped regression test checks the exact property that was
      // broken: a shader paired with a non-opaque colour.
      final Paint paint = TailedBubblePainter.fillPaint(
        gradient: BlablaXColors.chatOutgoingGradient,
        color: null,
        size: const Size(200, 80),
      );
      expect(paint.shader, isNotNull,
          reason: 'the outgoing fill must be the blue gradient shader');
      expect(
        paint.color.alpha,
        0xFF,
        reason: 'the colour alpha modulates the shader — anything below '
            'opaque fades the gradient towards invisible (the old '
            'Colors.transparent painted nothing at all)',
      );
      // And the shader's own stops still clear AA under white text.
      for (final Color stop in BlablaXColors.chatOutgoingGradient.colors) {
        expect(
          _contrast(Colors.white, stop),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('incoming bubble fill paint is the solid colour, no shader', () {
      final Paint paint = TailedBubblePainter.fillPaint(
        gradient: null,
        color: BlablaXColors.incomingBubbleLight,
        size: const Size(200, 80),
      );
      expect(paint.shader, isNull);
      expect(paint.color, BlablaXColors.incomingBubbleLight);
    });

    testWidgets(
        'voice transcript chip label contrasts with the pale '
        'chip in light mode', (WidgetTester tester) async {
      const TranscriptionResult transcript = TranscriptionResult(
        text: 'hello there',
        convertedToMsa: false,
        requestedLocale: 'ar-JO',
        model: 'whisper',
      );
      await _pumpBubble(
        tester,
        _message(type: MessageType.voice),
        isMine: true,
        theme: AppTheme.lightTheme,
        transcript: transcript,
        transcriptLocaleLabel: 'ar-JO',
      );
      final Text chipLabel = tester.widget<Text>(find.text('ar-JO'));
      final Color? color = chipLabel.style?.color;
      expect(color, isNotNull);
      expect(
        _contrast(color!, BlablaXColors.surfaceSubtleLight),
        greaterThanOrEqualTo(4.5),
        reason: 'chip label must be theme text, not the white inherited '
            'from the own-voice bubble',
      );
    });

    testWidgets('own dolphin status stays readable in dark mode too',
        (WidgetTester tester) async {
      await _pumpBubble(
        tester,
        _message(type: MessageType.dolphin),
        isMine: true,
        theme: AppTheme.darkTheme,
      );
      final Text time = tester.widget<Text>(find.text('10:00'));
      expect(time.style?.color, BlablaXColors.textPrimaryDark);
      expect(
        _contrast(time.style!.color!, BlablaXColors.chatBackgroundDark),
        greaterThanOrEqualTo(4.5),
      );
    });
  });
}
