# NeroBand — Smart Watch AI Companion App

**NeroBand** is a cross-platform **Flutter** mobile companion application built for the **LILYGO T-Watch (ESP32-S3)** smartwatch. It combines live biometric monitoring, smart scheduled reminders, Siri-like native Android phone control, and **Nero** — a bilingual (**Arabic / English**) voice-and-chat AI assistant powered by **Google Gemini** with live Google Search grounding and natural speech synthesis.

---

## Key Features

- **Nero AI Voice & Chat Assistant (`lib/screens/nero_screen.dart`):**
  - Low-latency **SSE streaming** responses with multi-turn conversation memory (last 16 messages).
  - Live **Google Search grounding** with clickable source pills (copy-to-clipboard).
  - Natural Egyptian Arabic & English voice via **Gemini TTS** (`VoiceService`), with RIFF/WAV `data`-chunk extraction and **RMS/ZCR DSP static trimming** to eliminate trailing audio hiss.
  - **2-clip pipelined playback** synchronized with text reveal via `onAudioStarted`.
  - Dynamic **active-model discovery** (`ListModels`) with automatic fallback across free-tier Flash/Lite models to prevent `HTTP 404` / `HTTP 429` errors.
  - Glassmorphic animated **NeuralOrb** (`60fps`) isolated on a dedicated `ValueNotifier<double>` reacting to real-time microphone sound levels.
  - Smart **offline fallback** for watch telemetry and reminder creation when no API key is configured.
- **Siri-like Native Android Control (`scripts/MainActivity.kt` + `DeviceActionService`):**
  - Opens installed apps (with Arabic/English aliases and fuzzy search using `normalizeArabic()`).
  - Calls contacts or phone numbers (with `READ_CONTACTS` / `CALL_PHONE` support and `ACTION_DIAL` fallback).
  - Opens pre-filled WhatsApp chats (`wa.me`), toggles flashlight, launches camera, searches YouTube/Google, opens Maps, and jumps to system Settings.
- **Biometric Health Dashboard (`lib/screens/metrics_screen.dart`):**
  - Circular gradient progress ring for daily steps, live heart rate waveform, SpO2, sleep duration, and dynamic sync status footer.
  - Automatic elevated heart rate alert banner, Android notification, and watch vibration trigger.
- **Smart Reminders & Schedule (`lib/screens/schedule_screen.dart`):**
  - Real-time 7-day calendar strip, category icons, add/edit/delete bottom sheets, daily repeat toggles, and persistent local storage.
  - Voice-triggered reminder creation directly from Nero (`ADD_REMINDER:` structured action).
- **Watch Settings & Personalization (`lib/screens/settings_screen.dart`):**
  - Real isolated **LILYGO T-Watch** device card with BLE scan/pair/disconnect, battery percentage, and vibration test.
  - Persistent **Light / Dark** theme toggle and **Arabic (`RTL`) / English (`LTR`)** language switcher.
  - **Simulator Mode** for live hardware-free demos, configurable heart rate threshold, voice style (`Puck` / `Kore`), and Gemini API key management.
- **Splash Screen & Custom Branding (`lib/screens/splash_screen.dart`):**
  - Smooth animated intro transition (`1.45s`, tap-to-skip) and custom launcher icons across `mdpi`–`xxxhdpi`.

---

## System Architecture

```mermaid
flowchart LR
    W["LILYGO T-Watch<br/>(ESP32-S3 BLE)"] <-->|"BLE Notify / Write<br/>JSON Telemetry & Commands"| BLE["BleWatchService"]
    BLE --> CTRL["AppController<br/>(ChangeNotifier)"]
    CTRL <--> STORE["StorageService<br/>(SharedPreferences)"]
    CTRL --> NOTIF["NotificationService<br/>(Local Alarms & Alerts)"]
    CTRL <--> AI["AiService<br/>(Gemini SSE + Search)"]
    AI <-->|"HTTPS SSE"| GEM["Google Gemini API"]
    CTRL <--> VOICE["VoiceService<br/>(Gemini TTS + WAV/DSP)"]
    VOICE <-->|"HTTPS Audio"| GEM
    CTRL --> DEV["DeviceActionService<br/>(MethodChannel)"]
    DEV --> KT["MainActivity.kt<br/>(Native Android APIs)"]
    CTRL --> UI["4 Flutter Screens + Splash"]
```

