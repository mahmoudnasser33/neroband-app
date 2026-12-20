# دليل مشروع التخرج — تطبيق **NeroBand**

> ساعة ذكية (**LILYGO T-Watch / ESP32-S3**) مدعومة بتطبيق موبايل **Flutter** ومساعد ذكاء اصطناعي تفاعلي (**نيرو** — صوت وشات) باللغتين **العربية والإنجليزية** والوضعين **الداكن والفاتح**.

---

## 1. مخطط معمارية النظام (System Architecture)

```mermaid
flowchart LR
    W["LILYGO T-Watch<br/>(ESP32-S3 Sensors)"] <-->|"Bluetooth Low Energy (BLE)<br/>JSON Telemetry & Vibration"| BLE["BleWatchService<br/>(ble_watch_service.dart)"]
    BLE --> CTRL["AppController<br/>(Central ChangeNotifier)"]
    CTRL <--> STORE["StorageService<br/>(SharedPreferences)"]
    CTRL --> NOTIF["NotificationService<br/>(Local Alarms & Alerts)"]
    CTRL <--> AI["AiService<br/>(Gemini 2.5 Flash REST API<br/>+ Offline Fallback)"]
    AI <-->|"HTTPS JSON"| GEM["Google Gemini Cloud"]
    CTRL --> UI["4 Flutter Screens<br/>(Nero / Metrics / Schedule / Settings)"]
```

---

## 2. هيكل المشروع وخريطة الأكواد للمناقشة

| المجلد / الملف | الوظيفة (إيه اللي تقوله للدكتور) |
| :--- | :--- |
| `lib/main.dart` | نقطة بداية التطبيق؛ تهيئة `AppController`، ربط الوضع الداكن/الفاتح، وضبط اتجاه الواجهة تلقائياً (`RTL` للعربي / `LTR` للإنجليزي). |
| `lib/theme/app_theme.dart` | تعريف نظام الألوان المخصص (`NeroColors` كـ `ThemeExtension`) للوضع الداكن والفاتح. |
| `lib/l10n/app_strings.dart` | قاموس الترجمة الكامل (العربية والإنجليزية) وتنسيق الأرقام والتواريخ وأيام الأسبوع. |
| `lib/models/health_metrics.dart` | نموذج بيانات القراءات الحيوية (الخطوات، الهدف، نبض القلب + منحنى التاريخ، الأكسجين، النوم، البطارية). |
| `lib/models/reminder_item.dart` | نموذج بيانات المواعيد والمنبهات مع التحويل لـ `JSON` للحفظ الدائم. |
| `lib/models/chat_message.dart` | نموذج رسائل المحادثة مع المساعد الذكي نيرو. |
| `lib/services/ble_watch_service.dart` | خدمة الربط عبر البلوتوث منخفض الطاقة (`flutter_blue_plus`)؛ مسح الأجهزة، الاتصال، استقبال القراءات، وإرسال أمر الاهتزاز للساعة. |
| `lib/services/ai_service.dart` | خدمة الذكاء الاصطناعي؛ إرسال السؤال + حالة الساعة والمواعيد إلى **Gemini 2.5 Flash REST API** وتنفيذ أمر `ADD_REMINDER` تلقائياً، مع محرك ردود محلي احتياطي يعمل بدون إنترنت. |
| `lib/services/notification_service.dart` | خدمة الإشعارات والتنبيهات المجدولة (`flutter_local_notifications`) وتنبيهات ارتفاع النبض. |
| `lib/services/storage_service.dart` | حفظ الإعدادات والمواعيد ومفتاح الـ API محلياً على الجهاز (`shared_preferences`). |
| `lib/state/app_controller.dart` | العقل المركزي لإدارة الحالة (`ChangeNotifier`)؛ يربط الـ 4 شاشات مع المايك (`speech_to_text`) والصوت (`flutter_tts`) والـ BLE ووضع المحاكاة (`Simulator Mode`). |
| `lib/widgets/neural_orb.dart` | كرة الذكاء الاصطناعي المتحركة (`CustomPainter` + `AnimationController`) بألوان سماوي وأزرق وبنفسجي وموجات صوتية تتفاعل مع الصوت. |
| `lib/widgets/steps_ring_painter.dart` | رسم الحلقة الدائرية المتدرجة لنسبة إنجاز الخطوات. |
| `lib/widgets/wave_chart_painter.dart` | رسم المنحنيات الموجية الناعمة (`Cubic Bezier`) للنبض والأكسجين والنوم. |
| `lib/screens/home_shell.dart` | الإطار الرئيسي وشريط التنقل السفلي (4 تابات باستخدام `IndexedStack` للحفاظ على حالة كل شاشة). |
| `lib/screens/nero_screen.dart` | الواجهة الأولى: المساعد الذكي نيرو (صوت + شات + اختصارات `خطواتي` و`مواعيدي`). |
| `lib/screens/metrics_screen.dart` | الواجهة الثانية: المؤشرات الحيوية وتنبيه ارتفاع النبض. |
| `lib/screens/schedule_screen.dart` | الواجهة الثالثة: جدول المواعيد، شريط 7 أيام حقيقي، وإضافة/تعديل/حذف المنبهات. |
| `lib/screens/settings_screen.dart` | الواجهة الرابعة: كارت ساعة `LILYGO T-Watch` المفرّغة، تبديل المظهر واللغة، إعدادات الصوت والاهتزاز، ربط الـ BLE، والخصوصية (مفتاح Gemini + وضع المحاكاة). |
| `assets/images/neroband_watch.png` | صورة ساعة `LILYGO T-Watch` مفرّغة بخلفية شفافة. |
| `esp32/neroband_lilygo_twatch.ino` | كود Arduino جاهز للرفع على ساعة `LILYGO T-Watch (ESP32-S3)` لبث القراءات واستقبال أمر الاهتزاز. |

