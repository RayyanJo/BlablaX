// BlablaX — council agenda tile.
//
// Extracted from council_screen.dart so its layout is widget-testable:
// the ListTile version squeezed the title/subtitle into a narrow column
// (see the agenda-tile test) because ListTile lets its trailing expand
// freely and gives the title only what is left.

import 'package:flutter/material.dart';

/// One agenda item in the council room: order number, title, status +
/// target, and the moderator controls (move up / move down / skip).
class AgendaTile extends StatelessWidget {
  const AgendaTile({
    required this.item,
    required this.busy,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onSkip,
    super.key,
  });

  final Map<String, dynamic> item;
  final bool busy;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    // Explicit Row, NOT ListTile: ListTile lets its trailing expand
    // freely and gives the title only what is left — with two 48dp
    // IconButtons + a Skip button the title got ~62dp at phone width
    // and broke mid-word into a vertical sliver (user screenshot).
    // Here the text column is Expanded, so the title/subtitle wrap at
    // the full width left after the avatar and the compact controls.
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: CircleAvatar(
                child: Text('${(item['order'] as int? ?? 0) + 1}'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item['title'] as String? ?? '',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${item['status']} · ${item['target']}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_upward),
                  tooltip: 'Move up (prioritise)',
                  onPressed: busy ? null : onMoveUp,
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints.tightFor(width: 36, height: 36),
                  // Without this the M3 button enforces its 48dp minimum
                  // tap target and the tight 36dp constraints above are
                  // ignored — the controls then eat the title's width
                  // again (the ListTile bug in miniature).
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.arrow_downward),
                  tooltip: 'Move down',
                  onPressed: busy ? null : onMoveDown,
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints.tightFor(width: 36, height: 36),
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                if (onSkip != null)
                  TextButton(
                    onPressed: busy ? null : onSkip,
                    style: TextButton.styleFrom(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Skip'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
