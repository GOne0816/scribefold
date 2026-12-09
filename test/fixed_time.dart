import 'package:clock/clock.dart';
import 'package:flutter/material.dart' show SegmentedButton;
import 'package:flutter_test/flutter_test.dart' as flutter;
import 'package:scribefold/features/notes/presentation/block_tools.dart';

/// Creation/update labels must not make golden captures depend on wall time.
void testWidgetsAtFixedTime(
  String name,
  flutter.WidgetTesterCallback callback, {
  flutter.TestVariant<Object?> variant = const flutter.DefaultTestVariant(),
}) {
  flutter.testWidgets(
    name,
    (tester) => withClock(
      Clock.fixed(DateTime(2026, 11, 7, 10, 30)),
      () => callback(tester),
    ),
    variant: variant,
  );
}

Future<void> openLibraryFolder(
  flutter.WidgetTester tester,
  String folder,
) async {
  await tester.tap(flutter.find.byTooltip('Library tools'));
  await tester.pumpAndSettle();
  await tester.tap(flutter.find.text(folder).last);
  await tester.pumpAndSettle();
}

/// Follow the visible pill hierarchy as a user would, including horizontal scroll.
Future<void> tapPill(
  flutter.WidgetTester tester,
  String command, {
  bool settle = true,
}) async {
  final parents = <String, String>{
    'Block actions': 'Add content to note',
    'Text formatting': 'Block actions',
    'Merge through block': 'Merge blocks',
    'Paste formatted text': 'Copy and paste',
    for (final name in [...blockNames.values, 'Templates'])
      name: 'Add content to note',
    for (final name in [
      'Bold',
      'Italic',
      'Underline',
      'Strike',
      'Highlight',
      'Inline code',
      'Link',
    ])
      name: 'Text formatting',
    for (final name in [
      'Move block up',
      'Move block down',
      'Split block at cursor',
      'Merge blocks',
      'Nesting and spacing',
      'Copy and paste',
    ])
      name: 'Block actions',
    for (final name in [
      'Add child block',
      'Indent block',
      'Outdent block',
      'More spacing',
      'Less spacing',
    ])
      name: 'Nesting and spacing',
    for (final name in ['Copy block', 'Paste block', 'Save block as template'])
      name: 'Copy and paste',
    for (final name in ['Merge with previous block', 'Merge with next block'])
      name: 'Merge blocks',
    for (final name in [
      'Table calculations',
      'Next cell',
      'Previous cell',
      'Add row below',
      'Add column right',
    ])
      name: 'Table tools',
    'Cell alignment': 'Table tools',
    'Table structure': 'Table tools',
    for (final name in [
      'Align cell left',
      'Align cell center',
      'Align cell right',
    ])
      name: 'Cell alignment',
    for (final name in [
      'Header row',
      'Add row above',
      'Add column left',
      'Remove row',
      'Remove column',
    ])
      name: 'Table structure',
  };
  final group = command == 'Templates'
      ? BlockTypeGroup.insert
      : BlockTypeGroup.values.where((group) {
          return group.kinds.any((kind) => blockNames[kind] == command);
        }).firstOrNull;
  final tab = group == null
      ? null
      : flutter.find.descendant(
          of: flutter.find.byType(SegmentedButton<BlockTypeGroup>),
          matching: flutter.find.text(group.label),
        );
  if (flutter.find.byTooltip(command).evaluate().isEmpty) {
    if (tab == null || tab.evaluate().isEmpty) {
      while (flutter.find.byTooltip('Back to tools').evaluate().isNotEmpty) {
        await tester.tap(flutter.find.byTooltip('Back to tools'));
        await tester.pumpAndSettle();
      }
      final parent = parents[command];
      if (parent != null) {
        await tapPill(tester, parent);
      }
    }
    if (tab != null && flutter.find.byTooltip(command).evaluate().isEmpty) {
      await tester.tap(tab);
      await tester.pumpAndSettle();
    }
  }
  await tester.ensureVisible(flutter.find.byTooltip(command));
  await tester.pumpAndSettle();
  await tester.tap(flutter.find.byTooltip(command));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}
