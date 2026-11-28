import 'package:flutter/material.dart';

class NoteNavigation extends InheritedWidget {
  final Future<void> Function(String) open;
  const NoteNavigation({super.key, required this.open, required super.child});
  static NoteNavigation? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NoteNavigation>();
  @override
  bool updateShouldNotify(NoteNavigation oldWidget) => false;
}
