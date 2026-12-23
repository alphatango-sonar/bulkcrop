import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Files dropped on the Dock icon or sent with "Open With".
    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated { AppState.shared.add(urls) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct BulkCropApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @ObservedObject private var state = AppState.shared

    var body: some Scene {
        Window("bulkcrop", id: "main") { ContentView(state: state) }
            .defaultSize(width: 1180, height: 760)
            .commands {
                CommandGroup(replacing: .newItem) {
                    Button("Add Images…") { state.pickImages() }.keyboardShortcut("o")
                    Button("Crop All") { state.export() }.keyboardShortcut("s").disabled(!state.canExport)
                    Button("Crop & Replace…") { state.confirmingReplace = true }
                        .keyboardShortcut("s", modifiers: [.command, .shift]).disabled(!state.canExport)
                }
                CommandGroup(after: .pasteboard) {
                    Button("Copy Cropped Image") { state.copySelected() }
                        .keyboardShortcut("c", modifiers: [.command, .shift])
                        .disabled(state.fullImage == nil)
                }
            }
    }
}
