# دليل تشغيل مشروع **NeroBand** على الجهاز وخريطة الملفات الكاملة

> ساعة ذكية (`LILYGO T-Watch / ESP32-S3`) مدعومة بتطبيق موبايل `Flutter` وطبقة أندرويد أصلية بلغة `Kotlin` ومساعد ذكاء اصطناعي تفاعلي بالصوت والشات (`نيرو`) باللغتين العربية والإنجليزية والوضعين الداكن والفاتح.

---

## أولاً: طريقة تشغيل المشروع على اللابتوب خطوة بخطوة

الأدوات مثبتة وجاهزة على جهازك في المسارات التالية:
- **Flutter SDK:** `C:\Users\mahmo\dev\flutter`
- **Java JDK 21:** `C:\Users\mahmo\dev\jdk21`
- **Android SDK:** `C:\Users\mahmo\dev\android-sdk`
- **مجلد المشروع:** `C:\Users\mahmo\.gemini\antigravity\scratch\neroband_app`

### 1. فتح المشروع في `VS Code` لعرض الكود
1. افتح برنامج **VS Code**.
2. من قائمة `File` اختر `Open Folder` وافتح المسار:
   `C:\Users\mahmo\.gemini\antigravity\scratch\neroband_app`

### 2. تشغيل التطبيق مباشرة على موبايلك الأندرويد بالكابل (`USB`)
1. فعّل **خيارات المطور (`Developer Options`)** و**تصحيح أخطاء USB (`USB Debugging`)** على موبايلك ووصّله باللابتوب.
2. افتح نافذة `PowerShell` ونفّذ الأوامر التالية بالترتيب:

```powershell
$env:JAVA_HOME = "C:\Users\mahmo\dev\jdk21"
$env:ANDROID_HOME = "C:\Users\mahmo\dev\android-sdk"
$env:Path = "C:\Users\mahmo\dev\flutter\bin;C:\Users\mahmo\dev\jdk21\bin;$env:Path"
Set-Location "C:\Users\mahmo\.gemini\antigravity\scratch\neroband_app"

flutter pub get
python -B scripts/configure_android.py
flutter run
```

### 3. استخراج ملف تثبيت `APK` نهائي على جهازك بدون إنترنت سحابي
```powershell
flutter build apk --release
```
بعد اكتمال البناء ستجد ملف التثبيت جاهزاً في المسار:
`build\app\outputs\flutter-apk\app-release.apk`

### 4. فحص الكود للتأكد من خلوّه من الأخطاء قدام الدكتور
```powershell
flutter analyze --no-fatal-infos --no-fatal-warnings
```

### 5. رفع الكود على ساعة `LILYGO T-Watch (ESP32-S3)`
1. افتح برنامج **Arduino IDE**.
2. افتح الملف `esp32/neroband_lilygo_twatch.ino`.
3. اختر البوردة `ESP32S3 Dev Module` أو `LilyGo T-Watch S3`، ووصّل الساعة بالكابل ثم اضغط **Upload**.

---

## ثانياً: التنظيم الكامل لملفات المشروع ومهمة كل ملف

### 1. ملفات الجذر والإعدادات والبناء السحابي

| المسار | مهمة الملف بالتفصيل |
| :--- | :--- |
| `pubspec.yaml` | تعريف اسم المشروع وإصداره والمكتبات الـ 11 وملفات الصور المدمجة |
| `analysis_options.yaml` | قواعد فحص جودة ونظافة كود `Dart` عبر `flutter_lints` |
| `README.md` | واجهة التعريف الرسمية بالمشروع على `GitHub` وهيكل المجلدات وبروتوكول الساعة |
| `NEROBAND_GUIDE.md` | هذا الدليل العربي لتشغيل المشروع محلياً وشرح وظيفة كل ملف |
| `.gitignore` | تحديد المجلدات المؤقتة ومخرجات البناء التي لا تُرفع على `GitHub` |
| `.github/workflows/build_apk.yml` | خط البناء الآلي على `GitHub Actions` لفحص الكود وتشغيل الاختبارات وبناء `NeroBand.apk` |

### 2. نقطة البداية وإدارة الحالة والألوان والترجمة (`lib/`)

| المسار | مهمة الملف بالتفصيل |
| :--- | :--- |
| `lib/main.dart` | نقطة تشغيل التطبيق، تهيئة الخدمات، ضبط الثيم الداكن/الفاتح، وعكس الاتجاه `RTL` و`LTR` |
| `lib/state/app_controller.dart` | العقل المركزي للتطبيق؛ يربط الشاشات بالمايك والصوت والبلوتوث والمحاكي والمنبهات |
| `lib/theme/app_theme.dart` | تعريف لوحة ألوان الوضع الداكن والوضع الفاتح عبر `NeroColors` كـ `ThemeExtension` |
| `lib/l10n/app_strings.dart` | قاموس جميع النصوص بالعربية والإنجليزية ودوال تنسيق التاريخ والوقت والأرقام |

### 3. نماذج البيانات (`lib/models/`)

| المسار | مهمة الملف بالتفصيل |
| :--- | :--- |
| `lib/models/health_metrics.dart` | نموذج القراءات الصحية: الخطوات، الهدف اليومي، النبض وسجله البياني، الأكسجين، النوم، والبطارية |
| `lib/models/reminder_item.dart` | نموذج المواعيد والتصنيفات مع دوال التحويل من وإلى `JSON` للحفظ المحلي |
| `lib/models/chat_message.dart` | نموذج رسائل المحادثة بين المستخدم ونيرو مع قائمة روابط المصادر `ChatSource` |

### 4. الخدمات الأساسية (`lib/services/`)

