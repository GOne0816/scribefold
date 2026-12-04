// Profile-only entry point: build with -P/ORG_GRADLE_PROJECT_nexaBenchmark=true
// and --dart-define=NEXA_BENCHMARK=true. The isolated Android package and local
// synthetic workspace keep production notes, credentials and sync out of tests.
import 'dart:async';
import 'dart:convert';
import 'dart:developer' show Timeline;
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/data/local_store.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/presentation/note_card.dart';
import 'package:scribefold/features/notes/presentation/note_editor.dart';
import 'package:scribefold/features/notes/presentation/home_screen.dart';
import 'package:scribefold/features/settings/preferences.dart';
import 'package:scribefold/features/security/domain/sealed_note.dart';
import 'package:scribefold/features/settings/account_controller.dart';

const label = String.fromEnvironment(
  'NEXA_BENCHMARK_LABEL',
  defaultValue: 'probe',
);
final frames = <FrameTiming>[];
final reports = <Map<String, Object>>[];

Future<void> main() async {
  if (!const bool.fromEnvironment('NEXA_BENCHMARK')) {
    throw StateError('Use the isolated benchmark build.');
  }
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool('welcomed', true);
  await prefs.setString('theme', 'dark');
  final root = Directory(
    '${(await getApplicationSupportDirectory()).path}/synthetic-$label',
  );
  final store = LocalStore(root);
  await store.write('guest', [
    Note(
      id: 'perf-target',
      title: 'Synthetic long document',
      updatedAt: 1000000,
      blocks: [
        for (var i = 0; i < 180; i++)
          NoteBlock.text(
            i % 10 == 0
                ? 'Section $i'
                : 'Synthetic paragraph $i. Readable writing across several lines. ' *
                      3,
            kind: switch (i % 10) {
              0 => BlockKind.heading2,
              3 => BlockKind.checklist,
              5 => BlockKind.code,
              7 => BlockKind.quote,
              8 => BlockKind.callout,
              _ => BlockKind.paragraph,
            },
          ),
      ],
    ),
    Note(
      id: 'perf-locked',
      updatedAt: 900000,
      sealed: const SealedNote(
        salt: 'AAAAAAAAAAAAAAAAAAAAAA==',
        payload: 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==',
        label: 'Synthetic locked note',
      ),
    ),
    for (var i = 0; i < 400; i++)
      Note(
        id: 'perf-$i',
        title: 'Synthetic card $i',
        updatedAt: 10000 - i,
        color: ['violet', 'cyan', 'pink', 'amber'][i % 4],
        tileSize: i % 11 == 0 ? TileSize.wide : TileSize.auto,
        blocks: [NoteBlock.text('Synthetic card writing. ' * (2 + i % 7))],
      ),
  ], {});
  final container = ProviderContainer(
    overrides: [
      localStoreProvider.overrideWithValue(store),
      preferencesProvider.overrideWithValue(prefs),
      firebaseReadyProvider.overrideWithValue(false),
    ],
  );
  await container.read(accountProvider.notifier).start();
  SchedulerBinding.instance.addTimingsCallback(frames.addAll);
  runApp(
    UncontrolledProviderScope(container: container, child: const NexaApp()),
  );
  try {
    while (WidgetsBinding.instance.lifecycleState !=
        AppLifecycleState.resumed) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    await Future<void>.delayed(const Duration(seconds: 3));
    for (var i = 0; i < 6; i++) {
      await measure('open-$i', () async {
        tap(
          findElement(
            (e) =>
                e.widget is NoteCard &&
                (e.widget as NoteCard).note.id == 'perf-target',
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 600));
      });
      if (i == 3) {
        final editorScroll = scrollPosition(
          findElement((e) => e.widget is NoteEditor),
        );
        await measure(
          'editor-scroll-down',
          () => scrollTo(
            editorScroll,
            math.min(4000, editorScroll.maxScrollExtent),
          ),
        );
        await measure('editor-scroll-up', () => scrollTo(editorScroll, 0));
      }
      await measure('close-$i', () async {
        tap(
          findElement(
            (e) =>
                e.widget is IconButton &&
                (e.widget as IconButton).tooltip == 'Back',
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
    }
    final homeScroll = scrollPosition(
      findElement((e) => e.widget is HomeScreen),
    );
    await measure(
      'scroll-down',
      () => scrollTo(homeScroll, math.min(4000, homeScroll.maxScrollExtent)),
    );
    await measure('scroll-up', () => scrollTo(homeScroll, 0));
    await File('${root.path}/report.json').writeAsString(jsonEncode(reports));
    // Only synthetic frame statistics, never account/note values from the user.
    // ignore: avoid_print
    print('NEXA_PERF_DONE $label');
  } catch (e, stack) {
    // ignore: avoid_print
    print('NEXA_PERF_ERROR $label $e $stack');
  } finally {
    SchedulerBinding.instance.removeTimingsCallback(frames.addAll);
    await const MethodChannel('nexa/benchmark').invokeMethod<void>('complete');
  }
}

ScrollPosition scrollPosition(Element screen) {
  final element = findElement(
    (e) =>
        e is StatefulElement &&
        e.state is ScrollableState &&
        (e.state as ScrollableState).position.axis == Axis.vertical,
    within: screen,
  ) as StatefulElement;
  final position = (element.state as ScrollableState).position;
  if (position.maxScrollExtent <= 0) {
    throw StateError('Missing scrollable workload.');
  }
  return position;
}

Future<void> scrollTo(ScrollPosition position, double offset) => position
    .animateTo(
      offset,
      duration: const Duration(seconds: 2),
      curve: Curves.linear,
    )
    .timeout(const Duration(seconds: 6));

Element findElement(bool Function(Element) matches, {Element? within}) {
  Element? found;
  void visit(Element element) {
    if (found != null) return;
    if (matches(element)) {
      found = element;
      return;
    }
    if (element.widget is Offstage && (element.widget as Offstage).offstage) {
      return;
    }
    element.visitChildren(visit);
  }

  (within ?? WidgetsBinding.instance.rootElement!).visitChildren(visit);
  return found ?? (throw StateError('Benchmark control not found.'));
}

int pointer = 1;
void tap(Element element) {
  final render = element.findRenderObject()! as RenderBox;
  final position = render.localToGlobal(render.size.center(Offset.zero));
  final id = pointer++;
  GestureBinding.instance.handlePointerEvent(
    PointerDownEvent(pointer: id, position: position),
  );
  GestureBinding.instance.handlePointerEvent(
    PointerUpEvent(pointer: id, position: position),
  );
}

Future<void> measure(String name, Future<void> Function() action) async {
  final start = Timeline.now;
  await action();
  final end = Timeline.now;
  // The engine batches timings; wait outside the measured interval for delivery.
  await Future<void>.delayed(const Duration(milliseconds: 1100));
  final captured = frames
      .where(
        (f) =>
            f.timestampInMicroseconds(FramePhase.vsyncStart) >= start &&
            f.timestampInMicroseconds(FramePhase.vsyncStart) <= end,
      )
      .toList();
  final ui = captured.map((f) => f.buildDuration.inMicroseconds).toList()
    ..sort();
  final raster = captured.map((f) => f.rasterDuration.inMicroseconds).toList()
    ..sort();
  int percentile(List<int> values, double q) =>
      values.isEmpty ? 0 : values[((values.length - 1) * q).round()];
  final hz = WidgetsBinding
      .instance
      .platformDispatcher
      .views
      .first
      .display
      .refreshRate;
  final budget = 1000000 / hz;
  final report = <String, Object>{
    'label': label,
    'phase': name,
    'refresh_hz': hz,
    'frames': captured.length,
    'ui_p50_us': percentile(ui, .5),
    'ui_p90_us': percentile(ui, .9),
    'ui_max_us': ui.isEmpty ? 0 : ui.last,
    'raster_p50_us': percentile(raster, .5),
    'raster_p90_us': percentile(raster, .9),
    'raster_max_us': raster.isEmpty ? 0 : raster.last,
    'over_budget': captured
        .where(
          (f) =>
              f.buildDuration.inMicroseconds > budget ||
              f.rasterDuration.inMicroseconds > budget,
        )
        .length,
    'ui_us': ui,
    'raster_us': raster,
  };
  reports.add(report);
  // ignore: avoid_print
  print('NEXA_PERF ${jsonEncode(report)}');
}
