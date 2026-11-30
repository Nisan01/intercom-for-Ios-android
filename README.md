# Intercom (iOS)

A tiny walkie‑talkie / intercom app for iPhone. No accounts, no server, no internet:
devices find each other over **Personal Hotspot**, the **same Wi‑Fi**, or **directly
device‑to‑device** and talk on a shared channel.

Pure Swift + SwiftUI + AVFoundation + MultipeerConnectivity — no third‑party
dependencies, so the packaged IPA lands around **1–2 MB**.

---

## Features

| Feature | Notes |
| --- | --- |
| Push‑to‑talk | Big hold‑to‑talk button, haptic + roger beep |
| Open mic | Hands‑free, echo‑cancelled via `.voiceChat` audio session |
| Channels | Random preset on first launch; the oldest device sets the room channel and others auto-join. Pick one manually to pin it |
| Peer discovery | Automatic, no setup, up to 8 devices |
| Peer list | Live presence + who is talking |
| Volume / mute / listen | Independent mic mute and speaker mute |
| Background audio mode | Keeps the session alive when backgrounded |
| Auto reconnect | Handles route changes (headsets), radio restart |

## Requirements

- iPhone on iOS 16 or newer
- Xcode 15+ **on macOS** to compile (Apple only ships the iOS toolchain for macOS)

---

## Building the unsigned IPA

> An `.ipa` is just a zip with a `Payload/Intercom.app` folder. It still has to be
> **signed** before iOS will install it — that part is yours, as requested.

### Option A — GitHub Actions (no Mac needed)

1. Create a GitHub repo and push this folder.
2. Go to **Actions → Build unsigned IPA → Run workflow**.
3. Download the `Intercom-unsigned-ipa` artifact when it finishes.

The workflow runs on a free macOS runner and uses `build_ipa.sh` (unsigned build,
no certificates or Apple account required).

### Option B — a Mac

```bash
cd Intercom_proj
chmod +x build_ipa.sh
./build_ipa.sh
```

Output: `build/Intercom-unsigned.ipa`.

The script runs:

```bash
xcodebuild -project Intercom.xcodeproj -scheme Intercom -configuration Release \
  -sdk iphoneos -destination "generic/platform=iOS" \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  build
```

then zips `Payload/`.

### Option C — Xcode GUI

Open `Intercom.xcodeproj`, set your Team + bundle identifier, then
**Product → Archive → Distribute App → Development/Ad Hoc**.

---

## Signing & installing

Use whatever signer you already use (Sideloadly, AltStore, eSign, TrollStore, your own
certificate, or Xcode). Point it at `build/Intercom-unsigned.ipa` and your provisioning
profile. With a free Apple ID the app must be re‑signed every 7 days.

If you sign manually, the app needs at minimum:

- `application-identifier` entitlement
- `get-task-allow` (for development installs)
- a matching `embedded.mobileprovision`
- `NSMicrophoneUsageDescription` + `NSLocalNetworkUsageDescription` (already in `Info.plist`)

---

## Using it

1. On the host iPhone: **Settings → Personal Hotspot → Allow Others to Join**.
2. Join that hotspot from the other iPhones (or put everyone on the same Wi‑Fi; or just
   have them nearby with Wi‑Fi + Bluetooth on — MultipeerConnectivity will use AWDL).
3. Open the app on each device, allow **Microphone** and **Local Network**.
4. Channels sort themselves out: the device that has been running longest owns the
   channel and everyone else auto-joins it (Alpha, Bravo, Charlie…). Tap a preset chip,
   the dice, or a peer to pin a specific channel instead.
5. Hold the big button to talk (PTT), or switch to **OPEN** for hands‑free.

### Troubleshooting

- **No peers found** → allow the *Local Network* permission (Settings → Privacy →
  Local Network). Devices must be within range.
- **Can't hear anyone** → same channel? Volume up? Not in `MUTE`?
- **Echo / feedback** → keep the phones a couple of metres apart; the `.voiceChat`
  audio mode does echo cancellation but is not magic.
- **Hotspot clients don't see each other** → some carriers isolate hotspot clients.
  Use AWDL (same room, no network) or a normal Wi‑Fi router instead.

---

## How it works

- **Discovery / transport:** `MCNearbyServiceAdvertiser` + `MCNearbyServiceBrowser`
  with service type `intercom-audio`, one `MCSession` per device, encrypted.
- **Audio in:** `AVAudioEngine` input tap → `AVAudioConverter` → **16 kHz mono Int16**,
  20 ms frames (640 bytes).
- **Audio out:** frames go over `MCSession` in `.unreliable` mode (UDP‑like, low
  latency, lossy is fine for voice).
- **Playback:** `AVAudioPlayerNode` with 16 kHz float buffers, converted by the mixer.
- **Packet format**

  ```
  audio:   0xA1 0x01 <channelHash:UInt16 LE> <seq:UInt16 LE> <PCM Int16 LE ...>
  control: 0xA1 0x02 <JSON>
  ```

  Control messages carry `ptt`, `mute`, `mode`, `channel` updates.
- **Half duplex by default:** the mic only streams while transmitting (PTT) or while
  open mic is unmuted, so the channel stays clean.
- **Channel authority:** each device advertises its channel plus the wall-clock time its
  radio started (`s` in the discovery info). The oldest device owns the channel; newer
  devices adopt it automatically. Choosing a channel by hand pins it and opts out.

## Project layout

```
Intercom.xcodeproj/          Xcode project (shared scheme included)
Intercom/
  IntercomApp.swift          App entry point
  ContentView.swift          Main intercom UI
  SettingsView.swift         Name / channel / audio settings
  IntercomEngine.swift       Multipeer radio, peers, protocol, state
  AudioIO.swift              Mic capture, PCM framing, playback, beeps
  Info.plist                 Permissions + Bonjour + background audio
  Assets.xcassets/           App icon + accent colour
build_ipa.sh                 One-command unsigned IPA build (macOS)
project.yml                  Optional XcodeGen spec
tools/make-icon.ps1          Regenerates the 1024×1024 app icon
.github/workflows/build-ipa.yml
```

## Tuning

- **Latency:** lower `AVAudioIOBufferDuration` (currently 20 ms) or shrink the frame
  size in `AudioIO.frameSamples` (320 = 20 ms). Smaller = snappier, more overhead.
- **Quality:** bump `AudioIO.sampleRate` to 24000/48000 (bandwidth grows linearly).
- **Peers:** MultipeerConnectivity caps a session at 8 devices.
- **Bundle id:** change `PRODUCT_BUNDLE_IDENTIFIER` in the project settings before
  signing.

## License

Do whatever you want with it.

## Android app (cross-platform testing)

`android/` holds a small Kotlin app that talks to the iOS app. Multipeer is Apple-only,
so both apps also speak a shared **UDP broadcast** protocol (port 47474) on the local
network. Put the phones on the same Wi-Fi or hotspot (either phone can host it).

Build the APK without Android Studio: push, then **Actions → Build Android APK**, download
`Intercom-android-apk`, and install it (enable "install unknown apps"). Or open `android/`
in Android Studio and run it.

Wire format: `0xA1, type, nameLen, name, body` — type `0x03` audio (`hash LE16, seq LE16,
PCM16 16 kHz mono, 20 ms frames`), type `0x04` control (JSON; `channel` hello every second).
