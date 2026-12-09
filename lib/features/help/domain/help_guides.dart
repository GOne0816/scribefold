import '../../notes/domain/note.dart';
import '../../notes/domain/note_details.dart';
import '../../notes/domain/login_details.dart';
import '../../notes/domain/note_table.dart';

class HelpGuide {
  final String id, title, subtitle;
  final List<({String title, String body})> steps;
  final bool practice;
  const HelpGuide(
    this.id,
    this.title,
    this.subtitle,
    this.steps, {
    this.practice = false,
  });
  bool matches(String query) =>
      ('$title $subtitle ${steps.map((s) => '${s.title} ${s.body}').join(' ')}')
          .toLowerCase()
          .contains(query.trim().toLowerCase());
}

const helpGuides = [
  HelpGuide(
    'writing',
    'Writing & formatting',
    'Capture first. Format when you need it.',
    [
      (
        title: 'Start with one tap',
        body: 'Tap + on Home, then type. Tap any ordinary text to edit directly; changes save automatically.',
      ),
      (
        title: 'Use the pill',
        body: 'Insert opens the block picker. The A button opens text styles: bold, italic, underline, links, highlight and inline code. Common tools keep their place when you select another block. Hold an icon to see its name; a thin scroll indicator shows when more tools are available.',
      ),
      (
        title: 'Enter once, or twice',
        body: 'In text, headings, code, quotes and callouts, Enter adds a line inside the block. Enter again on its final blank line starts a normal text block. Lists continue with one Enter; an empty item exits or outdents.',
      ),
      (
        title: 'Select, split, merge',
        body: 'While editing, drag the selection handles to format several words. Block actions can split at the cursor or merge compatible neighbours. Undo reverses the change.',
      ),
    ],
    practice: true,
  ),
  HelpGuide(
    'gestures',
    'Moving & copying blocks',
    'Hold, then choose a direction.',
    [
      (
        title: 'Move a whole block',
        body: 'Dismiss the keyboard, hold a block briefly, then drag up or down. Child blocks move with their parent.',
      ),
      (
        title: 'Copy left, delete right',
        body: 'After holding, drag left to copy or right to delete. Once a direction is chosen, the other gesture stays out of the way. Undo restores a deleted block.',
      ),
      (
        title: 'Use the buttons instead',
        body: 'Block actions also offers Move up/down, Split, Merge and Nesting & spacing. Copy and paste has the block clipboard for other notes.',
      ),
    ],
    practice: true,
  ),
  HelpGuide(
    'tables',
    'Tables & calculations',
    'Organize rows, then calculate.',
    [
      (
        title: 'Enter cells quickly',
        body: '+ → Table creates a table. Tap a cell to type. Keyboard Next moves across the row and appends at the end of existing cell text; at the final cell it adds a row. Shift+Enter on a physical keyboard adds a line inside a cell.',
      ),
      (
        title: 'Open Table tools',
        body: 'Select a cell, then tap the table icon beside the keyboard-hide button in the main pill. Next/Previous cell and adding rows/columns come first. Cell alignment groups the text alignment options; Table structure groups the header, insert-above/left and removal actions. The double-back arrow returns to the parent group.',
      ),
      (
        title: 'Total, Average, Multiply',
        body: 'Table tools → Table calculations offers Total/Average per column, or a new Amount column from two input columns. Apply commits your settings; Cancel keeps the original. Copy icons copy results only.',
      ),
      (
        title: 'Understand a result',
        body: 'Headers and blanks are excluded. Summaries show how many numbers were used or texts ignored. Plain numbers and grouped decimals are supported; currency symbols and identifiers should stay as text. Calculated cells are read-only; edit their inputs or formula.',
      ),
    ],
    practice: true,
  ),
  HelpGuide(
    'links',
    'Links to notes & websites',
    'Open when reading. Edit when typing.',
    [
      (
        title: 'Create a link',
        body: 'Select words → Text formatting → Link. Enter a website/email or choose Link to a note. The note picker searches your current workspace.',
      ),
      (
        title: 'Tap the linked words',
        body: 'With no field or keyboard editing, tap the linked text to open its destination. While typing anywhere in the note, the words stay editable. The small trailing icon explicitly opens the link even during editing.',
      ),
      (
        title: 'Edit a link-only line',
        body: 'Tap the empty space after the linked line to place the cursor, then select or edit its words. There is no manual Edit/Done mode.',
      ),
      (
        title: 'Private and missing destinations',
        body: 'Locked notes still ask for fingerprint/PIN. If a destination was deleted or has not synced, restore/sync it first. Back returns to the source note.',
      ),
    ],
    practice: true,
  ),
  HelpGuide(
    'details',
    'Details & login cards',
    'Copy one value without selecting text.',
    [
      (
        title: 'Name a Details card',
        body: '+ → Details lets you start with a blank card or choose a bank or ID template. Tap a value to copy it, preserving zeros and spaces.',
      ),
      (
        title: 'Keep many cards compact',
        body: 'Tap a Details card title to expand or fold it. Hold the expanded title to open Edit details. Tap Done to return to reading.',
      ),
      (
        title: 'Store platform logins',
        body: '+ → Login details has Platform/site, Email/username/ID and Password fields. Passwords start hidden, with separate compact copy controls. Two or more logins enable Find login in the top bar.',
      ),
      (
        title: 'Protect sensitive notes',
        body: 'Masking hides a password on screen; locking the containing note encrypts its content. Use Note options → Lock & encrypt, or select notes on Home and use Lock.',
      ),
    ],
    practice: true,
  ),
  HelpGuide(
    'locked',
    'PIN, fingerprint & recovery',
    'One master lock for your private notes.',
    [
      (
        title: 'Set up the master lock',
        body: 'Account & Settings → Security → Master PIN & fingerprint. Set a four-digit PIN and optionally enable fingerprint. Fingerprint opens first, with PIN available as a fallback.',
      ),
      (
        title: 'Lock and find your notes',
        body: 'Select notes on Home and use the lock action, or use Note options → Lock & encrypt. Card names are visible before unlock and searchable in Locked. Body, tags, history and images stay encrypted. Older notes gain their card name after their next unlock. Locked also includes archived protected notes; Trash stays separate.',
      ),
      (
        title: 'Recover through your account',
        body: 'Forgot PIN? uses the same Google account and requires an internet connection. Wait for Synced before reinstalling or changing phones. Keep access to that Google account.',
      ),
      (
        title: 'Know the recovery model',
        body: 'Google recovery keeps private recovery material in your Firebase account data. Project administrators can access that recovery material. A screen-hidden password alone is not encrypted protection.',
      ),
    ],
  ),
  HelpGuide(
    'backup',
    'Google backup & restore',
    'Know what is on this device and in the cloud.',
    [
      (
        title: 'Connect an account',
        body: 'Open Account & Settings and sign in with Google. Local-only notes join that account. Signing out opens a separate local workspace; accounts keep separate caches.',
      ),
      (
        title: 'Read the sync state',
        body: 'Synced means the current queue finished and the cloud connection was confirmed. Offline or Sync issue means edits stay on the device. Tap the Home status → Retry sync to retry without signing in again.',
      ),
      (
        title: 'Restore after reinstall',
        body: 'Wait for Synced before uninstalling. Sign in with the same Google account to restore notes, Trash and synced history. Local-only notes and device-local templates are not reinstall backups.',
      ),
      (
        title: 'Use export and history',
        body: 'Data & export creates Markdown (with an image archive when needed). Locked contents stay protected in this export. Note options → Version history can restore an older saved version.',
      ),
    ],
  ),
  HelpGuide(
    'library',
    'Labels, templates & Home',
    'Find things without folders.',
    [
      (
        title: 'Filter or label notes',
        body: 'Use All, Pinned, Tasks and label chips below search. A new note inherits the selected label. Hold a note to select several, then use Labels in the selection pill.',
      ),
      (
        title: 'Manage the library',
        body: 'Home → Library holds Templates and Manage labels. Rename or delete a label there; deleting a label keeps its notes. Search can be cleared without resetting other filters.',
      ),
      (
        title: 'Reuse a template',
        body: 'Save a note from Note options, or a block from Copy and paste → Save block as template. Reuse from Library or editor + → Templates. Field values, table body values and images are excluded; ordinary text is retained.',
      ),
      (
        title: 'Resize, archive, restore',
        body: 'Hold cards for accent/resize, pin, archive or Trash actions. Auto size adapts to content. Archive keeps notes; Trash allows multi-restore or deletion. Set how long deleted notes stay in Trash under Settings → Preferences.',
      ),
    ],
  ),
];

