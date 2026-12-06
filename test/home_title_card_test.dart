import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/app/theme.dart';
import 'package:scribefold/features/notes/domain/login_details.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_details.dart';
import 'package:scribefold/features/notes/presentation/nexa_rich_text.dart';
import 'package:scribefold/features/notes/presentation/structured_block_frame.dart';
import 'package:scribefold/features/notes/presentation/note_card.dart';
import 'package:scribefold/features/notes/presentation/note_tile_layout.dart';
import 'package:scribefold/features/security/domain/sealed_note.dart';

void main() {
  testWidgets(
    'home previews show structured blocks without revealing Details values',
    (tester) async {
      final quote = NoteBlock.text(
        'Make space for ideas.',
        kind: BlockKind.quote,
      );
      final callout = NoteBlock.text(
        'Keep this nearby.',
        kind: BlockKind.callout,
      );
      final details = NoteBlock(
        kind: BlockKind.details,
        details: NoteDetails(
          name: 'Sample card',
          rows: [DetailEntry(label: 'Reference', value: 'Hidden sample value')],
        ),
      );
      final note = Note(blocks: [quote, callout, details]);
      final size = NoteTileLayout.measure(
        note,
        cellWidth: 160,
        columns: 1,
        scaler: TextScaler.noScaling,
        direction: TextDirection.ltr,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 160,
              height: size.height,
              child: NoteCard(note: note, onTap: () {}, onLongPress: () {}),
            ),
          ),
        ),
      );
      final quotePreview = find.byKey(
        ValueKey('structured-preview-${quote.id}'),
      );
      final calloutPreview = find.byKey(
        ValueKey('structured-preview-${callout.id}'),
      );
      final detailsPreview = find.byKey(
        ValueKey('details-preview-${details.id}'),
      );
      expect(tester.widget<QuoteCalloutFrame>(quotePreview).quote, isTrue);
      expect(tester.widget<QuoteCalloutFrame>(calloutPreview).quote, isFalse);
      expect(
        find.descendant(
          of: quotePreview,
          matching: find.byType(PositionedDirectional),
        ),
        findsNothing,
      );
      for (final preview in [quotePreview, calloutPreview]) {
        expect(
          find.descendant(of: preview, matching: find.byType(DecoratedBox)),
          findsNothing,
        );
      }
      expect(
        find.descendant(
          of: calloutPreview,
          matching: find.byIcon(Icons.info_outline_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: calloutPreview, matching: find.byType(ColoredBox)),
        findsNothing,
      );
      final header = find.descendant(
        of: calloutPreview,
        matching: find.text('Callout'),
      );
      final body = find.descendant(
        of: calloutPreview,
        matching: find.byType(NexaRichText),
      );
      expect(header, findsOneWidget);
      expect(
        tester.getBottomLeft(header).dy,
        lessThan(tester.getTopLeft(body).dy),
      );
      final quotedText = tester.widget<NexaRichText>(
        find.descendant(of: quotePreview, matching: find.byType(NexaRichText)),
      );
      expect(quotedText.style.fontStyle, FontStyle.italic);
      expect(detailsPreview, findsOneWidget);
      expect(find.text('Sample card').hitTestable(), findsOneWidget);
      expect(find.text('Hidden sample value'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'untitled preview is compact and uses the note color for links and login',
    (tester) async {
      final note = Note(
        color: 'blue',
        isPinned: true,
        blocks: [
          NoteBlock(
            delta: [
              {
                'insert': 'Example',
                'attributes': {'link': 'https://example.test'},
              },
              {'insert': '\n'},
            ],
          ),
          NoteBlock(
            kind: BlockKind.login,
            login: const LoginDetails(platform: 'Example login'),
          ),
        ],
      );
      final size = NoteTileLayout.measure(
        note,
        cellWidth: 180,
        columns: 1,
        scaler: TextScaler.noScaling,
        direction: TextDirection.ltr,
      );
      expect(size.height, lessThan(140));
      await tester.pumpWidget(
        MaterialApp(
          theme: nexaTheme(Brightness.dark, accent: 'pink'),
          home: Scaffold(
            body: SizedBox(
              width: 180,
              height: size.height,
              child: NoteCard(note: note, onTap: () {}, onLongPress: () {}),
            ),
          ),
        ),
      );
      final expected = notePaperTheme(
        'blue',
        brightness: Brightness.dark,
        appAccent: 'pink',
      ).colorScheme.primary;
      expect(
        tester.widget<Icon>(find.byIcon(Icons.key_rounded)).color,
        expected,
      );
      expect(
        tester.widget<Icon>(find.byIcon(Icons.north_east_rounded)).color,
        expected,
      );
      expect(find.byIcon(Icons.push_pin_rounded), findsOneWidget);
      expect(find.text('Untitled note'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'accent follows the title and the centered unlock prompt opens the card',
    (tester) async {
      var opened = false;
      const scaler = TextScaler.linear(1.7);
      const width = 158.0;
      const title = 'First line\nSecond line\nThird line';
      final note = Note(
        sealed: const SealedNote(
          salt: 'sample',
          payload: 'sample',
          label: title,
        ),
      );
      final size = NoteTileLayout.measure(
        note,
        cellWidth: width,
        columns: 1,
        scaler: scaler,
        direction: TextDirection.ltr,
      );
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: scaler),
            child: child!,
          ),
          home: Scaffold(
            body: SizedBox(
              width: width,
              height: size.height,
              child: NoteCard(
                note: note,
                onTap: () {
                  opened = true;
                },
                onLongPress: () {},
              ),
            ),
          ),
        ),
      );
      final marker = find.byWidgetPredicate(
        (w) => w is Positioned && w.width == 3,
      );
      expect(
        tester.getSize(marker).height,
        closeTo(tester.getSize(find.text(title)).height - 6, 1),
      );
      final icon = find.byIcon(Icons.lock_outline_rounded);
      final label = find.text('Tap to unlock');
      expect(tester.getCenter(icon).dx, closeTo(tester.getCenter(label).dx, 1));
      expect(
        tester.getCenter(label).dx,
        closeTo(tester.getCenter(find.byType(NoteCard)).dx, 1),
      );
      expect(
        tester.getBottomLeft(icon).dy,
        lessThan(tester.getTopLeft(label).dy),
      );
      await tester.tap(label);
      expect(opened, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
