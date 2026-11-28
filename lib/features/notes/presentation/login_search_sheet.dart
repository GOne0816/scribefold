import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/visuals.dart';
import '../application/notes_controller.dart';
import '../domain/note.dart';
import 'login_block.dart';

/// Search only platform/account metadata. Copying a result does not edit notes.
class LoginSearchSheet extends ConsumerStatefulWidget {
  final String noteId, owner;
  final Note? draft;
  const LoginSearchSheet({
    super.key,
    required this.noteId,
    required this.owner,
    this.draft,
  });
  @override
  ConsumerState<LoginSearchSheet> createState() => _LoginSearchSheetState();
}

class _LoginSearchSheetState extends ConsumerState<LoginSearchSheet> {
  final query = TextEditingController();
  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notes = ref.watch(notesProvider);
    final stored = notes.where((n) => n.id == widget.noteId).firstOrNull;
    final note = widget.draft ?? stored;
    if (ref.read(notesProvider.notifier).owner != widget.owner ||
        note == null ||
        note.isPurged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          Navigator.pop(context);
        }
      });
      return const SizedBox.shrink();
    }
    final terms = query.text
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty);
    final entries = note.blocks.where((b) => b.kind == BlockKind.login).where((
      b,
    ) {
      final metadata = '${b.login!.platform}\n${b.login!.account}'
          .toLowerCase();
      return terms.every(metadata.contains);
    }).toList();
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .68,
          child: CustomScrollView(
            key: const ValueKey('login-search-results'),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    NexaSheetHeader(
                      title: 'Find login',
                      subtitle: 'Search platform, email, username or ID. Copy directly from a result.',
                      onClose: () => Navigator.pop(context),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: query,
                      autofocus: true,
                      decoration:
                          NexaUi.fieldDecoration(
                            context,
                            hintText: 'Platform or username',
                          ).copyWith(
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 20,
                            ),
                            suffixIcon: query.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Clear login search',
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                    ),
                                    onPressed: () => setState(query.clear),
                                  ),
                          ),
                      onChanged: (_) => setState(() {}),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        '${entries.length} ${entries.length == 1 ? 'login' : 'logins'}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              if (entries.isEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('No matching logins')),
                  ),
                )
              else
                SliverList.separated(
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, i) => LoginBlock(
                    key: ValueKey('login-result-${entries[i].id}'),
                    block: entries[i],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
