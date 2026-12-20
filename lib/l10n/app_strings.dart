/// Complete bilingual (Arabic & English) string dictionary for NeroBand.
class AppStrings {
  final bool isArabic;

  const AppStrings(this.isArabic);

  String get appName => 'NeroBand';

  // Bottom Navigation
  String get navNero => isArabic ? 'نيرو' : 'Nero';
  String get navMetrics => isArabic ? 'المؤشرات' : 'Metrics';
  String get navSchedule => isArabic ? 'المواعيد' : 'Schedule';
  String get navSettings => isArabic ? 'الإعدادات' : 'Settings';

  // Connection status
  String get connectedToWatch => isArabic ? 'متصل بالساعة' : 'Connected to watch';
  String get simulatorActive => isArabic ? 'وضع المحاكاة نشط' : 'Simulator active';
  String get disconnectedWatch => isArabic ? 'الساعة غير متصلة' : 'Watch disconnected';
  String get connectingWatch => isArabic ? 'جاري الاتصال...' : 'Connecting...';

  // Screen 1: Nero AI
  String get splashTagline =>
      isArabic ? 'مساعدك الذكي المتصل بساعتك' : 'Your AI Smart Watch Companion';
  String get neroGreeting => isArabic ? 'أهلاً، أنا نيرو' : 'Hi, I\'m Nero';
  String get neroSubtitle => isArabic ? 'أقدر أساعدك إزاي؟' : 'How can I help you?';
  String get tapToSpeak => isArabic ? 'اضغط واتكلم' : 'Tap to speak';
  String get tapToStop => isArabic ? 'اضغط للإرسال' : 'Tap to send';
  String get listening => isArabic ? 'أنا سامعك...' : 'Listening...';
  String get thinking => isArabic ? 'جاري البحث والتفكير...' : 'Searching & thinking...';
  String get speaking => isArabic ? 'نيرو يتحدث...' : 'Nero is speaking...';
  String get sourcesLabel => isArabic ? 'المصادر' : 'Sources';
  String get linkCopied => isArabic ? 'تم نسخ رابط المصدر' : 'Source link copied';
  String get apiKeyBanner => isArabic
      ? 'الوضع الأوفلاين نشط • أضف مفتاح Gemini للبحث والصوت الطبيعي'
      : 'Offline mode • Add Gemini key for live search & natural voice';
  String get addKeyBtn => isArabic ? 'تفعيل' : 'Activate';
  String get mySteps => isArabic ? 'خطواتي' : 'My Steps';
  String get mySchedule => isArabic ? 'مواعيدي' : 'My Schedule';
  String get writeToNero => isArabic ? 'اكتب لنيرو...' : 'Message Nero...';
  String get clearChat => isArabic ? 'مسح المحادثة' : 'Clear chat';
  String get micPermissionDenied => isArabic
      ? 'من فضلك اسمح بصلاحية الميكروفون للتحدث مع نيرو.'
      : 'Please grant microphone permission to talk to Nero.';
  String get speechUnavailable => isArabic
      ? 'ميزة التعرف على الصوت غير متاحة على هذا الجهاز حالياً.'
      : 'Speech recognition is unavailable on this device right now.';

  // Screen 2: Metrics
  String get metricsTitle => isArabic ? 'المؤشرات' : 'Metrics';
  String get steps => isArabic ? 'الخطوات' : 'Steps';
  String get stepUnit => isArabic ? 'خطوة' : 'steps';
  String dailyGoal(String formatted) =>
      isArabic ? 'الهدف اليومي $formatted' : 'Daily goal $formatted';
  String get heartRate => isArabic ? 'نبض القلب' : 'Heart Rate';
  String get bpmUnit => isArabic ? 'نبضة / دقيقة' : 'BPM';
  String get oxygen => isArabic ? 'الأكسجين' : 'Oxygen';
  String get sleep => isArabic ? 'النوم' : 'Sleep';
  String get highHrAlertTitle =>
      isArabic ? 'تنبيه: ارتفاع في نبض القلب' : 'Alert: Elevated Heart Rate';
  String highHrAlertBody(int hr) => isArabic
      ? 'نبضك وصل إلى $hr نبضة/دقيقة. خذ نفساً عميقاً وارتاح قليلاً.'
      : 'Your heart rate reached $hr BPM. Take a deep breath and rest.';
  String lastSyncLive(String timeText) =>
      isArabic ? 'آخر مزامنة: $timeText' : 'Last sync: $timeText';
  String get lastSyncSim =>
      isArabic ? 'وضع المحاكاة • تحديث مباشر' : 'Simulator mode • Live updates';
  String get lastSyncDisconnected =>
      isArabic ? 'الساعة غير متصلة • اضغط للربط من الإعدادات' : 'Watch disconnected • Connect in Settings';
  String get nowText => isArabic ? 'الآن' : 'Just now';

