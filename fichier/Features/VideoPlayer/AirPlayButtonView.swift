//
//  AirPlayButtonView.swift
//  fichier
//

import SwiftUI
import AVKit

/// SwiftUI bridge wrapping AVKit's `AVRoutePickerView` for wireless AirPlay audio and video streaming.
public struct AirPlayButtonView: UIViewRepresentable {
    /// Inactive icon tint color.
    public var tintColor: UIColor
    
    /// Active route picker icon tint color when an AirPlay route is connected.
    public var activeTintColor: UIColor

    /// When `true`, displays external television and Apple TV targets prominently.
    public var prioritizesVideoDevices: Bool

    /// Optional callback invoked right before the route picker sheet is presented.
    public var onBeginPresentingRoutes: (() -> Void)?

    /// Optional callback invoked after the route picker sheet is dismissed.
    public var onEndPresentingRoutes: (() -> Void)?
    
    /// Memberwise designated initializer.
    ///
    /// - Parameters:
    ///   - tintColor: Inactive tint color (defaults to `.white`).
    ///   - activeTintColor: Active route tint color (defaults to `.systemBlue`).
    ///   - prioritizesVideoDevices: Whether to prioritize video AirPlay destinations (defaults to `true`).
    ///   - onBeginPresentingRoutes: Optional callback invoked when route presentation begins.
    ///   - onEndPresentingRoutes: Optional callback invoked when route presentation ends.
    public init(
        tintColor: UIColor = .white,
        activeTintColor: UIColor = .systemBlue,
        prioritizesVideoDevices: Bool = true,
        onBeginPresentingRoutes: (() -> Void)? = nil,
        onEndPresentingRoutes: (() -> Void)? = nil
    ) {
        self.tintColor = tintColor
        self.activeTintColor = activeTintColor
        self.prioritizesVideoDevices = prioritizesVideoDevices
        self.onBeginPresentingRoutes = onBeginPresentingRoutes
        self.onEndPresentingRoutes = onEndPresentingRoutes
    }

    public func makeCoordinator() -> AirPlayButtonCoordinator {
        AirPlayButtonCoordinator(
            onBeginPresentingRoutes: onBeginPresentingRoutes,
            onEndPresentingRoutes: onEndPresentingRoutes
        )
    }
    
    public func makeUIView(context: Context) -> AVRoutePickerView {
        let routePicker = AVRoutePickerView()
        routePicker.tintColor = tintColor
        routePicker.activeTintColor = activeTintColor
        routePicker.backgroundColor = .clear
        routePicker.prioritizesVideoDevices = prioritizesVideoDevices
        routePicker.delegate = context.coordinator
        return routePicker
    }
    
    public func updateUIView(_ uiView: AVRoutePickerView, context: Context) {
        uiView.tintColor = tintColor
        uiView.activeTintColor = activeTintColor
        uiView.prioritizesVideoDevices = prioritizesVideoDevices
        context.coordinator.onBeginPresentingRoutes = onBeginPresentingRoutes
        context.coordinator.onEndPresentingRoutes = onEndPresentingRoutes
    }
}
