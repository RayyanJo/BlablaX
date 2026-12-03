/// Shared timestamp formatting for chat UI.
///
/// Server timestamps arrive as UTC ISO-8601 (e.g. `2026-12-03T08:27:52Z`).
/// Formatting `.hour` directly would show server time — a group updated at
/// 08:27 UTC rendered as "08:27" on a phone where the local time was 11:27
/// (Asia/Amman, +03). Convert to local time first, everywhere.
String formatTimeOfDay(DateTime time) {
  final DateTime local = time.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
}