  // Screen 3: Schedule
  String get scheduleTitle => isArabic ? 'المواعيد' : 'Schedule';
  String get today => isArabic ? 'اليوم' : 'Today';
  String get everyDay => isArabic ? 'كل يوم' : 'Every day';
  String get once => isArabic ? 'مرة واحدة' : 'Once';
  String get tapToEditOrDelete => isArabic
      ? 'اضغط على الموعد لتعديله أو حذفه'
      : 'Tap a reminder to edit or delete';
  String get noReminders => isArabic
      ? 'لا توجد مواعيد حالياً. اضغط + لإضافة موعد جديد.'
      : 'No reminders yet. Tap + to add one.';
  String get addReminder => isArabic ? 'إضافة موعد جديد' : 'Add Reminder';
  String get editReminder => isArabic ? 'تعديل الموعد' : 'Edit Reminder';
  String get reminderTitleLabel => isArabic ? 'اسم الموعد' : 'Title';
  String get reminderTitleHint =>
      isArabic ? 'مثلاً: شرب المياه، موعد الدواء' : 'e.g., Drink water, Take medicine';
  String get timeLabel => isArabic ? 'الوقت' : 'Time';
  String get repeatDailyLabel => isArabic ? 'تكرار يومياً' : 'Repeat daily';
  String get categoryLabel => isArabic ? 'التصنيف' : 'Category';
  String get catAlarm => isArabic ? 'استيقاظ' : 'Alarm';
  String get catWork => isArabic ? 'عمل' : 'Work';
  String get catWater => isArabic ? 'مياه' : 'Water';
  String get catWalk => isArabic ? 'مشي' : 'Walk';
  String get catMed => isArabic ? 'دواء' : 'Medicine';
  String get save => isArabic ? 'حفظ' : 'Save';
  String get delete => isArabic ? 'حذف' : 'Delete';
  String get cancel => isArabic ? 'إلغاء' : 'Cancel';
  String get am => isArabic ? 'ص' : 'AM';
  String get pm => isArabic ? 'م' : 'PM';

  // Screen 4: Settings
  String get settingsTitle => isArabic ? 'الإعدادات' : 'Settings';
  String get appTheme => isArabic ? 'مظهر التطبيق' : 'App Theme';
  String get light => isArabic ? 'فاتح' : 'Light';
  String get dark => isArabic ? 'داكن' : 'Dark';
  String get language => isArabic ? 'اللغة' : 'Language';
  String get readRepliesAloud => isArabic ? 'قراءة الردود بصوت' : 'Read replies aloud';
  String get reminderAlerts => isArabic ? 'تنبيهات المواعيد' : 'Reminder alerts';
  String get watchVibration => isArabic ? 'اهتزاز الساعة' : 'Watch vibration';
  String get disconnectWatch => isArabic ? 'فصل الساعة' : 'Disconnect watch';
  String get connectWatch => isArabic ? 'ربط الساعة' : 'Connect watch';
  String get privacy => isArabic ? 'الخصوصية والإعدادات المتقدمة' : 'Privacy & Advanced';
  String get privacyShort => isArabic ? 'الخصوصية' : 'Privacy';
  String get settingsFooter => isArabic
      ? 'المظهر واللغة محفوظان على الجهاز'
      : 'Theme & language saved on device';

  // BLE / Privacy Bottom Sheets
  String get scanForWatch => isArabic ? 'البحث عن ساعة NeroBand' : 'Scan for NeroBand Watch';
  String get scanning => isArabic ? 'جاري البحث عبر البلوتوث...' : 'Scanning via Bluetooth...';
  String get noDevicesFound => isArabic
      ? 'لم يتم العثور على أجهزة قريبة. تأكد من تشغيل البلوتوث والساعة.'
      : 'No nearby devices found. Make sure Bluetooth and the watch are on.';
  String get testVibration => isArabic ? 'اختبار اهتزاز الساعة' : 'Test watch vibration';
  String get vibrationSent => isArabic ? 'تم إرسال أمر الاهتزاز للساعة' : 'Vibration command sent';
  String get rescan => isArabic ? 'إعادة البحث' : 'Rescan';
  String get connect => isArabic ? 'اتصال' : 'Connect';

