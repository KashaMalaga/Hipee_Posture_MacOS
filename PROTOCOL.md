# Hipee BLE Protocol

Reverse-engineered from the Android APK and the community repo
[yonirom/hipee_protocol](https://github.com/yonirom/hipee_protocol).

## BLE Identifiers

| Role | UUID |
|---|---|
| Service | `FFF0` (advertised) |
| Notify characteristic | `FFF1` (subscribe for device → host frames) |
| Write characteristic | `FFF2` (host → device commands) |

The device advertises the `FFF0` service UUID. In some firmware versions the
device name begins with `JZ-` or `jiaozi-`. Both discovery paths are tried in
`HipeeBLEManager.swift`.

## Frame Format

```
[MAGIC][LEN][CMD][PARAMS...][CHK]
```

| Byte | Meaning |
|---|---|
| `0x09` | Magic byte — always present |
| LEN | `params.count + 1` (counts CMD byte + all param bytes) |
| CMD | Command / response ID (see table below) |
| PARAMS | Zero or more parameter bytes, big-endian multi-byte fields |
| CHK | `(256 - (sum_of_all_preceding_bytes % 256)) % 256` |

**Checksum verification:** the sum of all bytes in a valid frame (including CHK)
is `≡ 0 (mod 256)`.

### Example — helloReq

```
09 01 01 F5
│  │  │  └── CHK: (256 - (9+1+1) % 256) = (256 - 11) = 245 = 0xF5
│  │  └───── CMD: 0x01 (helloReq)
│  └──────── LEN: 1 (just the CMD byte, no params)
└─────────── MAGIC: 0x09
```

## Command Table

| HipeeCmd | Value | Direction | Notes |
|---|---|---|---|
| `helloReq` | `0x01` | host→device | Session open |
| `helloResp` | `0x02` | device→host | May not arrive on all firmware |
| `initialDataReq` | `0x03` | host→device | **Required** to start data stream (empirically) |
| `initialDataResp` | `0x04` | device→host | |
| `setTime` | `0x05` | host→device | 4-byte Unix timestamp, big-endian |
| `setTimeResp` | `0x06` | device→host | |
| `setConfig` | `0x30` | host→device | |
| `setConfigResp` | `0x31` | device→host | |
| `setStandard` | `0x32` | host→device | Calibrate: zero current pose |
| `setStandardResp` | `0x33` | device→host | Calibration ACK |
| `getLiveUpdate` | `0x34` | host→device | Enable/disable 0x35 stream |
| `liveUpdate` | `0x35` | device→host | Live posture frame at ~1 Hz |
| `getBattery` | `0x44` | host→device | Request battery state |
| `batteryState` | `0x45` | device→host | Battery response |
| `getConfig` | `0x46` | host→device | |
| `getConfigResp` | `0x47` | device→host | |
| `setExtConfig` | `0x50` | host→device | |
| `setExtConfigResp` | `0x51` | device→host | |
| `error` | `0xFF` | device→host | Error frame |

## Connection Handshake (Empirically Verified)

The following sequence reliably starts live data on tested hardware. All writes
go to the FFF2 characteristic.

```
1. Subscribe FFF1 notify
2. → helloReq          (0x09 01 01 F5)
3. → initialDataReq    (0x09 01 03 F3)   ← required; omitting this stops the data stream
4. → setTime           (0x09 05 05 <4-byte unix ts BE> <chk>)
5. → enableLiveUpdates (0x09 04 34 03 E8 01 D3)  [interval=1000ms, enable=1]
```

Steps 2–5 are sent at 300 ms intervals (no response gating). The device may or
may not send `helloResp` (0x02); do not wait for it. State transitions to
`.connected` after step 5.

After `.connected`:
- Battery is fetched once automatically (2 s delay to avoid write collision)
- Battery is polled every 60 s by a background timer
- Live 0x35 frames arrive at ~1 Hz until `enableLiveUpdates(enable: false)` or disconnect

## 0x35 Live Update Frame

```
[09][LEN][35][payload...][CHK]
```

Payload offsets (relative to `frame[3]`, i.e., after the CMD byte):

| Offset | Size | Field | Notes |
|---|---|---|---|
| 0–3 | UInt32 BE | currentTime | Unix timestamp from device |
| 4 | Int8 | backForwardAngle | Degrees. **+positive = forward lean (confirmed)** |
| 5 | Int8 | backLeftRightAngle | Degrees. Sign/direction **⏳ unverified in worn position** |
| 6–7 | UInt16 BE | errorNum | |
| 8–9 | UInt16 BE | longSitReady | |
| 10 | UInt8 | mode | |
| 11 | UInt8 | doNotDisturb | 0 = off, non-zero = on |
| 12–15 | UInt32 BE | challengeProgress | |

Minimum valid frame length: 3 header + 16 payload + 1 CHK = **20 bytes**.

### Angle Encoding — Verified

- Encoding: signed `Int8` (`Int8(bitPattern: byte)`)
- **Forward/Back**: `+` = leaning forward, confirmed with physical device (0° neutral → +19° at ~20° forward lean)
- **Left/Right**: large raw value (~-106° = byte `0x96` = 150) observed when device not worn; sign convention not yet confirmed in correct worn position — **calibrate first**

### Calibration

Sending `setStandard` (0x32) zeros both axes at the current physical position. Always
calibrate while sitting straight with the device clipped correctly.

## 0x45 Battery State Frame

```
[09][LEN][45][percent][chargeState][...][CHK]
```

| Offset | Field | Values |
|---|---|---|
| 3 | percent | 0–100 |
| 4 | chargeState | 0=charging, 1=full, 2=discharging |

Minimum valid frame length: 6 bytes.

## Write Type

The app auto-detects the correct write type from characteristic properties:

```swift
let type: CBCharacteristicWriteType = char.properties.contains(.write)
    ? .withResponse : .withoutResponse
```

## setConfig (0x30) — Device Reminder Settings

Observed from the official iOS app's "Personalized reminder settings" screen
(screenshots captured 2026-05-30). The exact byte layout is **not yet
reverse-engineered** but the parameters sent are known:

| Setting | Official app values | Notes |
|---|---|---|
| Vibration method | short shock / long shock / double short | Controls how device vibrates on slouch |
| Delay reminder | no delay / 2s / 3s / 5s / 10s / 20s | Grace period before vibration fires |
| Reminder angle at rest | 5° / 10° / 15° / **20°** / 25° / 30° | Slouch threshold for sitting/desk use |
| Angle during exercise | 5° / 10° / 15° / 20° / 25° / 30° | Looser threshold for walking/movement |
| Double-tap button | on/off | Toggle vibration reminder with 2× power button |
| Auto re-enable vibration | 30min (after manual silence) | Re-enables after silencing with double-tap |
| Intelligent filtering | on/off | Ignores tying shoes, standing, brief bends |
| Sedentary reminder | on/off | Vibrates after prolonged inactivity (WHO: max 60 min sitting) |

> **Key insight**: the device vibrates **itself** — independent of the phone/Mac.
> Sending the right `setConfig` frame tells the device what angle + delay to use,
> and it autonomously vibrates the wearer when slouching. This is the most useful
> alert mode for a Mac menu bar app since the user doesn't need to watch the screen.

The `setConfig` (0x30) and/or `setExtConfig` (0x50) commands likely encode these
parameters. The params layout is **TODO — needs APK decompilation or traffic
capture** to determine exact byte offsets and value encodings.

## 0x35 `mode` Byte — Rest vs Exercise

The official app has two angle thresholds: "at rest" and "during exercise".
The `mode` field at payload offset 10 of the 0x35 frame likely reflects which
mode the device is currently in:

| mode value | Meaning (hypothesis) |
|---|---|
| 0 | At rest / sitting |
| 1 | Exercise / walking |

**Not yet verified** — needs empirical testing (start walking while monitoring
the mode byte in DEBUG log output).

## Device Storage

The "Device Management" screen shows "Remaining storage space: 99%". The device
has onboard flash and likely logs posture sessions locally. The command to
retrieve stored sessions is unknown — not currently used by our app.

## Debugging Raw Frames

In a DEBUG build, raw 0x35 bytes are printed to stdout:

```
[Hipee] 0x35 raw=[09 1A 35 ...] fb=5 lr=-2
```

These appear in Xcode's console or when running via `swift run`. They do **not**
appear in macOS Console.app (which only captures `os_log`/`NSLog` output).
To see them in Console.app, switch the print calls to `os_log`.
