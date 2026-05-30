import Foundation

// Command IDs for both outgoing requests and incoming responses.
enum HipeeCmd: UInt8 {
    case helloReq           = 0x01
    case helloResp          = 0x02
    case initialDataReq     = 0x03
    case initialDataResp    = 0x04
    case setTime            = 0x05
    case setTimeResp        = 0x06
    case setConfig          = 0x30
    case setConfigResp      = 0x31
    case setStandard        = 0x32   // calibration
    case setStandardResp    = 0x33
    case getLiveUpdate      = 0x34
    case liveUpdate         = 0x35
    case getBattery         = 0x44
    case batteryState       = 0x45
    case getConfig          = 0x46
    case getConfigResp      = 0x47
    case setExtConfig       = 0x50
    case setExtConfigResp   = 0x51
    case error              = 0xFF
}

// Frame format: [0x09][LEN][CMD][PARAMS...][CHK]
// LEN  = count of (CMD + PARAMS) bytes = params.count + 1
// CHK  = (256 - (sum of all preceding bytes % 256)) % 256
// All multi-byte param fields are big-endian.
enum HipeeFrame {
    static let magic: UInt8 = 0x09

    static func make(_ cmd: HipeeCmd, params: [UInt8] = []) -> Data {
        var bytes: [UInt8] = [magic, UInt8(params.count + 1), cmd.rawValue]
        bytes.append(contentsOf: params)
        let sum = bytes.reduce(0) { $0 + Int($1) }
        let chk = UInt8((256 - (sum % 256)) % 256)
        bytes.append(chk)
        return Data(bytes)
    }

    // Splits a rolling receive buffer into complete, checksum-valid frames.
    // Mutates buffer in place, leaving any incomplete trailing bytes.
    static func parse(buffer: inout Data) -> [Data] {
        var out: [Data] = []
        while buffer.count >= 4 {
            guard buffer[buffer.startIndex] == magic else {
                buffer.removeFirst()   // resync
                continue
            }
            let len = Int(buffer[buffer.startIndex + 1])  // cmd + params byte count
            let total = 2 + len + 1                        // magic + lenByte + payload + chk
            guard buffer.count >= total else { break }     // wait for more data
            let frame = Data(buffer.prefix(total))
            if frame.reduce(0, { $0 + Int($1) }) % 256 == 0 {
                out.append(frame)
            }
            buffer.removeFirst(total)
        }
        return out
    }

    // MARK: - Outgoing command helpers

    static func helloReq() -> Data { make(.helloReq) }
    static func setStandard() -> Data { make(.setStandard) }
    static func getBattery() -> Data { make(.getBattery) }
    static func initialDataReq() -> Data { make(.initialDataReq) }
    static func getConfig() -> Data { make(.getConfig) }

    static func setTime(_ date: Date = Date()) -> Data {
        let t = UInt32(date.timeIntervalSince1970).bigEndian
        return make(.setTime, params: withUnsafeBytes(of: t) { Array($0) })
    }

    static func enableLiveUpdates(intervalMs: UInt16 = 1000, enable: Bool = true) -> Data {
        let ms = intervalMs.bigEndian
        var p = withUnsafeBytes(of: ms) { Array($0) }
        p.append(enable ? 1 : 0)
        return make(.getLiveUpdate, params: p)
    }

    // MARK: - Debug sanity checks

    static func verifySanityChecks() {
        // make(.helloReq) → [09 01 01 F5]
        let hello = make(.helloReq)
        assert(hello == Data([0x09, 0x01, 0x01, 0xF5]), "hello frame wrong: \(hello as NSData)")

        // make(.setStandard) → [09 01 32 C4]
        let cal = make(.setStandard)
        assert(cal == Data([0x09, 0x01, 0x32, 0xC4]), "setStandard frame wrong: \(cal as NSData)")

        // any frame: sum of all bytes ≡ 0 (mod 256)
        let live = enableLiveUpdates(intervalMs: 1000, enable: true)
        assert(live.reduce(0) { $0 + Int($1) } % 256 == 0, "live update checksum invalid")
    }
}
