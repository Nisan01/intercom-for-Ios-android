<div align="center">

<img src="ios/Intercom/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="112" height="112" alt="Intercom App Icon" />

# 🎙️ I N T E R C O M

### **Zero-Server Walkie-Talkie for iOS & Android**

*No accounts · No internet · No cloud · No third-party dependencies*

<br />

<!-- CI & Platform Status Badges (matched to app palette: Obsidian #161920 + Amber #FFB021 + Live #38E085) -->
<p>
  <a href="https://github.com/Nisan01/intercom-for-Ios/releases/latest">
    <img src="https://img.shields.io/github/v/release/Nisan01/intercom-for-Ios?style=for-the-badge&label=Release&labelColor=161920&color=FFB021&logo=github&logoColor=FFB021" alt="Latest GitHub Release" />
  </a>
  <a href="https://github.com/Nisan01/intercom-for-Ios/actions/workflows/build-ipa.yml">
    <img src="https://img.shields.io/github/actions/workflow/status/Nisan01/intercom-for-Ios/build-ipa.yml?style=for-the-badge&label=iOS%20IPA&labelColor=161920&logo=apple&logoColor=FFB021" alt="iOS IPA Build Status" />
  </a>
  <a href="https://github.com/Nisan01/intercom-for-Ios/actions/workflows/build-apk.yml">
    <img src="https://img.shields.io/github/actions/workflow/status/Nisan01/intercom-for-Ios/build-apk.yml?style=for-the-badge&label=Android%20APK&labelColor=161920&logo=android&logoColor=38E085" alt="Android APK Build Status" />
  </a>
  <img src="https://img.shields.io/badge/iOS-16.0%2B-FFB021?style=for-the-badge&labelColor=161920&logo=swift&logoColor=FFB021" alt="iOS 16.0+" />
  <img src="https://img.shields.io/badge/Android-8.0%2B%20(API%2026)-38E085?style=for-the-badge&labelColor=161920&logo=kotlin&logoColor=38E085" alt="Android 8.0+" />
  <img src="https://img.shields.io/badge/Dependencies-ZERO-EDF0F5?style=for-the-badge&labelColor=161920" alt="Zero Dependencies" />
</p>

<!-- Primary Action Buttons -->
<p>
  <a href="https://github.com/Nisan01/intercom-for-Ios/releases/latest">
    <img src="https://img.shields.io/badge/%E2%AC%87%EF%B8%8F%20%20DOWNLOAD%20LATEST%20RELEASE-FFB021?style=for-the-badge&logo=github&logoColor=090B0F" alt="Download Latest Release" />
  </a>
  &nbsp;
  <a href="https://github.com/Nisan01/intercom-for-Ios/actions/workflows/build-ipa.yml">
    <img src="https://img.shields.io/badge/%E2%9A%99%EF%B8%8F%20%20iOS%20CI%20BUILD-21252E?style=for-the-badge&logo=apple&logoColor=FFB021" alt="iOS CI Build" />
  </a>
  &nbsp;
  <a href="https://github.com/Nisan01/intercom-for-Ios/actions/workflows/build-apk.yml">
    <img src="https://img.shields.io/badge/%E2%9A%99%EF%B8%8F%20%20ANDROID%20CI%20BUILD-21252E?style=for-the-badge&logo=android&logoColor=38E085" alt="Android CI Build" />
  </a>
  &nbsp;
  <a href="#-quick-start">
    <img src="https://img.shields.io/badge/%F0%9F%93%96%20%20QUICK%20START-161920?style=for-the-badge" alt="Quick Start" />
  </a>
</p>

<br />

<!-- Clean Typographic Section Nav -->
<p>
  <a href="#-features"><code>Features</code></a> &nbsp;·&nbsp;
  <a href="#-how-it-works"><code>Architecture</code></a> &nbsp;·&nbsp;
  <a href="#-build--install"><code>Build & Install</code></a> &nbsp;·&nbsp;
  <a href="#-quick-start"><code>Quick Start</code></a> &nbsp;·&nbsp;
  <a href="#-wire-protocol"><code>Wire Protocol</code></a> &nbsp;·&nbsp;
  <a href="#-project-layout"><code>Project Layout</code></a>
</p>

</div>

---

**Intercom** turns nearby iPhones and Android phones into an instant, low-latency walkie-talkie. Devices discover each other automatically over **Personal Hotspot**, a shared **Wi-Fi network**, or **peer-to-peer AWDL** (Apple-to-Apple, no router required) and stream 16 kHz PCM voice on a shared channel.

Built with pure **Swift / SwiftUI** on iOS and pure **Kotlin / Android SDK** on Android — zero external packages, keeping the packaged builds ultra-light (**~1–2 MB**).

<br />

## ✨ Features

<table>
  <thead>
    <tr>
      <th width="26%">Capability</th>
      <th width="50%">Details</th>
      <th width="24%" align="center">Platform</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td><strong>🎙️ Push-to-Talk (PTT)</strong></td>
      <td>Oversized tactile hold-to-talk button with live audio level ring, haptic feedback, and classic roger beep</td>
      <td align="center"><img src="https://img.shields.io/badge/iOS_%2B_Android-FFB021?style=flat-square&labelColor=161920" alt="iOS and Android" /></td>
    </tr>
    <tr>
      <td><strong>📻 Open Mic Mode</strong></td>
      <td>Hands-free continuous voice with hardware echo cancellation (<code>.voiceChat</code> on iOS)</td>
      <td align="center"><img src="https://img.shields.io/badge/iOS_%2B_Android-FFB021?style=flat-square&labelColor=161920" alt="iOS and Android" /></td>
    </tr>
    <tr>
      <td><strong>📡 Auto-Channel Sync</strong></td>
      <td>26 NATO phonetic presets (<code>Alpha</code>–<code>Zulu</code>) + custom channels. The longest-running device sets the room channel; others auto-join unless pinned</td>
      <td align="center"><img src="https://img.shields.io/badge/iOS_%2B_Android-FFB021?style=flat-square&labelColor=161920" alt="iOS and Android" /></td>
    </tr>
    <tr>
      <td><strong>📶 Live Signal Gauge</strong></td>
      <td>4-bar real-time link quality card derived from the weakest active peer connection</td>
      <td align="center"><img src="https://img.shields.io/badge/iOS_%2B_Android-FFB021?style=flat-square&labelColor=161920" alt="iOS and Android" /></td>
    </tr>
    <tr>
      <td><strong>👥 Live Peer Roster</strong></td>
      <td>Instant peer discovery with active-speaker highlight, channel badges, and independent Mic Mute / Listen toggles</td>
      <td align="center"><img src="https://img.shields.io/badge/iOS_%2B_Android-FFB021?style=flat-square&labelColor=161920" alt="iOS and Android" /></td>
    </tr>
    <tr>
      <td><strong>🔄 Zero-Config P2P</strong></td>
      <td>Works device-to-device via AWDL/Bluetooth between iPhones (up to 8 peers), or cross-platform over any Wi-Fi / Hotspot</td>
      <td align="center"><img src="https://img.shields.io/badge/AWDL_%2B_UDP-38E085?style=flat-square&labelColor=161920" alt="AWDL and UDP" /></td>
    </tr>
    <tr>
      <td><strong>🎧 Background Audio</strong></td>
      <td>Keeps the voice link alive while locked or backgrounded, with automatic route-change recovery for headsets</td>
      <td align="center"><img src="https://img.shields.io/badge/iOS_Background-858FA1?style=flat-square&labelColor=161920" alt="iOS Background" /></td>
    </tr>
  </tbody>
</table>

### 🎨 Signal Strength & Theme Palette

Both apps share a high-contrast dark cockpit palette (`#090B0F` obsidian canvas, `#161920` panels, `#FFB021` amber PTT) with a live signal card:

| Bars | Status | Indicator | Condition |
| :---: | :--- | :--- | :--- |
| 🟩🟩🟩🟩 | **Strong signal** | `Loud and clear` | Quality `>= 80%` (or Multipeer link) |
| 🟨🟨🟨⬛ | **Fair signal** | `Stay close to keep it clear` | Quality `50% – 79%` |
| 🟧🟧⬛⬛ | **Weak signal** | `Signal low — move closer` | Quality `15% – 49%` |
| 🟥⬛⬛⬛ | **No signal** | `Go closer to the other device` | Quality `< 15%` |
| ⬜⬛⬛⬛ | **Searching…** | `Looking for nearby devices` | No peers discovered yet |

<br />

## 🧠 How It Works

Intercom runs a dual-transport radio so **iPhones can talk directly without any Wi-Fi**, while **iOS and Android interoperate seamlessly** on any local network or mobile hotspot:

```mermaid
flowchart LR
    subgraph Apple ["🍎 Apple Peer-to-Peer (No Router Needed)"]
        direction TB
        IOS1["iPhone A<br/>MultipeerConnectivity"] <-->|"Encrypted MCSession<br/>AWDL / Wi-Fi / BT<br/>0xA1 0x01 / 0x02"| IOS2["iPhone B<br/>MultipeerConnectivity"]
    end

    subgraph Cross ["🌐 Cross-Platform LAN (Wi-Fi / Hotspot)"]
        direction TB
        IOSL["iPhone<br/>LanTransport (UDP :47474)"] <-->|"1s Directed Broadcast Hello<br/>+ Unicast PCM16 Audio<br/>0xA1 0x03 / 0x04"| AND["Android<br/>IntercomEngine (UDP :47474)"]
    end

    Apple --- Cross
```

- **Audio Pipeline:** Captures mic input and converts it to **16 kHz · Mono · Signed 16-bit LE PCM** in **20 ms frames** (320 samples / 640 bytes) for ultra-low latency.
- **Smart UDP Delivery:** Discovery uses a once-per-second directed broadcast `"hello"` on UDP port `47474`; once a peer's IP is learned, voice and control packets switch to **unicast** to avoid slow Wi-Fi multicast/broadcast rates and choppy audio.
- **Half-Duplex Cleanliness:** Mic frames only leave the device while actively holding **PTT** or while **Open Mic** is unmuted.

<br />

## 🛠️ Build & Install

> [!NOTE]
> **Requirements**
> - **iOS:** iPhone running **iOS 16.0+**. Building locally requires **macOS + Xcode 15+**, or download directly from [GitHub Releases](https://github.com/Nisan01/intercom-for-Ios/releases/latest).
> - **Android:** Device running **Android 8.0+ (API 26)**. Built with **Java 17** & **Gradle 8.7**.

### 📦 Direct Download — GitHub Releases *(Recommended)*

Download ready-to-install assets straight from the [**Releases**](https://github.com/Nisan01/intercom-for-Ios/releases/latest) page (e.g. `Intercom v1.0.0`):

| Platform | Asset Name | Install Notes |
| :---: | :--- | :--- |
| 🍎 **iOS** | `Intercom-ios-<version>.ipa` | Unsigned `.ipa` — sideload / sign with AltStore, Sideloadly, eSign, or TrollStore |
| 🤖 **Android** | `Intercom-android-apk-<version>.apk` | Debug `.apk` — install directly on Android (allow *"Install unknown apps"*) |

<details>
<summary><strong>🚀 Maintainers: How to Publish a New GitHub Release</strong></summary>

Publishing a release automatically builds both `Intercom-ios-<version>.ipa` and `Intercom-android-apk-<version>.apk` and attaches them to a new release titled **`Intercom v<version>`**:

- **Option 1 — Push a version tag:**
  ```bash
  git tag v1.0.0
  git push origin v1.0.0
  ```
- **Option 2 — GitHub UI:** Go to **Actions → [Release Intercom](https://github.com/Nisan01/intercom-for-Ios/actions/workflows/release.yml) → Run workflow**, enter a version (e.g. `1.0.0`), and run.

</details>

---

### 🍎 iOS — Build from CI or Mac

An `.ipa` is a standard archive containing `Payload/Intercom.app`. It must be **signed** with your provisioning profile before iOS will install it.

<table>
  <tr>
    <td width="50%" valign="top">

#### Option A — GitHub Actions *(No Mac Required)*
1. Open the [**Build unsigned IPA**](https://github.com/Nisan01/intercom-for-Ios/actions/workflows/build-ipa.yml) workflow.
2. Click **Run workflow** and optionally enter an app version (e.g. `1.0.0`).
3. Download the **`Intercom-ios-ipa-<version>`** artifact (or **`Intercom-ios-ipa-build-<run>`** when triggered on push or left blank).

    </td>
    <td width="50%" valign="top">

#### Option B — Local Mac CLI
```bash
chmod +x ios/scripts/build_ipa.sh
./ios/scripts/build_ipa.sh
```
Outputs **`build/Intercom-unsigned.ipa`** ready for sideloading.

    </td>
  </tr>
</table>

<details>
<summary><strong>Option C — Xcode GUI & Manual Signing Requirements</strong></summary>

1. Open `ios/Intercom.xcodeproj` in Xcode 15+.
2. Select the `Intercom` target → **Signing & Capabilities** → choose your **Team** and set a unique `PRODUCT_BUNDLE_IDENTIFIER` (default: `com.infinite.intercom`).
3. Run directly to your iPhone, or use **Product → Archive → Distribute App**.

**Sideloading (`Sideloadly` / `AltStore` / `eSign` / `TrollStore`):**
Point your signer at the unsigned `.ipa`. With a free Apple ID, apps must be re-signed every 7 days. Manual signing requires:
- `application-identifier` entitlement + matching `embedded.mobileprovision`
- `get-task-allow` (for development installs)
- `NSMicrophoneUsageDescription` & `NSLocalNetworkUsageDescription` (already configured in `ios/Intercom/Info.plist`)

</details>

---

### 🤖 Android — Debug `.apk`

<table>
  <tr>
    <td width="50%" valign="top">

#### Option A — GitHub Actions *(One-Click)*
1. Open the [**Build Android APK**](https://github.com/Nisan01/intercom-for-Ios/actions/workflows/build-apk.yml) workflow.
2. Click **Run workflow** and optionally enter an app version (e.g. `1.0.0`) — or push changes under `android/`.
3. Download **`Intercom-android-apk-<version>`** (or **`Intercom-android-apk-build-<run>`** on push/blank), transfer to your phone, and install (allow *"Install unknown apps"*).

    </td>
    <td width="50%" valign="top">

#### Option B — Local Gradle / Android Studio
```bash
cd android
gradle assembleDebug --no-daemon
```
Outputs **`android/app/build/outputs/apk/debug/app-debug.apk`**. You can also open `android/` directly in Android Studio.

    </td>
  </tr>
</table>

<br />

## 🚀 Quick Start

1. **Connect Devices:**
   - **iOS ↔ iOS only:** Enable **Wi-Fi + Bluetooth** on both iPhones (works even with no router via AWDL), or join the same Wi-Fi / Personal Hotspot.
   - **iOS ↔ Android:** Put all phones on the **same Wi-Fi network** or connect them to a **Personal / Mobile Hotspot** hosted by either phone.
2. **Launch & Allow Permissions:** Grant **Microphone** and **Local Network** (iOS) when prompted.
3. **Sync Channel:** The device running longest sets the room channel automatically (`Alpha`, `Bravo`, `Charlie`, …). Open **Settings** (`≡`) to pick a channel manually, roll the dice 🎲, or rename your device.
4. **Talk:** Hold the big amber **PTT** button to transmit, or toggle **OPEN** for hands-free conversation.

<details>
<summary><strong>🩺 Troubleshooting Common Issues</strong></summary>

| Issue | Fix |
| :--- | :--- |
| **No peers found** | On iOS, ensure **Settings → Privacy & Security → Local Network → Intercom** is enabled. For Android ↔ iOS, confirm both are on the same Wi-Fi/Hotspot subnet. |
| **Hotspot clients can't see each other** | Some carriers or routers enable AP/client isolation on hotspots. Switch to a standard Wi-Fi network, or use iOS-to-iOS AWDL without a hotspot. |
| **Can't hear anyone** | Verify both devices display the **same channel**, speaker volume is up, and **Listen** isn't toggled off (`MUTE` only mutes your mic). |
| **Echo or feedback** | Keep phones a couple of metres apart; `.voiceChat` echo cancellation reduces feedback but cannot eliminate close-proximity speaker-to-mic loops. |

</details>

<br />

## 📡 Wire Protocol

All packets begin with magic byte `0xA1`. Channel matching uses a 16-bit folded **FNV-1a** hash of the lowercased channel name.

<details>
<summary><strong>View Binary Packet Layouts (Multipeer & UDP Port 47474)</strong></summary>

#### 1. Apple MultipeerConnectivity (`serviceType: "intercom-audio"`, max 8 peers)
```text
Audio   (type 0x01):  0xA1 | 0x01 | <channelHash: UInt16 LE> | <seq: UInt16 LE> | <PCM Int16 LE...>
Control (type 0x02):  0xA1 | 0x02 | <UTF-8 JSON: ptt / mute / mode / channel>
```

#### 2. Cross-Platform UDP LAN (`0.0.0.0:47474`)
```text
Header:  0xA1 | <type: UInt8> | <nameLen: UInt8> | <name: UTF-8 (max 60B)> | <body...>

type 0x03 (Audio):    <channelHash: UInt16 LE> | <seq: UInt16 LE> | <PCM16 16kHz mono (640B / 20ms)>
type 0x04 (Control):  UTF-8 JSON  e.g. {"t":"channel","c":"Alpha","s":1700000000,"n":42}
                                       {"t":"ptt","on":true}
```

</details>

<br />

## 📁 Project Layout

```text
Intercom_proj/
├── .github/workflows/
│   ├── build-ipa.yml              # macOS CI — builds & uploads unsigned .ipa
│   ├── build-apk.yml              # Ubuntu CI — builds & uploads debug .apk
│   └── release.yml                # Tag / manual CI — builds both & publishes GitHub Release
├── ios/
│   ├── Intercom.xcodeproj/        # Xcode project + shared scheme
│   ├── project.yml                # Optional XcodeGen spec (iOS 16+, Swift 5)
│   ├── scripts/build_ipa.sh       # One-command unsigned IPA packager
│   └── Intercom/
│       ├── IntercomApp.swift      # App entry point
│       ├── ContentView.swift      # Dark cockpit UI, signal card & PTT button
│       ├── SettingsView.swift     # Name, channel chips, audio & radio info
│       ├── IntercomEngine.swift   # Multipeer radio, channel authority & state
│       ├── LanTransport.swift     # Cross-platform UDP (:47474) broadcast/unicast
│       ├── AudioIO.swift          # AVAudioEngine capture, 16 kHz framing & playback
│       ├── Info.plist             # Mic, Local Network, Bonjour & background audio
│       └── Assets.xcassets/       # AppIcon + #FFB021 AccentColor
├── android/
│   ├── build.gradle.kts
│   └── app/src/main/
│       ├── AndroidManifest.xml    # Audio, Wi-Fi & multicast permissions
│       └── java/com/intercom/app/
│           ├── MainActivity.kt    # Matching iOS-style UI & runtime permissions
│           └── IntercomEngine.kt  # UDP (:47474) transport, signal & AudioTrack I/O
└── tools/
    └── make-icon.ps1              # Generates the 1024×1024 AppIcon.png
```

<details>
<summary><strong>⚙️ Tuning & Customization</strong></summary>

- **Latency vs. Overhead:** Lower `setPreferredIOBufferDuration(0.02)` or `AudioIO.frameSamples` (`320` = 20 ms) in `ios/Intercom/AudioIO.swift`, and matching `FRAME_SAMPLES` in `android/.../IntercomEngine.kt`.
- **Audio Quality:** Raise `AudioIO.sampleRate` / `SAMPLE_RATE` (`16000` → `24000` / `48000`) in both engines (bandwidth scales linearly).
- **Session Cap:** `MultipeerConnectivity` enforces a hard limit of **8 peers** per `MCSession`; UDP LAN has no 8-peer cap.
- **Bundle ID:** Change `PRODUCT_BUNDLE_IDENTIFIER` in `ios/Intercom.xcodeproj` (or `ios/project.yml`) before signing.

</details>

---

<div align="center">

**License:** Do whatever you want with it.

<sub>Built with SwiftUI, AVFoundation, MultipeerConnectivity, and Kotlin · Local-first voice communication</sub>

</div>