---

## 3. بروتوكول الربط مع الساعة (BLE Protocol)

| العنصر | القيمة (UUID) | الاتجاه |
| :--- | :--- | :--- |
| **Device Name** | `NeroBand-Watch` | Broadcast |
| **Service UUID** | `4fafc201-1fb5-459e-8fcc-c5c9c331914b` | Primary Service |
| **Telemetry Characteristic** | `beb5483e-36e1-4688-b7f5-ea07361b26a8` | الساعة ← الموبايل (`Notify`) |
| **Command Characteristic** | `beb5483e-36e1-4688-b7f5-ea07361b26a9` | الموبايل ← الساعة (`Write`) |

**صيغة بيانات JSON المرسلة من الساعة:**
```json
{"hr":76,"spo2":98,"steps":6420,"sleep":440,"bat":82}
```
كما يدعم التطبيق أيضاً خدمات الـ GATT القياسية:
- Heart Rate Service (`0x180D` / `0x2A37`)
- Battery Service (`0x180F` / `0x2A19`)

---

## 4. تشغيل الذكاء السحابي (Gemini API) ووضع المحاكاة يوم المناقشة

1. افتح التطبيق ← اذهب إلى **الإعدادات** ← اضغط على **الخصوصية**.
2. لتفعيل الذكاء السحابي الكامل: احصل على مفتاح مجاني من `https://aistudio.google.com` وألصقه في خانة **مفتاح Gemini API** ثم اضغط **حفظ**. *(وحتى بدون مفتاح، يعمل المساعد بعقل محلي احتياطي ذكي).*
3. **لعرض المشروع قدام اللجنة بدون الساعة أو لاختبار الطوارئ:**
   - فعّل **وضع المحاكاة (Simulator Mode)** لتوليد قراءات حية.
   - اضغط **تجربة تنبيه نبض مرتفع** لمشاهدة تحذير الخطر والإشعار الفوري في شاشة المؤشرات.
