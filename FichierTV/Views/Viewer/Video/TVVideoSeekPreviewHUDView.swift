//
//  TVVideoSeekPreviewHUDView.swift
//  FichierTV
//
//

import FichierKit
import SwiftUI

/// Non-focusable floating seek preview HUD displayed during `<<`/`>>` remote taps and holds
/// so Focus Engine focus remains uninterrupted on `TVPlayerRemoteCatcherView`.
public struct TVVideoSeekPreviewHUDView: View {
    @Environment(\.fichierTheme) private var theme
    public let engineKind: PlayerEngineKind
    public let duration: Double
    public let preview: TVRemoteSeekPreview
    public let chapters: [PlayerChapter]
    public let seekThumbnailState: TVSeekThumbnailState?

    public init(
        engineKind: PlayerEngineKind = .native,
        duration: Double,
        preview: TVRemoteSeekPreview,
        chapters: [PlayerChapter] = [],
        seekThumbnailState: TVSeekThumbnailState? = nil
    ) {
        self.engineKind = engineKind
        self.duration = duration
        self.preview = preview
        self.chapters = chapters
        self.seekThumbnailState = seekThumbnailState
    }

    private var formattedDelta: String {
        TVRemoteSeekCalculator.formattedDelta(preview.deltaSeconds)
    }

    private var formattedTargetTime: String {
        TVRemoteSeekCalculator.formattedTimestamp(preview.targetTime)
    }

    private var engineTintColor: Color {
        engineKind == .extended ? theme.playerTertiaryAccent : theme.playerSecondaryAccent
    }

    public var body: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: 16) {
                if let seekThumbnailState {
                    TVSeekThumbnailPreviewCardView(
                        thumbnailState: seekThumbnailState,
                        duration: duration,
                        detailLabel: formattedDelta,
                        tintColor: engineTintColor
                    )
                }

                TVVideoScrubberView(
                    currentTime: preview.targetTime,
                    duration: duration,
                    scrubbingTime: preview.targetTime,
                    isFocused: true,
                    tintColor: engineTintColor,
                    chapters: chapters,
                    showsPreviewBubble: false
                )
            }
            .padding(.horizontal, 60)
            .padding(.bottom, 50)
            .padding(.top, 36)
            .background(
                LinearGradient(
                    colors: [
                        Color.clear,
                        Color.black.opacity(0.82)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(.Strings.tvVideoSeekPreviewAccessibility))
        .accessibilityValue("\(formattedDelta), \(formattedTargetTime)")
    }
}
