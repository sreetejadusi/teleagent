<div align="center">
  <img src="assets/logo.png" alt="TeleAgent Logo" width="110" />

  <h1>TeleAgent</h1>
  <p><strong>100% Offline Automated Voice-Broadcast &amp; Campaign Dialer for Android</strong></p>
  <p>Zero servers. Zero root. Zero recurring SaaS fees. Run automated voice update campaigns directly from your Android SIM with real-time listener retention analytics.</p>

  <p>
    <img src="https://img.shields.io/badge/Platform-Android-3DDC84?style=flat-square&logo=android&logoColor=white" alt="Platform Android" />
    <img src="https://img.shields.io/badge/Framework-Flutter-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter" />
    <img src="https://img.shields.io/badge/Database-Hive%20(100%25%20Offline)-FFCA28?style=flat-square" alt="Hive Offline" />
    <img src="https://img.shields.io/badge/Root-Not%20Required-success?style=flat-square" alt="No Root Required" />
    <img src="https://img.shields.io/badge/License-MIT-blue?style=flat-square" alt="MIT License" />
  </p>
</div>

---

## Overview

**TeleAgent** is a standalone, offline-first Android application built for local and small businesses to broadcast pre-recorded voice updates to customer lists (e.g., 100–120 contacts per week) using their own physical SIM card.

Unlike cloud auto-dialers, TeleAgent requires **no backend server, no internet connection, and no account sign-up**. All customer contacts, voice recordings, campaign states, and call telemetry are stored locally on the device using **Hive**, while a native Kotlin `InCallService` and `ForegroundService` engine automates dialing, audio playback injection, cooldown pacing, and hangup detection—continuing to run even when the app is swiped away from Recent Apps.

---

## Key Features

- **100% Offline Local Storage (Hive):** Stores contacts, audio recordings, campaign queues, call logs, and calibration settings locally on-device with zero external network calls.
- **Unrooted Audio Injection (`Wired Loopback` & `Speakerphone`):**
  - **Wired TRRS Loopback Mode (Default):** Locks audio routing to an external TRRS loopback plug on Android 12+, disabling internal room microphones so recipients hear pure digital audio with zero ambient room noise.
  - **Acoustic Speakerphone Mode:** Cable-free fallback routing playback into the device microphone during active calls.
- **Background Foreground Service Survival:** Runs inside a sticky Android `ForegroundService` with partial wake-lock protection during cooldown timers—surviving app swipe-close from the Recents tray and persisting progress after every call.
- **Automated Campaign Pacing & Interrupt Controls:**
  - **Dual-SIM Selection (`SIM 1` / `SIM 2`):** Choose which SIM card to dial from based on carrier availability.
  - **Configurable Cooldown Timer:** Set delays between consecutive calls (`30s`, `1 min`, `2 min`, or custom seconds) to avoid carrier spam throttling.
  - **Graceful Pause / Resume / End:** Finishes the current active call cleanly before holding the queue.
  - **Incoming Call Auto-Pause:** Automatically pauses the running campaign whenever an inbound call rings so you never miss personal or business calls, allowing manual resume afterward.
  - **Live Mute / Monitor Toggle:** Run campaigns silently in the background or unmute speaker output at any time to monitor live recipient reactions.
- **Persistent Global Top Campaign Banner:** Sticky live status bar visible across every screen (`Campaigns`, `Call Logs`, `Catalog`, `Settings`) displaying the active campaign, current contact, audio playback progress, cooldown countdown, and instant Mute/Pause controls.
- **Campaign Retention Analytics:**
  - KPI metrics for **Answer Rate**, **Full-Listen Rate (`>= 90%`)**, **Early Hangup Rate**, and **Average Listen Duration**.
  - Interactive outcome breakdown donut chart and audience drop-off retention curve (`0–25%`, `25–50%`, `50–75%`, `75–100%`).
  - Per-number drilldown with one-tap **Do-Not-Call (DNC)** opt-out tagging and **Retry Unanswered** campaign cloning.