| المسار | مهمة الملف بالتفصيل |
| :--- | :--- |
| `lib/services/ai_service.dart` | الاتصال بـ `Gemini API` بالبث المباشر والبحث الحي، اكتشاف الموديلات تلقائياً، استخراج أوامر المواعيد والهاتف، والرد الاحتياطي بدون إنترنت |
| `lib/services/voice_service.dart` | توليد الصوت الطبيعي عبر `Gemini TTS` بتقنية التجهيز المتوازي، وفك ملفات `RIFF/WAV` وتنقيتها بفلتر `DSP` من التشويش |
| `lib/services/ble_watch_service.dart` | البحث عن الساعة والاتصال بها عبر `BLE`، واستقبال قراءات `JSON` بخاصية `Notify`، وإرسال أوامر الاهتزاز بخاصية `Write` |
| `lib/services/device_action_service.dart` | جسر `MethodChannel` في `Dart` لإرسال أوامر التحكم الصوتي في الهاتف إلى طبقة `Kotlin` |
| `lib/services/notification_service.dart` | إعداد قنوات الإشعارات وجدولة المنبهات اليومية والفردية وإرسال تحذيرات النبض المرتفع |
| `lib/services/storage_service.dart` | حفظ واسترجاع جميع إعدادات المستخدم والمواعيد ومفتاح الذكاء الاصطناعي محلياً في `SharedPreferences` |

### 5. شاشات التطبيق (`lib/screens/`)

| المسار | مهمة الملف بالتفصيل |
| :--- | :--- |
| `lib/screens/splash_screen.dart` | شاشة الترحيب التفاعلية المتحركة عند فتح التطبيق والانتقال السلس للشاشة الرئيسية |
| `lib/screens/home_shell.dart` | الإطار الرئيسي وشريط التنقل السفلي بين الواجهات الأربع مع `IndexedStack` وإخفاء الشريط أثناء فتح الكيبورد |
| `lib/screens/nero_screen.dart` | الواجهة الأولى: المساعد الذكي نيرو بالصوت والشات، كرة الصوت التفاعلية، الاختصارات السريعة، وعرض المصادر |
| `lib/screens/metrics_screen.dart` | الواجهة الثانية: عرض حلقة الخطوات ومنحنيات النبض والأكسجين والنوم وشريط تحذير النبض المرتفع |
| `lib/screens/schedule_screen.dart` | الواجهة الثالثة: شريط تقويم 7 أيام، وعرض وإضافة وتعديل وحذف وتفعيل المواعيد والمنبهات |
| `lib/screens/settings_screen.dart` | الواجهة الرابعة: بطاقة ساعة `LILYGO T-Watch`، تبديل المظهر واللغة، إعدادات الصوت والاهتزاز، ربط البلوتوث، ونافذة الخصوصية والمحاكاة |

### 6. العناصر الرسومية المخصصة (`lib/widgets/`)

| المسار | مهمة الملف بالتفصيل |
| :--- | :--- |
| `lib/widgets/neural_orb.dart` | رسم وتحريك كرة الذكاء الاصطناعي الزجاجية المتفاعلة مع مستوى صوت المايك بسرعة `60fps` |
| `lib/widgets/steps_ring_painter.dart` | رسم الحلقة الدائرية المتدرجة لنسبة إنجاز الخطوات اليومية |
| `lib/widgets/wave_chart_painter.dart` | رسم المنحنيات البيانية الناعمة بمعادلات `Cubic Bezier` للنبض والأكسجين والنوم |
| `lib/widgets/neroband_logo.dart` | رسم شعار `NeroBand` المتناسق مع الهوية البصرية في أعلى التطبيق |
| `lib/widgets/connection_badge.dart` | شارة حالة الاتصال بالساعة (متصل، وضع المحاكاة، جاري الاتصال، غير متصل) |

### 7. طبقة الأندرويد الأصلية، كود الساعة، الأصول، والاختبارات

| المسار | مهمة الملف بالتفصيل |
| :--- | :--- |
| `scripts/MainActivity.kt` | كود `Kotlin` الأصلي لتنفيذ 9 أوامر على الهاتف (فتح التطبيقات، المكالمات، واتساب، الكشاف، الكاميرا، الخرائط، البحث، الإعدادات) مع تطبيع الحروف العربية `normalizeArabic` |
| `scripts/configure_android.py` | سكريبت `Python` يحقن الصلاحيات وتصاريح `<queries>` وإعدادات `Gradle` وينسخ `MainActivity.kt` والأيقونات داخل مجلد `android/` |
| `android/` | مجلد مشروع الأندرويد المحلي الجاهز للتشغيل المباشر عبر `flutter run` والمحدّث بكل الصلاحيات وكود `Kotlin` |
| `esp32/neroband_lilygo_twatch.ino` | كود `Arduino / C++` لساعة `LILYGO T-Watch (ESP32-S3)` لبث القراءات عبر `BLE` واستقبال أوامر الاهتزاز |
| `assets/images/neroband_watch.png` | صورة ساعة `LILYGO T-Watch` مفرّغة بخلفية شفافة لبطاقة الإعدادات |
| `assets/images/app_icon.png` | التصميم الأساسي عالي الدقة لأيقونة تطبيق `NeroBand` |
| `assets/icons/mipmap-*/ic_launcher.png` | أيقونات التطبيق الرسمية بخمسة مقاسات قياسية لجميع كثافات شاشات أندرويد |
| `test/neroband_test.dart` | اختبارات الوحدات الآلية الأربعة للتحقق من الذكاء الاحتياطي واستخراج المواعيد وتسلسل `JSON` والترجمة |
