import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get about => 'حول التطبيق';

  @override
  String aboutVersion(String version) {
    return 'الإصدار $version';
  }

  @override
  String get account => 'الحساب';

  @override
  String get bio => 'نبذة';

  @override
  String get bioHint => 'اكتب نبذة قصيرة عن نفسك';

  @override
  String get bioTooLong => 'يجب أن تكون النبذة 500 حرف كحد أقصى';

  @override
  String get block_blockFailed => 'تعذّر حظر هذا المستخدم. حاول مرة أخرى.';

  @override
  String get block_blockUser => 'حظر';

  @override
  String get block_blockedUsers => 'المستخدمون المحظورون';

  @override
  String get block_confirm => 'حظر هذا المستخدم؟ لن يتمكن من إرسال رسائل إليك.';

  @override
  String get block_empty => 'لا يوجد مستخدمون محظورون بعد';

  @override
  String get block_listNote => 'المستخدمون الذين حظرتهم من هذا الجهاز.';

  @override
  String get block_searchEmpty => 'لم يتم العثور على مستخدمين';

  @override
  String get block_searchHint => 'ابحث بالاسم أو البريد الإلكتروني';

  @override
  String get block_unblockUnavailable => 'إلغاء الحظر غير متاح بعد — الخادم لا يوفر خيار إلغاء الحظر.';

  @override
  String get block_userBlocked => 'تم حظر المستخدم';

  @override
  String get blockedUsersNotAvailable => 'المستخدمون المحظورون غير متاحين بعد';

  @override
  String get changePhoto => 'تغيير الصورة';

  @override
  String get chat_askAiPrivateFailed => 'تعذّر الحصول على إجابة خاصة. حاول مجدداً.';

  @override
  String get chat_askAiPrivateThinking => 'جارٍ سؤال الذكاء الاصطناعي بشكل خاص…';

  @override
  String get chat_askAiPrivateUnavailable => 'الإجابات الخاصة من الذكاء الاصطناعي غير متوفرة بعد — حاول مجدداً لاحقاً.';

  @override
  String get chat_conversationDeleted => 'تم حذف المحادثة';

  @override
  String get chat_deleteConversation => 'حذف المحادثة';

  @override
  String get chat_deleteConversationConfirm => 'حذف هذه المحادثة؟ ستتم إزالتها من محادثاتك.';

  @override
  String get chat_fallbackTitle => 'محادثة';

  @override
  String get chat_groupFallbackTitle => 'مجموعة';

  @override
  String get chat_leftGroup => 'لقد غادرت المجموعة';

  @override
  String get chat_leaveGroup => 'مغادرة المجموعة';

  @override
  String get chat_leaveGroupConfirm => 'مغادرة هذه المجموعة؟ ستتوقف عن تلقي رسائلها.';

  @override
  String get chat_onlyYouCanSee => 'أنت فقط من يرى هذا';

  @override
  String get chat_pin => 'تثبيت';

  @override
  String get chat_recordingTapToStop => 'جارٍ التسجيل — اضغط للإيقاف';

  @override
  String get chat_source => 'المصدر';

  @override
  String get chat_unpin => 'إلغاء التثبيت';

  @override
  String get displayName => 'الاسم الظاهر';

  @override
  String get displayNameEmpty => 'يرجى إدخال الاسم الظاهر';

  @override
  String get displayNameTooLong => 'يجب أن يكون الاسم 100 حرف كحد أقصى';

  @override
  String get editProfile => 'تعديل الملف الشخصي';

  @override
  String get messageNotifications => 'إشعارات الرسائل';

  @override
  String get profileDetailsUnavailable => 'بيانات تسجيل الدخول غير متاحة بعد.';

  @override
  String get profilePhotoComingSoon => 'الصورة الشخصية قريباً — مع إرسال الصور';

  @override
  String get profileSaveFailed => 'تعذّر حفظ الملف الشخصي. حاول مجدداً.';

  @override
  String get profileSaved => 'تم حفظ الملف الشخصي';

  @override
  String get pushNotifications => 'الإشعارات الفورية';

  @override
  String get addMembers => 'إضافة أعضاء';

  @override
  String get adminDashboard => 'لوحة تحكم المسؤول';

  @override
  String get agentDetail => 'تفاصيل الوكيل';

  @override
  String get agents => 'الوكلاء';

  @override
  String get aiAssistant => 'المساعد الذكي';

  @override
  String get aiChat => 'محادثة الذكاء الاصطناعي';

  @override
  String get appName => 'بلابلاكس';

  @override
  String get appearance => 'المظهر';

  @override
  String get attach => 'إرفاق';

  @override
  String get calling => 'جارٍ الاتصال…';

  @override
  String get camera => 'الكاميرا';

  @override
  String get cancel => 'إلغاء';

  @override
  String get chats => 'المحادثات';

  @override
  String get chooseModel => 'اختر النموذج';

  @override
  String get createAccount => 'إنشاء حساب';

  @override
  String get createGroup => 'إنشاء مجموعة';

  @override
  String get darkMode => 'الوضع الداكن';

  @override
  String get delete => 'حذف';

  @override
  String get email => 'البريد الإلكتروني';

  @override
  String get emptyChats => 'لا توجد محادثات بعد';

  @override
  String get endCall => 'إنهاء المكالمة';

  @override
  String get error => 'حدث خطأ ما';

  @override
  String get file => 'ملف';

  @override
  String get forgotPassword => 'هل نسيت كلمة المرور؟';

  @override
  String get groups => 'المجموعات';

  @override
  String get language => 'اللغة';

  @override
  String get lang_chooseLanguage => 'اختر لغتك';

  @override
  String get lang_chooseLanguageHint => 'يمكنك تغيير هذا لاحقًا من الإعدادات.';

  @override
  String get lang_continue => 'متابعة';

  @override
  String get lightMode => 'الوضع الفاتح';

  @override
  String get loading => 'جارٍ التحميل…';

  @override
  String get login => 'تسجيل الدخول';

  @override
  String get loginButton => 'تسجيل الدخول';

  @override
  String get logout => 'تسجيل الخروج';

  @override
  String get members => 'الأعضاء';

  @override
  String get moderation => 'الإشراف';

  @override
  String get newAgent => 'وكيل جديد';

  @override
  String get newChat => 'محادثة جديدة';

  @override
  String get noResults => 'لا توجد نتائج';

  @override
  String get notifications => 'الإشعارات';

  @override
  String get offline => 'غير متصل';

  @override
  String get online => 'متصل';

  @override
  String get password => 'كلمة المرور';

  @override
  String get privacy => 'الخصوصية';

  @override
  String get profile => 'الملف الشخصي';

  @override
  String get register => 'إنشاء حساب';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get save => 'حفظ';

  @override
  String get search => 'بحث';

  @override
  String get send => 'إرسال';

  @override
  String get settings => 'الإعدادات';

  @override
  String get sounds => 'الأصوات';

  @override
  String get soundsEnabled => 'أصوات التطبيق';

  @override
  String get soundsHint => 'أصوات قصيرة وهادئة للكتابة والإرسال والاستلام.';

  @override
  String get streaming => 'جارٍ البث…';

  @override
  String get system => 'النظام';

  @override
  String get systemTheme => 'مظهر النظام';

  @override
  String get transcriptionAsSpoken => 'كما قيل (باللهجة)';

  @override
  String get transcriptionAsSpokenHint => 'يظهر النص كما قيل.';

  @override
  String get transcriptionLanguage => 'لغة التفريغ الصوتي';

  @override
  String get transcriptionToMsa => 'التحويل إلى العربية الفصحى';

  @override
  String get transcriptionToMsaHint => 'يُعلَّم النص المحوّل، ويُحتفظ بالنص الأصلي باللهجة معه.';

  @override
  String get twoFactorHint => 'أدخل الرمز المكوّن من 6 أرقام من تطبيق المصادقة.';

  @override
  String get twoFactorTitle => 'المصادقة الثنائية';

  @override
  String get typeMessage => 'اكتب رسالة';

  @override
  String get typing => 'يكتب…';

  @override
  String get users => 'المستخدمون';

  @override
  String get verify => 'تحقق';

  @override
  String get videoCall => 'مكالمة فيديو';

  @override
  String get voiceAndAi => 'الصوت والذكاء الاصطناعي';

  @override
  String get voiceCall => 'مكالمة صوتية';

  @override
  String get voiceNote => 'رسالة صوتية';

  @override
  String get reply => 'رد';

  @override
  String get edit => 'تعديل';

  @override
  String get edited => 'تم التعديل';

  @override
  String get disappearingMessages => 'رسائل مختفية';

  @override
  String get disappearingOff => 'إيقاف';

  @override
  String get disappearing24h => '24 ساعة';

  @override
  String get disappearing7d => '7 أيام';

  @override
  String get disappearing90d => '90 يومًا';

  @override
  String get disappearingActive24h => 'الرسائل في هذه المحادثة تختفي بعد 24 ساعة';

  @override
  String get disappearingActive7d => 'الرسائل في هذه المحادثة تختفي بعد 7 أيام';

  @override
  String get disappearingActive90d => 'الرسائل في هذه المحادثة تختفي بعد 90 يومًا';

  @override
  String get deleteMessageConfirm => 'حذف هذه الرسالة نهائيًا؟';

  @override
  String get star => 'تمييز بنجمة';

  @override
  String get unstar => 'إلغاء التمييز بنجمة';

  @override
  String get starredMessages => 'الرسائل المميزة بنجمة';

  @override
  String get starredEmpty => 'لا توجد رسائل مميزة بنجمة بعد';

  @override
  String get starredEmptyHint => 'ميّز رسالة بنجمة لتجدها هنا لاحقاً.';

  @override
  String get searchStarred => 'ابحث في الرسائل المميزة';

  @override
  String get archived => 'المؤرشفة';

  @override
  String get archive => 'أرشفة';

  @override
  String get unarchive => 'إلغاء الأرشفة';

  @override
  String get archivedEmpty => 'لا توجد محادثات مؤرشفة';

  @override
  String get archivedEmptyHint => 'ستظهر المحادثات المؤرشفة هنا.';

  @override
  String get aiChatLabel => 'محادثة الذكاء الاصطناعي';

  @override
  String get dolphinMessage => '🐬 دولفين';

  @override
  String get dolphinSend => 'أرسل دولفيناً';

  @override
  String get emptyChatsHint => 'ابدأ محادثة جديدة — أو أرسل دولفيناً للترحيب.';

  @override
  String get emptyMessages => 'لا توجد رسائل بعد';

  @override
  String get emptyMessagesHint => 'قل مرحباً — أو أرسل دولفيناً.';

  @override
  String get searchInChat => 'بحث في المحادثة';

  @override
  String get searchNoMatches => 'لا نتائج في هذه المحادثة';

  @override
  String get splashSlogan => 'محادثة تفهمك';

  @override
  String get blabaxAi => 'بلابلاكس AI';

  @override
  String get blabaxSubtitle => 'محادثة الذكاء والوكلاء والأدوات';

  @override
  String get myBlablaX => 'مساحتي';

  @override
  String get myBlablaXSubtitle => 'مساحتي: الحالة والمميزة والأرشيف';

  @override
  String get status => 'الحالة';

  @override
  String get createStatus => 'إنشاء حالة';

  @override
  String get statusComingSoon => 'الحالة قادمة مع إرسال الصور';

  @override
  String get statusComingSoonHint => 'ستعيش حالتك لمدة 24 ساعة هنا عندما يصبح إرسال الصور جاهزاً.';

  @override
  String get myMedia => 'وسائطي';

  @override
  String get myMediaEmpty => 'لا وسائط بعد — الصور والفيديوهات والملفات التي ترسلها أو تستلمها ستظهر هنا.';

  @override
  String get aiUsage => 'استهلاك الذكاء';

  @override
  String get comingSoon => 'قريباً';

  @override
  String get comingSoonMessage => 'هذه الميزة قادمة في خطوة لاحقة.';

  @override
  String get councilComingSoon => 'غرف مجلس الوكلاء تحتاج منتقي غرف أولاً — قادمة في خطوة لاحقة.';

  @override
  String get polls => 'الاستطلاعات';

  @override
  String get communities => 'المجتمعات';

  @override
  String get groupMigrationKit => 'عدة نقل المجموعة';

  @override
  String get groupSummaries => 'ملخص المجموعات';

  @override
  String get semanticSearch => 'اسأل محادثاتك';

  @override
  String get taskAssistant => 'مساعد المهام';

  @override
  String get imageGeneration => 'توليد الصور بالذكاء';

  @override
  String get askAiAboutStarred => 'اسأل الذكاء عن المميزة';

  @override
  String get agentCouncil => 'مجلس الوكلاء';

  @override
  String get agentsGroup => 'مجموعة الوكلاء';

  @override
  String get aiOffSwitch => 'إيقاف الذكاء';

  @override
  String get smartReplies => 'ردود ذكية';

  @override
  String get translation => 'الترجمة';

  @override
  String lastSeen(String time) {
    return 'آخر ظهور $time';
  }

  @override
  String get myQrCode => 'رمز QR الخاص بي';

  @override
  String get scanQrCode => 'مسح رمز QR';

  @override
  String get shareQrCode => 'مشاركة رمز QR';

  @override
  String get qrShareFileName => 'blablax-qr.png';

  @override
  String get qrScanHint => 'وجّه الكاميرا نحو رمز QR الخاص بـ BlablaX';

  @override
  String get qrNotBlablaX => 'هذا ليس رمز BlablaX';

  @override
  String get qrUserNotFound => 'المستخدم غير موجود';

  @override
  String get qrCameraDenied => 'يلزم السماح بالوصول إلى الكاميرا لمسح رموز QR. اسمح بالوصول إلى الكاميرا من إعدادات الهاتف ثم حاول مجدداً.';

  @override
  String get qrCameraError => 'تعذّر فتح الكاميرا';

  @override
  String get qrScanFailed => 'تعذّرت قراءة ذلك الرمز. حاول مجدداً.';

  @override
  String get qrPickFromGallery => 'اختيار من المعرض';

  @override
  String get qrNoCodeInImage => 'لا يوجد رمز QR في هذه الصورة. جرّب صورة أخرى.';

  @override
  String get startChat => 'ابدأ المحادثة';

  @override
  String get contacts => 'جهات الاتصال';

  @override
  String get contactsEmpty => 'لا توجد جهات اتصال بعد';

  @override
  String get contactsEmptyHint => 'أضف شخصاً بمسح رمز QR الخاص به أو بإدخال معرّف BlablaX الخاص به.';

  @override
  String get contactsNoResults => 'لا توجد جهات اتصال مطابقة لبحثك';

  @override
  String get searchContacts => 'ابحث في جهات الاتصال';

  @override
  String get addContact => 'إضافة جهة اتصال';

  @override
  String get addById => 'إدخال معرّف BlablaX';

  @override
  String get addByIdHint => 'الصق معرّف مستخدم BlablaX أو رمز blablax://';

  @override
  String get userIdInvalid => 'أدخل معرّف BlablaX صحيحاً';

  @override
  String get shareInvite => 'مشاركة دعوة';

  @override
  String inviteText(String code) {
    return 'انضم إليّ على BlablaX! أضفني برمزي: $code';
  }

  @override
  String get contactsNote => 'حسابات BlablaX تعتمد البريد الإلكتروني وليس أرقام الهواتف، لذا جهات الاتصال هنا هم أشخاص تراسلهم أو تضيفهم برمز QR أو بالمعرّف — ولا تتم مطابقتها أبداً من دفتر عناوين هاتفك.';

  @override
  String get addedToContacts => 'تمت الإضافة إلى جهات الاتصال';

  @override
  String get attachPhoto => 'صورة من المعرض';

  @override
  String get attachVideo => 'فيديو من المعرض';

  @override
  String get takePhoto => 'التقاط صورة';

  @override
  String get recordVideo => 'تسجيل فيديو';

  @override
  String get uploading => 'جارٍ الرفع…';

  @override
  String get uploadFailed => 'تعذّر الرفع. حاول مجدداً.';

  @override
  String get fileTooLarge => 'هذا الملف أكبر من 100 م.ب.';

  @override
  String get pickFailed => 'تعذّر اختيار ذلك الملف. حاول مجدداً.';

  @override
  String get imageQualityTitle => 'جودة الصورة';

  @override
  String imageQualityOriginal(String size) {
    return 'الأصلية — $size';
  }

  @override
  String get imageQualityOriginalHint => 'الدقة الكاملة، ملف أكبر';

  @override
  String get imageQualityCompressed => 'مضغوطة';

  @override
  String get imageQualityCompressedHint => 'ملف أصغر وإرسال أسرع';

  @override
  String get imageQualityDefault => 'افتراضي';

  @override
  String get photoUpdated => 'تم تحديث الصورة الشخصية';

  @override
  String get groupPhotoUpdated => 'تم تحديث صورة المجموعة';

  @override
  String get photoUpdateFailed => 'تعذّر تحديث الصورة. حاول مجدداً.';

  @override
  String get changeGroupPhoto => 'تغيير صورة المجموعة';

  @override
  String get addCaption => 'أضف تعليقاً…';

  @override
  String get storyPosted => 'تم نشر الحالة';

  @override
  String get storyDeleted => 'تم حذف الحالة';

  @override
  String get deleteStory => 'حذف الحالة';

  @override
  String get noStories => 'لا توجد حالات بعد';

  @override
  String get noStoriesHint => 'شارك صورة أو فيديو يختفي بعد 24 ساعة.';

  @override
  String get yourStory => 'حالتك';

  @override
  String get imageMessage => 'صورة';

  @override
  String get videoMessage => 'فيديو';

  @override
  String get videoFailedToLoad => 'تعذّر تحميل هذا الفيديو.';

  @override
  String get imageFailedToLoad => 'تعذّر تحميل هذه الصورة.';

  @override
  String get mediaSendFailed => 'تعذّر الإرسال. حاول مجدداً.';

  @override
  String get voiceNoteUploadFailed => 'تعذّر إرسال الرسالة الصوتية. حاول مجدداً.';

  @override
  String get tapToPlayVideo => 'اضغط للتشغيل';

  @override
  String get viewPhoto => 'عرض الصورة';

  @override
  String storyHoursLeft(int hours) {
    return 'متبقٍّ $hours س';
  }

  @override
  String storyMinutesLeft(int minutes) {
    return 'متبقٍّ $minutes د';
  }

  @override
  String get storyLessThanMinute => 'أقل من دقيقة متبقية';

  @override
  String get emoji => 'إيموجي';

  @override
  String get imageQuality => 'جودة الصورة';

  @override
  String get imageQualityOriginalLabel => 'أصلية';

  @override
  String get imageQualityHint => 'الجودة الأصلية ترسل الصور بجودتها الكاملة وتستهلك بيانات أكثر.';

  @override
  String get removeContact => 'إزالة جهة الاتصال';

  @override
  String removeContactConfirm(String name) {
    return 'إزالة $name من جهات الاتصال؟';
  }

  @override
  String get contactRemoved => 'تمت إزالة جهة الاتصال';

  @override
  String get councilRooms => 'غرف المجلس';

  @override
  String get newCouncil => 'مجلس جديد';

  @override
  String get councilTopicLabel => 'ما الموضوع الذي سيناقشه الوكلاء؟';

  @override
  String get noCouncilsYet => 'لا توجد غرف بعد — ابدأ غرفة وسيتناقش الوكلاء حول الموضوع.';

  @override
  String get twoFactorNoSession => 'انتهت صلاحية تسجيل الدخول. سجّل الدخول مجدداً.';

  @override
  String get twoFactorCodeHint => 'تتجدد الرموز كل 30 ثانية — استخدم الرمز الحالي من تطبيق المصادقة.';

  @override
  String get pushNotificationsHint => 'أوقفها لإيقاف كل الإشعارات الفورية على هذا الجهاز.';

  @override
  String get messageNotificationsHint => 'أوقفها لإيقاف الإشعارات الفورية للرسائل الجديدة.';

  @override
  String get verificationCode => 'رمز التحقق';

  @override
  String get enterSixDigitCode => 'أدخل الرمز المكوّن من 6 أرقام.';

  @override
  String get signIn => 'تسجيل الدخول';

  @override
  String get backToSignIn => 'العودة لتسجيل الدخول';

  @override
  String get create => 'إنشاء';

  @override
  String get realtimeConnecting => 'جارٍ الاتصال بالتحديثات المباشرة…';

  @override
  String get realtimeDisconnected => 'انقطع الاتصال — يتم التحديث من الخادم';

  @override
  String get realtimeError => 'تعذّرت التحديثات المباشرة — يتم التحديث من الخادم';

  @override
  String get realtimeNotConfigured => 'التحديثات المباشرة غير مهيأة — تُعرض بيانات الخادم';

  @override
  String get activeSessions => 'الجلسات النشطة';

  @override
  String get activeSessionsNote => 'يمكنك تسجيل الدخول في 5 جلسات نشطة كحد أقصى. عند تسجيل الدخول من جهاز جديد بعد تجاوز الحد، تُنهى أقدم جلسة تلقائياً.';

  @override
  String get thisDevice => 'هذا الجهاز';

  @override
  String get endSession => 'إنهاء';

  @override
  String get endSessionConfirm => 'إنهاء هذه الجلسة؟ سيتم تسجيل الخروج من ذلك الجهاز.';

  @override
  String get sessionEnded => 'تم إنهاء الجلسة';

  @override
  String get sessionEndFailed => 'تعذّر إنهاء الجلسة. حاول مجدداً.';

  @override
  String get sessionsEmpty => 'لا توجد جلسات نشطة';

  @override
  String get sessionsLoadFailed => 'تعذّر تحميل الجلسات.';

  @override
  String lastUsed(String time) {
    return 'آخر استخدام $time';
  }

  @override
  String get unknownDevice => 'جهاز غير معروف';

  @override
  String get memoryTitle => 'ذاكرة المحادثة';

  @override
  String get memorySubtitle => 'اسأل محادثاتك، واستورد تصديرات واتساب، واحتفظ بالقرارات.';

  @override
  String get importWhatsApp => 'استيراد محادثة واتساب';

  @override
  String get importWhatsAppHint => 'ارفع ملف .txt من تصدير واتساب لتسأل عنه لاحقاً.';

  @override
  String get pickTxtFile => 'اختر ملف .txt';

  @override
  String get noFileChosen => 'لم تختر ملفاً بعد';

  @override
  String get confirmRights => 'أنا من حقي أستورد هاي المحادثة';

  @override
  String get confirmRightsHint => 'استورد بس محادثة أنت جزء منها أو عندك إذن باستيرادها.';

  @override
  String get uploadImport => 'ارفع واستورد';

  @override
  String get importUploading => 'جارٍ الرفع…';

  @override
  String importResult(int count) {
    return 'تم استيراد $count رسالة';
  }

  @override
  String importParticipants(String names) {
    return 'المشاركون: $names';
  }

  @override
  String importFailed(String error) {
    return 'فشل الاستيراد: $error';
  }

  @override
  String get importInvalidFile => 'هذا الملف لا يبدو تصدير واتساب. اختر ملف .txt الذي يصدّره واتساب.';

  @override
  String get importsEmpty => 'لا توجد استيرادات بعد — استورد تصدير واتساب لتسأل عنه.';

  @override
  String get importsTitle => 'استيراداتي';

  @override
  String get deleteImport => 'حذف الاستيراد';

  @override
  String get deleteImportConfirm => 'تحذف هذا الاستيراد؟ أسئلته رح تتوقف.';

  @override
  String get importDeleted => 'تم حذف الاستيراد';

  @override
  String get askConversation => 'اسأل المحادثة';

  @override
  String get askYourChats => 'اسأل محادثاتك';

  @override
  String get askHint => 'اسأل سؤالاً عن هاي المحادثة — الجواب بيستشهد بالرسائل اللي جاء منها.';

  @override
  String get askQuestionLabel => 'سؤالك';

  @override
  String get askButton => 'اسأل';

  @override
  String get asking => 'جارٍ السؤال…';

  @override
  String get askEmpty => 'لا يوجد جواب بعد — اسأل سؤالاً أعلاه.';

  @override
  String get citations => 'المصادر';

  @override
  String citationFrom(String name, String date) {
    return '$name · $date';
  }

  @override
  String get optInTitle => 'اسمح للذكاء بقراءة هاي المحادثة';

  @override
  String get optInBody => 'السؤال بيشتغل بس بعد ما تفعّل هاد. الذكاء بيقرأ رسائل هاي المحادثة ليجاوب — وما بيتغير شي ثاني.';

  @override
  String get optInEnable => 'فعّل الذاكرة لهاي المحادثة';

  @override
  String get optInOn => 'الذكاء بيقرأ هاي المحادثة';

  @override
  String optInFailed(String error) {
    return 'تعذّر تغيير الإعداد: $error';
  }

  @override
  String get decisionsTitle => 'القرارات والمواعيد';

  @override
  String get decisionsEmpty => 'لا توجد قرارات بعد — أضف واحداً أو استخرجها تلقائياً.';

  @override
  String get addDecision => 'إضافة';

  @override
  String get decisionTextLabel => 'القرار أو الموعد';

  @override
  String get decisionKindDecision => 'قرار';

  @override
  String get decisionKindAppointment => 'موعد';

  @override
  String get dueDate => 'تاريخ الاستحقاق';

  @override
  String get pickDate => 'اختر تاريخاً';

  @override
  String get extractDecisions => 'استخراج تلقائي';

  @override
  String get extractingDecisions => 'جارٍ الاستخراج…';

  @override
  String get decisionSaved => 'تم الحفظ';

  @override
  String get decisionDeleted => 'تم الحذف';

  @override
  String get decisionDeleteConfirm => 'تحذف هذا العنصر؟';

  @override
  String get editDecision => 'تعديل';

  @override
  String get guestLinkTitle => 'رابط الضيف';

  @override
  String get guestLinkBody => 'أي شخص معه هذا الرابط بيقدر يقرأ هاي المحادثة من المتصفح — قراءة فقط وبدون حساب.';

  @override
  String get shareGuestLink => 'مشاركة رابط ضيف';

  @override
  String get createGuestLink => 'إنشاء رابط ضيف';

  @override
  String get copyLink => 'نسخ الرابط';

  @override
  String get linkCopied => 'تم نسخ الرابط';

  @override
  String get revokeLink => 'إلغاء الرابط';

  @override
  String get linkRevoked => 'تم إلغاء الرابط';

  @override
  String guestLinkFailed(String error) {
    return 'تعذّر إنشاء الرابط: $error';
  }

  @override
  String get guestLinkExpires => 'الرابط بينتهي بعد 7 أيام';

  @override
  String get openDecisions => 'لوحة القرارات';

  @override
  String get group_addMember => 'إضافة عضو';

  @override
  String get group_removeMember => 'إزالة عضو';

  @override
  String get group_removeMemberConfirm => 'إزالة هذا العضو من المجموعة؟';

  @override
  String get group_memberRemoved => 'تمت إزالة العضو';

  @override
  String get group_memberAdded => 'تمت إضافة العضو';

  @override
  String get group_makeAdmin => 'جعله مشرفاً';

  @override
  String get group_removeAdmin => 'إزالة الإشراف';

  @override
  String get group_roleUpdated => 'تم تحديث الدور';

  @override
  String get group_muted => 'تم الكتم';

  @override
  String get group_unmuted => 'تم إلغاء الكتم';

  @override
  String get group_mute => 'كتم';

  @override
  String get group_unmute => 'إلغاء الكتم';

  @override
  String get group_noMembers => 'لا يوجد أعضاء.';

  @override
  String get group_notFound => 'المجموعة غير موجودة.';

  @override
  String get group_couldNotLoad => 'تعذّر تحميل المجموعة.';

  @override
  String get group_couldNotLoadGroups => 'تعذّر تحميل المجموعات.';

  @override
  String get group_openChat => 'فتح المحادثة';

  @override
  String group_addMemberFailed(String error) {
    return 'تعذّرت إضافة العضو: $error';
  }

  @override
  String group_couldNotRemove(String error) {
    return 'تعذّرت إزالة العضو: $error';
  }

  @override
  String group_couldNotChangeRole(String error) {
    return 'تعذّر تغيير الدور: $error';
  }

  @override
  String group_couldNotMute(String error) {
    return 'تعذّر تغيير الكتم: $error';
  }

  @override
  String group_couldNotLeave(String error) {
    return 'تعذّرت مغادرة المجموعة: $error';
  }

  @override
  String get group_searchUsers => 'ابحث عن مستخدم بالاسم أو البريد';

  @override
  String get group_searchToAdd => 'اكتب للبحث عن مستخدمين لإضافتهم';

  @override
  String get group_noUsersFound => 'لا يوجد مستخدمون';

  @override
  String get group_nameRequired => 'اسم المجموعة مطلوب.';

  @override
  String get group_addAtLeastOne => 'أضف عضواً واحداً على الأقل.';

  @override
  String group_createFailed(String error) {
    return 'تعذّر إنشاء المجموعة: $error';
  }

  @override
  String get group_roleOwner => 'المالك';

  @override
  String get group_roleAdmin => 'مشرف';

  @override
  String get group_roleMember => 'عضو';

  @override
  String get group_you => 'أنت';

  @override
  String get group_onlyOwnerCanManage => 'مالك المجموعة فقط يمكنه إزالة الأعضاء أو تغيير الأدوار.';

  @override
  String group_membersCount(String count) {
    return '$count أعضاء';
  }

  @override
  String get group_noGroupsYet => 'لا توجد مجموعات بعد.\nأنشئ مجموعة للمحادثة مع عدة أشخاص معاً.';

  @override
  String get chat_mute => 'كتم';

  @override
  String get chat_unmute => 'إلغاء الكتم';

  @override
  String get admin_accessRequired => 'الوصول للإدارة مطلوب';

  @override
  String get admin_accessRequiredBody => 'ليس لديك صلاحية إدارة. تواصل مع أحد المشرفين إن احتجتها.';

  @override
  String get admin_users => 'المستخدمون';

  @override
  String get admin_reports => 'التقارير';

  @override
  String get admin_aiProviders => 'مزودات الذكاء الاصطناعي / النماذج';

  @override
  String get admin_agents => 'الوكلاء';

  @override
  String get admin_subscriptions => 'الاشتراكات';

  @override
  String get admin_systemHealth => 'صحة النظام';

  @override
  String get admin_auditLog => 'سجل التدقيق';

  @override
  String get group_nameLabel => 'اسم المجموعة';
}
