import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../notes/domain/note.dart';
import '../../history/presentation/history_sheet.dart';
import '../application/vault_manager.dart';

class VaultHistorySheet extends StatefulWidget {
  final VaultSession session;
  final Note current;
  const VaultHistorySheet({
    super.key,
    required this.session,
    required this.current,
  });
  @override
  State<VaultHistorySheet> createState() => _VaultHistorySheetState();
}

class _VaultHistorySheetState extends State<VaultHistorySheet> {
  int? selected;
  @override
  Widget build(BuildContext context) {
    final versions = widget.session.history;
    final version = selected == null ? null : versions[selected!];
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .82,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  const Icon(Icons.lock_outline_rounded, size: 18),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Encrypted version history',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close history',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: versions.isEmpty
                  ? const Center(
                      child: Text('Earlier versions will appear as you edit.'),
                    )
                  : selected == null
                  ? ListView.builder(
                      itemCount: versions.length,
                      itemBuilder: (_, i) => ListTile(
                        leading: const Icon(Icons.history_rounded),
                        title: Text(
                          DateFormat('MMM d, yyyy · h:mm a').format(
                            DateTime.fromMillisecondsSinceEpoch(
                              versions[i].editedAt,
                            ),
                          ),
                        ),
                        subtitle: const Text('Encrypted with this note'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => setState(() => selected = i),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: RevisionPreview(
                        note: version!.applyTo(widget.current),
                      ),
                    ),
            ),
            if (version != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    TextButton(
                      onPressed: () => setState(() => selected = null),
                      child: const Text('Back to versions'),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: () {
                        widget.session.history.insert(
                          0,
                          widget.session.checkpoint(widget.current),
                        );
                        Navigator.pop(context, version.applyTo(widget.current));
                      },
                      child: const Text('Restore'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
