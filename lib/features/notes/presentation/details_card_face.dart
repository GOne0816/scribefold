import 'package:flutter/material.dart';

import '../domain/note_details.dart';
import 'details_value_row.dart';

enum _CardKind { payment, bank, identity }

/// A reading layout inferred from field labels so existing and renamed cards
/// keep their data and acquire the layout without a migration.
class DetailsCardFace extends StatelessWidget {
  const DetailsCardFace._({
    required this.blockId,
    required this._kind,
    required this.identifier,
    required this.issuer,
    required this.mainFields,
    required this.extras,
    this.editField,
    this.matchedRow,
  });

  final String blockId;
  final _CardKind _kind;
  final DetailEntry? identifier, issuer;
  final List<DetailEntry> mainFields, extras;
  final Widget Function(DetailEntry, DetailValueStyle, String?)? editField;
  final String? matchedRow;

  static DetailsCardFace? fromDetails(
    String blockId,
    NoteDetails details, {
    NoteDetails? structure,
    Widget Function(DetailEntry, DetailValueStyle, String?)? editField,
    String? matchedRow,
  }) {
    final savedRows = (structure ?? details).rows.where((row) => !row.isEmpty);
    final rows = editField == null
        ? details.rows.where((row) => !row.isEmpty)
        : details.rows;
    final byId = {for (final row in rows) row.id: row};
    DetailEntry? field(String pattern) {
      final label = RegExp('^(?:$pattern)\$', caseSensitive: false);
      return savedRows
          .where(
            (row) => label.hasMatch(
              row.label
                  .trim()
                  .replaceFirst(RegExp(r'[:：]+$'), '')
                  .trim()
                  .replaceAll(RegExp(r'\s+'), ' '),
            ),
          )
          .firstOrNull;
    }

    final payment = field(
      r'(?:(?:debit|credit|atm|payment) )?card\s*(?:no\.?|number|#)',
    );
    final bank = field(r'(?:bank )?(?:account|a/c)\s*(?:no\.?|number|#)');
    final identity = field(r'(?:pan|a{1,2}dha{1,2}r)(?: (?:number|no\.?|id))?');
    final identifier = payment ?? bank ?? identity;
    if (identifier == null) return null;

    final kind = payment != null
        ? _CardKind.payment
        : bank != null
        ? _CardKind.bank
        : _CardKind.identity;
    final issuer = kind == _CardKind.identity
        ? null
        : field(r'bank(?: name)?|issuer');
    final holder = field(
      r'card\s*holder(?: name)?|account holder(?: name)?|holder(?: name)?|name|name on card',
    );
    final footer = [
      ?holder,
      if (kind == _CardKind.payment) ...[
        ?field(r'exp(?:iry|iration)?(?: date)?|valid (?:thru|through|until)'),
        ?field(r'cvv2?|cvc2?|security code'),
      ],
      if (kind == _CardKind.bank)
        ?field(r'ifsc(?: / routing code)?|routing (?:code|number)|sort code'),
      if (kind == _CardKind.identity) ?field(r'date of birth|dob|birth date'),
    ];
    final shown = {identifier.id, issuer?.id, for (final row in footer) row.id};
    return DetailsCardFace._(
      blockId: blockId,
      kind: kind,
      identifier: byId[identifier.id],
      issuer: byId[issuer?.id],
      mainFields: [for (final row in footer) ?byId[row.id]],
      extras: [
        for (final row in rows)
          if (!shown.contains(row.id)) row,
      ],
      editField: editField,
      matchedRow: matchedRow,
    );
  }

  Widget _value(DetailEntry row, DetailValueStyle style, {String? nextId}) {
    return editField?.call(row, style, nextId) ??
        DetailsValueRow(
          key: ValueKey('detail-read-${row.id}'),
          blockId: blockId,
          row: row,
          style: style,
          groupDigits:
              style == DetailValueStyle.identifier &&
              _kind == _CardKind.payment,
        );
  }

