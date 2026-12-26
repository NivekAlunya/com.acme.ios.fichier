//
//  FichierApp.swift
//  fichier
//

import SwiftUI
import UIKit
import Wappn
import FichierKit

/// Main entry point for the Fichier application.
///
/// Launches the primary `WindowGroup` scene embedding `MediaBrowserSplitView`, the root visual coordinator.
@main
struct FichierApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var themeStore = FichierThemeStore.shared

    init() {
        // According to Apple's BSD Sockets & Multitasking documentation:
        // "By default, a SIGPIPE signal is sent to the process when a write to a socket or pipe fails
        // because the other end has closed the connection. The default action for SIGPIPE is to terminate
        // the process... To prevent SIGPIPE from terminating your application, set the signal handler
        // for SIGPIPE to SIG_IGN."
        Wappn.ignoreSigpipe()
        #if DEBUG
        // Must run first: archives last session's crash report and arms the crash handlers for this one.
        CrashReporting.start()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            MediaBrowserSplitView()
                .fichierThemeRoot(store: themeStore)
                .preferredColorScheme(themeStore.appearanceMode.colorScheme)
                .task {
                    // Warm up lazy singletons while the sidebar is idle instead of mid-folder-push.
                    _ = VideoPlaybackStore.shared
                    _ = MediaDetailStore.shared
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .inactive || newPhase == .background {
                        flushStoresForBackground()
                    }
                }
        }
    }

    @MainActor
    private func flushStoresForBackground() {
        VideoPlaybackStore.shared.flush()
        Task { @MainActor in
            var taskID: UIBackgroundTaskIdentifier = .invalid
            taskID = UIApplication.shared.beginBackgroundTask(withName: "FlushMediaDetailStore") {
                if taskID != .invalid {
                    UIApplication.shared.endBackgroundTask(taskID)
                    taskID = .invalid
                }
            }
            await MediaDetailStore.shared.flush()
            if taskID != .invalid {
                UIApplication.shared.endBackgroundTask(taskID)
                taskID = .invalid
            }
        }
    }
}
