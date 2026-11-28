import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/visuals.dart';
import '../../settings/account_controller.dart';
import '../../notes/presentation/library_sheet_frame.dart';
import '../application/app_support.dart';

Future<void> showSupportSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => const SupportSheet(),
    );

class SupportSheet extends ConsumerStatefulWidget {
  const SupportSheet({super.key});
  @override
  ConsumerState<SupportSheet> createState() => _SupportSheetState();
}

class _SupportSheetState extends ConsumerState<SupportSheet> {
  final steps = TextEditingController();
  bool copying = false;
  String? result;
  @override
  void dispose() {
    steps.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final info = ref.watch(appInfoProvider);
    final account = ref.watch(accountProvider);
    return LibrarySheetFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NexaSheetHeader(
            title: 'Report a problem',
            subtitle: 'Copy a report to share yourself. Nothing is sent automatically.',
            closeLabel: 'Close problem report',
            onClose: () => Navigator.pop(context),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Automatic details include app/device version, sync state and a safe error code. Account identity, note contents, passwords and logs are excluded.',
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    key: const ValueKey('problem-steps'),
                    controller: steps,
                    minLines: 3,
                    maxLines: 6,
                    maxLength: 600,
                    decoration: NexaUi.fieldDecoration(
                      context,
                      labelText: 'What happened? (optional)',
                      hintText:
                          'Describe the steps. Leave out private note content.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (info.hasValue)
                    NexaPanel(
                      child: SelectableText(
                        supportReport(info.requireValue, account),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  if (result != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(result!, semanticsLabel: result),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: !info.hasValue || copying
                ? null
                : () async {
                    setState(() => copying = true);
                    try {
                      await Clipboard.setData(
                        ClipboardData(
                          text: supportReport(
                            info.requireValue,
                            ref.read(accountProvider),
                            steps: steps.text,
                          ),
                        ),
                      );
                      if (mounted) {
                        setState(
                          () => result =
                              'Report copied. Paste it when asking for help.',
                        );
                      }
                    } catch (_) {
                      if (mounted) {
                        setState(() => result = 'Could not copy. Try again.');
                      }
                    } finally {
                      if (mounted) setState(() => copying = false);
                    }
                  },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copy report'),
          ),
        ],
      ),
    );
  }
}