  void _showMore(BuildContext context, List<DetailEntry> rows) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('More fields'),
        scrollable: true,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _value(row, DetailValueStyle.standard),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bank = issuer, number = identifier;
    final colors = Theme.of(context).colorScheme;
    final mark = switch (_kind) {
      _CardKind.payment => const _Chip(),
      _CardKind.bank => Icon(
        Icons.account_balance_outlined,
        size: 25,
        color: colors.primary,
      ),
      _CardKind.identity => Icon(
        Icons.badge_outlined,
        size: 25,
        color: colors.primary,
      ),
    };
    final visible = editField != null ? extras : extras.take(3).toList();
    final matching = extras.where((row) => row.id == matchedRow).firstOrNull;
    if (matching != null && !visible.contains(matching)) {
      visible[visible.length - 1] = matching;
    }
    final hidden = extras.where((row) => !visible.contains(row)).toList();
    final order = [?bank, ?number, ...mainFields, ...visible];
    String? next(DetailEntry row) {
      final index = order.indexOf(row);
      return order.elementAtOrNull(index + 1)?.id;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(5, 0, 5, 5),
          child: Row(
            children: [
              ExcludeSemantics(child: mark),
              if (bank != null)
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 160),
                      child: _value(
                        bank,
                        DetailValueStyle.card,
                        nextId: next(bank),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (number != null)
          _value(number, DetailValueStyle.identifier, nextId: next(number)),
        if (mainFields.isNotEmpty)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < mainFields.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  flex: mainFields.length == 3 ? 3 - i : 1,
                  child: _value(
                    mainFields[i],
                    DetailValueStyle.card,
                    nextId: next(mainFields[i]),
                  ),
                ),
              ],
            ],
          ),
        if (visible.isNotEmpty) ...[
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 8.0;
              final twoColumns =
                  constraints.maxWidth >= 224 &&
                  MediaQuery.textScalerOf(context).scale(13) <= 19;
              final width = twoColumns
                  ? (constraints.maxWidth - gap) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: gap,
                runSpacing: 2,
                children: [
                  for (final row in visible)
                    SizedBox(
                      key: ValueKey(row.id),
                      width: width,
                      child: _value(
                        row,
                        DetailValueStyle.cardExtra,
                        nextId: next(row),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
        if (hidden.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => _showMore(context, hidden),
              child: const Text('More fields'),
            ),
          ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip();

  @override
  Widget build(BuildContext context) {
    final tint = Theme.of(context).colorScheme.primary;
    return Container(
      width: 35,
      height: 25,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(const Color(0xffe4e2da), tint, .30)!,
            Color.lerp(const Color(0xff99978d), tint, .48)!,
          ],
        ),
        border: Border.all(color: Color.lerp(Colors.white, tint, .5)!),
        borderRadius: BorderRadius.circular(5),
      ),
      child: const CustomPaint(painter: _ChipTraces()),
    );
  }
}

class _ChipTraces extends CustomPainter {
  const _ChipTraces();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final lines = Paint()
      ..color = const Color(0xff675739)
      ..strokeWidth = .8
      ..style = PaintingStyle.stroke;
    for (final y in [h * .31, h * .69]) {
      canvas.drawLine(Offset(0, y), Offset(w * .37, y), lines);
      canvas.drawLine(Offset(w * .63, y), Offset(w, y), lines);
    }
    for (final x in [w * .26, w * .74]) {
      canvas.drawLine(Offset(x, 0), Offset(x, h * .31), lines);
      canvas.drawLine(Offset(x, h * .69), Offset(x, h), lines);
    }
    canvas.drawRRect(
      RRect.fromLTRBAndCorners(
        w * .37,
        h * .23,
        w * .63,
        h * .77,
        topLeft: const Radius.circular(3),
        topRight: const Radius.circular(3),
        bottomLeft: const Radius.circular(3),
        bottomRight: const Radius.circular(3),
      ),
      lines,
    );
  }

  @override
  bool shouldRepaint(_ChipTraces oldDelegate) => false;
}
