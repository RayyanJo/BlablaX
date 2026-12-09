import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'gen/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en')
  ];

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @aboutVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String aboutVersion(String version);

  /// No description provided for @account.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get account;

  /// No description provided for @bio.
  ///
  /// In en, this message translates to:
  /// **'Bio'**
  String get bio;

  /// No description provided for @bioHint.
  ///
  /// In en, this message translates to:
  /// **'Tell others a little about yourself'**
  String get bioHint;

  /// No description provided for @bioTooLong.
  ///
  /// In en, this message translates to:
  /// **'Bio must be 500 characters or fewer'**
  String get bioTooLong;

  /// No description provided for @block_blockFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not block this user. Please try again.'**
  String get block_blockFailed;

  /// No description provided for @block_blockUser.
  ///
  /// In en, this message translates to:
  /// **'Block'**
  String get block_blockUser;

  /// No description provided for @block_blockedUsers.
  ///
  /// In en, this message translates to:
  /// **'Blocked users'**
  String get block_blockedUsers;

  /// No description provided for @block_confirm.
  ///
  /// In en, this message translates to:
  /// **'Block this user? They won\'t be able to send you messages.'**
  String get block_confirm;

  /// No description provided for @block_empty.
  ///
  /// In en, this message translates to:
  /// **'No blocked users yet'**
  String get block_empty;

  /// No description provided for @block_listNote.
  ///
  /// In en, this message translates to:
  /// **'Users you blocked from this device.'**
  String get block_listNote;

  /// No description provided for @block_searchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No users found'**
  String get block_searchEmpty;

  /// No description provided for @block_searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search by name or email'**
  String get block_searchHint;

  /// No description provided for @block_unblockUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unblocking isn\'t available yet — the server doesn\'t offer an unblock option.'**
  String get block_unblockUnavailable;

  /// No description provided for @block_userBlocked.
  ///
  /// In en, this message translates to:
  /// **'User blocked'**
  String get block_userBlocked;

  /// No description provided for @blockedUsersNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Blocked users are not available yet'**
  String get blockedUsersNotAvailable;

  /// No description provided for @changePhoto.
  ///
  /// In en, this message translates to:
  /// **'Change photo'**
  String get changePhoto;

  /// No description provided for @chat_askAiPrivateFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t get a private AI answer. Please try again.'**
  String get chat_askAiPrivateFailed;

  /// No description provided for @chat_askAiPrivateThinking.
  ///
  /// In en, this message translates to:
  /// **'Asking AI privately…'**
  String get chat_askAiPrivateThinking;

  /// No description provided for @chat_askAiPrivateUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Private AI answers aren\'t available yet — please try again later.'**
  String get chat_askAiPrivateUnavailable;

  /// No description provided for @chat_conversationDeleted.
  ///
  /// In en, this message translates to:
  /// **'Conversation deleted'**
  String get chat_conversationDeleted;

  /// No description provided for @chat_deleteConversation.
  ///
  /// In en, this message translates to:
  /// **'Delete conversation'**
  String get chat_deleteConversation;

  /// No description provided for @chat_deleteConversationConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this conversation? It will be removed from your chats.'**
  String get chat_deleteConversationConfirm;

  /// No description provided for @chat_fallbackTitle.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get chat_fallbackTitle;

  /// No description provided for @chat_groupFallbackTitle.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get chat_groupFallbackTitle;

  /// No description provided for @chat_leftGroup.
  ///
  /// In en, this message translates to:
  /// **'You left the group'**
  String get chat_leftGroup;

  /// No description provided for @chat_leaveGroup.
  ///
  /// In en, this message translates to:
  /// **'Leave group'**
  String get chat_leaveGroup;

  /// No description provided for @chat_leaveGroupConfirm.
  ///
  /// In en, this message translates to:
  /// **'Leave this group? You will stop receiving its messages.'**
  String get chat_leaveGroupConfirm;

  /// No description provided for @chat_onlyYouCanSee.
  ///
  /// In en, this message translates to:
  /// **'Only you can see this'**
  String get chat_onlyYouCanSee;

  /// No description provided for @chat_pin.
  ///
  /// In en, this message translates to:
  /// **'Pin'**
  String get chat_pin;

  /// No description provided for @chat_recordingTapToStop.
  ///
  /// In en, this message translates to:
  /// **'Recording — tap stop'**
  String get chat_recordingTapToStop;

  /// No description provided for @chat_source.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get chat_source;

  /// No description provided for @chat_unpin.
  ///
  /// In en, this message translates to:
  /// **'Unpin'**
  String get chat_unpin;

  /// No description provided for @displayName.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get displayName;

  /// No description provided for @displayNameEmpty.
  ///
  /// In en, this message translates to:
  /// **'Please enter a display name'**
  String get displayNameEmpty;

  /// No description provided for @displayNameTooLong.
  ///
  /// In en, this message translates to:
  /// **'Display name must be 100 characters or fewer'**
  String get displayNameTooLong;

  /// No description provided for @editProfile.
  ///
  /// In en, this message translates to:
  /// **'Edit profile'**
  String get editProfile;

  /// No description provided for @messageNotifications.
  ///
  /// In en, this message translates to:
  /// **'Message notifications'**
  String get messageNotifications;

  /// No description provided for @profileDetailsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Sign-in details are not available yet.'**
  String get profileDetailsUnavailable;

  /// No description provided for @profilePhotoComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Profile photo coming soon — with photo sending'**
  String get profilePhotoComingSoon;

  /// No description provided for @profileSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save your profile. Please try again.'**
  String get profileSaveFailed;

  /// No description provided for @profileSaved.
  ///
  /// In en, this message translates to:
  /// **'Profile saved'**
  String get profileSaved;

  /// No description provided for @pushNotifications.
  ///
  /// In en, this message translates to:
  /// **'Push notifications'**
  String get pushNotifications;

  /// No description provided for @addMembers.
  ///
  /// In en, this message translates to:
  /// **'Add members'**
  String get addMembers;

  /// No description provided for @adminDashboard.
  ///
  /// In en, this message translates to:
  /// **'Admin dashboard'**
  String get adminDashboard;

  /// No description provided for @agentDetail.
  ///
  /// In en, this message translates to:
  /// **'Agent details'**
  String get agentDetail;

  /// No description provided for @agents.
  ///
  /// In en, this message translates to:
  /// **'Agents'**
  String get agents;

  /// No description provided for @aiAssistant.
  ///
  /// In en, this message translates to:
  /// **'AI Assistant'**
  String get aiAssistant;

  /// No description provided for @aiChat.
  ///
  /// In en, this message translates to:
  /// **'AI Chat'**
  String get aiChat;

  /// The app name shown in the title bar.
  ///
  /// In en, this message translates to:
  /// **'BlablaX'**
  String get appName;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @attach.
  ///
  /// In en, this message translates to:
  /// **'Attach'**
  String get attach;

  /// No description provided for @calling.
  ///
  /// In en, this message translates to:
  /// **'Calling…'**
  String get calling;

  /// No description provided for @camera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get camera;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @chats.
  ///
  /// In en, this message translates to:
  /// **'Chats'**
  String get chats;

  /// No description provided for @chooseModel.
  ///
  /// In en, this message translates to:
  /// **'Choose model'**
  String get chooseModel;

  /// No description provided for @createAccount.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get createAccount;

  /// No description provided for @createGroup.
  ///
  /// In en, this message translates to:
  /// **'Create group'**
  String get createGroup;

  /// No description provided for @darkMode.
  ///
  /// In en, this message translates to:
  /// **'Dark mode'**
  String get darkMode;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @email.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get email;

  /// No description provided for @emptyChats.
  ///
  /// In en, this message translates to:
  /// **'No chats yet'**
  String get emptyChats;

  /// No description provided for @endCall.
  ///
  /// In en, this message translates to:
  /// **'End call'**
  String get endCall;

  /// No description provided for @error.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get error;

  /// No description provided for @file.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get file;

  /// No description provided for @forgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPassword;

  /// No description provided for @groups.
  ///
  /// In en, this message translates to:
  /// **'Groups'**
  String get groups;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @lang_chooseLanguage.
  ///
  /// In en, this message translates to:
  /// **'Choose your language'**
  String get lang_chooseLanguage;

  /// No description provided for @lang_chooseLanguageHint.
  ///
  /// In en, this message translates to:
  /// **'You can change this later in Settings.'**
  String get lang_chooseLanguageHint;

  /// No description provided for @lang_continue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get lang_continue;

  /// No description provided for @lightMode.
  ///
  /// In en, this message translates to:
  /// **'Light mode'**
  String get lightMode;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get loading;

  /// No description provided for @login.
  ///
  /// In en, this message translates to:
  /// **'Log in'**
  String get login;

  /// No description provided for @loginButton.
  ///
  /// In en, this message translates to:
  /// **'Log in'**
  String get loginButton;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get logout;

  /// No description provided for @members.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get members;

  /// No description provided for @moderation.
  ///
  /// In en, this message translates to:
  /// **'Moderation'**
  String get moderation;

  /// No description provided for @newAgent.
  ///
  /// In en, this message translates to:
  /// **'New agent'**
  String get newAgent;

  /// No description provided for @newChat.
  ///
  /// In en, this message translates to:
  /// **'New chat'**
  String get newChat;

  /// No description provided for @noResults.
  ///
  /// In en, this message translates to:
  /// **'No results found'**
  String get noResults;

  /// No description provided for @notifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// No description provided for @offline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get offline;

  /// No description provided for @online.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get online;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @privacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get privacy;

  /// No description provided for @profile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// No description provided for @register.
  ///
  /// In en, this message translates to:
  /// **'Register'**
  String get register;

  /// Shared by chat and common sections.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @send.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get send;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @sounds.
  ///
  /// In en, this message translates to:
  /// **'Sounds'**
  String get sounds;

  /// No description provided for @soundsEnabled.
  ///
  /// In en, this message translates to:
  /// **'App sounds'**
  String get soundsEnabled;

  /// No description provided for @soundsHint.
  ///
  /// In en, this message translates to:
  /// **'Short, quiet sounds for typing, sending and receiving.'**
  String get soundsHint;

  /// No description provided for @streaming.
  ///
  /// In en, this message translates to:
  /// **'Streaming…'**
  String get streaming;

  /// No description provided for @system.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get system;

  /// No description provided for @systemTheme.
  ///
  /// In en, this message translates to:
  /// **'System theme'**
  String get systemTheme;

  /// No description provided for @transcriptionAsSpoken.
  ///
  /// In en, this message translates to:
  /// **'As spoken (dialect)'**
  String get transcriptionAsSpoken;

  /// No description provided for @transcriptionAsSpokenHint.
  ///
  /// In en, this message translates to:
  /// **'Transcript shows the words as said.'**
  String get transcriptionAsSpokenHint;

  /// No description provided for @transcriptionLanguage.
  ///
  /// In en, this message translates to:
  /// **'Transcription language'**
  String get transcriptionLanguage;

  /// No description provided for @transcriptionToMsa.
  ///
  /// In en, this message translates to:
  /// **'Convert to Modern Standard Arabic'**
  String get transcriptionToMsa;

  /// No description provided for @transcriptionToMsaHint.
  ///
  /// In en, this message translates to:
  /// **'Converted text is labelled, and the original dialect text is kept with it.'**
  String get transcriptionToMsaHint;

  /// No description provided for @twoFactorHint.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code from your authenticator app.'**
  String get twoFactorHint;

  /// No description provided for @twoFactorTitle.
  ///
  /// In en, this message translates to:
  /// **'Two-factor authentication'**
  String get twoFactorTitle;

  /// No description provided for @typeMessage.
  ///
  /// In en, this message translates to:
  /// **'Type a message'**
  String get typeMessage;

  /// No description provided for @typing.
  ///
  /// In en, this message translates to:
  /// **'Typing…'**
  String get typing;

  /// No description provided for @users.
  ///
  /// In en, this message translates to:
  /// **'Users'**
  String get users;

  /// No description provided for @verify.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get verify;

  /// No description provided for @videoCall.
  ///
  /// In en, this message translates to:
  /// **'Video call'**
  String get videoCall;

  /// No description provided for @voiceAndAi.
  ///
  /// In en, this message translates to:
  /// **'Voice & AI'**
  String get voiceAndAi;

  /// No description provided for @voiceCall.
  ///
  /// In en, this message translates to:
  /// **'Voice call'**
  String get voiceCall;

  /// No description provided for @voiceNote.
  ///
  /// In en, this message translates to:
  /// **'Voice note'**
  String get voiceNote;

  /// No description provided for @reply.
  ///
  /// In en, this message translates to:
  /// **'Reply'**
  String get reply;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @edited.
  ///
  /// In en, this message translates to:
  /// **'Edited'**
  String get edited;

  /// No description provided for @disappearingMessages.
  ///
  /// In en, this message translates to:
  /// **'Disappearing messages'**
  String get disappearingMessages;

  /// No description provided for @disappearingOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get disappearingOff;

  /// No description provided for @disappearing24h.
  ///
  /// In en, this message translates to:
  /// **'24 hours'**
  String get disappearing24h;

  /// No description provided for @disappearing7d.
  ///
  /// In en, this message translates to:
  /// **'7 days'**
  String get disappearing7d;

  /// No description provided for @disappearing90d.
  ///
  /// In en, this message translates to:
  /// **'90 days'**
  String get disappearing90d;

  /// No description provided for @disappearingActive24h.
  ///
  /// In en, this message translates to:
  /// **'Messages in this chat disappear after 24 hours'**
  String get disappearingActive24h;

  /// No description provided for @disappearingActive7d.
  ///
  /// In en, this message translates to:
  /// **'Messages in this chat disappear after 7 days'**
  String get disappearingActive7d;

  /// No description provided for @disappearingActive90d.
  ///
  /// In en, this message translates to:
  /// **'Messages in this chat disappear after 90 days'**
  String get disappearingActive90d;

  /// No description provided for @deleteMessageConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this message permanently?'**
  String get deleteMessageConfirm;

  /// No description provided for @star.
  ///
  /// In en, this message translates to:
  /// **'Star'**
  String get star;

  /// No description provided for @unstar.
  ///
  /// In en, this message translates to:
  /// **'Unstar'**
  String get unstar;

  /// No description provided for @starredMessages.
  ///
  /// In en, this message translates to:
  /// **'Starred messages'**
  String get starredMessages;

  /// No description provided for @starredEmpty.
  ///
  /// In en, this message translates to:
  /// **'No starred messages yet'**
  String get starredEmpty;

  /// No description provided for @starredEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Star a message to find it here later.'**
  String get starredEmptyHint;

  /// No description provided for @searchStarred.
  ///
  /// In en, this message translates to:
  /// **'Search starred messages'**
  String get searchStarred;

  /// No description provided for @archived.
  ///
  /// In en, this message translates to:
  /// **'Archived'**
  String get archived;

  /// No description provided for @archive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get archive;

  /// No description provided for @unarchive.
  ///
  /// In en, this message translates to:
  /// **'Unarchive'**
  String get unarchive;

  /// No description provided for @archivedEmpty.
  ///
  /// In en, this message translates to:
  /// **'No archived chats'**
  String get archivedEmpty;

  /// No description provided for @archivedEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Archived chats will appear here.'**
  String get archivedEmptyHint;

  /// No description provided for @aiChatLabel.
  ///
  /// In en, this message translates to:
  /// **'AI chat'**
  String get aiChatLabel;

  /// No description provided for @dolphinMessage.
  ///
  /// In en, this message translates to:
  /// **'🐬 Dolphin'**
  String get dolphinMessage;

  /// No description provided for @dolphinSend.
  ///
  /// In en, this message translates to:
  /// **'Send a dolphin'**
  String get dolphinSend;

  /// No description provided for @emptyChatsHint.
  ///
  /// In en, this message translates to:
  /// **'Start a new chat — or send a dolphin to say hello.'**
  String get emptyChatsHint;

  /// No description provided for @emptyMessages.
  ///
  /// In en, this message translates to:
  /// **'No messages yet'**
  String get emptyMessages;

  /// No description provided for @emptyMessagesHint.
  ///
  /// In en, this message translates to:
  /// **'Say hello — or send a dolphin.'**
  String get emptyMessagesHint;

  /// No description provided for @searchInChat.
  ///
  /// In en, this message translates to:
  /// **'Search in chat'**
  String get searchInChat;

  /// No description provided for @searchNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matches in this chat'**
  String get searchNoMatches;

  /// No description provided for @splashSlogan.
  ///
  /// In en, this message translates to:
  /// **'Talk beyond words.'**
  String get splashSlogan;

  /// No description provided for @blabaxAi.
  ///
  /// In en, this message translates to:
  /// **'BlabaX AI'**
  String get blabaxAi;

  /// No description provided for @blabaxSubtitle.
  ///
  /// In en, this message translates to:
  /// **'AI chat, agents & tools'**
  String get blabaxSubtitle;

  /// No description provided for @myBlablaX.
  ///
  /// In en, this message translates to:
  /// **'MyBlablaX'**
  String get myBlablaX;

  /// No description provided for @myBlablaXSubtitle.
  ///
  /// In en, this message translates to:
  /// **'My space: status, starred & archive'**
  String get myBlablaXSubtitle;

  /// No description provided for @status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get status;

  /// No description provided for @createStatus.
  ///
  /// In en, this message translates to:
  /// **'Create status'**
  String get createStatus;

  /// No description provided for @statusComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Status is coming with photo sending'**
  String get statusComingSoon;

  /// No description provided for @statusComingSoonHint.
  ///
  /// In en, this message translates to:
  /// **'Your 24-hour status will live here once photo sending is ready.'**
  String get statusComingSoonHint;

  /// No description provided for @myMedia.
  ///
  /// In en, this message translates to:
  /// **'My media'**
  String get myMedia;

  /// No description provided for @myMediaEmpty.
  ///
  /// In en, this message translates to:
  /// **'No media yet — photos, videos and files you send or receive will appear here.'**
  String get myMediaEmpty;

  /// No description provided for @aiUsage.
  ///
  /// In en, this message translates to:
  /// **'AI usage'**
  String get aiUsage;

  /// No description provided for @comingSoon.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get comingSoon;

  /// No description provided for @comingSoonMessage.
  ///
  /// In en, this message translates to:
  /// **'This feature is coming in a later step.'**
  String get comingSoonMessage;

  /// No description provided for @councilComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Agent Council rooms need a room picker first — coming in a later step.'**
  String get councilComingSoon;

  /// No description provided for @polls.
  ///
  /// In en, this message translates to:
  /// **'Polls'**
  String get polls;

  /// No description provided for @communities.
  ///
  /// In en, this message translates to:
  /// **'Communities'**
  String get communities;

  /// No description provided for @groupMigrationKit.
  ///
  /// In en, this message translates to:
  /// **'Group migration kit'**
  String get groupMigrationKit;

  /// No description provided for @groupSummaries.
  ///
  /// In en, this message translates to:
  /// **'Group catch-up'**
  String get groupSummaries;

  /// No description provided for @semanticSearch.
  ///
  /// In en, this message translates to:
  /// **'Ask your chats'**
  String get semanticSearch;

  /// No description provided for @taskAssistant.
  ///
  /// In en, this message translates to:
  /// **'Task assistant'**
  String get taskAssistant;

  /// No description provided for @imageGeneration.
  ///
  /// In en, this message translates to:
  /// **'AI image generation'**
  String get imageGeneration;

  /// No description provided for @askAiAboutStarred.
  ///
  /// In en, this message translates to:
  /// **'Ask AI about starred'**
  String get askAiAboutStarred;

  /// No description provided for @agentCouncil.
  ///
  /// In en, this message translates to:
  /// **'Agent Council'**
  String get agentCouncil;

  /// No description provided for @agentsGroup.
  ///
  /// In en, this message translates to:
  /// **'Agents group'**
  String get agentsGroup;

  /// No description provided for @aiOffSwitch.
  ///
  /// In en, this message translates to:
  /// **'Turn off AI'**
  String get aiOffSwitch;

  /// No description provided for @smartReplies.
  ///
  /// In en, this message translates to:
  /// **'Smart replies'**
  String get smartReplies;

  /// No description provided for @translation.
  ///
  /// In en, this message translates to:
  /// **'Translation'**
  String get translation;

  /// No description provided for @lastSeen.
  ///
  /// In en, this message translates to:
  /// **'Last seen {time}'**
  String lastSeen(String time);

  /// No description provided for @myQrCode.
  ///
  /// In en, this message translates to:
  /// **'My QR code'**
  String get myQrCode;

  /// No description provided for @scanQrCode.
  ///
  /// In en, this message translates to:
  /// **'Scan QR code'**
  String get scanQrCode;

  /// No description provided for @shareQrCode.
  ///
  /// In en, this message translates to:
  /// **'Share QR code'**
  String get shareQrCode;

  /// No description provided for @qrShareFileName.
  ///
  /// In en, this message translates to:
  /// **'blablax-qr.png'**
  String get qrShareFileName;

  /// No description provided for @qrScanHint.
  ///
  /// In en, this message translates to:
  /// **'Point your camera at a BlablaX QR code'**
  String get qrScanHint;

  /// No description provided for @qrNotBlablaX.
  ///
  /// In en, this message translates to:
  /// **'This is not a BlablaX code'**
  String get qrNotBlablaX;

  /// No description provided for @qrUserNotFound.
  ///
  /// In en, this message translates to:
  /// **'User not found'**
  String get qrUserNotFound;

  /// No description provided for @qrCameraDenied.
  ///
  /// In en, this message translates to:
  /// **'Camera access is needed to scan QR codes. Allow camera access in your phone settings and try again.'**
  String get qrCameraDenied;

  /// No description provided for @qrCameraError.
  ///
  /// In en, this message translates to:
  /// **'Could not open the camera'**
  String get qrCameraError;

  /// No description provided for @qrScanFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read that code. Try again.'**
  String get qrScanFailed;

  /// No description provided for @qrPickFromGallery.
  ///
  /// In en, this message translates to:
  /// **'Choose from gallery'**
  String get qrPickFromGallery;

  /// No description provided for @qrNoCodeInImage.
  ///
  /// In en, this message translates to:
  /// **'No QR code found in that image. Try another photo.'**
  String get qrNoCodeInImage;

  /// No description provided for @startChat.
  ///
  /// In en, this message translates to:
  /// **'Start chat'**
  String get startChat;

  /// No description provided for @contacts.
  ///
  /// In en, this message translates to:
  /// **'Contacts'**
  String get contacts;

  /// No description provided for @contactsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No contacts yet'**
  String get contactsEmpty;

  /// No description provided for @contactsEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Add someone by scanning their QR code or entering their BlablaX ID.'**
  String get contactsEmptyHint;

  /// No description provided for @contactsNoResults.
  ///
  /// In en, this message translates to:
  /// **'No contacts match your search'**
  String get contactsNoResults;

  /// No description provided for @searchContacts.
  ///
  /// In en, this message translates to:
  /// **'Search contacts'**
  String get searchContacts;

  /// No description provided for @addContact.
  ///
  /// In en, this message translates to:
  /// **'Add contact'**
  String get addContact;

  /// No description provided for @addById.
  ///
  /// In en, this message translates to:
  /// **'Enter a BlablaX ID'**
  String get addById;

  /// No description provided for @addByIdHint.
  ///
  /// In en, this message translates to:
  /// **'Paste a BlablaX user ID or a blablax:// code'**
  String get addByIdHint;

  /// No description provided for @userIdInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid BlablaX ID'**
  String get userIdInvalid;

  /// No description provided for @shareInvite.
  ///
  /// In en, this message translates to:
  /// **'Share invite'**
  String get shareInvite;

  /// No description provided for @inviteText.
  ///
  /// In en, this message translates to:
  /// **'Join me on BlablaX! Add me with my code: {code}'**
  String inviteText(String code);

  /// No description provided for @contactsNote.
  ///
  /// In en, this message translates to:
  /// **'BlablaX accounts use email, not phone numbers, so contacts here are people you chat with or add by QR code or ID — never matched from your phone\'s address book.'**
  String get contactsNote;

  /// No description provided for @addedToContacts.
  ///
  /// In en, this message translates to:
  /// **'Added to contacts'**
  String get addedToContacts;

  /// No description provided for @attachPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photo from gallery'**
  String get attachPhoto;

  /// No description provided for @attachVideo.
  ///
  /// In en, this message translates to:
  /// **'Video from gallery'**
  String get attachVideo;

  /// No description provided for @takePhoto.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get takePhoto;

  /// No description provided for @recordVideo.
  ///
  /// In en, this message translates to:
  /// **'Record a video'**
  String get recordVideo;

  /// No description provided for @uploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading…'**
  String get uploading;

  /// No description provided for @uploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not upload. Please try again.'**
  String get uploadFailed;

  /// No description provided for @fileTooLarge.
  ///
  /// In en, this message translates to:
  /// **'This file is larger than 100 MB.'**
  String get fileTooLarge;

  /// No description provided for @pickFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not pick that file. Please try again.'**
  String get pickFailed;

  /// No description provided for @imageQualityTitle.
  ///
  /// In en, this message translates to:
  /// **'Photo quality'**
  String get imageQualityTitle;

  /// No description provided for @imageQualityOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original — {size}'**
  String imageQualityOriginal(String size);

  /// No description provided for @imageQualityOriginalHint.
  ///
  /// In en, this message translates to:
  /// **'Full resolution, larger file'**
  String get imageQualityOriginalHint;

  /// No description provided for @imageQualityCompressed.
  ///
  /// In en, this message translates to:
  /// **'Compressed'**
  String get imageQualityCompressed;

  /// No description provided for @imageQualityCompressedHint.
  ///
  /// In en, this message translates to:
  /// **'Smaller file, faster to send'**
  String get imageQualityCompressedHint;

  /// No description provided for @imageQualityDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get imageQualityDefault;

  /// No description provided for @photoUpdated.
  ///
  /// In en, this message translates to:
  /// **'Profile photo updated'**
  String get photoUpdated;

  /// No description provided for @groupPhotoUpdated.
  ///
  /// In en, this message translates to:
  /// **'Group photo updated'**
  String get groupPhotoUpdated;

  /// No description provided for @photoUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update the photo. Please try again.'**
  String get photoUpdateFailed;

  /// No description provided for @changeGroupPhoto.
  ///
  /// In en, this message translates to:
  /// **'Change group photo'**
  String get changeGroupPhoto;

  /// No description provided for @addCaption.
  ///
  /// In en, this message translates to:
  /// **'Add a caption…'**
  String get addCaption;

  /// No description provided for @storyPosted.
  ///
  /// In en, this message translates to:
  /// **'Story posted'**
  String get storyPosted;

  /// No description provided for @storyDeleted.
  ///
  /// In en, this message translates to:
  /// **'Story deleted'**
  String get storyDeleted;

  /// No description provided for @deleteStory.
  ///
  /// In en, this message translates to:
  /// **'Delete story'**
  String get deleteStory;

  /// No description provided for @noStories.
  ///
  /// In en, this message translates to:
  /// **'No stories yet'**
  String get noStories;

  /// No description provided for @noStoriesHint.
  ///
  /// In en, this message translates to:
  /// **'Share a photo or video that disappears after 24 hours.'**
  String get noStoriesHint;

  /// No description provided for @yourStory.
  ///
  /// In en, this message translates to:
  /// **'Your story'**
  String get yourStory;

  /// No description provided for @imageMessage.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get imageMessage;

  /// No description provided for @videoMessage.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get videoMessage;

  /// No description provided for @videoFailedToLoad.
  ///
  /// In en, this message translates to:
  /// **'Could not load this video.'**
  String get videoFailedToLoad;

  /// No description provided for @imageFailedToLoad.
  ///
  /// In en, this message translates to:
  /// **'Could not load this photo.'**
  String get imageFailedToLoad;

  /// No description provided for @mediaSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not send. Please try again.'**
  String get mediaSendFailed;

  /// No description provided for @voiceNoteUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not send the voice note. Please try again.'**
  String get voiceNoteUploadFailed;

  /// No description provided for @tapToPlayVideo.
  ///
  /// In en, this message translates to:
  /// **'Tap to play'**
  String get tapToPlayVideo;

  /// No description provided for @viewPhoto.
  ///
  /// In en, this message translates to:
  /// **'View photo'**
  String get viewPhoto;

  /// No description provided for @storyHoursLeft.
  ///
  /// In en, this message translates to:
  /// **'{hours}h left'**
  String storyHoursLeft(int hours);

  /// No description provided for @storyMinutesLeft.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m left'**
  String storyMinutesLeft(int minutes);

  /// No description provided for @storyLessThanMinute.
  ///
  /// In en, this message translates to:
  /// **'less than a minute left'**
  String get storyLessThanMinute;

  /// No description provided for @emoji.
  ///
  /// In en, this message translates to:
  /// **'Emoji'**
  String get emoji;

  /// No description provided for @imageQuality.
  ///
  /// In en, this message translates to:
  /// **'Image quality'**
  String get imageQuality;

  /// No description provided for @imageQualityOriginalLabel.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get imageQualityOriginalLabel;

  /// No description provided for @imageQualityHint.
  ///
  /// In en, this message translates to:
  /// **'Original sends photos at full quality and uses more data.'**
  String get imageQualityHint;

  /// No description provided for @removeContact.
  ///
  /// In en, this message translates to:
  /// **'Remove contact'**
  String get removeContact;

  /// No description provided for @removeContactConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove {name} from your contacts?'**
  String removeContactConfirm(String name);

  /// No description provided for @contactRemoved.
  ///
  /// In en, this message translates to:
  /// **'Contact removed'**
  String get contactRemoved;

  /// No description provided for @councilRooms.
  ///
  /// In en, this message translates to:
  /// **'Council rooms'**
  String get councilRooms;

  /// No description provided for @newCouncil.
  ///
  /// In en, this message translates to:
  /// **'New council'**
  String get newCouncil;

  /// No description provided for @councilTopicLabel.
  ///
  /// In en, this message translates to:
  /// **'What should the agents debate?'**
  String get councilTopicLabel;

  /// No description provided for @noCouncilsYet.
  ///
  /// In en, this message translates to:
  /// **'No council rooms yet — start one and the agents will debate the topic.'**
  String get noCouncilsYet;

  /// No description provided for @twoFactorNoSession.
  ///
  /// In en, this message translates to:
  /// **'Your sign-in expired. Please sign in again.'**
  String get twoFactorNoSession;

  /// No description provided for @twoFactorCodeHint.
  ///
  /// In en, this message translates to:
  /// **'Codes refresh every 30 seconds — use the current code from your authenticator app.'**
  String get twoFactorCodeHint;

  /// No description provided for @pushNotificationsHint.
  ///
  /// In en, this message translates to:
  /// **'Turn off to stop all push notifications on this device.'**
  String get pushNotificationsHint;

  /// No description provided for @messageNotificationsHint.
  ///
  /// In en, this message translates to:
  /// **'Turn off to stop push notifications for new messages.'**
  String get messageNotificationsHint;

  /// No description provided for @verificationCode.
  ///
  /// In en, this message translates to:
  /// **'Verification code'**
  String get verificationCode;

  /// No description provided for @enterSixDigitCode.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code.'**
  String get enterSixDigitCode;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signIn;

  /// No description provided for @backToSignIn.
  ///
  /// In en, this message translates to:
  /// **'Back to sign in'**
  String get backToSignIn;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @realtimeConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting to live updates…'**
  String get realtimeConnecting;

  /// No description provided for @realtimeDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Connection lost — refreshing from the server'**
  String get realtimeDisconnected;

  /// No description provided for @realtimeError.
  ///
  /// In en, this message translates to:
  /// **'Live updates failed — refreshing from the server'**
  String get realtimeError;

  /// No description provided for @realtimeNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Live updates are not set up — showing server data'**
  String get realtimeNotConfigured;

  /// No description provided for @activeSessions.
  ///
  /// In en, this message translates to:
  /// **'Active sessions'**
  String get activeSessions;

  /// No description provided for @activeSessionsNote.
  ///
  /// In en, this message translates to:
  /// **'You can have up to 5 active sessions. When you sign in on a new device beyond that, the oldest session is ended automatically.'**
  String get activeSessionsNote;

  /// No description provided for @thisDevice.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get thisDevice;

  /// No description provided for @endSession.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get endSession;

  /// No description provided for @endSessionConfirm.
  ///
  /// In en, this message translates to:
  /// **'End this session? That device will be signed out.'**
  String get endSessionConfirm;

  /// No description provided for @sessionEnded.
  ///
  /// In en, this message translates to:
  /// **'Session ended'**
  String get sessionEnded;

  /// No description provided for @sessionEndFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not end the session. Please try again.'**
  String get sessionEndFailed;

  /// No description provided for @sessionsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No active sessions'**
  String get sessionsEmpty;

  /// No description provided for @sessionsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load sessions.'**
  String get sessionsLoadFailed;

  /// No description provided for @lastUsed.
  ///
  /// In en, this message translates to:
  /// **'Last used {time}'**
  String lastUsed(String time);

  /// No description provided for @unknownDevice.
  ///
  /// In en, this message translates to:
  /// **'Unknown device'**
  String get unknownDevice;

  /// No description provided for @memoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Conversation memory'**
  String get memoryTitle;

  /// No description provided for @memorySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Ask your chats, import WhatsApp exports and keep decisions.'**
  String get memorySubtitle;

  /// No description provided for @importWhatsApp.
  ///
  /// In en, this message translates to:
  /// **'Import WhatsApp chat'**
  String get importWhatsApp;

  /// No description provided for @importWhatsAppHint.
  ///
  /// In en, this message translates to:
  /// **'Upload a WhatsApp .txt export to ask it questions later.'**
  String get importWhatsAppHint;

  /// No description provided for @pickTxtFile.
  ///
  /// In en, this message translates to:
  /// **'Choose a .txt file'**
  String get pickTxtFile;

  /// No description provided for @noFileChosen.
  ///
  /// In en, this message translates to:
  /// **'No file chosen yet'**
  String get noFileChosen;

  /// No description provided for @confirmRights.
  ///
  /// In en, this message translates to:
  /// **'I have the right to import this conversation'**
  String get confirmRights;

  /// No description provided for @confirmRightsHint.
  ///
  /// In en, this message translates to:
  /// **'Only import a conversation you are part of, or have permission to import.'**
  String get confirmRightsHint;

  /// No description provided for @uploadImport.
  ///
  /// In en, this message translates to:
  /// **'Upload and import'**
  String get uploadImport;

  /// No description provided for @importUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading…'**
  String get importUploading;

  /// No description provided for @importResult.
  ///
  /// In en, this message translates to:
  /// **'Imported {count} messages'**
  String importResult(int count);

  /// No description provided for @importParticipants.
  ///
  /// In en, this message translates to:
  /// **'Participants: {names}'**
  String importParticipants(String names);

  /// No description provided for @importFailed.
  ///
  /// In en, this message translates to:
  /// **'Import failed: {error}'**
  String importFailed(String error);

  /// No description provided for @importInvalidFile.
  ///
  /// In en, this message translates to:
  /// **'This file does not look like a WhatsApp export. Please choose the .txt file WhatsApp exports.'**
  String get importInvalidFile;

  /// No description provided for @importsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No imports yet — import a WhatsApp export to ask it questions.'**
  String get importsEmpty;

  /// No description provided for @importsTitle.
  ///
  /// In en, this message translates to:
  /// **'My imports'**
  String get importsTitle;

  /// No description provided for @deleteImport.
  ///
  /// In en, this message translates to:
  /// **'Delete import'**
  String get deleteImport;

  /// No description provided for @deleteImportConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this import? Its questions will stop working.'**
  String get deleteImportConfirm;

  /// No description provided for @importDeleted.
  ///
  /// In en, this message translates to:
  /// **'Import deleted'**
  String get importDeleted;

  /// No description provided for @askConversation.
  ///
  /// In en, this message translates to:
  /// **'Ask the conversation'**
  String get askConversation;

  /// No description provided for @askYourChats.
  ///
  /// In en, this message translates to:
  /// **'Ask your chats'**
  String get askYourChats;

  /// No description provided for @askHint.
  ///
  /// In en, this message translates to:
  /// **'Ask a question about this conversation — the answer cites the messages it came from.'**
  String get askHint;

  /// No description provided for @askQuestionLabel.
  ///
  /// In en, this message translates to:
  /// **'Your question'**
  String get askQuestionLabel;

  /// No description provided for @askButton.
  ///
  /// In en, this message translates to:
  /// **'Ask'**
  String get askButton;

  /// No description provided for @asking.
  ///
  /// In en, this message translates to:
  /// **'Asking…'**
  String get asking;

  /// No description provided for @askEmpty.
  ///
  /// In en, this message translates to:
  /// **'No answer yet — ask a question above.'**
  String get askEmpty;

  /// No description provided for @citations.
  ///
  /// In en, this message translates to:
  /// **'Sources'**
  String get citations;

  /// No description provided for @citationFrom.
  ///
  /// In en, this message translates to:
  /// **'{name} · {date}'**
  String citationFrom(String name, String date);

  /// No description provided for @optInTitle.
  ///
  /// In en, this message translates to:
  /// **'Let AI read this conversation'**
  String get optInTitle;

  /// No description provided for @optInBody.
  ///
  /// In en, this message translates to:
  /// **'Asking works only after you turn this on. The AI reads this conversation\'s messages to answer — nothing else changes.'**
  String get optInBody;

  /// No description provided for @optInEnable.
  ///
  /// In en, this message translates to:
  /// **'Turn on memory for this chat'**
  String get optInEnable;

  /// No description provided for @optInOn.
  ///
  /// In en, this message translates to:
  /// **'AI can read this conversation'**
  String get optInOn;

  /// No description provided for @optInFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not change the setting: {error}'**
  String optInFailed(String error);

  /// No description provided for @decisionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Decisions & appointments'**
  String get decisionsTitle;

  /// No description provided for @decisionsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No decisions yet — add one, or extract them automatically.'**
  String get decisionsEmpty;

  /// No description provided for @addDecision.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get addDecision;

  /// No description provided for @decisionTextLabel.
  ///
  /// In en, this message translates to:
  /// **'Decision or appointment'**
  String get decisionTextLabel;

  /// No description provided for @decisionKindDecision.
  ///
  /// In en, this message translates to:
  /// **'Decision'**
  String get decisionKindDecision;

  /// No description provided for @decisionKindAppointment.
  ///
  /// In en, this message translates to:
  /// **'Appointment'**
  String get decisionKindAppointment;

  /// No description provided for @dueDate.
  ///
  /// In en, this message translates to:
  /// **'Due date'**
  String get dueDate;

  /// No description provided for @pickDate.
  ///
  /// In en, this message translates to:
  /// **'Pick a date'**
  String get pickDate;

  /// No description provided for @extractDecisions.
  ///
  /// In en, this message translates to:
  /// **'Extract automatically'**
  String get extractDecisions;

  /// No description provided for @extractingDecisions.
  ///
  /// In en, this message translates to:
  /// **'Extracting…'**
  String get extractingDecisions;

  /// No description provided for @decisionSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get decisionSaved;

  /// No description provided for @decisionDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get decisionDeleted;

  /// No description provided for @decisionDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this item?'**
  String get decisionDeleteConfirm;

  /// No description provided for @editDecision.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get editDecision;

  /// No description provided for @guestLinkTitle.
  ///
  /// In en, this message translates to:
  /// **'Guest link'**
  String get guestLinkTitle;

  /// No description provided for @guestLinkBody.
  ///
  /// In en, this message translates to:
  /// **'Anyone with this link can read this conversation in their browser — read-only, no account needed.'**
  String get guestLinkBody;

  /// No description provided for @shareGuestLink.
  ///
  /// In en, this message translates to:
  /// **'Share guest link'**
  String get shareGuestLink;

  /// No description provided for @createGuestLink.
  ///
  /// In en, this message translates to:
  /// **'Create guest link'**
  String get createGuestLink;

  /// No description provided for @copyLink.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get copyLink;

  /// No description provided for @linkCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get linkCopied;

  /// No description provided for @revokeLink.
  ///
  /// In en, this message translates to:
  /// **'Revoke link'**
  String get revokeLink;

  /// No description provided for @linkRevoked.
  ///
  /// In en, this message translates to:
  /// **'Link revoked'**
  String get linkRevoked;

  /// No description provided for @guestLinkFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create the link: {error}'**
  String guestLinkFailed(String error);

  /// No description provided for @guestLinkExpires.
  ///
  /// In en, this message translates to:
  /// **'Link expires in 7 days'**
  String get guestLinkExpires;

  /// No description provided for @openDecisions.
  ///
  /// In en, this message translates to:
  /// **'Decisions board'**
  String get openDecisions;

  /// No description provided for @group_addMember.
  ///
  /// In en, this message translates to:
  /// **'Add member'**
  String get group_addMember;

  /// No description provided for @group_removeMember.
  ///
  /// In en, this message translates to:
  /// **'Remove member'**
  String get group_removeMember;

  /// No description provided for @group_removeMemberConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove this member from the group?'**
  String get group_removeMemberConfirm;

  /// No description provided for @group_memberRemoved.
  ///
  /// In en, this message translates to:
  /// **'Member removed'**
  String get group_memberRemoved;

  /// No description provided for @group_memberAdded.
  ///
  /// In en, this message translates to:
  /// **'Member added'**
  String get group_memberAdded;

  /// No description provided for @group_makeAdmin.
  ///
  /// In en, this message translates to:
  /// **'Make admin'**
  String get group_makeAdmin;

  /// No description provided for @group_removeAdmin.
  ///
  /// In en, this message translates to:
  /// **'Remove admin'**
  String get group_removeAdmin;

  /// No description provided for @group_roleUpdated.
  ///
  /// In en, this message translates to:
  /// **'Role updated'**
  String get group_roleUpdated;

  /// No description provided for @group_muted.
  ///
  /// In en, this message translates to:
  /// **'Muted'**
  String get group_muted;

  /// No description provided for @group_unmuted.
  ///
  /// In en, this message translates to:
  /// **'Unmuted'**
  String get group_unmuted;

  /// No description provided for @group_mute.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get group_mute;

  /// No description provided for @group_unmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get group_unmute;

  /// No description provided for @group_noMembers.
  ///
  /// In en, this message translates to:
  /// **'No members listed.'**
  String get group_noMembers;

  /// No description provided for @group_notFound.
  ///
  /// In en, this message translates to:
  /// **'Group not found.'**
  String get group_notFound;

  /// No description provided for @group_couldNotLoad.
  ///
  /// In en, this message translates to:
  /// **'Could not load group.'**
  String get group_couldNotLoad;

  /// No description provided for @group_couldNotLoadGroups.
  ///
  /// In en, this message translates to:
  /// **'Could not load groups.'**
  String get group_couldNotLoadGroups;

  /// No description provided for @group_openChat.
  ///
  /// In en, this message translates to:
  /// **'Open chat'**
  String get group_openChat;

  /// No description provided for @group_addMemberFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not add member: {error}'**
  String group_addMemberFailed(String error);

  /// No description provided for @group_couldNotRemove.
  ///
  /// In en, this message translates to:
  /// **'Could not remove member: {error}'**
  String group_couldNotRemove(String error);

  /// No description provided for @group_couldNotChangeRole.
  ///
  /// In en, this message translates to:
  /// **'Could not change role: {error}'**
  String group_couldNotChangeRole(String error);

  /// No description provided for @group_couldNotMute.
  ///
  /// In en, this message translates to:
  /// **'Could not change mute setting: {error}'**
  String group_couldNotMute(String error);

  /// No description provided for @group_couldNotLeave.
  ///
  /// In en, this message translates to:
  /// **'Could not leave the group: {error}'**
  String group_couldNotLeave(String error);

  /// No description provided for @group_searchUsers.
  ///
  /// In en, this message translates to:
  /// **'Search users by name or email'**
  String get group_searchUsers;

  /// No description provided for @group_searchToAdd.
  ///
  /// In en, this message translates to:
  /// **'Type to search for users to add'**
  String get group_searchToAdd;

  /// No description provided for @group_noUsersFound.
  ///
  /// In en, this message translates to:
  /// **'No users found'**
  String get group_noUsersFound;

  /// No description provided for @group_nameRequired.
  ///
  /// In en, this message translates to:
  /// **'Group name is required.'**
  String get group_nameRequired;

  /// No description provided for @group_addAtLeastOne.
  ///
  /// In en, this message translates to:
  /// **'Add at least one member.'**
  String get group_addAtLeastOne;

  /// No description provided for @group_createFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create group: {error}'**
  String group_createFailed(String error);

  /// No description provided for @group_roleOwner.
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get group_roleOwner;

  /// No description provided for @group_roleAdmin.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get group_roleAdmin;

  /// No description provided for @group_roleMember.
  ///
  /// In en, this message translates to:
  /// **'Member'**
  String get group_roleMember;

  /// No description provided for @group_you.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get group_you;

  /// No description provided for @group_onlyOwnerCanManage.
  ///
  /// In en, this message translates to:
  /// **'Only the group owner can remove members or change roles.'**
  String get group_onlyOwnerCanManage;

  /// No description provided for @group_membersCount.
  ///
  /// In en, this message translates to:
  /// **'{count} members'**
  String group_membersCount(String count);

  /// No description provided for @group_noGroupsYet.
  ///
  /// In en, this message translates to:
  /// **'No groups yet.\nCreate a group to chat with several people at once.'**
  String get group_noGroupsYet;

  /// No description provided for @chat_mute.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get chat_mute;

  /// No description provided for @chat_unmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get chat_unmute;

  /// No description provided for @admin_accessRequired.
  ///
  /// In en, this message translates to:
  /// **'Admin access required'**
  String get admin_accessRequired;

  /// No description provided for @admin_accessRequiredBody.
  ///
  /// In en, this message translates to:
  /// **'You do not have admin access. Contact an administrator if you need it.'**
  String get admin_accessRequiredBody;

  /// No description provided for @admin_users.
  ///
  /// In en, this message translates to:
  /// **'Users'**
  String get admin_users;

  /// No description provided for @admin_reports.
  ///
  /// In en, this message translates to:
  /// **'Reports'**
  String get admin_reports;

  /// No description provided for @admin_aiProviders.
  ///
  /// In en, this message translates to:
  /// **'AI Providers / Models'**
  String get admin_aiProviders;

  /// No description provided for @admin_agents.
  ///
  /// In en, this message translates to:
  /// **'Agents'**
  String get admin_agents;

  /// No description provided for @admin_subscriptions.
  ///
  /// In en, this message translates to:
  /// **'Subscriptions'**
  String get admin_subscriptions;

  /// No description provided for @admin_systemHealth.
  ///
  /// In en, this message translates to:
  /// **'System Health'**
  String get admin_systemHealth;

  /// No description provided for @admin_auditLog.
  ///
  /// In en, this message translates to:
  /// **'Audit Log'**
  String get admin_auditLog;

  /// No description provided for @group_nameLabel.
  ///
  /// In en, this message translates to:
  /// **'Group name'**
  String get group_nameLabel;
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {


  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar': return AppLocalizationsAr();
    case 'en': return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.'
  );
}
