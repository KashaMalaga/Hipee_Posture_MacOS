import SwiftUI

@main
struct HipeePostureApp: App {
    @StateObject private var vm = PostureViewModel()

    var body: some Scene {
        MenuBarExtra {
            PopoverView(vm: vm)
        } label: {
            MenuBarLabel(vm: vm)
        }
        .menuBarExtraStyle(.window)   // rich popover, not a plain text menu
    }
}
