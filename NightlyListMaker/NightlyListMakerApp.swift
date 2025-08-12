import SwiftUI

@main
struct NightlyListMakerApp: App {
    @StateObject private var store = ListStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
        .commands {
            CommandMenu("Nightly List") {
                Button("Copy Plan") { store.copyPlanToClipboard() }.keyboardShortcut("c", modifiers: [.command, .shift])
                Button("Export JSON…") { store.exportJSON() }.keyboardShortcut("e", modifiers: [.command, .shift])
                Button("Import JSON…") { store.importJSON() }.keyboardShortcut("i", modifiers: [.command, .shift])
                Divider()
                Button("Print…") { store.printPlan() }.keyboardShortcut("p", modifiers: [.command, .shift])
                Button("Clear Plan") { store.clearPlan() }.keyboardShortcut(.delete, modifiers: [.command, .shift])
            }
        }
    }
}
