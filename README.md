# NeroBand — Smart Watch Companion & AI Voice Assistant

**NeroBand** is a graduation-project mobile companion application built with **Flutter** and **Native Android (Kotlin)** for the **LILYGO T-Watch (ESP32-S3)** smartwatch. It combines real-time **Bluetooth Low Energy (BLE)** biometric monitoring, smart local reminders, and an interactive **Arabic / English AI voice & chat assistant (Nero)** capable of live web search and hands-free Android phone control.

---

## Key Features

- **Nero AI Voice & Chat Assistant (`lib/screens/nero_screen.dart`):**
  - Low-latency **SSE streaming** powered by Google Gemini REST API with dynamic model discovery and multi-model fallback.
  - **Live Google Search grounding** with clickable source citations.
  - **Natural Neural TTS (`VoiceService`)** with pipelined playback, RIFF/WAV `data` chunk extraction, and DSP static filtering (`RMS` + `ZCR` + cosine fade-out), plus offline fallback.
  - **Siri-like Native Android Control (`MainActivity.kt`):** Open installed apps, call contacts (with Arabic spelling normalization), open WhatsApp chats, toggle flashlight, launch camera, search YouTube/Google, and open Maps or Settings.
- **Live Biometric Metrics (`lib/screens/metrics_screen.dart`):**
  - Custom-painted daily steps progress ring (`StepsRingPainter`) and smooth cubic-Bezier waveforms (`WaveChartPainter`) for Heart Rate, Blood Oxygen (`SpO2`), and Sleep, with configurable high-heart-rate emergency alerts and watch vibration.
- **Smart Schedule & Alarms (`lib/screens/schedule_screen.dart`):**
  - 7-day interactive calendar strip, daily and one-time reminders persisted locally, scheduled Android notifications, and companion watch vibration triggers.
- **Bilingual & Dual-Theme Design (`lib/screens/settings_screen.dart`):**
  - Instant switching between **Arabic (`RTL`)** and **English (`LTR`)** and between **Dark** and **Light** themes (`ThemeExtension<NeroColors>`), BLE device scanner, and built-in **Simulator Mode** for live hardware-free demonstrations.

---

## Project Structure

```text
neroband_app/
├── .github/workflows/
│   └── build_apk.yml              # Automated analyze, test & release APK CI pipeline
├── assets/
│   ├── icons/mipmap-*/            # Custom launcher icons (mdpi to xxxhdpi)
│   └── images/                    # Transparent LILYGO T-Watch & app icon assets
├── esp32/
│   └── neroband_lilygo_twatch.ino # ESP32-S3 BLE GATT server & haptic command sketch
├── lib/
│   ├── l10n/app_strings.dart      # Bilingual Arabic / English strings & formatters
│   ├── models/                    # HealthMetrics, ReminderItem, ChatMessage
│   ├── screens/                   # SplashScreen, HomeShell & 4 main feature screens
│   ├── services/                  # AI, Voice/DSP, BLE, DeviceAction, Notifications, Storage
│   ├── state/app_controller.dart  # Central ChangeNotifier & 60fps mic ValueNotifier
│   ├── theme/app_theme.dart       # Dark & Light NeroColors ThemeExtension
│   ├── widgets/                   # NeuralOrb, StepsRingPainter, WaveChartPainter, Logo, Badge
│   └── main.dart                  # Application entry point & RTL/LTR Directionality
├── scripts/
│   ├── MainActivity.kt            # Native Kotlin MethodChannel for Android actions
│   └── configure_android.py       # Idempotent Manifest, Gradle desugaring & icon setup
├── test/
│   └── neroband_test.dart         # Automated unit tests
├── NEROBAND_GUIDE.md              # Arabic local run guide & complete file reference
└── pubspec.yaml                   # Dependencies & asset declarations
```

---

## BLE GATT Protocol (`LILYGO T-Watch / ESP32-S3`)

| Item | UUID / Value | Direction |
| :--- | :--- | :--- |
| **Advertised Name** | `NeroBand-Watch` | Broadcast |
| **Primary Service** | `4fafc201-1fb5-459e-8fcc-c5c9c331914b` | GATT Service |
| **Telemetry JSON** | `beb5483e-36e1-4688-b7f5-ea07361b26a8` | Watch -> Phone (`READ` / `NOTIFY`) |
| **Haptic Command** | `beb5483e-36e1-4688-b7f5-ea07361b26a9` | Phone -> Watch (`WRITE`: `ALARM`, `ALERT`, `NOTIFY`, `TEST`) |
| **Standard GATT** | `0x180D` (Heart Rate), `0x180F` (Battery) | Compatible with standard BLE wearables |

Sample telemetry payload:
```json
{"hr":76,"spo2":98,"steps":6420,"sleep":440,"bat":82}
```

---

## Local Setup & Build

```bash
# 1. Fetch Dart/Flutter packages
flutter pub get

# 2. Generate (if missing) & configure Android native layer
flutter create --platforms=android --org com.neroband --project-name neroband_app .
python scripts/configure_android.py

# 3. Verify static analysis & unit tests
flutter analyze
flutter test

# 4. Run on a connected Android device or build release APK
flutter run
flutter build apk --release
```
