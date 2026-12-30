import AppKit
import SwiftUI

@main
struct XiaocaiResumeApp: App {
    @NSApplicationDelegateAdaptor(ResumeAppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup("简历架") {
            RootView()
                .environmentObject(model)
                .frame(minWidth: 1180, minHeight: 720)
        }
        .defaultSize(width: 1420, height: 860)
        .windowStyle(.titleBar)
    }
}

final class ResumeAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