---

## Tech Stack

| Layer | Technology |
| :--- | :--- |
| **Mobile Framework** | Flutter (Dart 3.7+, Material 3) |
| **State Management** | `ChangeNotifier` + `ValueNotifier` (`AppController`) |
| **AI & Grounding** | Google Gemini REST API (`streamGenerateContent` SSE + `google_search` + `ListModels` discovery) |
| **Voice I/O** | `speech_to_text` (STT), Gemini TTS + `audioplayers` (WAV/DSP playback), `flutter_tts` (offline fallback) |
| **Watch Connectivity** | `flutter_blue_plus` (BLE GATT + custom JSON service) |
| **Native Phone Control** | Kotlin `MethodChannel` (`com.neroband/device_actions`) |
| **Notifications & Storage** | `flutter_local_notifications` + `timezone`, `shared_preferences` |
| **Hardware Companion** | Arduino C++ sketch for **LILYGO T-Watch (ESP32-S3)** |
| **CI/CD** | GitHub Actions (automated `analyze`, `test`, and release `APK` build) |

---

## Project Structure

```text
neroband_app/
├── .github/workflows/build_apk.yml   # Automated CI/CD APK pipeline
├── assets/
│   ├── icons/                        # Android launcher icons (mdpi..xxxhdpi)
│   └── images/neroband_watch.png     # Transparent LILYGO T-Watch asset
├── esp32/
│   └── neroband_lilygo_twatch.ino    # ESP32-S3 BLE peripheral sketch
├── lib/
│   ├── main.dart                     # App entry, theme & RTL/LTR directionality
│   ├── l10n/app_strings.dart         # Arabic & English localization + formatters
│   ├── models/                       # HealthMetrics, ReminderItem, ChatMessage
│   ├── screens/                      # Splash, HomeShell, Nero, Metrics, Schedule, Settings
│   ├── services/                     # AI, Voice (WAV/DSP), BLE, DeviceAction, Notifications, Storage
│   ├── state/app_controller.dart     # Central state orchestrator
│   ├── theme/app_theme.dart          # Dark & Light ThemeExtension (NeroColors)
│   └── widgets/                      # NeuralOrb, StepsRing, WaveChart, Logo, ConnectionBadge
├── scripts/
│   ├── MainActivity.kt               # Native Android control channel
│   └── configure_android.py          # Manifest, Gradle desugaring, icons & Kotlin injection
├── test/neroband_test.dart           # Unit tests (AI offline parsing, serialization, i18n)
├── NEROBAND_GUIDE.md                 # Full Arabic technical & defense guide
└── pubspec.yaml                      # Dependencies & assets
```

---

## BLE Protocol (LILYGO T-Watch)

| Field | Value | Direction |
| :--- | :--- | :--- |
| **Device Name** | `NeroBand-Watch` | Broadcast |
| **Service UUID** | `4fafc201-1fb5-459e-8fcc-c5c9c331914b` | Primary Service |
| **Telemetry UUID** | `beb5483e-36e1-4688-b7f5-ea07361b26a8` | Watch -> App (`Notify`) |
| **Command UUID** | `beb5483e-36e1-4688-b7f5-ea07361b26a9` | App -> Watch (`Write`) |

**JSON Telemetry Payload:**
```json
{"hr":76,"spo2":98,"steps":6420,"sleep":440,"bat":82}
```

Standard GATT services (`0x180D` / `0x2A37` Heart Rate and `0x180F` / `0x2A19` Battery Level) are also supported.

---

## Setup, Testing & Build

```bash
flutter pub get
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
flutter build apk --release --dart-define="GEMINI_API_KEY=YOUR_KEY"
```

- You can also configure your Gemini API key once at runtime inside **Settings -> Privacy & Advanced**.
- To build automatically on GitHub Actions with an embedded key, add a repository secret named **`GEMINI_API_KEY`** under **Settings -> Secrets and variables -> Actions**.
