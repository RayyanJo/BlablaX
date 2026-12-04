// BlablaX — profile screen (polish round, item 55).
//
// Shows the signed-in user's display name, email and bio from
// `GET /users/me`, and saves edits via `PATCH /users/me` followed by a
// fresh `GET /users/me`, so the shown values are what the server stored
// — never just a local echo.
//
// Profile PICTURE (batch B): the avatar's camera badge opens a
// gallery/camera sheet; the pick is uploaded via the shared uploader
// and set with `POST /users/me/avatar`, then the profile is re-read so
// the avatar everywhere is the server-confirmed one.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/core/theme/design_tokens.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/media/presentation/providers/media_providers.dart';
import 'package:blablax/features/media/presentation/widgets/media_pick_sheet.dart';
import 'package:blablax/features/qr/presentation/screens/qr_scanner_screen.dart';
import 'package:blablax/features/qr/presentation/widgets/my_qr_card.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';
import 'package:blablax/shared/widgets/premium_widgets.dart';

/// Client-side limits, mirroring the backend
/// (`backend/src/users/dto.ts`: displayName ≤ 100, bio ≤ 500).
const int profileDisplayNameMaxLength = 100;
const int profileBioMaxLength = 500;

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _bioController = TextEditingController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  bool _loading = true;
  bool _saving = false;
  bool _filled = false;
  bool _uploadingPhoto = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      await ref.read(authProvider.notifier).refreshProfile();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = null;
      });
      _fillFromState();
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = e.message;
      });
      // Fall back to whatever the auth state already holds (e.g. the
      // restored session), so a failed refresh still shows the profile.
      _fillFromState();
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _fillFromState();
    }
  }

  void _fillFromState() {
    final user = ref.read(authProvider).user;
    if (user == null || _filled) return;
    _nameController.text = user.displayName;
    _bioController.text = user.bio ?? '';
    _filled = true;
  }

  /// Changes the profile picture (batch B): gallery or camera pick,
  /// upload via the shared uploader, `POST /users/me/avatar`, then a
  /// profile re-read so the avatar is the server-confirmed one.
  /// Failures are honest snackbars; the old picture is never replaced
  /// locally until the server confirms.
  Future<void> _changePhoto() async {
    if (_uploadingPhoto) return;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final PhotoChoice? choice = await showPhotoSheet(context);
    if (choice == null || !mounted) return;
    XFile? picked;
    try {
      picked = await ImagePicker().pickImage(
        source: choice == PhotoChoice.camera
            ? ImageSource.camera
            : ImageSource.gallery,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.pickFailed)),
      );
      return;
    }
    if (picked == null || !mounted) return;
    setState(() => _uploadingPhoto = true);
    try {
      final String mediaId = (await ref
              .read(mediaUploaderProvider)
              .uploadFile(File(picked.path)))
          .mediaId;
      await ref.read(authProvider.notifier).setAvatar(mediaId: mediaId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.photoUpdated)),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.photoUpdateFailed)),
      );
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  String? _validateName(String? value) {
    final l10n = AppLocalizations.of(context);
    final String text = (value ?? '').trim();
    if (text.isEmpty) return l10n.displayNameEmpty;
    if (text.length > profileDisplayNameMaxLength) {
      return l10n.displayNameTooLong;
    }
    return null;
  }

  String? _validateBio(String? value) {
    final l10n = AppLocalizations.of(context);
    if ((value ?? '').length > profileBioMaxLength) {
      return l10n.bioTooLong;
    }
    return null;
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await ref.read(authProvider.notifier).updateProfile(
            displayName: _nameController.text.trim(),
            bio: _bioController.text.trim(),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.profileSaved)),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.profileSaveFailed)),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final user = ref.watch(authProvider).user;
    final String name = user?.displayName ?? '';
    final String email = user?.email ?? '';

    return Scaffold(
      appBar: AppBar(title: Text(l10n.profile)),
      body: _loading && user == null
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  BlablaXSpace.screenPadding,
                  BlablaXSpace.lg,
                  BlablaXSpace.screenPadding,
                  BlablaXSpace.xxxl,
                ),
                children: <Widget>[
                  if (_loadError != null)
                    Padding(
                      padding:
                          const EdgeInsets.only(bottom: BlablaXSpace.md),
                      child: Text(
                        _loadError!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  // Avatar with the (honest) photo affordance + identity.
                  Center(
                    child: Column(
                      children: <Widget>[
                        Stack(
                          clipBehavior: Clip.none,
                          children: <Widget>[
                            PremiumAvatar(
                              label: name,
                              imageUrl: user?.avatarUrl,
                              radius: 44,
                              showRing: true,
                            ),
                            PositionedDirectional(
                              end: -4,
                              bottom: -4,
                              child: Material(
                                color: BlablaXColors.blue,
                                shape: const CircleBorder(),
                                elevation: 2,
                                child: Tooltip(
                                  message: l10n.changePhoto,
                                  child: InkWell(
                                    key: const Key('profilePhotoButton'),
                                    customBorder: const CircleBorder(),
                                    onTap:
                                        _uploadingPhoto ? null : _changePhoto,
                                    child: Padding(
                                      padding: const EdgeInsets.all(8),
                                      child: _uploadingPhoto
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child:
                                                  CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.camera_alt,
                                              size: 18,
                                              color: Colors.white,
                                            ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: BlablaXSpace.md),
                        Text(
                          name.isEmpty ? l10n.profile : name,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          email.isEmpty
                              ? l10n.profileDetailsUnavailable
                              : email,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: BlablaXSpace.xxl),
                  // Editable fields.
                  GlassCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        TextFormField(
                          key: const Key('profileNameField'),
                          controller: _nameController,
                          maxLength: profileDisplayNameMaxLength,
                          textInputAction: TextInputAction.next,
                          validator: _validateName,
                          decoration: InputDecoration(
                            labelText: l10n.displayName,
                            border: const OutlineInputBorder(),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: BlablaXSpace.md,
                              vertical: BlablaXSpace.sm,
                            ),
                          ),
                        ),
                        const SizedBox(height: BlablaXSpace.md),
                        TextFormField(
                          key: const Key('profileBioField'),
                          controller: _bioController,
                          maxLength: profileBioMaxLength,
                          minLines: 3,
                          maxLines: 5,
                          validator: _validateBio,
                          decoration: InputDecoration(
                            labelText: l10n.bio,
                            hintText: l10n.bioHint,
                            border: const OutlineInputBorder(),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: BlablaXSpace.md,
                              vertical: BlablaXSpace.sm,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: BlablaXSpace.xxl),
                  FilledButton(
                    key: const Key('profileSaveButton'),
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(l10n.save),
                  ),
                  // My QR code + scan: friend-adding lives on the
                  // Profile tab. The QR section only renders for a
                  // signed-in user (user == null shows nothing here —
                  // the screen already shows the loading spinner then).
                  if (user != null) ...<Widget>[
                    const SizedBox(height: BlablaXSpace.xxl),
                    MyQrCard(
                      userId: user.id,
                      displayName: name.isEmpty ? l10n.profile : name,
                    ),
                    const SizedBox(height: BlablaXSpace.md),
                    OutlinedButton.icon(
                      key: const Key('profileScanQrButton'),
                      onPressed: () => QrScannerScreen.open(context),
                      icon: const Icon(Icons.qr_code_scanner),
                      label: Text(l10n.scanQrCode),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}
