//
//  TVAudioPlayerView.swift
//  FichierTV
//

import SwiftUI
import FichierKit

/// Full-screen tvOS Audio Player with Focus Engine transport controls, progress bar,
/// repeat/shuffle toggles, engine switcher, and queue sheet.
public struct TVAudioPlayerView: View {
    @State private var viewModel: TVAudioPlayerViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.fichierTheme) private var theme

    public init(
        initialItem: MediaSourceItem,
        tracks: [MediaSourceItem]
    ) {
        _viewModel = State(wrappedValue: TVAudioPlayerViewModel(
            initialItem: initialItem,
            tracks: tracks
        ))
    }

    public var body: some View {
        ZStack {
            backgroundGradient

            if let errorMessage = viewModel.errorMessage {
                errorOverlay(message: errorMessage)
            } else {
                playerContent
            }
        }
        .onAppear {
            viewModel.loadCurrentTrack()
        }
        .onDisappear {
            viewModel.tearDown()
        }
        .onPlayPauseCommand {
            viewModel.togglePlayPause()
        }
        .sheet(isPresented: $viewModel.isShowingQueueSheet) {
            TVAudioQueueSheetView(
                tracks: viewModel.tracks,
                currentIndex: viewModel.currentIndex,
                onSelectTrack: { index in
                    viewModel.selectTrack(at: index)
                }
            )
        }
    }

    @ViewBuilder
    private var backgroundGradient: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let cover = viewModel.coverImage {
                Image(uiImage: cover)
                    .resizable()
                    .scaledToFill()
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                    .clipped()
                    .ignoresSafeArea()
                    .blur(radius: 60)
                    .opacity(0.45)
            } else {
                let accent = MediaFormatStyle.color(for: viewModel.currentItem)
                LinearGradient(
                    colors: [accent.opacity(0.35), Color.black.opacity(0.95)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
            }
        }
    }

    private var playerContent: some View {
        VStack(spacing: 40) {
            Spacer()

            artworkCard

            VStack(spacing: 10) {
                Text(viewModel.displayTitle)
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)

                HStack(spacing: 14) {
                    if let folder = viewModel.folderDisplayName {
                        Text(folder)
                            .foregroundStyle(.secondary)
                    }
                    if viewModel.hasMultipleTracks {
                        Text("\(viewModel.currentIndex + 1) / \(viewModel.tracks.count)")
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.headline)
            }
            .padding(.horizontal, 80)

            progressSection
                .padding(.horizontal, 140)

            transportControlsRow

            Spacer()
        }
    }

    @ViewBuilder
    private var artworkCard: some View {
        let format = MediaFormatStyle.formatInfo(for: viewModel.currentItem)
        Group {
            if let cover = viewModel.coverImage {
                Image(uiImage: cover)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 36, style: .continuous)
                        .fill(format.color.opacity(0.22))
                        .overlay(
                            RoundedRectangle(cornerRadius: 36, style: .continuous)
                                .strokeBorder(format.color.opacity(0.45), lineWidth: 2)
                        )

                    VStack(spacing: 20) {
                        Image(systemName: viewModel.isPlaying ? "waveform" : "music.note")
                            .font(.system(size: 88, weight: .medium))
                            .foregroundStyle(format.color)
                            .symbolEffect(.variableColor.iterative, isActive: viewModel.isPlaying)

                        Text(format.label)
                            .font(.caption.bold())
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(format.color.opacity(0.3), in: Capsule())
                            .foregroundStyle(.white)
                    }
                }
            }
        }
        .frame(width: 320, height: 320)
        .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
        .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
    }

    private var progressSection: some View {
        let fraction: Double = (viewModel.duration.isFinite && viewModel.duration > 0 && viewModel.currentTime.isFinite)
            ? min(max(viewModel.currentTime / viewModel.duration, 0), 1)
            : 0
        let elapsedFormatted = MediaFormatHelper.formatDuration(viewModel.currentTime)
        let elapsedText = elapsedFormatted.isEmpty ? "00:00" : elapsedFormatted

        return VStack(spacing: 12) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.2))
                    Capsule()
                        .fill(.white)
                        .frame(width: geo.size.width * fraction)
                }
            }
            .frame(height: 10)

            HStack {
                Text(elapsedText)
                Spacer()
                if viewModel.duration.isFinite, viewModel.duration > 0 {
                    Text(MediaFormatHelper.formatDuration(viewModel.duration))
                }
            }
            .font(.callout.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }

    private var transportControlsRow: some View {
        HStack(spacing: 24) {
            Button {
                viewModel.previous()
            } label: {
                Image(systemName: "backward.end.fill")
            }
            .disabled(!viewModel.canGoPrevious)
            .accessibilityLabel(Text(.Strings.videoPlayerControlPreviousVideo))

            Button {
                viewModel.seekRelative(-15)
            } label: {
                Image(systemName: "gobackward.15")
            }
            .accessibilityLabel(Text(.Strings.videoPlayerControlBackward15))

            Button {
                viewModel.togglePlayPause()
            } label: {
                Image(systemName: viewModel.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title2)
            }
            .accessibilityLabel(Text(viewModel.isPlaying ? "Pause" : "Play"))

            Button {
                viewModel.seekRelative(15)
            } label: {
                Image(systemName: "goforward.15")
            }
            .accessibilityLabel(Text(.Strings.videoPlayerControlForward15))

            Button {
                viewModel.next()
            } label: {
                Image(systemName: "forward.end.fill")
            }
            .disabled(!viewModel.canGoNext)
            .accessibilityLabel(Text(.Strings.videoPlayerControlNextVideo))

            Button {
                viewModel.toggleShuffle()
            } label: {
                Image(systemName: "shuffle")
                    .foregroundStyle(viewModel.isShuffled ? theme.playerAccent : Color.primary)
            }
            .disabled(!viewModel.hasMultipleTracks)
            .accessibilityLabel(Text(.Strings.audioPlayerActionShuffle))

            Button {
                viewModel.cycleRepeatMode()
            } label: {
                Image(systemName: viewModel.repeatMode.iconName)
                    .foregroundStyle(viewModel.repeatMode != .off ? theme.playerAccent : Color.primary)
            }
            .accessibilityLabel(Text(.Strings.audioPlayerActionRepeat))

            Button {
                viewModel.toggleFavorite()
            } label: {
                Image(systemName: viewModel.isCurrentItemFavorite ? "heart.fill" : "heart")
                    .foregroundStyle(viewModel.isCurrentItemFavorite ? Color.red : Color.primary)
            }
            .accessibilityLabel(Text(
                viewModel.isCurrentItemFavorite
                    ? .Strings.galleryActionRemoveFromFavorites
                    : .Strings.galleryActionAddToFavorites
            ))

            if viewModel.hasMultipleTracks {
                Button {
                    viewModel.isShowingQueueSheet = true
                } label: {
                    Image(systemName: "list.bullet")
                }
                .accessibilityLabel(Text(.Strings.audioPlayerActionQueue))
            }

            Button {
                viewModel.switchEngine()
            } label: {
                Text(viewModel.activeEngineKind == .native ? "AV" : "VLC")
                    .font(.callout.bold())
            }
            .accessibilityLabel(Text(.Strings.audioPlayerActionEngine))
        }
        .buttonStyle(.bordered)
    }

    private func errorOverlay(message: String) -> some View {
        VStack(spacing: 24) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.yellow)

            Text(message)
                .font(.headline)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 80)

            HStack(spacing: 24) {
                Button {
                    viewModel.loadCurrentTrack()
                } label: {
                    Label(.Strings.commonRetry, systemImage: "arrow.clockwise")
                }

                Button {
                    dismiss()
                } label: {
                    Text(.Strings.audioPlayerActionClose)
                }
            }
            .buttonStyle(.borderedProminent)
        }
    }
}
