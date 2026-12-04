import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/presentation/note_card.dart';
import 'package:scribefold/features/notes/presentation/note_tile_layout.dart';
import 'package:scribefold/features/security/domain/sealed_note.dart';

void main() {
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
