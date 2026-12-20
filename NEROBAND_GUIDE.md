# دليل مشروع التخرج الشامل — تطبيق **NeroBand**

> ساعة ذكية (**LILYGO T-Watch / ESP32-S3**) مدعومة بتطبيق موبايل **Flutter** ومساعد ذكاء اصطناعي تفاعلي (**نيرو** — صوت طبيعي وشات حي) مع **تحكم كامل في الموبايل (مثل Siri)** باللغتين **العربية (`RTL`) والإنجليزية (`LTR`)** والوضعين **الداكن والفاتح**.

---

## 1. مخطط معمارية النظام (System Architecture)

```mermaid
flowchart LR
    W["LILYGO T-Watch<br/>(ESP32-S3 Sensors)"] <-->|"BLE Notify / Write<br/>JSON Telemetry & Vibration"| BLE["BleWatchService"]
    BLE --> CTRL["AppController<br/>(ChangeNotifier)"]
    CTRL <--> STORE["StorageService<br/>(SharedPreferences)"]
    CTRL --> NOTIF["NotificationService<br/>(Local Alarms & Alerts)"]
    CTRL <--> AI["AiService<br/>(Gemini SSE + Search<br/>+ ListModels Discovery)"]
    AI <-->|"HTTPS SSE"| GEM["Google Gemini API"]
    CTRL <--> VOICE["VoiceService<br/>(Gemini TTS + RIFF/WAV Parser<br/>+ RMS/ZCR DSP Trimmer)"]
    VOICE <-->|"HTTPS Audio"| GEM
    CTRL --> DEV["DeviceActionService<br/>(MethodChannel)"]
    DEV --> KT["MainActivity.kt<br/>(Native Android APIs)"]
    CTRL --> UI["Splash + 4 Flutter Screens<br/>(Nero / Metrics / Schedule / Settings)"]
```

### مسارات البيانات الرئيسية (3 Flows)
1. **مسار الساعة -> المؤشرات:** `LILYGO T-Watch` تبعت JSON عبر BLE (`Notify`) -> `BleWatchService._parseCustomJson()` يحولها لـ `BleTelemetry` -> `AppController` يحدث `HealthMetrics` ويطلق تنبيه + اهتزاز لو النبض تخطى `hrThreshold` -> شاشة `MetricsScreen` تعيد الرسم تلقائياً.
2. **مسار الصوت -> التحكم في الموبايل:** `speech_to_text` يلتقط صوتك (مع `pauseFor: 4s`) -> `AiService.askStream()` يرسل السياق + آخر 16 رسالة -> Gemini يرد + يلحق `DEVICE_ACTION:{...}` -> `AppController` يمرره لـ `DeviceActionService` -> `MethodChannel` ينفّذ الدالة الأصلية في `MainActivity.kt` (فتح تطبيق، اتصال، واتساب، كشاف، كاميرا، خرائط، يوتيوب، إعدادات).
3. **مسار الصوت -> جدولة المواعيد:** Gemini يرجّع `ADD_REMINDER:{...}` -> `AppController.addReminder()` -> حفظ دائم في `StorageService` (`SharedPreferences`) + جدولة إشعار محلي عبر `NotificationService` + نبضة اهتزاز للساعة.

---

## 2. خريطة كل ملفات المشروع للمناقشة

