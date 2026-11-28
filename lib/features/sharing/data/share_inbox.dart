import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/shared_text.dart';

final shareInboxProvider = Provider<ShareInbox>(
  (ref) => Platform.isAndroid ? AndroidShareInbox() : EmptyShareInbox(),
);

abstract class ShareInbox {
  void listen(void Function() onChanged);
  Future<List<SharedText>> pending();
  Future<SharedText> claim(String id, String owner);
  Future<void> acknowledge(String id);
  void dispose();
}

class AndroidShareInbox implements ShareInbox {
  static const channel = MethodChannel('com.scribefold.notes/share_inbox');
  @override
  void listen(void Function() onChanged) {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') onChanged();
    });
  }

  @override
  Future<List<SharedText>> pending() async {
    final items = await channel.invokeListMethod<Object?>('pending') ?? [];
    return items
        .map((item) => SharedText.fromMap(item as Map<Object?, Object?>))
        .toList();
  }

  @override
  Future<SharedText> claim(String id, String owner) async => SharedText.fromMap(
    (await channel.invokeMapMethod<Object?, Object?>('claim', {
      'id': id,
      'owner': owner,
    }))!,
  );
  @override
  Future<void> acknowledge(String id) =>
      channel.invokeMethod<void>('acknowledge', {'id': id});
  @override
  void dispose() => channel.setMethodCallHandler(null);
}

class EmptyShareInbox implements ShareInbox {
  @override
  void listen(void Function() onChanged) {}
  @override
  Future<List<SharedText>> pending() async => [];
  @override
  Future<SharedText> claim(String id, String owner) =>
      throw StateError('No share receiver.');
  @override
  Future<void> acknowledge(String id) async {}
  @override
  void dispose() {}
}
