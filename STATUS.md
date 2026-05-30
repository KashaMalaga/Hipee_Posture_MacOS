# Verification Status

Last updated: 2026-05-30. All tests done against the physical Hipee device.

## Milestone Checklist

### M1 — App skeleton ✅
- [x] SF Symbol `figure.stand` appears in menu bar
- [x] Clicking opens 280pt popover
- [x] No dock icon (`LSUIElement = true`)
- [x] Quit button works

### M2 — BLE scan & connect ✅
- [x] Discovers device by `FFF0` service UUID
- [x] Fallback discovery by name prefix `JZ-`/`jiaozi-`
- [x] Full GATT handshake completes (connect → discover services → discover chars → subscribe notify)
- [x] Handshake command sequence works: `helloReq → initialDataReq → setTime → enableLiveUpdates`
- [x] Status pill in popover updates through all states (Scanning → Connecting → Discovering → Handshaking → Connected)
- [x] Auto-reconnect on disconnect (2 s delay, then rescan)
- [x] 15 s connection timeout with reconnect fallback

### M3 — Live posture data ✅ / ⏳
- [x] 0x35 frames decoded correctly (checksum validated)
- [x] `forwardBack` updates at ~1 Hz in popover
- [x] `leftRight` updates at ~1 Hz in popover
- [x] Angle values turn red when they exceed threshold
- [x] Forward/Back sign confirmed: **+positive = forward lean** (tested physically)
- [ ] ⏳ Left/Right sign/direction — needs verification in correctly worn position

  **What to do:** Clip device to collar. Sit straight. Press Calibrate. Then slowly
  tilt head/shoulders left — confirm sign direction of `leftRight` reading.
  Raw byte at payload offset 5 (`Int8(bitPattern:)`): large raw value ~0x96 (-106)
  observed when device not on body; after calibration in worn position it should
  read near 0°.

### M4 — Battery ✅ / ⏳
- [x] Battery % appears automatically on connect (2 s after connected, before user interaction)
- [x] Battery icon changes by level (25/50/75/100)
- [x] Charging bolt icon shown when `chargeState == .charging`
- [x] Manual "Battery" button refreshes on demand
- [x] Battery polled every 60 s by background timer
- [ ] ⏳ Verify charging state icon with device on charger

### M5 — Calibrate ✅ / ⏳
- [x] "Calibrate" button visible only when connected
- [x] Sends `setStandard` (0x32) frame to device
- [x] Console logs `[Hipee] Calibration acknowledged` on `setStandardResp` (0x33)
- [ ] ⏳ Physical verification: sit straight → press Calibrate → confirm angles zero out → lean forward → confirm angle grows

### M6 — Slouch alert ⏳
- [x] Slouch detection logic implemented (grace period timer + 60 s cooldown)
- [x] Red `figure.walk` icon in menu bar when slouching
- [x] Red banner in popover when slouching
- [x] `UNUserNotificationCenter` notification fires once per slouch event
- [x] Threshold slider (5°–45°) persisted to UserDefaults
- [x] Grace period slider (2–30 s) persisted to UserDefaults
- [ ] ⏳ Physical test: set threshold to ~8°, lean forward past it, hold for grace period → verify red icon + notification fires
- [ ] ⏳ Verify 60 s cooldown prevents notification spam
- [ ] ⏳ Verify icon and banner clear when posture corrected

### M7 — Polish (not started)
- [ ] Launch at login toggle (`SMAppService.mainApp`, macOS 13+)
- [ ] Switch `print()` debug logs to `os_log` so they appear in Console.app
- [ ] Self-signed certificate to avoid Bluetooth re-prompt on each rebuild
- [ ] App icon (custom instead of SF Symbol in menu bar)

## Known Behaviours & Quirks

### helloResp not received
The device does not send a `helloResp` (0x02) frame in response to `helloReq` on
tested firmware. The handshake does not gate on receiving it — all init commands
fire in sequence unconditionally.

### initialDataReq is required
Omitting `initialDataReq` (0x03) from the handshake causes the device to not send
any 0x35 or 0x45 frames. This was discovered empirically: removing it produced a
"Connected" UI state with all angles stuck at 0 and no battery data. Adding it
back immediately restored data flow. The protocol reference does not explain why
this command is necessary.

### Rapid PowerLogger connect/disconnect during connection setup
The macOS `bluetoothd` PowerLogger logs show rapid connect/disconnect cycling
(~180 ms intervals) while CoreBluetooth is establishing the GATT connection. This
is normal BLE radio-layer behaviour and is not caused by the app. Actual GATT
connection completes after several seconds.