| المجلد / الملف | الوظيفة وأهم الكلاسات / الدوال |
| :--- | :--- |
| `lib/main.dart` | نقطة الدخول؛ تهيئة `AppController` والخدمات، ضبط الوضع الداكن/الفاتح، وتحديد اتجاه الواجهة (`RTL` / `LTR`). |
| `lib/theme/app_theme.dart` | نظام ألوان مخصص عبر `ThemeExtension` (`NeroColors.dark` و `NeroColors.light`). |
| `lib/l10n/app_strings.dart` | قاموس الترجمة الكامل للعربي والإنجليزي وتنسيق الأرقام والتواريخ وأيام الأسبوع (`formatNumber`, `formatTime`, `formatDate`). |
| `lib/models/health_metrics.dart` | نموذج بيانات القراءات الحيوية (الخطوات، الهدف، النبض، الأكسجين، النوم، البطارية، ومنحنيات التاريخ). |
| `lib/models/reminder_item.dart` | نموذج بيانات المواعيد مع `toMap` / `fromMap` و `encodeList` / `decodeList` للحفظ كـ JSON. |
| `lib/models/chat_message.dart` | نموذج الرسائل + `ChatSource` لعرض مصادر بحث جوجل + حالات `isStreaming` و `isError`. |
| `lib/state/app_controller.dart` | العقل المركزي (`ChangeNotifier`)؛ يربط الشاشات بالـ BLE والـ AI والـ Voice والتنبيهات ووضع المحاكاة، مع `soundLevelNotifier` منفصل لـ 60fps. |
| `lib/services/ai_service.dart` | ربط **Gemini REST SSE Streaming** + `google_search` + اكتشاف الموديلات تلقائياً (`_resolveChatModels`) + fallback للـ `429`/`404` + استخراج `ADD_REMINDER` و `DEVICE_ACTION` + وضع أوفلاين احتياطي. |
| `lib/services/voice_service.dart` | نطق طبيعي عبر **Gemini TTS** بتشغيل بمقطعين متوازيين (pipelining) + `_tryParseRiffWav` لاستخراج الـ `data` فقط + `_cleanAndWrapPcmAsWav` بفلتر `RMS/ZCR` لإزالة تشويش الواكي توكي + `cosine fade-out` + fallback صوت أندرويد. |
| `lib/services/device_action_service.dart` | جسر Flutter عبر `MethodChannel('com.neroband/device_actions')` لتنفيذ أوامر الهاتف وطباعة طلب الصلاحيات اللازمة. |
| `lib/services/ble_watch_service.dart` | ربط البلوتوث (`flutter_blue_plus`)؛ البحث، الاتصال، الاشتراك في `Notify`، دعم JSON المخصص وخدمات GATT القياسية، وإرسال أوامر الاهتزاز. |
| `lib/services/notification_service.dart` | جدولة التنبيهات المحلية (`flutter_local_notifications` + `timezone`) وإطلاق تنبيهات ارتفاع النبض. |
| `lib/services/storage_service.dart` | حفظ الإعدادات والمواعيد ومفتاح Gemini محلياً عبر `SharedPreferences` + دعم `--dart-define=GEMINI_API_KEY=...`. |
| `lib/screens/splash_screen.dart` | شاشة الترحيب التفاعلية (`1.45s` مع انتقال `Fade + Scale` أو تخطي باللمس). |
| `lib/screens/home_shell.dart` | الإطار الرئيسي وشريط التنقل السفلي بـ 4 تابات باستخدام `IndexedStack`. |
| `lib/screens/nero_screen.dart` | واجهة المساعد الذكي **نيرو** (صوت + شات Streaming + عرض المصادر + اختصارات `خطواتي`/`مواعيدي`). |
| `lib/screens/metrics_screen.dart` | واجهة المؤشرات الحيوية (حلقة الخطوات، منحنى النبض، الأكسجين، النوم، تنبيه ارتفاع النبض، وحالة المزامنة الديناميكية). |
| `lib/screens/schedule_screen.dart` | واجهة المواعيد (تقويم 7 أيام حقيقي، إضافة/تعديل/حذف عبر Bottom Sheet، ومفاتيح تشغيل التنبيه). |
| `lib/screens/settings_screen.dart` | واجهة الإعدادات (كارت ساعة `LILYGO T-Watch` المفرّغة، تبديل المظهر واللغة، الصوت، الاهتزاز، ربط BLE، والخصوصية). |
| `lib/widgets/neural_orb.dart` | كرة الصوت الزجاجية المطابقة لأيقونة التطبيق (`CustomPainter` + 3 حلقات زجاجية + 5 أعمدة صوت متفاعلة). |
| `lib/widgets/steps_ring_painter.dart` | رسم الحلقة الدائرية المتدرجة لنسبة الخطوات. |
| `lib/widgets/wave_chart_painter.dart` | رسم المنحنيات الموجية (`Cubic Bezier`) للنبض والأكسجين والنوم. |
| `lib/widgets/neroband_logo.dart` | شعار `NeroBand` مع أيقونة الموجات الصوتية. |
| `lib/widgets/connection_badge.dart` | شارة حالة اتصال الساعة (`متصل / جاري الاتصال / غير متصل`). |
| `scripts/MainActivity.kt` | كود Android Native (`Kotlin`) لتنفيذ فتح التطبيقات، المكالمات، واتساب، الكشاف، الكاميرا، يوتيوب، جوجل، الخرائط، والإعدادات، مع `normalizeArabic()`. |
| `scripts/configure_android.py` | سكربت أوتوماتيك لضبط `AndroidManifest.xml` و `build.gradle.kts` (`minSdk = 24`, `desugaring`) ونسخ الأيقونات و`MainActivity.kt`. |
| `esp32/neroband_lilygo_twatch.ino` | كود Arduino جاهز لساعة `LILYGO T-Watch (ESP32-S3)` لبث القراءات واستقبال أمر الاهتزاز. |
| `test/neroband_test.dart` | اختبارات وحدة (`Unit Tests`) لذكاء نيرو الأوفلاين، تحليل المواعيد العربية، حفظ واسترجاع JSON، والترجمة. |
| `.github/workflows/build_apk.yml` | Pipeline تلقائي على GitHub Actions (Java 21 + Flutter + `analyze` + `test` + بناء ورفع `NeroBand.apk`). |

