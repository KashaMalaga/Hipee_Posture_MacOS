import SwiftUI

struct PopoverView: View {
    @ObservedObject var vm: PostureViewModel

    var body: some View {
        VStack(spacing: 0) {
            headerSection
            Divider()
            mainSection
            Divider()
            footerSection
        }
        .frame(width: 280)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 8) {
            Text("Hipee")
                .font(.headline)
            statusPill
            Spacer()
            batteryView
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var statusPill: some View {
        Text(vm.connectionState.displayText)
            .font(.caption2)
            .fontWeight(.medium)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(pillColor.opacity(0.15))
            .foregroundStyle(pillColor)
            .clipShape(Capsule())
    }

    private var pillColor: Color {
        switch vm.connectionState {
        case .connected:               return .green
        case .bluetoothOff,
             .unauthorized:            return .orange
        case .disconnected:            return .red
        default:                       return .secondary
        }
    }

    @ViewBuilder
    private var batteryView: some View {
        if let pct = vm.batteryPercent {
            HStack(spacing: 3) {
                Image(systemName: vm.isCharging ? "battery.100.bolt" : batteryIcon(pct))
                    .foregroundStyle(pct < 20 ? .red : .secondary)
                Text("\(pct)%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private func batteryIcon(_ pct: Int) -> String {
        switch pct {
        case 76...100: return "battery.100"
        case 51...75:  return "battery.75"
        case 26...50:  return "battery.50"
        case 1...25:   return "battery.25"
        default:       return "battery.0"
        }
    }

    // MARK: - Main content

    private var mainSection: some View {
        VStack(spacing: 10) {
            if vm.isSlouching { slouchBanner }

            angleRow(label: "Forward / Back", value: vm.forwardBack)
            angleRow(label: "Left / Right",   value: vm.leftRight)

            Divider()
            settingsSection
            actionButtons
        }
        .padding(12)
    }

    private var slouchBanner: some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.circle.fill")
            Text("You're slouching!")
                .fontWeight(.semibold)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color.red)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func angleRow(label: String, value: Int) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
                .font(.subheadline)
            Spacer()
            Text(value >= 0 ? "+\(value)°" : "\(value)°")
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(abs(value) > vm.slouchThreshold ? .red : .primary)
                .monospacedDigit()
        }
    }

    private var settingsSection: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Alert threshold")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(vm.slouchThreshold)°")
                    .font(.caption)
                    .monospacedDigit()
            }
            Slider(
                value: Binding(
                    get: { Double(vm.slouchThreshold) },
                    set: { vm.slouchThreshold = Int($0) }
                ),
                in: 5...45, step: 1
            )

            HStack {
                Text("Grace period")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(vm.slouchGraceSeconds))s")
                    .font(.caption)
                    .monospacedDigit()
            }
            Slider(value: $vm.slouchGraceSeconds, in: 2...30, step: 1)

            Divider().padding(.vertical, 2)

            Toggle(isOn: $vm.useIntrusiveAlert) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Full-screen alert")
                        .font(.caption)
                    Text("Covers screen — can't be missed")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)
            .controlSize(.mini)
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 8) {
            if vm.connectionState == .connected {
                Button("Calibrate") { vm.calibrate() }
                    .help("Sit up straight, then press to zero the reference posture.")
                Button("Battery") { vm.fetchBattery() }
            } else if vm.connectionState == .disconnected || vm.connectionState == .scanning {
                Button("Reconnect") { vm.reconnect() }
            }
        }
        .buttonStyle(.bordered)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Footer

    private var footerSection: some View {
        HStack {
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