  String get advancedTitle => isArabic ? 'الخصوصية والربط المتقدم' : 'Privacy & Advanced';
  String get privacyNote => isArabic
      ? 'يتم حفظ جميع مواعيدك وإعداداتك محلياً على جهازك فقط.'
      : 'All your reminders and preferences are stored locally on your device.';
  String get geminiKeyLabel => isArabic ? 'مفتاح Gemini API (يُحفظ مرة واحدة)' : 'Gemini API Key (saved once)';
  String get geminiKeyHint => isArabic ? 'أدخل مفتاح AIza... للذكاء الكامل والصوت المصري' : 'Paste AIza... for full AI & Egyptian voice';
  String get elevenLabsKeyLabel => isArabic ? 'مفتاح ElevenLabs للصوت الفوري (اختياري)' : 'ElevenLabs Voice Key (optional)';
  String get elevenLabsKeyHint => isArabic ? 'أدخل مفتاح sk_... لصوت مصري فوري بدون حد يومي' : 'Paste sk_... for ultra-fast voice (10k free chars/mo)';
  String get voiceStyleLabel => isArabic ? 'نبرة صوت نيرو' : 'Nero Voice';
  String get voiceMale => isArabic ? 'شبابي (Puck)' : 'Male (Puck)';
  String get voiceFemale => isArabic ? 'ناعم (Kore)' : 'Female (Kore)';
  String get testVoiceBtn => isArabic ? 'اختبار الصوت المصري الآن' : 'Test Natural Voice Now';
  String get testingVoiceBtn => isArabic ? 'جاري اختبار الصوت...' : 'Testing voice...';
  String get voiceStatusNeural => isArabic ? 'صوت طبيعي شغال' : 'Natural Neural Voice Active';
  String get voiceStatusOffline => isArabic ? 'صوت الهاتف الاحتياطي (روبوت)' : 'Fallback Device Voice (Robotic)';
  String get simulatorModeLabel => isArabic ? 'وضع المحاكاة (Simulator Mode)' : 'Simulator Mode';
  String get simulatorModeSub => isArabic
      ? 'توليد قراءات حية للعرض بدون الساعة الفعلية'
      : 'Generate live readings for demos without hardware';
  String get simulateHighHr => isArabic ? 'تجربة تنبيه نبض مرتفع' : 'Simulate High HR Alert';
  String get resetNormalHr => isArabic ? 'إرجاع النبض طبيعي' : 'Reset Normal HR';
  String get hrThresholdLabel => isArabic ? 'حد تنبيه النبض المرتفع' : 'High HR Alert Threshold';
  String get savedSuccess => isArabic ? 'تم الحفظ بنجاح' : 'Saved successfully';

  String weekdayShort(int weekday) {
    if (isArabic) {
      const days = ['اثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت', 'أحد'];
      return days[(weekday - 1).clamp(0, 6)];
    } else {
      const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      return days[(weekday - 1).clamp(0, 6)];
    }
  }

  String monthName(int month) {
    if (isArabic) {
      const months = [
        'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
        'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
      ];
      return months[(month - 1).clamp(0, 11)];
    } else {
      const months = [
        'January', 'February', 'March', 'April', 'May', 'June',
        'July', 'August', 'September', 'October', 'November', 'December'
      ];
      return months[(month - 1).clamp(0, 11)];
    }
  }

  String formatDate(DateTime date) {
    if (isArabic) {
      return '${date.day} ${monthName(date.month)} ${date.year}';
    }
    return '${monthName(date.month)} ${date.day}, ${date.year}';
  }

  String formatTime(int hour, int minute) {
    final isPm = hour >= 12;
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    final mStr = minute.toString().padLeft(2, '0');
    return '$h12:$mStr ${isPm ? pm : am}';
  }

  String formatNumber(int value) {
    final str = value.toString();
    final buf = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      final pos = str.length - i;
      buf.write(str[i]);
      if (pos > 1 && pos % 3 == 1) buf.write(',');
    }
    return buf.toString();
  }
}
