# Hipee Posture — macOS Menu Bar App

A native macOS menu bar app for the **Hipee** (JZ-) BLE posture sensor. The official Android and iOS apps are abandoned — this replaces them with a lightweight, privacy-first SwiftUI agent that lives quietly in your menu bar.

<p align="center">
  <img src="screenshots/popover.png" width="240" alt="Menu bar popover — Connected, live angles, battery, settings">
  &nbsp;&nbsp;
  <img src="screenshots/alert.png" width="240" alt="Full-screen slouch alert — Sit up straight!">
  &nbsp;&nbsp;
  <img src="screenshots/notification.png" width="280" alt="macOS system notification — Sit up straight">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-blue?logo=apple" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-5.9-orange?logo=swift" alt="Swift 5.9">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT License">
  <img src="https://img.shields.io/badge/dependencies-none-brightgreen" alt="No dependencies">
</p>

---

## What it does

| Feature | |
|---|---|
| Connects to the Hipee BLE sensor | Discovers by `FFF0` service UUID; auto-reconnects on drop |
| Live posture angles at ~1 Hz | Forward/Back and Left/Right in degrees, shown in the popover |
| Battery level | Displayed automatically on connect, refreshed every 60 s |
| One-click calibration | Zeros both axes at your current (upright) position |
| Slouch alert | Configurable threshold (5°–45°) and grace period (2–30 s) |
| Standard notification | macOS system notification — clean, dismissible |
| **Full-screen overlay** | Optional red card that takes over the whole screen — impossible to miss |
| Menu bar icon changes colour | Turns red when you're slouching, returns when you correct |
| No dock icon, no server, no account | Pure BLE — your posture data never leaves your Mac |

---

## Why this exists

The official Hipee app (iOS/Android) was pulled and is no longer maintained. The device itself is fully functional via BLE — it just needs a host app to:

1. Perform the GATT handshake and start the data stream
2. Display live angle data
3. Alert you when you've been slouching too long

This app does all three. See [`PROTOCOL.md`](PROTOCOL.md) if you want to understand or extend the BLE protocol.

---

## Requirements

- **macOS 14 (Sonoma)** or later — uses `MenuBarExtra(.window)` (macOS 13+) and async Swift
- **Xcode command-line tools**: `xcode-select --install`
- **No external dependencies** — pure SwiftPM, zero packages

---

## Build & Run

```bash
# Clone
git clone https://github.com/KashaMalaga/Hipee_Posture_MacOS.git
cd Hipee_Posture_MacOS

# Build and assemble the .app bundle (debug)
./Scripts/bundle.sh debug

# Or a release build
./Scripts/bundle.sh release

# Launch
open build/Hipee.app
```

On first launch macOS will prompt for **Bluetooth** and **Notifications** — grant both.

> **Bluetooth re-prompt after rebuild?** This is normal with ad-hoc signing. Each new binary hash triggers a new permission check. Reset with:
> ```bash
> tccutil reset Bluetooth com.kshmlg.hipee.HipeePosture
> ```
> For a stable signature during development, create a self-signed certificate in Keychain Access and replace `-` in `Scripts/bundle.sh` with its name.

---

## Screenshots

### Menu bar popover

<img src="screenshots/popover.png" width="320" alt="Popover showing Connected status, 100% battery, Forward/Back +12°, Left/Right -127°, alert threshold slider, grace period slider, full-screen alert toggle, Calibrate and Battery buttons">

The popover shows:
- **Connection status** pill (Scanning / Connecting / Connected / Disconnected)
- **Battery level** with icon — updates automatically on connect
- **Live angle readings** — turn red when they exceed the alert threshold
- **Alert threshold** slider — how many degrees forward before an alert fires (default 15°)
- **Grace period** slider — how long you must hold the bad angle before the alert fires (default 5 s)
- **Full-screen alert** toggle — switch between a standard macOS notification and the intrusive overlay
- **Calibrate** button — zeros both axes at your current position; always calibrate while sitting upright
- **Battery** button — manual battery refresh

### Slouch alerts — two modes

**Standard (macOS notification):**

