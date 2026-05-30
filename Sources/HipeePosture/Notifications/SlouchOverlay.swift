import SwiftUI
import AppKit

// Floating full-screen overlay shown above every window (including the popover).
// Appears when the intrusive alert mode is enabled.
final class SlouchOverlayController {
    private var window: NSWindow?

    func show(angle: Int) {
        guard window == nil else { return }

        let screen = NSScreen.main ?? NSScreen.screens[0]
        let w = NSWindow(
            contentRect: screen.frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false,
            screen: screen
        )
        w.level = NSWindow.Level(rawValue: Int(NSWindow.Level.popUpMenu.rawValue) + 10)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        w.ignoresMouseEvents = false

        let view = SlouchOverlayView(angle: angle) { [weak self] in
            self?.dismiss()
        }
        w.contentView = NSHostingView(rootView: view)
        w.makeKeyAndOrderFront(nil)
        self.window = w

        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            self?.dismiss()
        }
    }

    func dismiss() {
        window?.orderOut(nil)
        window = nil
    }
}

private struct SlouchOverlayView: View {
    let angle: Int
    let onDismiss: () -> Void

    @State private var visible = false

    var angleText: String { "\(angle > 0 ? "+" : "")\(angle)°" }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(spacing: 24) {
                Image(systemName: "figure.walk")
                    .font(.system(size: 72, weight: .light))
                    .foregroundStyle(.white)

                Text("Sit up straight!")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                Text("You've been slouching (\(angleText) forward).\nReset your posture.")
                    .font(.system(size: 20))
                    .foregroundStyle(.white.opacity(0.88))
                    .multilineTextAlignment(.center)

                Text("Tap anywhere to dismiss")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.top, 4)
            }
            .padding(.horizontal, 56)
            .padding(.vertical, 48)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color.red.opacity(0.93))
                    .shadow(color: .black.opacity(0.4), radius: 40, y: 12)
            )
            .scaleEffect(visible ? 1 : 0.85)
            .opacity(visible ? 1 : 0)
            .animation(.spring(response: 0.35, dampingFraction: 0.75), value: visible)
            .onTapGesture { onDismiss() }
        }
        .onAppear { visible = true }
    }
}
