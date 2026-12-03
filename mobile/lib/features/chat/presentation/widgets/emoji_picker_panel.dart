import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:blablax/core/theme/design_tokens.dart';

/// Emoji picker panel shown above the composer (WhatsApp-style).
///
/// Two tabs: the standard emoji grid (from `emoji_picker_flutter`,
/// wired to the composer's [TextEditingController] so tapping an emoji
/// inserts it at the cursor and the picker's backspace deletes a whole
/// grapheme), and Stickers — which do NOT exist yet. The Stickers tab
/// is an honest empty state ("coming soon"), never a button that does
/// nothing: stickers arrive with the sticker feature (round-2 item 13),
/// and this tab is where they will live.
class EmojiPickerPanel extends StatelessWidget {
  const EmojiPickerPanel({
    required this.controller,
    required this.onClose,
    super.key,
  });

  final TextEditingController controller;

  /// Called when the user taps the keyboard button: closes the panel
  /// (the screen re-focuses the composer so the keyboard comes back).
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final bool isArabic =
        Localizations.localeOf(context).languageCode == 'ar';
    final Color background = isDark
        ? BlablaXColors.surfaceElevatedDark
        : BlablaXColors.surfaceLight;
    return DefaultTabController(
      length: 2,
      child: Container(
        decoration: BoxDecoration(
          color: background,
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: TabBar(
                    indicatorColor: BlablaXColors.teal,
                    labelColor: BlablaXColors.teal,
                    unselectedLabelColor:
                        Theme.of(context).colorScheme.onSurfaceVariant,
                    tabs: <Widget>[
                      Tab(text: isArabic ? 'إيموجي' : 'Emoji'),
                      Tab(text: isArabic ? 'ملصقات' : 'Stickers'),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.keyboard_outlined),
                  tooltip:
                      isArabic ? 'إظهار لوحة المفاتيح' : 'Show keyboard',
                  onPressed: onClose,
                ),
              ],
            ),
            SizedBox(
              height: 252,
              child: TabBarView(
                children: <Widget>[
                  EmojiPicker(
                    textEditingController: controller,
                    config: Config(
                      height: 252,
                      emojiViewConfig: EmojiViewConfig(
                        columns: 8,
                        emojiSizeMax: 32,
                        backgroundColor: background,
                      ),
                      categoryViewConfig: CategoryViewConfig(
                        // Open on smileys, not the (empty) Recents tab.
                        initCategory: Category.SMILEYS,
                        backgroundColor: background,
                        indicatorColor: BlablaXColors.teal,
                        iconColorSelected: BlablaXColors.teal,
                      ),
                      bottomActionBarConfig: const BottomActionBarConfig(
                        backgroundColor: BlablaXColors.teal,
                        buttonColor: BlablaXColors.teal,
                      ),
                    ),
                  ),
                  const _StickersComingSoon(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Honest placeholder for the Stickers tab: stickers do not exist yet
/// (round-2 item 13), so the tab says so instead of showing a dead grid
/// or a button that does nothing.
class _StickersComingSoon extends StatelessWidget {
  const _StickersComingSoon();

  @override
  Widget build(BuildContext context) {
    final bool isArabic =
        Localizations.localeOf(context).languageCode == 'ar';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(BlablaXSpace.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.image_outlined,
              size: 48,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: BlablaXSpace.md),
            Text(
              isArabic ? 'الملصقات قريباً' : 'Stickers coming soon',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: BlablaXSpace.xs),
            Text(
              isArabic
                  ? 'ستظهر الملصقات هنا عند توفر ميزة الملصقات.'
                  : 'Stickers will live here once the stickers feature arrives.',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