String helpTopicFor(BlockKind? kind) => switch (kind) {
  BlockKind.table || BlockKind.calculation => 'tables',
  BlockKind.details || BlockKind.login => 'details',
  _ => 'writing',
};

/// Fresh identities and fixed, fictional values: no existing note is read.
Note practiceNote(String topic) {
  final blocks = switch (topic) {
    'tables' => [
      NoteBlock.text(
        'Try Next between cells, then open Table tools → Table calculations.',
      ),
      NoteBlock(
        kind: BlockKind.table,
        table: NoteTable(
          rows: [
            [
              NoteTableCell(
                delta: [
                  {'insert': 'Item\n'},
                ],
              ),
              NoteTableCell(
                delta: [
                  {'insert': 'Quantity\n'},
                ],
              ),
              NoteTableCell(
                delta: [
                  {'insert': 'Price\n'},
                ],
              ),
            ],
            [
              NoteTableCell(
                delta: [
                  {'insert': 'Notebook\n'},
                ],
              ),
              NoteTableCell(
                delta: [
                  {'insert': '2\n'},
                ],
              ),
              NoteTableCell(
                delta: [
                  {'insert': '45\n'},
                ],
              ),
            ],
            [
              NoteTableCell(
                delta: [
                  {'insert': 'Pen\n'},
                ],
              ),
              NoteTableCell(
                delta: [
                  {'insert': '3\n'},
                ],
              ),
              NoteTableCell(
                delta: [
                  {'insert': '10\n'},
                ],
              ),
            ],
          ],
        ),
      ),
    ],
    'details' => [
      NoteBlock(
        kind: BlockKind.details,
        details: NoteDetails(
          name: 'Sample membership',
          rows: [
            DetailEntry(label: 'Member', value: 'Sample Person'),
            DetailEntry(label: 'Reference', value: '001234'),
          ],
        ),
      ),
      NoteBlock(
        kind: BlockKind.login,
        login: const LoginDetails(
          platform: 'Example platform',
          account: 'sample@example.test',
          password: 'sample-only',
        ),
      ),
    ],
    'links' => [
      NoteBlock.text(
        'Tap the linked words while reading; tap this paragraph to edit, then try the link again.',
      ),
      NoteBlock(
        delta: [
          {
            'insert': 'Open the example website',
            'attributes': {'link': 'https://example.com'},
          },
          {'insert': '\n'},
        ],
      ),
    ],
    'gestures' => [
      NoteBlock.text('Hold me, then move up/down.'),
      NoteBlock.text('Hold and drag left to copy.'),
      NoteBlock.text('Hold and drag right to delete. Undo brings me back.'),
    ],
    _ => [
      NoteBlock.text('Your practice space', kind: BlockKind.heading1),
      NoteBlock.text(
        'Tap here and select a few words. Try bold, highlight or a link.',
      ),
      NoteBlock.text(
        'Enter adds a line. Enter on the final blank line exits this block.',
        kind: BlockKind.quote,
      ),
      NoteBlock.text('Try checking this item', kind: BlockKind.checklist),
    ],
  };
  return Note(
    title:
        'Practice · ${helpGuides.firstWhere((g) => g.id == topic, orElse: () => helpGuides.first).title}',
    blocks: blocks,
  );
}
