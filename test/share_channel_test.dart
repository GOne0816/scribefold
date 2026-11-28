import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/sharing/data/share_inbox.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  test('Android channel carries receipts, claims, acknowledgements and warm notifications', () async {
    final calls = <MethodCall>[];
    final payload = <String, Object?>{
      'id': '01234567-89ab-4cde-8012-0123456789ab',
      'text': 'hello',
      'subject': 'Subject',
      'receivedAt': 1794020000000,
      'owner': null,
    };
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      AndroidShareInbox.channel,
      (call) async {
        calls.add(call);
        return switch (call.method) {
          'pending' => [payload],
          'claim' => {...payload, 'owner': (call.arguments as Map)['owner']},
          _ => null,
        };
      },
    );
    addTearDown(
      () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
        AndroidShareInbox.channel,
        null,
      ),
    );
    final inbox = AndroidShareInbox();
    addTearDown(inbox.dispose);
    int changes = 0;
    inbox.listen(() => changes++);
    final item = (await inbox.pending()).single;
    expect(item.text, 'hello');
    expect((await inbox.claim(item.id, 'guest')).owner, 'guest');
    await inbox.acknowledge(item.id);
    expect(calls.map((c) => c.method), ['pending', 'claim', 'acknowledge']);
    expect(calls.last.arguments, {'id': item.id});
    final done = Completer<void>();
    binding.channelBuffers.push(
      AndroidShareInbox.channel.name,
      const StandardMethodCodec().encodeMethodCall(const MethodCall('changed')),
      (_) => done.complete(),
    );
    await done.future;
    expect(changes, 1);
  });
}
