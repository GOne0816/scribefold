import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/visuals.dart';
import '../../app/theme.dart';
import '../notes/presentation/library_sheet_frame.dart';
import '../help/presentation/help_center.dart';
import '../help/presentation/support_sheet.dart';
import '../help/application/app_support.dart';
import 'preferences.dart';
import '../security/application/vault_manager.dart';
import '../security/presentation/master_lock.dart';
import 'account_controller.dart';
import '../notes/application/sync_engine.dart' show SyncPhase;
import '../notes/application/notes_controller.dart';

enum SettingsSection {
  account('Account'),
  preferences('Preferences'),
  more('More');

  final String label;
  const SettingsSection(this.label);
}

class SettingsSheet extends ConsumerStatefulWidget {
  final VoidCallback onExport;
  final SettingsSection initialSection;
  const SettingsSheet({
    super.key,
    required this.onExport,
    this.initialSection = SettingsSection.preferences,
  });
  @override
  ConsumerState<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends ConsumerState<SettingsSheet> {
  final search = TextEditingController();
  String query = '';
  late SettingsSection section = widget.initialSection;
  bool get searching => query.trim().isNotEmpty;
  bool savingTrashRetention = false;

  Future<void> _setTrashRetention(int? days) async {
    final previous = ref.read(trashRetentionProvider);
    if (days == null || days == previous || savingTrashRetention) return;
    setState(() => savingTrashRetention = true);
    try {
      if (days < previous) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Shorten Trash retention?'),
            content: Text(
              'Notes already in Trash for $days days or more may be permanently deleted, including on synced devices.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text('Use $days days'),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
      }
      await ref.read(trashRetentionProvider.notifier).set(days);
      if (mounted && days < previous) {
        await ref.read(notesProvider.notifier).purgeExpired();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update Trash retention. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => savingTrashRetention = false);
    }
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  bool shows(SettingsSection owner, String terms) => searching
      ? query
            .trim()
            .toLowerCase()
            .split(RegExp(r'\s+'))
            .every(terms.toLowerCase().contains)
      : section == owner;
  Widget group(String title, IconData icon, Widget child) => Padding(
    padding: const EdgeInsets.only(top: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 8),
            NexaSectionLabel(title),
          ],
        ),
        const SizedBox(height: 10),
        child,
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    final info = ref.watch(appInfoProvider);
    final groups = <Widget>[
      if (shows(
        SettingsSection.account,
        'Account backup Google sign in sign out last confirmed sync offline retry restore workspace',
      ))
        group(
          'Account & backup',
          Icons.cloud_sync_outlined,
          _accountSettings(context, ref),
        ),
      if (shows(
        SettingsSection.preferences,
        'Appearance dark light system theme AMOLED black accent color colour calendar week Sunday Monday',
      ))
        group(
          'Appearance',
          Icons.palette_outlined,
          NexaPanel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final mode in [
                        ThemeMode.dark,
                        ThemeMode.light,
                        ThemeMode.system,
                      ])
                        ChoiceChip(
                          label: Text(switch (mode) {
                            ThemeMode.dark => 'Dark',
                            ThemeMode.light => 'Light',
                            ThemeMode.system => 'System',
                          }),
                          avatar: Icon(switch (mode) {
                            ThemeMode.dark => Icons.dark_mode_outlined,
                            ThemeMode.light => Icons.light_mode_outlined,
                            ThemeMode.system =>
                              Icons.settings_brightness_outlined,
                          }, size: 16),
                          selected: ref.watch(themeModeProvider) == mode,
                          onSelected: (_) =>
                              ref.read(themeModeProvider.notifier).set(mode),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  title: const Text('Accent color'),
                  trailing: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      key: const ValueKey('accent-color'),
                      value: ref.watch(accentColorProvider),
                      onChanged: (value) {
                        if (value != null) {
                          ref.read(accentColorProvider.notifier).set(value);
                        }
                      },
                      items: [
                        for (final entry in accentNames.entries)
                          DropdownMenuItem(
                            value: entry.key,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.circle,
                                  color: accents[entry.key],
                                  size: 12,
                                ),
                                const SizedBox(width: 8),
                                Text(entry.value),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  title: const Text('Calendar week starts on'),
                  trailing: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: ref.watch(calendarWeekStartProvider),
                      items: const [
                        DropdownMenuItem(value: 0, child: Text('Sunday')),
                        DropdownMenuItem(value: 1, child: Text('Monday')),
                      ],
                      onChanged: (day) {
                        if (day != null) {
                          ref.read(calendarWeekStartProvider.notifier).set(day);
                        }
                      },
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                SwitchListTile.adaptive(
                  key: const ValueKey('amoled-toggle'),
                  title: const Text('AMOLED black'),
                  subtitle: const Text('Pure black when dark mode is active'),
                  value: ref.watch(amoledProvider),
                  onChanged: ref.read(amoledProvider.notifier).set,
                ),
              ],
            ),
          ),
        ),
      if (shows(
        SettingsSection.preferences,
        'Editor quote callout copy buttons',
      ))
        group(
          'Editor',
          Icons.edit_note_rounded,
          NexaPanel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile.adaptive(
                  key: const ValueKey('quote-copy-toggle'),
                  title: const Text('Quote copy button'),
                  subtitle: const Text('Show a copy icon on quotes'),
                  value: ref.watch(editorPreferencesProvider).quoteCopy,
                  onChanged: ref
                      .read(editorPreferencesProvider.notifier)
                      .setQuoteCopy,
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                SwitchListTile.adaptive(
                  key: const ValueKey('callout-copy-toggle'),
                  title: const Text('Callout copy button'),
                  subtitle: const Text('Show a copy icon on callouts'),
                  value: ref.watch(editorPreferencesProvider).calloutCopy,
                  onChanged: ref
                      .read(editorPreferencesProvider.notifier)
                      .setCalloutCopy,
                ),
              ],
            ),
          ),
        ),
      if (shows(
        SettingsSection.account,
        'Security privacy master PIN fingerprint recovery lock',
      ))
        group(
          'Security',
          Icons.lock_outline_rounded,
          NexaPanel(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.fingerprint_rounded),
              title: const Text('Master PIN & fingerprint'),
              subtitle: const Text('One lock, with Google account recovery'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => showMasterLockSettings(
                context,
                ref.read(vaultManagerProvider),
              ),
            ),
          ),
        ),
      if (shows(
        SettingsSection.preferences,
        'Trash retention permanently delete deleted notes days cleanup 7 14 30 90',
      ))
        group(
          'Trash',
          Icons.delete_outline_rounded,
          NexaPanel(
            padding: EdgeInsets.zero,
            child: ListTile(
              title: const Text('Permanently delete after'),
              subtitle: const Text('Applies to notes in Trash'),
              trailing: DropdownButton<int>(
                key: const ValueKey('trash-retention'),
                value: ref.watch(trashRetentionProvider),
                underline: const SizedBox.shrink(),
                items: [
                  for (final days in trashRetentionOptions)
                    DropdownMenuItem(value: days, child: Text('$days days')),
                ],
                onChanged: savingTrashRetention ? null : _setTrashRetention,
              ),
            ),
          ),
        ),
      if (shows(SettingsSection.more, 'Data export Markdown archive files'))
        group(
          'Data & export',
          Icons.file_download_outlined,
          NexaPanel(
            padding: EdgeInsets.zero,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              leading: const Icon(Icons.file_download_outlined, size: 20),
              title: const Text('Export all notes as Markdown'),
              subtitle: const Text(
                'Includes Archive. Excludes Trash and protected contents.',
              ),
              trailing: const Icon(Icons.chevron_right_rounded, size: 20),
              onTap: () {
                Navigator.pop(context);
                widget.onExport();
              },
            ),
          ),
        ),
      if (shows(
        SettingsSection.more,
        'Help guides about version report problem support gestures table calculations links backup',
      ))
        group(
          'Help & about',
          Icons.help_outline_rounded,
          NexaPanel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.menu_book_outlined),
                  title: const Text('Help & guides'),
                  subtitle: const Text('Search an answer or try a sample note'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => showHelpCenter(context),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.bug_report_outlined),
                  title: const Text('Report a problem'),
                  subtitle: const Text('Copy safe app and device details'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => showSupportSheet(context),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: const Text('Scribefold'),
                  subtitle: Text(
                    info.hasValue
                        ? 'Version ${info.requireValue.version} · Build ${info.requireValue.build}'
                        : 'Version information unavailable',
                  ),
                ),
              ],
            ),
          ),
        ),
    ];
    return LibrarySheetFrame(
      heightFraction: .9,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NexaSheetHeader(
            title: 'Settings',
            closeLabel: 'Close settings',
            onClose: () => Navigator.pop(context),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const ValueKey('settings-search'),
            controller: search,
            textInputAction: TextInputAction.search,
            onChanged: (v) => setState(() => query = v),
            decoration:
                NexaUi.fieldDecoration(
                  context,
                  hintText: 'Find a setting…',
                ).copyWith(
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear settings search',
                          onPressed: () {
                            search.clear();
                            setState(() => query = '');
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
          ),
          if (!searching) ...[
            const SizedBox(height: 12),
            SegmentedButton<SettingsSection>(
              expandedInsets: EdgeInsets.zero,
              showSelectedIcon: false,
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 4),
                ),
              ),
              segments: [
                for (final option in SettingsSection.values)
                  ButtonSegment(
                    value: option,
                    label: Text(option.label, overflow: TextOverflow.ellipsis),
                  ),
              ],
              selected: {section},
              onSelectionChanged: (value) {
                FocusManager.instance.primaryFocus?.unfocus();
                setState(() => section = value.single);
              },
            ),
          ],
          Expanded(
            child: SingleChildScrollView(
              key: ValueKey(searching ? query.trim() : section),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...groups,
                  if (groups.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Column(
                        children: [
                          Text(
                            'No settings found',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () => showHelpCenter(context),
                            child: const Text('Search Help & guides'),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _accountSettings(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider),
        colors = Theme.of(context).colorScheme;
    return NexaPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  account.user == null
                      ? Icons.cloud_off_outlined
                      : Icons.account_circle_outlined,
                  color: colors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.user?.displayName ?? 'Local workspace',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      account.user?.email ?? 'Saved on this device',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (account.message != null) ...[
            const SizedBox(height: 12),
            Text(
              account.message!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: account.phase == SyncPhase.offline
                    ? colors.onSurfaceVariant
                    : colors.error,
              ),
            ),
          ],
          if (account.user != null) ...[
            const SizedBox(height: 12),
            Text(
              account.lastSyncedAt == null
                  ? 'No completed sync recorded on this device yet.'
                  : 'Last confirmed sync: ${DateFormat("d MMM, h:mm a").format(DateTime.fromMillisecondsSinceEpoch(account.lastSyncedAt!))}',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 16),
          if (account.user == null) ...[
            Text(
              account.configured
                  ? 'Sign in to back up and restore your notes.'
                  : 'Google backup is unavailable in this build.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: account.busy || !account.configured
                  ? null
                  : () => ref.read(accountProvider.notifier).signIn(),
              icon: account.busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_sync_outlined, size: 20),
              label: const Text('Sign in with Google'),
            ),
          ] else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: account.busy || account.retrying
                      ? null
                      : () => ref.read(accountProvider.notifier).retry(),
                  icon: account.retrying
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync_rounded, size: 20),
                  label: Text(
                    account.retrying
                        ? 'Connecting…'
                        : account.phase == SyncPhase.offline ||
                              account.phase == SyncPhase.error
                        ? 'Retry sync'
                        : account.status,
                  ),
                ),
                TextButton(
                  onPressed: account.busy || account.retrying
                      ? null
                      : () => _signOut(context, ref),
                  child: const Text('Sign out'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Notes stay in this account’s private cache on this device. Unsynced edits will upload when you sign back in. Local-only mode opens a separate workspace.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await ref.read(accountProvider.notifier).signOut();
    }
  }
}
