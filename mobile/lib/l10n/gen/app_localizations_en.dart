import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get about => 'About';

  @override
  String aboutVersion(String version) {
    return 'Version $version';
  }

  @override
  String get account => 'Account';

  @override
  String get bio => 'Bio';

  @override
  String get bioHint => 'Tell others a little about yourself';

  @override
  String get bioTooLong => 'Bio must be 500 characters or fewer';

  @override
  String get block_blockFailed => 'Could not block this user. Please try again.';

  @override
  String get block_blockUser => 'Block';

  @override
  String get block_blockedUsers => 'Blocked users';

  @override
  String get block_confirm => 'Block this user? They won\'t be able to send you messages.';

  @override
  String get block_empty => 'No blocked users yet';

  @override
  String get block_listNote => 'Users you blocked from this device.';

  @override
  String get block_searchEmpty => 'No users found';

  @override
  String get block_searchHint => 'Search by name or email';

  @override
  String get block_unblockUnavailable => 'Unblocking isn\'t available yet — the server doesn\'t offer an unblock option.';

  @override
  String get block_userBlocked => 'User blocked';

  @override
  String get blockedUsersNotAvailable => 'Blocked users are not available yet';

  @override
  String get changePhoto => 'Change photo';

  @override
  String get chat_askAiPrivateFailed => 'Couldn\'t get a private AI answer. Please try again.';

  @override
  String get chat_askAiPrivateThinking => 'Asking AI privately…';

  @override
  String get chat_askAiPrivateUnavailable => 'Private AI answers aren\'t available yet — please try again later.';

  @override
  String get chat_conversationDeleted => 'Conversation deleted';

  @override
  String get chat_deleteConversation => 'Delete conversation';

  @override
  String get chat_deleteConversationConfirm => 'Delete this conversation? It will be removed from your chats.';

  @override
  String get chat_fallbackTitle => 'Chat';

  @override
  String get chat_groupFallbackTitle => 'Group';

  @override
  String get chat_leftGroup => 'You left the group';

  @override
  String get chat_leaveGroup => 'Leave group';

  @override
  String get chat_leaveGroupConfirm => 'Leave this group? You will stop receiving its messages.';

  @override
  String get chat_onlyYouCanSee => 'Only you can see this';

  @override
  String get chat_pin => 'Pin';

  @override
  String get chat_recordingTapToStop => 'Recording — tap stop';

  @override
  String get chat_source => 'Source';

  @override
  String get chat_unpin => 'Unpin';

  @override
  String get displayName => 'Display name';

  @override
  String get displayNameEmpty => 'Please enter a display name';

  @override
  String get displayNameTooLong => 'Display name must be 100 characters or fewer';

  @override
  String get editProfile => 'Edit profile';

  @override
  String get messageNotifications => 'Message notifications';

  @override
  String get profileDetailsUnavailable => 'Sign-in details are not available yet.';

  @override
  String get profilePhotoComingSoon => 'Profile photo coming soon — with photo sending';

  @override
  String get profileSaveFailed => 'Could not save your profile. Please try again.';

  @override
  String get profileSaved => 'Profile saved';

  @override
  String get pushNotifications => 'Push notifications';

  @override
  String get addMembers => 'Add members';

  @override
  String get adminDashboard => 'Admin dashboard';

  @override
  String get agentDetail => 'Agent details';

  @override
  String get agents => 'Agents';

  @override
  String get aiAssistant => 'AI Assistant';

  @override
  String get aiChat => 'AI Chat';

  @override
  String get appName => 'BlablaX';

  @override
  String get appearance => 'Appearance';

  @override
  String get attach => 'Attach';

  @override
  String get calling => 'Calling…';

  @override
  String get camera => 'Camera';

  @override
  String get cancel => 'Cancel';

  @override
  String get chats => 'Chats';

  @override
  String get chooseModel => 'Choose model';

  @override
  String get createAccount => 'Create account';

  @override
  String get createGroup => 'Create group';

  @override
  String get darkMode => 'Dark mode';

  @override
  String get delete => 'Delete';

  @override
  String get email => 'Email';

  @override
  String get emptyChats => 'No chats yet';

  @override
  String get endCall => 'End call';

  @override
  String get error => 'Something went wrong';

  @override
  String get file => 'File';

  @override
  String get forgotPassword => 'Forgot password?';

  @override
  String get groups => 'Groups';

  @override
  String get language => 'Language';

  @override
  String get lang_chooseLanguage => 'Choose your language';

  @override
  String get lang_chooseLanguageHint => 'You can change this later in Settings.';

  @override
  String get lang_continue => 'Continue';

  @override
  String get lightMode => 'Light mode';

  @override
  String get loading => 'Loading…';

  @override
  String get login => 'Log in';

  @override
  String get loginButton => 'Log in';

  @override
  String get logout => 'Log out';

  @override
  String get members => 'Members';

  @override
  String get moderation => 'Moderation';

  @override
  String get newAgent => 'New agent';

  @override
  String get newChat => 'New chat';

  @override
  String get noResults => 'No results found';

  @override
  String get notifications => 'Notifications';

  @override
  String get offline => 'Offline';

  @override
  String get online => 'Online';

  @override
  String get password => 'Password';

  @override
  String get privacy => 'Privacy';

  @override
  String get profile => 'Profile';

  @override
  String get register => 'Register';

  @override
  String get retry => 'Retry';

  @override
  String get save => 'Save';

  @override
  String get search => 'Search';

  @override
  String get send => 'Send';

  @override
  String get settings => 'Settings';

  @override
  String get sounds => 'Sounds';

  @override
  String get soundsEnabled => 'App sounds';

  @override
  String get soundsHint => 'Short, quiet sounds for typing, sending and receiving.';

  @override
  String get streaming => 'Streaming…';

  @override
  String get system => 'System';

  @override
  String get systemTheme => 'System theme';

  @override
  String get transcriptionAsSpoken => 'As spoken (dialect)';

  @override
  String get transcriptionAsSpokenHint => 'Transcript shows the words as said.';

  @override
  String get transcriptionLanguage => 'Transcription language';

  @override
  String get transcriptionToMsa => 'Convert to Modern Standard Arabic';

  @override
  String get transcriptionToMsaHint => 'Converted text is labelled, and the original dialect text is kept with it.';

  @override
  String get twoFactorHint => 'Enter the 6-digit code from your authenticator app.';

  @override
  String get twoFactorTitle => 'Two-factor authentication';

  @override
  String get typeMessage => 'Type a message';

  @override
  String get typing => 'Typing…';

  @override
  String get users => 'Users';

  @override
  String get verify => 'Verify';

  @override
  String get videoCall => 'Video call';

  @override
  String get voiceAndAi => 'Voice & AI';

  @override
  String get voiceCall => 'Voice call';

  @override
  String get voiceNote => 'Voice note';

  @override
  String get reply => 'Reply';

  @override
  String get edit => 'Edit';

  @override
  String get edited => 'Edited';

  @override
  String get disappearingMessages => 'Disappearing messages';

  @override
  String get disappearingOff => 'Off';

  @override
  String get disappearing24h => '24 hours';

  @override
  String get disappearing7d => '7 days';

  @override
  String get disappearing90d => '90 days';

  @override
  String get disappearingActive24h => 'Messages in this chat disappear after 24 hours';

  @override
  String get disappearingActive7d => 'Messages in this chat disappear after 7 days';

  @override
  String get disappearingActive90d => 'Messages in this chat disappear after 90 days';

  @override
  String get deleteMessageConfirm => 'Delete this message permanently?';

  @override
  String get star => 'Star';

  @override
  String get unstar => 'Unstar';

  @override
  String get starredMessages => 'Starred messages';

  @override
  String get starredEmpty => 'No starred messages yet';

  @override
  String get starredEmptyHint => 'Star a message to find it here later.';

  @override
  String get searchStarred => 'Search starred messages';

  @override
  String get archived => 'Archived';

  @override
  String get archive => 'Archive';

  @override
  String get unarchive => 'Unarchive';

  @override
  String get archivedEmpty => 'No archived chats';

  @override
  String get archivedEmptyHint => 'Archived chats will appear here.';

  @override
  String get aiChatLabel => 'AI chat';

  @override
  String get dolphinMessage => '🐬 Dolphin';

  @override
  String get dolphinSend => 'Send a dolphin';

  @override
  String get emptyChatsHint => 'Start a new chat — or send a dolphin to say hello.';

  @override
  String get emptyMessages => 'No messages yet';

  @override
  String get emptyMessagesHint => 'Say hello — or send a dolphin.';

  @override
  String get searchInChat => 'Search in chat';

  @override
  String get searchNoMatches => 'No matches in this chat';

  @override
  String get splashSlogan => 'Talk beyond words.';

  @override
  String get blabaxAi => 'BlabaX AI';

  @override
  String get blabaxSubtitle => 'AI chat, agents & tools';

  @override
  String get myBlablaX => 'MyBlablaX';

  @override
  String get myBlablaXSubtitle => 'My space: status, starred & archive';

  @override
  String get status => 'Status';

  @override
  String get createStatus => 'Create status';

  @override
  String get statusComingSoon => 'Status is coming with photo sending';

  @override
  String get statusComingSoonHint => 'Your 24-hour status will live here once photo sending is ready.';

  @override
  String get myMedia => 'My media';

  @override
  String get myMediaEmpty => 'No media yet — photos, videos and files you send or receive will appear here.';

  @override
  String get aiUsage => 'AI usage';

  @override
  String get comingSoon => 'Coming soon';

  @override
  String get comingSoonMessage => 'This feature is coming in a later step.';

  @override
  String get councilComingSoon => 'Agent Council rooms need a room picker first — coming in a later step.';

  @override
  String get polls => 'Polls';

  @override
  String get communities => 'Communities';

  @override
  String get groupMigrationKit => 'Group migration kit';

  @override
  String get groupSummaries => 'Group catch-up';

  @override
  String get semanticSearch => 'Ask your chats';

  @override
  String get taskAssistant => 'Task assistant';

  @override
  String get imageGeneration => 'AI image generation';

  @override
  String get askAiAboutStarred => 'Ask AI about starred';

  @override
  String get agentCouncil => 'Agent Council';

  @override
  String get agentsGroup => 'Agents group';

  @override
  String get aiOffSwitch => 'Turn off AI';

  @override
  String get smartReplies => 'Smart replies';

  @override
  String get translation => 'Translation';

  @override
  String lastSeen(String time) {
    return 'Last seen $time';
  }

  @override
  String get myQrCode => 'My QR code';

  @override
  String get scanQrCode => 'Scan QR code';

  @override
  String get shareQrCode => 'Share QR code';

  @override
  String get qrShareFileName => 'blablax-qr.png';

  @override
  String get qrScanHint => 'Point your camera at a BlablaX QR code';

  @override
  String get qrNotBlablaX => 'This is not a BlablaX code';

  @override
  String get qrUserNotFound => 'User not found';

  @override
  String get qrCameraDenied => 'Camera access is needed to scan QR codes. Allow camera access in your phone settings and try again.';

  @override
  String get qrCameraError => 'Could not open the camera';

  @override
  String get qrScanFailed => 'Could not read that code. Try again.';

  @override
  String get qrPickFromGallery => 'Choose from gallery';

  @override
  String get qrNoCodeInImage => 'No QR code found in that image. Try another photo.';

  @override
  String get startChat => 'Start chat';

  @override
  String get contacts => 'Contacts';

  @override
  String get contactsEmpty => 'No contacts yet';

  @override
  String get contactsEmptyHint => 'Add someone by scanning their QR code or entering their BlablaX ID.';

  @override
  String get contactsNoResults => 'No contacts match your search';

  @override
  String get searchContacts => 'Search contacts';

  @override
  String get addContact => 'Add contact';

  @override
  String get addById => 'Enter a BlablaX ID';

  @override
  String get addByIdHint => 'Paste a BlablaX user ID or a blablax:// code';

  @override
  String get userIdInvalid => 'Enter a valid BlablaX ID';

  @override
  String get shareInvite => 'Share invite';

  @override
  String inviteText(String code) {
    return 'Join me on BlablaX! Add me with my code: $code';
  }

  @override
  String get contactsNote => 'BlablaX accounts use email, not phone numbers, so contacts here are people you chat with or add by QR code or ID — never matched from your phone\'s address book.';

  @override
  String get addedToContacts => 'Added to contacts';

  @override
  String get attachPhoto => 'Photo from gallery';

  @override
  String get attachVideo => 'Video from gallery';

  @override
  String get takePhoto => 'Take a photo';

  @override
  String get recordVideo => 'Record a video';

  @override
  String get uploading => 'Uploading…';

  @override
  String get uploadFailed => 'Could not upload. Please try again.';

  @override
  String get fileTooLarge => 'This file is larger than 100 MB.';

  @override
  String get pickFailed => 'Could not pick that file. Please try again.';

  @override
  String get imageQualityTitle => 'Photo quality';

  @override
  String imageQualityOriginal(String size) {
    return 'Original — $size';
  }

  @override
  String get imageQualityOriginalHint => 'Full resolution, larger file';

  @override
  String get imageQualityCompressed => 'Compressed';

  @override
  String get imageQualityCompressedHint => 'Smaller file, faster to send';

  @override
  String get imageQualityDefault => 'Default';

  @override
  String get photoUpdated => 'Profile photo updated';

  @override
  String get groupPhotoUpdated => 'Group photo updated';

  @override
  String get photoUpdateFailed => 'Could not update the photo. Please try again.';

  @override
  String get changeGroupPhoto => 'Change group photo';

  @override
  String get addCaption => 'Add a caption…';

  @override
  String get storyPosted => 'Story posted';

  @override
  String get storyDeleted => 'Story deleted';

  @override
  String get deleteStory => 'Delete story';

  @override
  String get noStories => 'No stories yet';

  @override
  String get noStoriesHint => 'Share a photo or video that disappears after 24 hours.';

  @override
  String get yourStory => 'Your story';

  @override
  String get imageMessage => 'Photo';

  @override
  String get videoMessage => 'Video';

  @override
  String get videoFailedToLoad => 'Could not load this video.';

  @override
  String get imageFailedToLoad => 'Could not load this photo.';

  @override
  String get mediaSendFailed => 'Could not send. Please try again.';

  @override
  String get voiceNoteUploadFailed => 'Could not send the voice note. Please try again.';

  @override
  String get tapToPlayVideo => 'Tap to play';

  @override
  String get viewPhoto => 'View photo';

  @override
  String storyHoursLeft(int hours) {
    return '${hours}h left';
  }

  @override
  String storyMinutesLeft(int minutes) {
    return '${minutes}m left';
  }

  @override
  String get storyLessThanMinute => 'less than a minute left';

  @override
  String get emoji => 'Emoji';

  @override
  String get imageQuality => 'Image quality';

  @override
  String get imageQualityOriginalLabel => 'Original';

  @override
  String get imageQualityHint => 'Original sends photos at full quality and uses more data.';

  @override
  String get removeContact => 'Remove contact';

  @override
  String removeContactConfirm(String name) {
    return 'Remove $name from your contacts?';
  }

  @override
  String get contactRemoved => 'Contact removed';

  @override
  String get councilRooms => 'Council rooms';

  @override
  String get newCouncil => 'New council';

  @override
  String get councilTopicLabel => 'What should the agents debate?';

  @override
  String get noCouncilsYet => 'No council rooms yet — start one and the agents will debate the topic.';

  @override
  String get twoFactorNoSession => 'Your sign-in expired. Please sign in again.';

  @override
  String get twoFactorCodeHint => 'Codes refresh every 30 seconds — use the current code from your authenticator app.';

  @override
  String get pushNotificationsHint => 'Turn off to stop all push notifications on this device.';

  @override
  String get messageNotificationsHint => 'Turn off to stop push notifications for new messages.';

  @override
  String get verificationCode => 'Verification code';

  @override
  String get enterSixDigitCode => 'Enter the 6-digit code.';

  @override
  String get signIn => 'Sign in';

  @override
  String get backToSignIn => 'Back to sign in';

  @override
  String get create => 'Create';

  @override
  String get realtimeConnecting => 'Connecting to live updates…';

  @override
  String get realtimeDisconnected => 'Connection lost — refreshing from the server';

  @override
  String get realtimeError => 'Live updates failed — refreshing from the server';

  @override
  String get realtimeNotConfigured => 'Live updates are not set up — showing server data';

  @override
  String get activeSessions => 'Active sessions';

  @override
  String get activeSessionsNote => 'You can have up to 5 active sessions. When you sign in on a new device beyond that, the oldest session is ended automatically.';

  @override
  String get thisDevice => 'This device';

  @override
  String get endSession => 'End';

  @override
  String get endSessionConfirm => 'End this session? That device will be signed out.';

  @override
  String get sessionEnded => 'Session ended';

  @override
  String get sessionEndFailed => 'Could not end the session. Please try again.';

  @override
  String get sessionsEmpty => 'No active sessions';

  @override
  String get sessionsLoadFailed => 'Could not load sessions.';

  @override
  String lastUsed(String time) {
    return 'Last used $time';
  }

  @override
  String get unknownDevice => 'Unknown device';

  @override
  String get memoryTitle => 'Conversation memory';

  @override
  String get memorySubtitle => 'Ask your chats, import WhatsApp exports and keep decisions.';

  @override
  String get importWhatsApp => 'Import WhatsApp chat';

  @override
  String get importWhatsAppHint => 'Upload a WhatsApp .txt export to ask it questions later.';

  @override
  String get pickTxtFile => 'Choose a .txt file';

  @override
  String get noFileChosen => 'No file chosen yet';

  @override
  String get confirmRights => 'I have the right to import this conversation';

  @override
  String get confirmRightsHint => 'Only import a conversation you are part of, or have permission to import.';

  @override
  String get uploadImport => 'Upload and import';

  @override
  String get importUploading => 'Uploading…';

  @override
  String importResult(int count) {
    return 'Imported $count messages';
  }

  @override
  String importParticipants(String names) {
    return 'Participants: $names';
  }

  @override
  String importFailed(String error) {
    return 'Import failed: $error';
  }

  @override
  String get importInvalidFile => 'This file does not look like a WhatsApp export. Please choose the .txt file WhatsApp exports.';

  @override
  String get importsEmpty => 'No imports yet — import a WhatsApp export to ask it questions.';

  @override
  String get importsTitle => 'My imports';

  @override
  String get deleteImport => 'Delete import';

  @override
  String get deleteImportConfirm => 'Delete this import? Its questions will stop working.';

  @override
  String get importDeleted => 'Import deleted';

  @override
  String get askConversation => 'Ask the conversation';

  @override
  String get askYourChats => 'Ask your chats';

  @override
  String get askHint => 'Ask a question about this conversation — the answer cites the messages it came from.';

  @override
  String get askQuestionLabel => 'Your question';

  @override
  String get askButton => 'Ask';

  @override
  String get asking => 'Asking…';

  @override
  String get askEmpty => 'No answer yet — ask a question above.';

  @override
  String get citations => 'Sources';

  @override
  String citationFrom(String name, String date) {
    return '$name · $date';
  }

  @override
  String get optInTitle => 'Let AI read this conversation';

  @override
  String get optInBody => 'Asking works only after you turn this on. The AI reads this conversation\'s messages to answer — nothing else changes.';

  @override
  String get optInEnable => 'Turn on memory for this chat';

  @override
  String get optInOn => 'AI can read this conversation';

  @override
  String optInFailed(String error) {
    return 'Could not change the setting: $error';
  }

  @override
  String get decisionsTitle => 'Decisions & appointments';

  @override
  String get decisionsEmpty => 'No decisions yet — add one, or extract them automatically.';

  @override
  String get addDecision => 'Add';

  @override
  String get decisionTextLabel => 'Decision or appointment';

  @override
  String get decisionKindDecision => 'Decision';

  @override
  String get decisionKindAppointment => 'Appointment';

  @override
  String get dueDate => 'Due date';

  @override
  String get pickDate => 'Pick a date';

  @override
  String get extractDecisions => 'Extract automatically';

  @override
  String get extractingDecisions => 'Extracting…';

  @override
  String get decisionSaved => 'Saved';

  @override
  String get decisionDeleted => 'Deleted';

  @override
  String get decisionDeleteConfirm => 'Delete this item?';

  @override
  String get editDecision => 'Edit';

  @override
  String get guestLinkTitle => 'Guest link';

  @override
  String get guestLinkBody => 'Anyone with this link can read this conversation in their browser — read-only, no account needed.';

  @override
  String get shareGuestLink => 'Share guest link';

  @override
  String get createGuestLink => 'Create guest link';

  @override
  String get copyLink => 'Copy link';

  @override
  String get linkCopied => 'Link copied';

  @override
  String get revokeLink => 'Revoke link';

  @override
  String get linkRevoked => 'Link revoked';

  @override
  String guestLinkFailed(String error) {
    return 'Could not create the link: $error';
  }

  @override
  String get guestLinkExpires => 'Link expires in 7 days';

  @override
  String get openDecisions => 'Decisions board';

  @override
  String get group_addMember => 'Add member';

  @override
  String get group_removeMember => 'Remove member';

  @override
  String get group_removeMemberConfirm => 'Remove this member from the group?';

  @override
  String get group_memberRemoved => 'Member removed';

  @override
  String get group_memberAdded => 'Member added';

  @override
  String get group_makeAdmin => 'Make admin';

  @override
  String get group_removeAdmin => 'Remove admin';

  @override
  String get group_roleUpdated => 'Role updated';

  @override
  String get group_muted => 'Muted';

  @override
  String get group_unmuted => 'Unmuted';

  @override
  String get group_mute => 'Mute';

  @override
  String get group_unmute => 'Unmute';

  @override
  String get group_noMembers => 'No members listed.';

  @override
  String get group_notFound => 'Group not found.';

  @override
  String get group_couldNotLoad => 'Could not load group.';

  @override
  String get group_couldNotLoadGroups => 'Could not load groups.';

  @override
  String get group_openChat => 'Open chat';

  @override
  String group_addMemberFailed(String error) {
    return 'Could not add member: $error';
  }

  @override
  String group_couldNotRemove(String error) {
    return 'Could not remove member: $error';
  }

  @override
  String group_couldNotChangeRole(String error) {
    return 'Could not change role: $error';
  }

  @override
  String group_couldNotMute(String error) {
    return 'Could not change mute setting: $error';
  }

  @override
  String group_couldNotLeave(String error) {
    return 'Could not leave the group: $error';
  }

  @override
  String get group_searchUsers => 'Search users by name or email';

  @override
  String get group_searchToAdd => 'Type to search for users to add';

  @override
  String get group_noUsersFound => 'No users found';

  @override
  String get group_nameRequired => 'Group name is required.';

  @override
  String get group_addAtLeastOne => 'Add at least one member.';

  @override
  String group_createFailed(String error) {
    return 'Could not create group: $error';
  }

  @override
  String get group_roleOwner => 'Owner';

  @override
  String get group_roleAdmin => 'Admin';

  @override
  String get group_roleMember => 'Member';

  @override
  String get group_you => 'You';

  @override
  String get group_onlyOwnerCanManage => 'Only the group owner can remove members or change roles.';

  @override
  String group_membersCount(String count) {
    return '$count members';
  }

  @override
  String get group_noGroupsYet => 'No groups yet.\nCreate a group to chat with several people at once.';

  @override
  String get chat_mute => 'Mute';

  @override
  String get chat_unmute => 'Unmute';

  @override
  String get admin_accessRequired => 'Admin access required';

  @override
  String get admin_accessRequiredBody => 'You do not have admin access. Contact an administrator if you need it.';

  @override
  String get admin_users => 'Users';

  @override
  String get admin_reports => 'Reports';

  @override
  String get admin_aiProviders => 'AI Providers / Models';

  @override
  String get admin_agents => 'Agents';

  @override
  String get admin_subscriptions => 'Subscriptions';

  @override
  String get admin_systemHealth => 'System Health';

  @override
  String get admin_auditLog => 'Audit Log';

  @override
  String get group_nameLabel => 'Group name';
}
