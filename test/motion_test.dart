import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scribefold/features/notes/presentation/lazy_bento_grid.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/app/motion.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/presentation/note_card.dart';
import 'package:scribefold/features/notes/presentation/formatting_toolbar.dart';
import 'package:scribefold/features/settings/preferences.dart';
import 'package:scribefold/features/settings/account_controller.dart';
import 'package:scribefold/main.dart';

import 'ui_test.dart' show MemoryLocalStore;

class _LayoutProbe extends SingleChildRenderObjectWidget {
  final ValueChanged<BoxConstraints> onLayout;
  const _LayoutProbe({super.child, required this.onLayout});
  @override
  RenderObject createRenderObject(BuildContext context) => _Probe(onLayout);
  @override
  void updateRenderObject(BuildContext context, covariant _Probe renderObject) {
    renderObject.onLayout = onLayout;
  }
}

class _Probe extends RenderProxyBox {
  ValueChanged<BoxConstraints> onLayout;
  _Probe(this.onLayout);
  @override
  void performLayout() {
    onLayout(constraints);
    super.performLayout();
  }
}

class _MotionAccount extends AccountController {
  _MotionAccount(super.notes, super.ready, super.preferences);
  void notifyStatus() => state = const AccountState(message: 'Status changed');
}

void main() {
  testWidgets(
    'note page moves at native text size without relayout or preview swap',
    (tester) async {
      final constraints = <BoxConstraints>[];
      late BuildContext home;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              home = context;
              return const Scaffold(body: Text('Home'));
            },
          ),
        ),
      );
      Navigator.of(home).push(
        PageRouteBuilder<void>(
          transitionDuration: NexaMotion.open,
          reverseTransitionDuration: NexaMotion.close,
          transitionsBuilder: (_, animation, _, child) => NotePageTransition(
            animation: animation,
            color: Colors.black,
            noteId: 'motion',
            child: child,
          ),
          pageBuilder: (_, _, _) => Scaffold(
            body: _LayoutProbe(
              onLayout: constraints.add,
              child: ListView(
                children: [
                  for (var i = 0; i < 40; i++)
                    Text(
                      'A long formatted paragraph $i. ' * 6,
                      key: ValueKey('paragraph-$i'),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      final paragraph = tester.renderObject(
        find.byKey(const ValueKey('paragraph-0')),
      );
      final start = constraints.length;
      for (var i = 0; i < 16; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final transform = paragraph.getTransformTo(null);
        expect(transform.storage[0], 1);
        expect(transform.storage[5], 1);
        expect(
          tester.renderObject(find.byKey(const ValueKey('paragraph-0'))),
          same(paragraph),
        );
        expect(find.byType(FittedBox), findsNothing);
        expect(find.byType(Hero), findsNothing);
        expect(tester.takeException(), isNull);
      }
      expect(constraints.length - start, lessThanOrEqualTo(1));
      expect(constraints.map((c) => c.maxWidth).toSet(), {800.0});
      final transition = find.byType(NotePageTransition);
      expect(
        find.descendant(of: transition, matching: find.byType(FadeTransition)),
        findsNothing,
      );
      await tester.pumpAndSettle();
      Navigator.of(home).pop();
      await tester.pump();
      final beforePop = constraints.length;
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (find.byKey(const ValueKey('paragraph-0')).evaluate().isNotEmpty) {
          final transform = paragraph.getTransformTo(null);
          expect(transform.storage[0], 1);
          expect(transform.storage[5], 1);
        }
        expect(tester.takeException(), isNull);
      }
      expect(constraints.length - beforePop, lessThanOrEqualTo(1));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('card stagger only animates paint and respects reduced motion', (
    tester,
  ) async {
    var layouts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: CardEntrance(
          animate: true,
          index: 4,
          child: _LayoutProbe(
            onLayout: (_) => layouts++,
            child: const Text('Stable layout'),
          ),
        ),
      ),
    );
    final fade = find.descendant(
      of: find.byType(CardEntrance),
      matching: find.byType(FadeTransition),
    );
    double opacity() => tester.widget<FadeTransition>(fade).opacity.value;
    expect(opacity(), 0);
    final initialLayouts = layouts;
    await tester.pump(const Duration(milliseconds: 40));
    expect(opacity(), 0); // A real delay, not a slower animation per card.
    await tester.pump(const Duration(milliseconds: 140));
    expect(opacity(), inExclusiveRange(0, 1));
    expect(layouts, initialLayouts);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    expect(opacity(), 1);
    await tester.pumpAndSettle();
  });

  testWidgets('recycled cards skip entrance tickers and paint transforms', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: CardEntrance(
          animate: false,
          index: 30,
          child: Text('Already appeared'),
        ),
      ),
    );
    final entrance = find.byType(CardEntrance);
    expect(
      find.descendant(of: entrance, matching: find.byType(FadeTransition)),
      findsNothing,
    );
    expect(
      find.descendant(of: entrance, matching: find.byType(SlideTransition)),
      findsNothing,
    );
    expect(tester.binding.transientCallbackCount, 0);
    expect(find.text('Already appeared'), findsOneWidget);
  });

  testWidgets('outgoing pill tools cannot receive taps during submenu fade', (
    tester,
  ) async {
    var menu = false, oldTaps = 0, newTaps = 0;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return Scaffold(
              body: PillMenuTransition(
                child: SizedBox(
                  key: ValueKey(menu),
                  width: 240,
                  child: TextButton(
                    onPressed: () => menu ? newTaps++ : oldTaps++,
                    child: Text(menu ? 'New tools' : 'Old tools'),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    update(() => menu = true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('Old tools'), findsOneWidget);
    expect(find.text('Old tools').hitTestable(), findsNothing);
    await tester.tap(find.text('New tools'));
    expect(oldTaps, 0);
    expect(newTaps, 1);
    await tester.pumpAndSettle();
    expect(find.text('Old tools'), findsNothing);
  });

  for (final reduced in [false, true]) {
    testWidgets(
      'home retains card state and pauses hidden autosave work $reduced',
      (tester) async {
        tester.view.physicalSize = const Size(420, 920);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        if (reduced) {
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
        }
        SharedPreferences.setMockInitialValues({'welcomed': true});
        final container = ProviderContainer(
          overrides: [
            localStoreProvider.overrideWithValue(MemoryLocalStore()),
            accountProvider.overrideWith(
              (ref) => _MotionAccount(
                ref.read(notesProvider.notifier),
                false,
                ref.read(preferencesProvider),
              ),
            ),
            preferencesProvider.overrideWithValue(
              await SharedPreferences.getInstance(),
            ),
          ],
        );
        addTearDown(container.dispose);
        final notes = container.read(notesProvider.notifier);
        await notes.load();
        final first = Note(
          title: 'First',
          blocks: [NoteBlock.text('Saved text')],
        );
        final second = Note(
          title: 'Second',
          blocks: [NoteBlock.text('Other text')],
        );
        await notes.put(first);
        await notes.put(second);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const NexaApp(),
          ),
        );
        await tester.pumpAndSettle();
        final tile = find.byKey(ValueKey('note-tile-${first.id}'));
        final cardElement = tester.element(tile);
        await notes.put(first.copyWith(title: 'Sorted first'));
        await tester.pump();
        expect(tester.element(tile), same(cardElement));
        expect(
          find.descendant(of: tile, matching: find.byType(FadeTransition)),
          findsNothing,
        );
        await tester.tap(find.text('Sorted first'));
        if (reduced) {
          await tester.pump();
          await tester.pump();
          expect(find.byKey(ValueKey('note-flight-${first.id}')), findsNothing);
          expect(find.byTooltip('Back'), findsOneWidget);
        }
        await tester.pumpAndSettle();
        NoteCard card() => tester
            .widgetList<NoteCard>(find.byType(NoteCard, skipOffstage: false))
            .firstWhere((card) => card.note.id == second.id);
        // The fixed leading control stays inside the capsule clip even at
        // the first frame of a wider submenu (and while returning to root).
        final capsule = find.descendant(
          of: find.byType(FormattingToolbar),
          matching: find.byType(NexaAnimatedSize),
        );
        for (final control in ['Add content to note', 'Back to tools']) {
          await tester.tap(find.byTooltip(control));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 16));
          final next = find.byTooltip(
            control == 'Add content to note'
                ? 'Back to tools'
                : 'Add content to note',
          );
          final clip = tester.getRect(capsule);
          final button = tester.getRect(next);
          expect(button.left, greaterThanOrEqualTo(clip.left));
          expect(button.right, lessThanOrEqualTo(clip.right));
          await tester.pumpAndSettle();
        }
        final covered = card();
        (container.read(accountProvider.notifier) as _MotionAccount)
            .notifyStatus();
        await tester.pump();
        expect(card(), same(covered));
        await notes.put(second.copyWith(title: 'Synced while editing'));
        await tester.pump();
        expect(card(), same(covered));
        expect(find.byKey(ValueKey('note-flight-${first.id}')), findsNothing);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.text('Synced while editing'), findsOneWidget);
        expect(find.byType(LazyBentoGrid), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