- **Catalog & One-Tap CSV/ZIP Export:** Import contacts via CSV, bulk paste, or manual entry with automatic phone normalization and DNC filtering, and export campaign reports, call logs, and contacts via the Android Share Sheet.

---

## Project Structure

TeleAgent uses Clean Architecture paired with `flutter_bloc` and native Kotlin telephony bridges:

```text
lib/
├── core/
│   ├── constants/        # App-wide constants and default thresholds
│   ├── di/               # Dependency injection (service_locator.dart)
│   ├── theme/            # Custom Material 3 theme tokens
│   └── utils/            # CSV parser, phone normalizer, duration formatters
├── data/
│   ├── datasources/      # Hive initialization & native MethodChannel/EventChannel bridge
│   ├── models/           # Typed Hive TypeAdapters
│   └── repositories/     # Hive & native telephony repository implementations
├── domain/
│   ├── entities/         # Campaign, Contact, Recording, CampaignLog, Analytics, SimSlot, PreflightStatus
│   ├── repositories/     # Abstract repository contracts
│   └── usecases/         # Analytics calculator, CSV importer, ZIP/CSV exporter
└── presentation/
    ├── blocs/            # CampaignsBloc, CampaignDetailCubit, ContactsBloc, LogsBloc, RecordingsBloc, SettingsBloc, ShellCubit
    ├── pages/            # HomeShell, Campaigns, CampaignWizard, CampaignDetail, Catalog, CallLogs, SettingsExport
    └── widgets/          # GlobalCampaignBanner, PreflightDialog, AudioRecorderSheet, OutcomeBadge, AppDrawer
```

---

## Hardware Setup for Silent Injection (No Root)

Because stock Android blocks third-party apps from writing directly into the cellular modem uplink (`VOICE_UPLINK`), TeleAgent achieves **zero-root digital audio injection** with zero room noise using a passive TRRS loopback setup:

1. Plug a **CTIA 3.5mm TRRS-to-Dual-TRS Headset Splitter** into your phone (using a USB-C DAC adapter if your phone has no 3.5mm jack).
2. Connect a short **3.5mm male-to-male AUX cable** between the splitter's **Headphone Out** jack and **Microphone In** jack.
3. Confirm the wired headset icon (`🎧`) appears in the Android status bar (verifying that built-in room microphones are disconnected).
4. Open **TeleAgent → Export & Settings**, select **Wired Loopback Mode**, and set **Playback Gain** to `20–30%` to prevent line-level audio clipping.

---

## Getting Started

### Prerequisites
- Flutter SDK (`3.x`+)
- Physical Android device (Android 10 / API 29+ recommended) with an active SIM card
- Android Studio / JDK 17+

### Installation & Run

```bash
# 1. Clone the repository
git clone [https://github.com/sreetejadusi/teleagent.git](https://github.com/sreetejadusi/teleagent.git)
cd teleagent

# 2. Install Flutter dependencies
flutter pub get

# 3. Run on a connected physical Android device
flutter run
```

### Required Android Permissions & Setup
On first launch, complete the built-in Pre-Flight check to grant:
- **Default Phone App (`ROLE_DIALER`):** Required so `InCallService` can detect exact call pickup (`STATE_ACTIVE`), inject audio upon answer, and automatically disconnect when playback completes.
- **Phone & Call State (`CALL_PHONE`, `READ_PHONE_STATE`, `READ_PHONE_NUMBERS`):** Required for dual-SIM slot selection and automated dialing.
- **Microphone (`RECORD_AUDIO`):** Required for recording voice messages directly inside the campaign wizard.
- **Unrestricted Battery Usage:** Recommended in Android App Info so the OS does not throttle the foreground service during multi-minute cooldown intervals.

---

## License

This project is open-source software licensed under the [MIT License](LICENSE).
````[cite: 5]