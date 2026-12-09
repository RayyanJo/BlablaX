import 'package:flutter/foundation.dart';

/// The home shell's current tab, shared so any screen can switch the
/// shell's tab DIRECTLY (fix round 2026-12-09, item 12).
///
/// The old path — the chat screen's bottom nav doing only
/// `context.go('/?tab=$i')` — did not land on the tapped tab: the
/// shell route already sitting under the chat was re-used with its
/// previous tab, so the user landed back on the Chats list (the
/// screen the chat was opened from) instead of the tab they tapped.
/// Setting this notifier switches the tab inside the existing shell
/// immediately; the `go('/?tab=$i')` that follows only pops the chat
/// back to the shell, which already shows the tapped tab. A fresh
/// shell (no route to re-use) reads the same tab from the `?tab=`
/// query, so both paths agree.
final ValueNotifier<int> homeTabNotifier = ValueNotifier<int>(0);
