//
//  FloatingMiniPlayerView.swift
//  fichier
//
//

import SwiftUI
import AVKit
import FichierKit
#if canImport(UIKit)
import UIKit
#endif

/// PiP-style corner-dockable floating mini player displaying live video with auto-hiding overlay controls
/// (expand, favorite, close, play/pause, and interactive scrub bar).
struct FloatingMiniPlayerView: View {
    var controller: VideoPlayerController
    let containerSize: CGSize
    @Binding var corner: MiniPlayerCorner
    let onExpand: () -> Void
    let onClose: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.fichierTheme) private var theme

    @State private var dragOffset: CGSize = .zero
    @State private var dragStartState: (offset: CGSize, initialTranslation: CGSize)?
    @State private var showControls: Bool = true
    @State private var autoHideTask: Task<Void, Never>?
    @State private var isScrubbing: Bool = false
    @State private var scrubSeconds: Double = 0
    @AppStorage("mini_player_scale") private var cardScale: Double = 1.0
    @State private var livePinchScale: CGFloat = 1.0

    private var baseCardSize: CGSize {
        horizontalSizeClass == .regular
            ? CGSize(width: 320, height: 180)
            : CGSize(width: 240, height: 135)
    }

    private var effectiveScale: CGFloat {
        min(max(CGFloat(cardScale) * livePinchScale, 0.75), 1.5)
    }

    private var cardSize: CGSize {
        CGSize(
            width: baseCardSize.width * effectiveScale,
            height: baseCardSize.height * effectiveScale
        )
    }

    private var isFavorite: Bool {
        FavoritesManager.shared.isFavorite(controller.currentItem)
    }

    private var displayedSeconds: Double {
        isScrubbing ? scrubSeconds : controller.currentPlaybackSeconds
    }

    private var progressFraction: Double {
        guard controller.totalDurationSeconds > 0 else { return 0 }
        return min(max(displayedSeconds / controller.totalDurationSeconds, 0), 1)
    }

    var body: some View {
        let restOrigin = originPoint(for: corner, in: containerSize)
        miniPlayerCard(restOrigin: restOrigin)
            .offset(
                x: restOrigin.x + dragOffset.width,
                y: restOrigin.y + dragOffset.height
            )
            .onAppear {
                scheduleAutoHide()
            }
        .onDisappear {
            autoHideTask?.cancel()
            autoHideTask = nil
        }
        .task(id: controller.currentItem.id) {
            if controller.currentlyLoadedItem?.id != controller.currentItem.id || controller.playbackState == .idle {
                controller.setupPlayer(for: controller.currentItem)
            }
        }
    }

    private func miniPlayerCard(restOrigin: CGPoint) -> some View {
        ZStack {
            VideoPlayerCanvasView(controller: controller, isInteractive: false)
                .frame(width: cardSize.width, height: cardSize.height)
                .background(Color.black)
                .allowsHitTesting(false)

            // Video-area tap & drag layer placed below controlsOverlay so buttons and scrubBar never drag the card.
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    toggleControlsVisibility()
                }
                .gesture(cornerDragGesture(in: containerSize, restOrigin: restOrigin))

            if showControls {
                controlsOverlay
                    .transition(.opacity)
            }
        }
        .frame(width: cardSize.width, height: cardSize.height)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .simultaneousGesture(pinchResizeGesture)
    }

    private func toggleControlsVisibility() {
        withAnimation(.easeInOut(duration: 0.2)) {
            showControls.toggle()
        }
        if showControls {
            scheduleAutoHide()
        } else {
            autoHideTask?.cancel()
        }
    }

    private var controlsOverlay: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    onExpand()
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.caption.weight(.bold))
                        .frame(width: 28, height: 28)
                        .background(Color.black.opacity(0.45), in: Circle())
                }
                .accessibilityLabel(Text(.Strings.videoPlayerActionExpand))

                Spacer()

                Button {
                    FavoritesManager.shared.toggleFavorite(controller.currentItem)
                    scheduleAutoHide()
                } label: {
                    Image(systemName: isFavorite ? "heart.fill" : "heart")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(isFavorite ? Color.red : Color.white)
                        .frame(width: 28, height: 28)
                        .background(Color.black.opacity(0.45), in: Circle())
                }
                .accessibilityLabel(Text(isFavorite ? .Strings.galleryActionRemoveFromFavorites : .Strings.galleryActionAddToFavorites))

                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .frame(width: 28, height: 28)
                        .background(Color.black.opacity(0.45), in: Circle())
                }
                .accessibilityLabel(Text(.Strings.commonClose))
            }
            .padding(.horizontal, 8)
            .padding(.top, 8)
            .background(
                LinearGradient(
                    colors: [Color.black.opacity(0.55), Color.clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            Spacer()

            HStack(spacing: 18) {
                Button {
                    controller.goToPrevious()
                    scheduleAutoHide()
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.body.weight(.semibold))
                        .frame(width: 34, height: 34)
                        .background(Color.black.opacity(0.45), in: Circle())
                }
                .disabled(controller.videos.count <= 1)
                .opacity(controller.videos.count <= 1 ? 0.4 : 1)
                .accessibilityLabel(Text(.Strings.commonPrevious))

                Button {
                    controller.togglePlayPause()
                    scheduleAutoHide()
                } label: {
                    Image(systemName: controller.playbackState.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title2.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .background(Color.black.opacity(0.5), in: Circle())
                }
                .accessibilityLabel(Text(controller.playbackState.isPlaying ? .Strings.commonPause : .Strings.commonPlay))

                Button {
                    controller.goToNext()
                    scheduleAutoHide()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.body.weight(.semibold))
                        .frame(width: 34, height: 34)
                        .background(Color.black.opacity(0.45), in: Circle())
                }
                .disabled(controller.videos.count <= 1)
                .opacity(controller.videos.count <= 1 ? 0.4 : 1)
                .accessibilityLabel(Text(.Strings.commonNext))
            }

            Spacer()

            scrubBar
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
                .padding(.top, 10)
                .background(
                    LinearGradient(
                        colors: [Color.clear, Color.black.opacity(0.60)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
    }

    private var scrubBar: some View {
        GeometryReader { geometry in
            let trackWidth = max(geometry.size.width, 1)
            let fillWidth = trackWidth * progressFraction

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.28))
                    .frame(height: 4)

                Capsule()
                    .fill(theme.accent)
                    .frame(width: fillWidth, height: 4)

                Circle()
                    .fill(Color.white)
                    .frame(width: isScrubbing ? 14 : 10, height: isScrubbing ? 14 : 10)
                    .offset(x: max(0, min(trackWidth - (isScrubbing ? 14 : 10), fillWidth - (isScrubbing ? 7 : 5))))
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard controller.totalDurationSeconds > 0 else { return }
                        if !isScrubbing {
                            isScrubbing = true
                            autoHideTask?.cancel()
                        }
                        let ratio = min(max(value.location.x / trackWidth, 0), 1)
                        scrubSeconds = ratio * controller.totalDurationSeconds
                    }
                    .onEnded { value in
                        guard controller.totalDurationSeconds > 0 else {
                            isScrubbing = false
                            return
                        }
                        let ratio = min(max(value.location.x / trackWidth, 0), 1)
                        let target = ratio * controller.totalDurationSeconds
                        let shouldResume = controller.playbackState.isPlaying
                        isScrubbing = false
                        controller.seekTo(target, resumePlaying: shouldResume)
                        scheduleAutoHide()
                    }
            )
        }
        .frame(height: 18)
    }

    private var windowSafeAreaInsets: UIEdgeInsets {
        #if canImport(UIKit) && !os(tvOS)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let keyWindow = scenes.flatMap(\.windows).first(where: \.isKeyWindow)
        return keyWindow?.safeAreaInsets ?? .zero
        #else
        return .zero
        #endif
    }

    private func originPoint(for corner: MiniPlayerCorner, in containerSize: CGSize) -> CGPoint {
        let inset: CGFloat = 14
        let safe = windowSafeAreaInsets
        let minX = safe.left + inset
        let maxX = max(minX, containerSize.width - safe.right - inset - cardSize.width)
        let minY = safe.top + inset
        let maxY = max(minY, containerSize.height - safe.bottom - inset - cardSize.height)

        switch corner {
        case .topLeading: return CGPoint(x: minX, y: minY)
        case .topTrailing: return CGPoint(x: maxX, y: minY)
        case .bottomLeading: return CGPoint(x: minX, y: maxY)
        case .bottomTrailing: return CGPoint(x: maxX, y: maxY)
        }
    }

    private func cornerDragGesture(in containerSize: CGSize, restOrigin: CGPoint) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { value in
                guard livePinchScale == 1.0, !isScrubbing else { return }
                let start: (offset: CGSize, initialTranslation: CGSize)
                if let existing = dragStartState {
                    start = existing
                } else {
                    start = (dragOffset, value.translation)
                    dragStartState = start
                }
                withAnimation(.interactiveSpring(response: 0.15, dampingFraction: 0.86)) {
                    dragOffset = CGSize(
                        width: start.offset.width + value.translation.width - start.initialTranslation.width,
                        height: start.offset.height + value.translation.height - start.initialTranslation.height
                    )
                }
            }
            .onEnded { value in
                let start = dragStartState
                dragStartState = nil
                guard livePinchScale == 1.0, !isScrubbing else {
                    dragOffset = .zero
                    return
                }
                let baseOffset = start?.offset ?? .zero
                let initial = start?.initialTranslation ?? .zero
                let deltaWidth = value.translation.width - initial.width
                let deltaHeight = value.translation.height - initial.height
                let releasedCenter = CGPoint(
                    x: restOrigin.x + baseOffset.width + cardSize.width / 2 + value.predictedEndTranslation.width - initial.width,
                    y: restOrigin.y + baseOffset.height + cardSize.height / 2 + value.predictedEndTranslation.height - initial.height
                )
                let isLeading = releasedCenter.x < containerSize.width / 2
                let isTop = releasedCenter.y < containerSize.height / 2
                let targetCorner: MiniPlayerCorner
                switch (isTop, isLeading) {
                case (true, true): targetCorner = .topLeading
                case (true, false): targetCorner = .topTrailing
                case (false, true): targetCorner = .bottomLeading
                case (false, false): targetCorner = .bottomTrailing
                }

                let currentOrigin = CGPoint(
                    x: restOrigin.x + baseOffset.width + deltaWidth,
                    y: restOrigin.y + baseOffset.height + deltaHeight
                )
                let targetOrigin = originPoint(for: targetCorner, in: containerSize)
                corner = targetCorner
                dragOffset = CGSize(
                    width: currentOrigin.x - targetOrigin.x,
                    height: currentOrigin.y - targetOrigin.y
                )
                withAnimation(.spring(response: 0.35, dampingFraction: 0.84)) {
                    dragOffset = .zero
                }
            }
    }

    private func scheduleAutoHide() {
        autoHideTask?.cancel()
        autoHideTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled, !isScrubbing else { return }
            withAnimation(.easeInOut(duration: 0.25)) {
                showControls = false
            }
        }
    }

    private var pinchResizeGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                livePinchScale = value.magnification
            }
            .onEnded { value in
                cardScale = Double(min(max(CGFloat(cardScale) * value.magnification, 0.75), 1.5))
                livePinchScale = 1.0
            }
    }
}
