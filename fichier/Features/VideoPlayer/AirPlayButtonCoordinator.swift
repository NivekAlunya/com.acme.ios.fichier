//
//  AirPlayButtonCoordinator.swift
//  fichier
//

import AVKit

/// `AVRoutePickerViewDelegate` bridge notifying SwiftUI hosts when the AirPlay route picker
/// opens and closes so toolbar auto-hide timers can pause during route selection.
@MainActor
public final class AirPlayButtonCoordinator: NSObject, AVRoutePickerViewDelegate {
    /// Invoked right before the system AirPlay route picker sheet is presented.
    public var onBeginPresentingRoutes: (() -> Void)?

    /// Invoked after the system AirPlay route picker sheet is dismissed.
    public var onEndPresentingRoutes: (() -> Void)?

    public init(
        onBeginPresentingRoutes: (() -> Void)? = nil,
        onEndPresentingRoutes: (() -> Void)? = nil
    ) {
        self.onBeginPresentingRoutes = onBeginPresentingRoutes
        self.onEndPresentingRoutes = onEndPresentingRoutes
        super.init()
    }

    public func routePickerViewWillBeginPresentingRoutes(_ routePickerView: AVRoutePickerView) {
        onBeginPresentingRoutes?()
    }

    public func routePickerViewDidEndPresentingRoutes(_ routePickerView: AVRoutePickerView) {
        onEndPresentingRoutes?()
    }
}
