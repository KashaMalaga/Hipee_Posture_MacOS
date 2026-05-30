import Foundation
import Combine

final class PostureViewModel: ObservableObject {
    // Connection
    @Published var connectionState: BLEConnectionState = .scanning

    // Posture (updated ~1 Hz when connected)
    @Published var forwardBack: Int = 0
    @Published var leftRight: Int = 0

    // Battery
    @Published var batteryPercent: Int? = nil
    @Published var isCharging: Bool = false

    // Slouch alert
    @Published var isSlouching: Bool = false

    @Published var slouchThreshold: Int = 15 {
        didSet { UserDefaults.standard.set(slouchThreshold, forKey: "slouchThreshold") }
    }
    @Published var slouchGraceSeconds: Double = 5 {
        didSet { UserDefaults.standard.set(slouchGraceSeconds, forKey: "slouchGraceSeconds") }
    }
    @Published var useIntrusiveAlert: Bool = false {
        didSet { UserDefaults.standard.set(useIntrusiveAlert, forKey: "useIntrusiveAlert") }
    }

    private let ble = HipeeBLEManager()
    private let overlay = SlouchOverlayController()
    private var slouchTimer: Timer?
    private var notificationCooldownActive = false
    private var batteryPollTimer: Timer?

    init() {
        let savedThreshold = UserDefaults.standard.integer(forKey: "slouchThreshold")
        if savedThreshold > 0 { slouchThreshold = savedThreshold }

        let savedGrace = UserDefaults.standard.double(forKey: "slouchGraceSeconds")
        if savedGrace > 0 { slouchGraceSeconds = savedGrace }

        if UserDefaults.standard.object(forKey: "useIntrusiveAlert") != nil {
            useIntrusiveAlert = UserDefaults.standard.bool(forKey: "useIntrusiveAlert")
        }

        ble.delegate = self
        SlouchNotifier.requestAuthorization()

        #if DEBUG
        HipeeFrame.verifySanityChecks()
        #endif

        batteryPollTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.ble.send(HipeeFrame.getBattery())
        }
    }

    // MARK: - Actions

    func calibrate() {
        ble.send(HipeeFrame.setStandard())
    }

    func reconnect() {
        ble.startScan()
    }

    func fetchBattery() {
        ble.send(HipeeFrame.getBattery())
    }

    // MARK: - Slouch logic (main thread only)

    private func evaluateSlouch() {
        let isBadPosture = abs(forwardBack) > slouchThreshold

        if isBadPosture {
            guard slouchTimer == nil else { return }
            slouchTimer = Timer.scheduledTimer(withTimeInterval: slouchGraceSeconds, repeats: false) { [weak self] _ in
                guard let self else { return }
                self.slouchTimer = nil
                self.isSlouching = true
                guard !self.notificationCooldownActive else { return }
                self.fireSlouchAlert()
                self.notificationCooldownActive = true
                Timer.scheduledTimer(withTimeInterval: 60, repeats: false) { [weak self] _ in
                    self?.notificationCooldownActive = false
                }
            }
        } else {
            slouchTimer?.invalidate()
            slouchTimer = nil
            isSlouching = false
            overlay.dismiss()
        }
    }

    private func fireSlouchAlert() {
        if useIntrusiveAlert {
            overlay.show(angle: forwardBack)
        } else {
            SlouchNotifier.notify(forwardBack: forwardBack)
        }
    }
}

// MARK: - HipeeBLEDelegate

extension PostureViewModel: HipeeBLEDelegate {
    func bleManager(_ manager: HipeeBLEManager, didUpdateState state: BLEConnectionState) {
        DispatchQueue.main.async {
            self.connectionState = state
            if state == .connected {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                    self?.fetchBattery()
                }
            }
        }
    }

    func bleManager(_ manager: HipeeBLEManager, didReceiveLiveUpdate update: LiveUpdate) {
        DispatchQueue.main.async {
            self.forwardBack = update.forwardBack
            self.leftRight   = update.leftRight
            self.evaluateSlouch()
        }
    }

    func bleManager(_ manager: HipeeBLEManager, didUpdateBattery battery: BatteryState) {
        DispatchQueue.main.async {
            self.batteryPercent = battery.percent
            self.isCharging     = battery.chargeState == .charging
        }
    }
}