<img src="screenshots/notification.png" width="380" alt="macOS system notification: 'Sit up straight — You've been slouching (+18°). Reset your posture.'">

The default mode sends a standard macOS notification. It respects Do Not Disturb and is logged in Notification Centre.

**Full-screen overlay (optional):**

<img src="screenshots/alert.png" width="320" alt="Red full-screen overlay: figure.walk icon, 'Sit up straight!', angle info, 'Tap anywhere to dismiss'">

Enable the **Full-screen alert** toggle in the popover to get a red card that animates in above every window — including the menu bar popover itself. It auto-dismisses after 6 seconds or on tap, and cancels immediately when your posture improves.

---

## Project layout

```
Package.swift                          # SwiftPM manifest — no external packages
Resources/Info.plist                   # Bundle metadata, LSUIElement, Bluetooth usage string
Scripts/bundle.sh                      # Build → assemble .app bundle → ad-hoc codesign

Sources/HipeePosture/
  HipeePostureApp.swift                # @main entry point, MenuBarExtra(.window)
  BLE/
    HipeeProtocol.swift                # Frame encoder/parser, HipeeCmd enum, checksum
    HipeeMessages.swift                # LiveUpdate (0x35) and BatteryState (0x45) decoders
    HipeeBLEManager.swift              # CBCentralManager state machine + delegate protocol
  Model/
    PostureViewModel.swift             # ObservableObject: slouch logic, UserDefaults, alerts
  Notifications/
    SlouchNotifier.swift               # UNUserNotificationCenter wrapper
    SlouchOverlay.swift                # Full-screen NSWindow overlay (above popUpMenu level)
  UI/
    MenuBarLabel.swift                 # Menu bar SF Symbol — state-aware colour
    PopoverView.swift                  # 280pt SwiftUI popover
```

See [`ARCHITECTURE.md`](ARCHITECTURE.md) for the full data-flow diagram and threading model.

---

## How the BLE protocol works

The device uses a simple framing protocol over a write/notify GATT pair:

| Role | UUID |
|---|---|
| Service | `FFF0` |
| Notify (device → Mac) | `FFF1` |
| Write (Mac → device) | `FFF2` |

The empirically verified handshake sequence (no response gating needed):

```
subscribe FFF1
→ helloReq          [09 01 01 F5]
→ initialDataReq    [09 01 03 F3]   ← required — omitting this stops all data
→ setTime           [09 05 05 <unix-ts-BE> <chk>]
→ enableLiveUpdates [09 04 34 03 E8 01 D3]
```

After that the device streams a `0x35` frame every second with the current angles.

Full protocol documentation, all command bytes, and frame layouts are in [`PROTOCOL.md`](PROTOCOL.md).

---

## Device compatibility

Tested against a **Hipee (JZ-)** posture corrector, firmware **V0.27**.

The device should advertise the `FFF0` service UUID. Some firmware versions also broadcast a device name starting with `JZ-` or `jiaozi-` — the app tries both discovery paths.

If you have a different firmware version and the handshake doesn't work, check `PROTOCOL.md` and open an issue with your raw BLE logs.

---

## Roadmap

- [ ] **Device vibration** — send `setConfig` (0x30) to program the device's onboard vibration threshold so it buzzes on your back, no screen needed (highest-impact feature)
- [ ] **Two angle thresholds** — rest (desk) vs exercise mode, matching official app
- [ ] **Sedentary reminder** — vibrate after prolonged inactivity
- [ ] **Launch at login** — `SMAppService.mainApp` toggle
- [ ] **Posture history** — read stored sessions from device flash storage
- [ ] Replace ad-hoc codesign with a self-signed certificate

---

## Contributing / Forking

This is intentionally simple — no external frameworks, no build system beyond SwiftPM. To get started:

```bash
swift build   # build from source directly (no .app bundle, no Bluetooth entitlement)
./Scripts/bundle.sh debug   # full .app with codesign — required for Bluetooth
```

If you crack the `setConfig` byte layout (device vibration) or test on different firmware, a PR or issue would be very welcome. The [`PROTOCOL.md`](PROTOCOL.md) has a `TODO` section specifically for this.

---

## License

MIT — see [`LICENSE`](LICENSE).
