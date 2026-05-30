import CoreBluetooth
import Foundation

private let serviceUUID = CBUUID(string: "FFF0")
private let notifyUUID  = CBUUID(string: "FFF1")
private let writeUUID   = CBUUID(string: "FFF2")
private let deviceNamePrefixes = ["JZ-", "jiaozi-"]

enum BLEConnectionState {
    case bluetoothOff, unauthorized, scanning, connecting
    case discoveringServices, subscribing, handshaking, connected, disconnected

    var displayText: String {
        switch self {
        case .bluetoothOff:        return "Bluetooth Off"
        case .unauthorized:        return "Unauthorized"
        case .scanning:            return "Scanning…"
        case .connecting:          return "Connecting…"
        case .discoveringServices: return "Discovering…"
        case .subscribing:         return "Subscribing…"
        case .handshaking:         return "Handshaking…"
        case .connected:           return "Connected"
        case .disconnected:        return "Disconnected"
        }
    }
}

protocol HipeeBLEDelegate: AnyObject {
    func bleManager(_ manager: HipeeBLEManager, didUpdateState state: BLEConnectionState)
    func bleManager(_ manager: HipeeBLEManager, didReceiveLiveUpdate update: LiveUpdate)
    func bleManager(_ manager: HipeeBLEManager, didUpdateBattery battery: BatteryState)
}

final class HipeeBLEManager: NSObject {
    weak var delegate: HipeeBLEDelegate?

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var notifyChar: CBCharacteristic?
    private var writeChar: CBCharacteristic?
    private var rxBuffer = Data()
    private var connectionTimer: Timer?
    private var reconnectTimer: Timer?

    private(set) var state: BLEConnectionState = .scanning {
        didSet { delegate?.bleManager(self, didUpdateState: state) }
    }

    override init() {
        super.init()
        // queue: nil → main queue; all callbacks arrive on main thread.
        central = CBCentralManager(delegate: self, queue: nil)
    }

    func startScan() {
        guard central.state == .poweredOn else { return }
        peripheral = nil
        notifyChar = nil
        writeChar  = nil
        rxBuffer   = Data()
        state = .scanning
        central.scanForPeripherals(withServices: [serviceUUID], options: nil)
    }

    func send(_ data: Data) {
        guard let p = peripheral, let char = writeChar, p.state == .connected else { return }
        let type: CBCharacteristicWriteType = char.properties.contains(.write)
            ? .withResponse : .withoutResponse
        p.writeValue(data, for: char, type: type)
    }

    // MARK: - Private helpers

    private func startConnectionTimeout() {
        connectionTimer?.invalidate()
        connectionTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: false) { [weak self] _ in
            guard let self else { return }
            if let p = self.peripheral { self.central.cancelPeripheralConnection(p) }
            self.scheduleReconnect()
        }
    }

    private func scheduleReconnect() {
        state = .disconnected
        reconnectTimer?.invalidate()
        reconnectTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: false) { [weak self] _ in
            self?.startScan()
        }
    }

    private func runHandshake() {
        // helloReq → initialDataReq → setTime → enableLiveUpdates; no response gating.
        // initialDataReq (0x03) appears necessary to start the device's data stream.
        send(HipeeFrame.helloReq())
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.send(HipeeFrame.initialDataReq())
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.send(HipeeFrame.setTime())
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            guard let self else { return }
            self.send(HipeeFrame.enableLiveUpdates(intervalMs: 1000, enable: true))
            self.connectionTimer?.invalidate()
            self.state = .connected
        }
    }

    private func handleFrame(_ frame: Data) {
        let d = Array(frame)
        guard d.count >= 3 else { return }
        let cmdByte = d[2]

        switch cmdByte {
        case HipeeCmd.helloResp.rawValue:
            let accepted = d.count > 3 ? d[3] : 0
            print("[Hipee] HelloResponse accepted=\(accepted)")

        case HipeeCmd.liveUpdate.rawValue:
            if let update = LiveUpdate(frame: frame) {
                // M3: log raw bytes to calibrate angle encoding on device.
                #if DEBUG
                let raw = update.rawBytes.prefix(12).map { String(format: "%02X", $0) }.joined(separator: " ")
                print("[Hipee] 0x35 raw=[\(raw)] fb=\(update.forwardBack) lr=\(update.leftRight)")
                #endif
                delegate?.bleManager(self, didReceiveLiveUpdate: update)
            }

        case HipeeCmd.batteryState.rawValue:
            if let battery = BatteryState(frame: frame) {
                delegate?.bleManager(self, didUpdateBattery: battery)
            }

        case HipeeCmd.setStandardResp.rawValue:
            print("[Hipee] Calibration acknowledged")

        case HipeeCmd.error.rawValue:
            print("[Hipee] Error response: \(d.count > 3 ? String(format: "0x%02X", d[3]) : "?")")

        default:
            print("[Hipee] Unhandled 0x\(String(cmdByte, radix: 16, uppercase: true))")
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension HipeeBLEManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            startScan()
        case .poweredOff:
            state = .bluetoothOff
        case .unauthorized:
            state = .unauthorized
        default:
            break
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let name = peripheral.name ?? ""
        let advertisedUUIDs = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let matchesService = advertisedUUIDs.contains(serviceUUID)
        let matchesName    = deviceNamePrefixes.contains(where: { name.hasPrefix($0) })
        guard matchesService || matchesName else { return }

        print("[Hipee] Found '\(name)' RSSI=\(RSSI)")
        central.stopScan()
        self.peripheral = peripheral
        peripheral.delegate = self
        state = .connecting
        central.connect(peripheral, options: nil)
        startConnectionTimeout()
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        state = .discoveringServices
        peripheral.discoverServices([serviceUUID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        print("[Hipee] Failed to connect: \(error?.localizedDescription ?? "unknown")")
        scheduleReconnect()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        print("[Hipee] Disconnected: \(error?.localizedDescription ?? "clean")")
        connectionTimer?.invalidate()
        notifyChar = nil
        writeChar  = nil
        rxBuffer   = Data()
        scheduleReconnect()
    }
}

// MARK: - CBPeripheralDelegate

extension HipeeBLEManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for service in services where service.uuid == serviceUUID {
            state = .subscribing
            peripheral.discoverCharacteristics([notifyUUID, writeUUID], for: service)
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        for char in service.characteristics ?? [] {
            if char.uuid == notifyUUID { notifyChar = char }
            if char.uuid == writeUUID  { writeChar  = char }
        }
        guard let notifyChar else {
            print("[Hipee] Notify characteristic not found")
            return
        }
        state = .handshaking
        peripheral.setNotifyValue(true, for: notifyChar)
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error {
            print("[Hipee] Notify enable error: \(error)")
            return
        }
        guard characteristic.isNotifying else { return }
        runHandshake()
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard characteristic.uuid == notifyUUID, let value = characteristic.value else { return }
        rxBuffer.append(value)
        for frame in HipeeFrame.parse(buffer: &rxBuffer) {
            handleFrame(frame)
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        if let error { print("[Hipee] Write error: \(error.localizedDescription)") }
    }
}
