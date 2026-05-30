import Foundation

// Live posture data received via 0x35 notifications.
// Payload offsets are relative to the CMD byte (frame[2]).
// Frame layout: [0x09][LEN][0x35][payload...][CHK]
// Payload field offsets (index into frame starting at frame[3]):
//   0-3: currentTime (UInt32 BE)
//   4:   backForwardAngle (Int8, degrees — sign & offset verified empirically in M3)
//   5:   backLeftRightAngle (Int8, degrees)
//   6-7: errorNum (UInt16 BE)
//   8-9: longSitReady (UInt16 BE)
//   10:  mode (UInt8)
//   11:  doNotDisturb (UInt8)
//   12-15: challengeProgress (UInt32 BE)
struct LiveUpdate {
    let rawBytes: [UInt8]     // kept for empirical logging in M3
    let time: UInt32
    let forwardBack: Int      // degrees, + = forward (verify sign/offset with device!)
    let leftRight: Int        // degrees, + = right (verify sign/offset with device!)
    let errorNum: Int
    let mode: Int
    let doNotDisturb: Bool

    init?(frame: Data) {
        let d = Array(frame)
        // minimum: 3 header + 16 payload + 1 chk = 20
        guard d.count >= 20, d[2] == HipeeCmd.liveUpdate.rawValue else { return nil }
        let p = Array(d[3...])
        func u16(_ i: Int) -> Int { Int(p[i]) << 8 | Int(p[i + 1]) }
        func u32(_ i: Int) -> UInt32 {
            (UInt32(p[i]) << 24) | (UInt32(p[i+1]) << 16) | (UInt32(p[i+2]) << 8) | UInt32(p[i+3])
        }
        self.rawBytes    = p
        self.time        = u32(0)
        self.forwardBack = Int(Int8(bitPattern: p[4]))
        self.leftRight   = Int(Int8(bitPattern: p[5]))
        self.errorNum    = u16(6)
        self.mode        = Int(p[10])
        self.doNotDisturb = p[11] != 0
    }
}

// Battery status received via 0x45 response.
struct BatteryState {
    let percent: Int
    let chargeState: ChargeState

    enum ChargeState: Int {
        case charging = 0, full = 1, discharging = 2
    }

    init?(frame: Data) {
        let d = Array(frame)
        guard d.count >= 6, d[2] == HipeeCmd.batteryState.rawValue else { return nil }
        self.percent = Int(d[3])
        self.chargeState = ChargeState(rawValue: Int(d[4])) ?? .discharging
    }
}