### Ad-hoc codesign re-prompts Bluetooth
Each rebuild changes the binary hash. macOS may show a new Bluetooth permission
dialog after relaunching. This is normal for ad-hoc signed apps. Workaround:
create a self-signed certificate in Keychain Access and use it in the bundle script.

### Debug print() not visible in Console.app
Swift's `print()` goes to stdout, not the system log. macOS Console.app only shows
`os_log`/`NSLog` output. To debug 0x35 raw bytes in Console.app, change the debug
print in `HipeeBLEManager.swift` to use `os_log`.

---

## Feature Backlog (from official iOS app, 2026-05-30)

Screenshots of the official "Posture Corrector" iOS app (firmware V0.27) reveal
the following capabilities not yet in our macOS app.

### 🔴 High priority — device vibration

**The device vibrates itself.** The official app sends `setConfig` to tell the
device its own angle threshold + delay. The device then autonomously vibrates the
wearer when slouching — no phone/Mac alert required. For a menu bar app this is
far more useful than any on-screen alert.

- **What to implement**: send `setConfig` (0x30) during/after handshake to program
  the device's onboard vibration threshold, delay, and vibration method.
- **Blocker**: exact `setConfig` param byte layout is unknown. Needs APK
  decompilation (`android-reverse-engineering:decompile` skill) or BLE traffic
  capture from the official iOS app to map params → bytes.
- **Settings to expose in popover**: vibration on/off, vibration method (short/long/double), angle threshold pushed to device

### 🟡 Medium priority

| Feature | Notes |
|---|---|
| **Two angle thresholds** | "at rest" (desk, 20°) vs "during exercise" (10°) — the 0x35 `mode` byte likely signals which is active |
| **Sedentary reminder** | Device vibrates after prolonged inactivity — good for Mac desk workers; needs `setConfig` param |
| **Intelligent filtering** | Official app auto-ignores tying shoes, brief bends — implemented in device firmware when enabled via config |
| **Double-tap silence** | Wearing the device and double-tapping its button silences the reminder — needs `setConfig` param to enable |

### 🟢 Lower priority / polish

| Feature | Notes |
|---|---|
| **Today's challenge** | Official app has "maintain correct posture for 60 min" gamification with a timer. Pure app-side, no BLE needed. |
| **Analysis tab** | Posture history charts — requires reading stored sessions from device storage (unknown command) |
| **Device storage readout** | "Remaining storage space: 99%" — shown in official Device Management screen |
| **Firmware version display** | V0.27 shown in Device Management — fetched via `getConfig` (0x46) response probably |
| **Practice tab** | Guided exercises in official app — pure UI, no new BLE needed |
| **Launch at login** | `SMAppService.mainApp` — macOS 13+, one toggle |

---

## Next Actions for Incoming Agent

### Immediate (hardware verification)

1. **Calibration (M5):** Have user clip device to collar, sit straight, press
   Calibrate. Confirm `Forward/Back` and `Left/Right` read near 0° after.

2. **Left/Right direction (M3):** After calibration, tilt left/right slowly and
   confirm which direction gives a positive value. Update the comment in
   `HipeeMessages.swift:18` with the confirmed sign convention.

3. **Slouch alert (M6):** Set threshold to ~8°. Lean forward past it. Hold for
   grace period. Confirm: red `figure.walk` icon, macOS notification (or
   full-screen overlay if enabled), red banner. Wait 60 s — confirm no second
   notification fires.

### Next sprint — device vibration (most impactful)

4. **Reverse-engineer `setConfig` params:** Use the
   `android-reverse-engineering:decompile` skill to decompile the official APK
   and find the byte encoding of the `setConfig` (0x30) command, specifically:
   vibration method, reminder angle, delay, intelligent filtering, sedentary.
   OR capture BLE traffic from the official iOS app using a BLE sniffer.

5. **Implement `setConfig` in `HipeeProtocol.swift`:** Once the param layout is
   known, add `static func setConfig(restAngle:delay:vibration:filtering:) -> Data`.

6. **Push device config on connect:** After handshake, send `setConfig` with the
   user's current threshold and grace period so the device vibrates autonomously
   — the most reliable alert since it's on the body.

7. **Launch at login (M7):** Add `SMAppService.mainApp.register()` toggle to the
   popover footer.
