// BlablaX — AI image generation screen (Round 1, approved item 15).
//
// Free image generation via the backend (`POST /ai/image/generate`,
// Pollinations anonymous tier, 10 images/day/user). The user types a
// prompt, picks a size, and gets a real image stored in B2 — the
// result is then sent into any chat as a NORMAL image message (same
// `type: "image"` + `mediaId` send as a photo), so it renders,
// forwards and views like any image. Nothing is faked: while
// generating the dolphin swims, a quota hit or a provider outage
// shows the server's real error message, and a failed preview never
// blocks sending (the B2 mediaId is the source of truth, the preview
// URL is a 15-minute presigned link that can expire).
//
// No video generation here: video needs a free API key from the user
// first, so there is no video button and no video endpoint.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import '../../../chat/data/models/message.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../chat/presentation/widgets/conversation_picker.dart';
import '../../../chat/presentation/widgets/dolphin_widgets.dart';
import '../../../settings/data/sound_service.dart';
import '../../data/models/ai_models.dart';
import '../providers/ai_provider.dart';

class AiImageScreen extends ConsumerStatefulWidget {
  const AiImageScreen({super.key});

  @override
  ConsumerState<AiImageScreen> createState() => _AiImageScreenState();
}

class _AiImageScreenState extends ConsumerState<AiImageScreen> {
  final TextEditingController _promptController = TextEditingController();
  AiImageSize _size = AiImageSize.square;
  bool _generating = false;
  GeneratedImage? _result;
  String? _error;
  bool _sending = false;
  // Elapsed seconds while a generation runs (diagnosed 2026-12-09:
  // the image itself arrives in ~5 s server-side, but the free
  // provider's shared-IP rate limit can add a retry, so the wait is
  // real and the screen used to show only a swimming dolphin with no
  // sense of time. The counter + the honest "usually 10–30 s" note
  // make the wait legible instead of feeling stuck).
  Timer? _elapsedTimer;
  int _elapsedSeconds = 0;

  @override
  void dispose() {
    _elapsedTimer?.cancel();
    _promptController.dispose();
    super.dispose();
  }

  bool get _isArabic => Localizations.localeOf(context).languageCode == 'ar';

  String _t(String en, String ar) => _isArabic ? ar : en;

