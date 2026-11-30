import SwiftUI

@main
struct VelaApp: App {
    @State private var store = PortfolioStore()
    @State private var ai = AIStore()

    var body: some Scene {
        Window("Vela", id: "main") {
            RootView()
                .environment(store)
                .environment(ai)
                .frame(minWidth: 1040, minHeight: 700)
        }
        // Always opens at full screen size.
        .defaultWindowPlacement { _, context in
            WindowPlacement(.center, size: context.defaultDisplay.visibleRect.size)
        }
        .restorationBehavior(.disabled)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add Stock…") {
                    if !store.needsOnboarding { store.showAddFlow = true }
                }
                .keyboardShortcut("n")
            }
            CommandMenu("Portfolio") {
                Button("Refresh Quotes") { Task { await store.refresh(force: true) } }
                    .keyboardShortcut("r")
                Divider()
                Button("Show Tutorial Again") { store.restartTutorial() }
                Button("Try a Demo Portfolio…") { store.askRegenerate = true }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                Divider()
                Button("Start Over…") { store.askReset = true }
            }
        }

        MenuBarExtra {
            MenuBarSummary()
                .environment(store)
        } label: {
            MenuBarLabel(store: store)
        }
        .menuBarExtraStyle(.window)
    }
}
