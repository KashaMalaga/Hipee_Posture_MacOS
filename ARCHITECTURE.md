# Architecture

## Overview

Pure SwiftPM executable target. No external packages. Bundled into a `.app`
via a shell script. Ad-hoc codesigned for local use.

```
SwiftPM executableTarget "HipeePosture"
  └── @main HipeePostureApp (SwiftUI App)
        └── MenuBarExtra(.window)
              ├── label: MenuBarLabel   ← SF Symbol in menu bar
              └── content: PopoverView ← 280pt popover window
                    └── @ObservedObject PostureViewModel
                          ├── HipeeBLEManager  (CoreBluetooth)
                          └── SlouchNotifier   (UserNotifications)
```

## Data Flow

```
Device (BLE)
  │  FFF1 notify characteristic
  ▼
HipeeBLEManager.peripheral(_:didUpdateValueFor:)
  │  appends to rxBuffer, calls HipeeFrame.parse(buffer:)
  │  dispatches complete frames to handleFrame(_:)
  │
  ├── 0x35 → LiveUpdate.init(frame:) → delegate.didReceiveLiveUpdate
  │           └── PostureViewModel (main thread)
  │                 ├── publishes forwardBack, leftRight
  │                 └── evaluateSlouch() → SlouchNotifier / isSlouching flag
  │
  ├── 0x45 → BatteryState.init(frame:) → delegate.didUpdateBattery
  │           └── PostureViewModel → publishes batteryPercent, isCharging
  │
  └── 0x33 → calibration ACK (logged only)

PostureViewModel (@Published properties)
  └── SwiftUI re-renders PopoverView + MenuBarLabel automatically
```

## Key Files

### `HipeeProtocol.swift`
- `HipeeCmd` enum — all command/response byte values
- `HipeeFrame` static namespace — `make(_:params:)` builds frames with checksum,
  `parse(buffer:)` splits a rolling `Data` buffer into complete validated frames
- Command helpers: `helloReq()`, `initialDataReq()`, `setTime()`,
  `enableLiveUpdates(intervalMs:enable:)`, `setStandard()`, `getBattery()`
- `verifySanityChecks()` — DEBUG assertions (`helloReq` → `[09 01 01 F5]`, etc.)

### `HipeeMessages.swift`
- `LiveUpdate` — decodes 0x35 frame; stores `rawBytes` for empirical logging
- `BatteryState` — decodes 0x45 frame; `percent`, `chargeState` enum

### `HipeeBLEManager.swift`
- `BLEConnectionState` enum with `displayText` for UI pill
- `HipeeBLEDelegate` protocol (3 callbacks: state, liveUpdate, battery)
- State machine: `.scanning → .connecting → .discoveringServices → .subscribing
  → .handshaking → .connected` (or `.disconnected` on failure)
- `CBCentralManager` initialised with `queue: nil` → all callbacks on main thread
- Handshake fires unconditionally (no response gating) after FFF1 notify is enabled
- 15 s connection timeout → disconnect → 2 s delay → rescan

### `PostureViewModel.swift`
- `ObservableObject` with `@Published` properties consumed by SwiftUI views
- Slouch logic: `evaluateSlouch()` — `Timer` for grace period, 60 s notification cooldown
- Settings (`slouchThreshold`, `slouchGraceSeconds`) persisted to `UserDefaults`
- Battery polled every 60 s via a background `Timer`
- Fetches battery automatically 2 s after state transitions to `.connected`

### `SlouchNotifier.swift`
- Thin wrapper around `UNUserNotificationCenter`
- `requestAuthorization()` called once on app init
- `notify(forwardBack:)` delivers a one-shot notification; caller manages cooldown

### `MenuBarLabel.swift`
- `figure.stand` (gray=scanning, primary=connected) / `figure.walk` (red=slouching)
- `exclamationmark.triangle` (orange) when Bluetooth is off or unauthorized

### `PopoverView.swift`
- Header: "Hipee" title + status pill + battery icon + percent
- Main: optional red slouch banner; angle rows (red past threshold);
  threshold slider (5–45°); grace slider (2–30 s); action buttons
- Footer: Quit button

## Threading Model

`CBCentralManager` is initialised with `queue: nil`, so CoreBluetooth calls all
delegate methods on the main queue. `PostureViewModel` delegate methods wrap
updates in `DispatchQueue.main.async` defensively, which is a no-op since we're
already on main.

## Build System

`Scripts/bundle.sh [debug|release]`:
1. `swift build -c $CONFIG`
2. `mkdir -p build/Hipee.app/Contents/MacOS`
3. Copies binary + `Resources/Info.plist`
4. `codesign --force --deep --sign -` (ad-hoc)

No Xcode project. No external tools. No XcodeGen. No Homebrew.