  Future<void> _generate() async {
    final String prompt = _promptController.text.trim();
    if (prompt.isEmpty || _generating) return;
    setState(() {
      _generating = true;
      _result = null;
      _error = null;
      _elapsedSeconds = 0;
    });
    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_generating) return;
      setState(() => _elapsedSeconds++);
    });
    try {
      final GeneratedImage image = await ref.read(aiRepositoryProvider).generateImage(
            prompt: prompt,
            size: _size,
          );
      if (!mounted) return;
      setState(() => _result = image);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error = _t(
          'Image generation failed. Check your connection and try again.',
          'تعذّر توليد الصورة. تحقق من الاتصال وحاول مجدداً.',
        ),
      );
    } finally {
      _elapsedTimer?.cancel();
      if (mounted) setState(() => _generating = false);
    }
  }

  /// Sends the generated image into a picked chat as a normal image
  /// message (`type: "image"` + the B2 `mediaId`, prompt as caption).
  /// No re-upload: the asset already lives in B2. After sending, the
  /// result stays on screen so it can go to another chat too.
  Future<void> _sendToChat() async {
    final GeneratedImage? image = _result;
    if (image == null || _sending) return;
    final Conversation? target = await ConversationPickerSheet.show(
      context,
      mode: ConversationPickerMode.forward,
    );
    if (target == null || !mounted) return;
    setState(() => _sending = true);
    try {
      await ref.read(chatRepositoryProvider).sendMessage(
            conversationId: target.id,
            type: MessageType.image,
            text: image.prompt.isEmpty ? null : image.prompt,
            mediaId: image.mediaId,
          );
      unawaited(ref.read(soundServiceProvider).playSend());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _t('Sent to ${target.title}', 'تم الإرسال إلى ${target.title}'),
          ),
          action: SnackBarAction(
            label: _t('Open chat', 'فتح المحادثة'),
            onPressed: () => context.push('/chat/${target.id}'),
          ),
        ),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _t('Could not send the image', 'تعذّر إرسال الصورة'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final String prompt = _promptController.text.trim();
    return Scaffold(
      appBar: AppBar(title: Text(l10n.imageGeneration)),
      body: ListView(
        padding: const EdgeInsets.all(BlablaXSpace.screenPadding),
        children: <Widget>[
          Text(
            _t(
              'Describe the image you want. Free — 10 images a day.',
              'صِف الصورة التي تريدها. مجاني — 10 صور يومياً.',
            ),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: BlablaXSpace.md),
          TextField(
            controller: _promptController,
            enabled: !_generating,
            minLines: 3,
            maxLines: 6,
            maxLength: 1000,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _generate(),
            decoration: InputDecoration(
              hintText: _t(
                'A blue dolphin jumping over waves at sunset…',
                'دولفين أزرق يقفز فوق الأمواج عند الغروب…',
              ),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: BlablaXSpace.md),
          Text(
            _t('Size', 'الحجم'),
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: BlablaXSpace.xs),
          Wrap(
            spacing: BlablaXSpace.sm,
            children: <Widget>[
              for (final AiImageSize size in AiImageSize.values)
                ChoiceChip(
                  label: Text(
                    switch (size) {
                      AiImageSize.square => _t('Square 1024×1024', 'مربع 1024×1024'),
                      AiImageSize.portrait => _t('Portrait 768×1152', 'عمودي 768×1152'),
                      AiImageSize.landscape => _t('Landscape 1152×768', 'أفقي 1152×768'),
                    },
                  ),
                  selected: _size == size,
                  onSelected: _generating
                      ? null
                      : (_) => setState(() => _size = size),
                ),
            ],
          ),
          const SizedBox(height: BlablaXSpace.md),
          FilledButton.icon(
            key: const ValueKey('generateImageButton'),
            onPressed: prompt.isEmpty || _generating ? null : _generate,
            icon: const Icon(Icons.auto_awesome),
            label: Text(
              _generating
                  ? _t('Generating…', 'جارٍ التوليد…')
                  : _t('Generate image', 'توليد الصورة'),
            ),
          ),
          const SizedBox(height: BlablaXSpace.md),
          if (_generating) ...<Widget>[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: BlablaXSpace.lg),
              child: Center(child: DolphinSwim(size: 72)),
            ),
            Center(
              child: Text(
                _t(
                  'Generating for ${_elapsedSeconds}s — usually 10–30s. The free provider is sometimes busy; please wait.',
                  'جارٍ التوليد منذ $_elapsedSeconds ث — عادةً 10–30 ث. المزوّد المجاني يكون مشغولاً أحياناً؛ يرجى الانتظار.',
                ),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
          ],
          if (_error != null)
            Container(
              padding: const EdgeInsets.all(BlablaXSpace.md),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(
                    Icons.error_outline,
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  ),
                  const SizedBox(width: BlablaXSpace.sm),
                  Expanded(
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_result != null) ...<Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                _result!.mediaUrl,
                fit: BoxFit.contain,
                // While the preview downloads (on a slow connection a
                // ~84 KB image can take seconds) show a spinner in a
                // fixed-height box instead of blank space, so the
                // result does not look stuck after "Generating…"
                // disappears.
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return Container(
                    height: 240,
                    color: isDark
                        ? BlablaXColors.surfaceElevatedDark
                        : BlablaXColors.surfaceSubtleLight,
                    alignment: Alignment.center,
                    child: const CircularProgressIndicator(),
                  );
                },
                // The preview URL is a 15-minute presigned link: if it
                // expired (or the network fails), the image is still
                // safely stored in B2 under its mediaId and can be
                // sent — say so instead of showing a broken image.
                errorBuilder: (context, error, stackTrace) => Container(
                  height: 240,
                  color: isDark
                      ? BlablaXColors.surfaceElevatedDark
                      : BlablaXColors.surfaceSubtleLight,
                  alignment: Alignment.center,
                  child: Padding(
                    padding: const EdgeInsets.all(BlablaXSpace.md),
                    child: Text(
                      _t(
                        'Preview unavailable — the image is saved and can still be sent to a chat.',
                        'المعاينة غير متاحة — الصورة محفوظة ويمكن إرسالها إلى محادثة.',
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: BlablaXSpace.sm),
            Text(
              _result!.prompt,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: BlablaXSpace.md),
            FilledButton.icon(
              onPressed: _sending ? null : _sendToChat,
              icon: const Icon(Icons.send_rounded),
              label: Text(
                _sending
                    ? _t('Sending…', 'جارٍ الإرسال…')
                    : _t('Send to a chat', 'إرسال إلى محادثة'),
              ),
            ),
            const SizedBox(height: BlablaXSpace.sm),
            OutlinedButton.icon(
              onPressed: _generating
                  ? null
                  : () => setState(() => _result = null),
              icon: const Icon(Icons.refresh),
              label: Text(_t('Generate another', 'توليد صورة أخرى')),
            ),
          ],
        ],
      ),
    );
  }
}
