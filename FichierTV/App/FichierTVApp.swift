//
//  FichierTVApp.swift
//  FichierTV
//

import SwiftUI
import UIKit
import Wappn
import FichierKit

/// tvOS application entry point.
@main
public struct FichierTVApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var themeStore = FichierThemeStore.shared

    public init() {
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

    public var body: some Scene {
        WindowGroup {
            TVRootMediaBrowserView()
                .fichierThemeRoot(store: themeStore)
                .task {
                    let warnings = NotificationCenter.default.notifications(
                        named: UIApplication.didReceiveMemoryWarningNotification
                    )
                    for await _ in warnings {
                        guard !Task.isCancelled else { break }
                        await SMBImageLoader.shared.clearCache()
                        await SMBVideoThumbnailLoader.shared.clearCache()
                        await PhotoThumbnailLoader.shared.clearCache()
                    }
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
