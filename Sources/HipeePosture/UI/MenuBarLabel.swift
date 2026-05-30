import SwiftUI

struct MenuBarLabel: View {
    @ObservedObject var vm: PostureViewModel

    var body: some View {
        Image(systemName: iconName)
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(iconColor)
    }

    private var iconName: String {
        switch vm.connectionState {
        case .bluetoothOff, .unauthorized:
            return "exclamationmark.triangle"
        case .connected:
            return vm.isSlouching ? "figure.walk" : "figure.stand"
        default:
            return "figure.stand"
        }
    }

    private var iconColor: Color {
        switch vm.connectionState {
        case .bluetoothOff, .unauthorized:
            return .orange
        case .connected:
            return vm.isSlouching ? .red : .primary
        default:
            return .secondary
        }
    }
}
