import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/ai/presentation/widgets/agenda_tile.dart';

/// The 3rd default council agenda item (backend
/// DEFAULT_COUNCIL_AGENDA): the one Ibrahim's screenshot showed
/// garbled — title + subtitle squeezed into a ~27dp vertical column,
/// one word-fragment per line, hyphenated mid-word.
const Map<String, dynamic> _thirdItem = <String, dynamic>{
  'id': 'a3',
  'order': 2,
  'title': 'Add voice-message-to-text transcription',
  'status': 'pending',
  'target': 'mobile/lib/features/chat/presentation/widgets/voice_note_bubble.dart',
};

/// The layout width actually handed to a [Text] — font-independent,
/// unlike the rendered line width: the old ListTile layout gave the
/// title only 61.6dp here, whatever the font.
double _layoutWidth(WidgetTester tester, String text) {
  final RenderParagraph paragraph =
      tester.renderObject(find.text(text)) as RenderParagraph;
  return paragraph.constraints.maxWidth;
}

void main() {
  testWidgets(
      'agenda tile title renders at full available width, not a narrow column',
      (WidgetTester tester) async {
    // Phone-width viewport (390dp), like Ibrahim's phone.
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // The tile as the council screen shows it: inside the screen's
    // ListView padding (16), last item so move-down is disabled and
    // Skip is offered — exactly the controls in the screenshot.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              AgendaTile(
                item: _thirdItem,
                busy: false,
                onMoveUp: () {},
                onMoveDown: null,
                onSkip: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The title gets the width left after the avatar and the controls
    // — wide enough for whole words ("Add", "voice-message-to-text",
    // "transcription"), not the ~62dp sliver the old ListTile layout
    // gave it (ListTile lets its trailing expand freely and hands the
    // title only what is left).
    expect(
      _layoutWidth(tester, 'Add voice-message-to-text transcription'),
      greaterThan(130),
    );

    // …and it does not wrap into a tall stack of fragments: at full
    // width it needs only a few lines, not one fragment per line (the
    // old layout needed ~11 lines under the test font).
    final Size titleSize =
        tester.getSize(find.text('Add voice-message-to-text transcription'));
    expect(titleSize.height, lessThan(150));

    // Same for the subtitle (status · target): it wraps at the same
    // full width instead of a narrow column.
    expect(
      _layoutWidth(
        tester,
        'pending · mobile/lib/features/chat/presentation/widgets/voice_note_bubble.dart',
      ),
      greaterThan(130),
    );

    // Controls are all still there.
    expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
    expect(find.byIcon(Icons.arrow_downward), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
  });
}