---

## 3. المشاكل الهندسية اللي واجهتنا وإزاي حلّيناها

1. **`HTTP 404` مع مفاتيح Gemini الجديدة:** جوجل حدّثت أسماء الموديلات -> عملنا اكتشاف ديناميكي عبر `ListModels` لترتيب واختيار أحدث موديل متاح تلقائياً.
2. **`HTTP 429` على الباقة المجانية:** بعض الموديلات أو أداة البحث حصتها `0` -> أضفنا تجربة تلقائية متتابعة لأكتر من موديل مع إعادة المحاولة بدون `google_search` وتخزين الموديل الناجح في `_workingModel`.
3. **قطع الصوت المبكر في `speech_to_text`:** رفعنا `listenFor` إلى `60s` و`pauseFor` إلى `4s` مع مؤقت `debounce` قبل الإرسال عشان آخر كلمة متضيعش.
4. **تشويش الواكي توكي ("شخشخشخ") آخر صوت TTS:** اكتشفنا إن Gemini TTS بيرجع أحياناً ملف `RIFF/WAV` كامل فيه metadata بعد الصوت -> بنينا `_tryParseRiffWav` لاستخراج جزء الـ `data` فقط، ثم فلتر `RMS + ZCR` لإزالة أي هسيس أو نبضة منفصلة بعد سكتة، مع `cosine fade-out (60ms)` وتشغيل عبر `DeviceFileSource`.
5. **تأخير النطق بعد ظهور النص:** طبّقنا **Pipelining بمقطعين** (أول جملة قصيرة تتحول لصوت فوراً وباقي الرد يتجهز متوازي) مع ربط ظهور النص بحدث `onAudioStarted` (ومؤقت أمان `1.4s`).
6. **سلاسة 60fps أثناء حركة كرة الصوت:** فصلنا مستوى الصوت في `ValueNotifier<double> soundLevelNotifier` داخل `ValueListenableBuilder` حتى تعاد رسم الكرة فقط بدلاً من إعادة بناء الشاشة بالكامل.
7. **تطابق الأسماء العربية في جهات الاتصال والتطبيقات:** أضفنا `normalizeArabic()` في `MainActivity.kt` لتوحيد `أ/إ/آ` -> `ا` و `ة` -> `ه` و `ى` -> `ي` وإزالة التشكيل.
8. **صلاحيات Android 11–16 وبناء `flutter_local_notifications`:** ضبطنا `minSdk = 24`، وتفعيل `isCoreLibraryDesugaringEnabled = true` مع `desugar_jdk_libs:2.1.5`، وإضافة `<queries>` وصلاحيات `BLUETOOTH_SCAN`/`BLUETOOTH_CONNECT`/`CALL_PHONE`/`READ_CONTACTS`/`QUERY_ALL_PACKAGES`.

---

## 4. بروتوكول الربط مع الساعة (BLE Protocol)

| العنصر | القيمة (UUID) | الاتجاه |
| :--- | :--- | :--- |
| **Device Name** | `NeroBand-Watch` | Broadcast |
| **Service UUID** | `4fafc201-1fb5-459e-8fcc-c5c9c331914b` | Primary Service |
| **Telemetry Characteristic** | `beb5483e-36e1-4688-b7f5-ea07361b26a8` | الساعة -> الموبايل (`Notify`) |
| **Command Characteristic** | `beb5483e-36e1-4688-b7f5-ea07361b26a9` | الموبايل -> الساعة (`Write`) |

```json
{"hr":76,"spo2":98,"steps":6420,"sleep":440,"bat":82}
```
كما يدعم التطبيق خدمات GATT القياسية: Heart Rate (`0x180D` / `0x2A37`) و Battery (`0x180F` / `0x2A19`).

---

## 5. الخطوات القادمة (Future Work)
- ربط القراءات الفعلية من حساسات ساعة `LILYGO T-Watch S3` (`MAX30102` / `BMA423` / `AXP2101`) بدل القيم التجريبية في ملف `.ino`.
- إضافة **Android Foreground Service** للبقاء متصلاً بالساعة وتنفيذ الأوامر من الساعة في الخلفية بدون فتح التطبيق.
- مزامنة سحابية اختيارية (`Firebase` / `Supabase`) للاحتفاظ بالسجل الصحي على أكثر من جهاز.
