//
//  AudioDetailView.swift
//  fichier
//
//

import SwiftUI
import FichierKit

/// Full-screen audio player displaying folder-nested cover artwork, scrubber, transport controls,
/// shuffle/repeat modes, playback speed, and queue access.
struct AudioDetailView: View {
    var controller: AudioPlayerController
    let onMinimize: () -> Void
    let onClose: () -> Void

    @State private var isScrubbing: Bool = false
    @State private var scrubSeconds: Double = 0
    @State private var showQueueSheet: Bool = false

    private var displayedSeconds: Double {
        isScrubbing ? scrubSeconds : controller.currentPlaybackSeconds
    }

    private var remainingSeconds: Double {
        max(0, controller.totalDurationSeconds - displayedSeconds)
    }

    private var isFavorite: Bool {
        FavoritesManager.shared.isFavorite(controller.currentItem)
    }

    var body: some View {
        ZStack {
            backdropView

            VStack(spacing: 24) {
                topBar

                Spacer(minLength: 8)

                artworkView

                trackInfoView

                scrubberView

                transportControlsView

                bottomActionsBar

                Spacer(minLength: 8)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .preferredColorScheme(.dark)
        .task(id: controller.currentItem.id) {
            if controller.currentlyLoadedItem?.id != controller.currentItem.id || controller.playbackState == .idle {
                controller.setupPlayer(for: controller.currentItem)
            }
        }
        .onChange(of: controller.currentItem.id) { _, _ in
            isScrubbing = false
            scrubSeconds = 0
        }
        .sheet(isPresented: $showQueueSheet) {
            AudioQueueSheetView(controller: controller)
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: - Subviews

    @ViewBuilder
    private var backdropView: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let cover = controller.coverImage {
                Image(uiImage: cover)
                    .resizable()
                    .scaledToFill()
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                    .clipped()
                    .ignoresSafeArea()
                    .blur(radius: 60)
                    .opacity(0.45)
            } else {
                LinearGradient(
                    colors: [Color.pink.opacity(0.35), Color.indigo.opacity(0.25), Color.black],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
            }
        }
    }

    private var topBar: some View {
        HStack {
            Button(action: onMinimize) {
                Image(systemName: "chevron.down")
                    .font(.title3.weight(.semibold))
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel(Text(.Strings.audioPlayerActionMinimize))

            Spacer()

            Text(MediaItemFormatStyle.label(for: controller.currentItem))
                .font(.caption.weight(.bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial, in: Capsule())

            Spacer()

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel(Text(.Strings.audioPlayerActionClose))
        }
        .foregroundStyle(.white)
    }

    private var artworkView: some View {
        Group {
            if let cover = controller.coverImage {
                Image(uiImage: cover)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 24)
                        .fill(
                            LinearGradient(
                                colors: [Color.pink.opacity(0.55), Color.purple.opacity(0.45)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Image(systemName: "music.note")
                        .font(.system(size: 72, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
        }
        .frame(maxWidth: 320, maxHeight: 320)
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
        .scaleEffect(controller.playbackState.isPlaying ? 1.0 : 0.94)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: controller.playbackState.isPlaying)
    }

    private var trackInfoView: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(controller.displayTitle)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(controller.folderDisplayName)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)

                if let errorMessage = controller.errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .lineLimit(2)
                }
            }

            Spacer()

            Button {
                FavoritesManager.shared.toggleFavorite(controller.currentItem)
            } label: {
                Image(systemName: isFavorite ? "heart.fill" : "heart")
                    .font(.title3)
                    .foregroundStyle(isFavorite ? .pink : .white.opacity(0.85))
                    .frame(width: 40, height: 40)
            }
            .accessibilityLabel(Text(isFavorite ? .Strings.galleryActionRemoveFromFavorites : .Strings.galleryActionAddToFavorites))
        }
        .frame(maxWidth: 360)
    }

    private var scrubberView: some View {
        VStack(spacing: 6) {
            Slider(
                value: Binding(
                    get: {
                        let maxVal = max(controller.totalDurationSeconds, 1)
                        return min(max(displayedSeconds, 0), maxVal)
                    },
                    set: { newValue in
                        scrubSeconds = newValue
                    }
                ),
                in: 0...max(controller.totalDurationSeconds, 1),
                onEditingChanged: { editing in
                    if editing {
                        isScrubbing = true
                        scrubSeconds = controller.currentPlaybackSeconds
                    } else {
                        isScrubbing = false
                        controller.seek(to: scrubSeconds)
                    }
                }
            )
            .tint(.white)
            .disabled(controller.totalDurationSeconds <= 0)

            HStack {
                Text(MediaFormatHelper.formatDuration(displayedSeconds))
                Spacer()
                if controller.totalDurationSeconds > 0 {
                    Text("-\(MediaFormatHelper.formatDuration(remainingSeconds))")
                } else {
                    Text("--:--")
                }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.white.opacity(0.75))
        }
        .frame(maxWidth: 360)
    }

    private var transportControlsView: some View {
        HStack(spacing: 28) {
            Button {
                controller.toggleShuffle()
            } label: {
                Image(systemName: "shuffle")
                    .font(.title3)
                    .foregroundStyle(controller.isShuffled ? Color.pink : Color.white.opacity(0.7))
            }
            .disabled(!controller.hasMultipleTracks)
            .accessibilityLabel(Text(.Strings.audioPlayerActionShuffle))

            Button {
                controller.previous()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
            }
            .accessibilityLabel(Text(.Strings.commonPrevious))

            Button {
                controller.togglePlayPause()
            } label: {
                ZStack {
                    Circle()
                        .fill(.white)
                        .frame(width: 68, height: 68)

                    if controller.playbackState.isBuffering || controller.playbackState == .loading {
                        ProgressView()
                            .tint(.black)
                    } else {
                        Image(systemName: controller.playbackState.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title.weight(.bold))
                            .foregroundStyle(.black)
                            .offset(x: controller.playbackState.isPlaying ? 0 : 2)
                    }
                }
            }
            .accessibilityLabel(Text(controller.playbackState.isPlaying ? .Strings.commonPause : .Strings.commonPlay))

            Button {
                controller.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.title2)
                    .foregroundStyle(controller.canGoNext ? Color.white : Color.white.opacity(0.35))
            }
            .disabled(!controller.canGoNext)
            .accessibilityLabel(Text(.Strings.commonNext))

            Button {
                controller.cycleRepeatMode()
            } label: {
                Image(systemName: controller.repeatMode.iconName)
                    .font(.title3)
                    .foregroundStyle(controller.repeatMode == .off ? Color.white.opacity(0.7) : Color.pink)
            }
            .accessibilityLabel(Text(.Strings.audioPlayerActionRepeat))
        }
    }

    private var bottomActionsBar: some View {
        HStack(spacing: 24) {
            Menu {
                ForEach([Float(0.75), 1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
                    Button {
                        controller.setPlaybackRate(rate)
                    } label: {
                        HStack {
                            Text(String(format: "%.2gx", rate))
                            if controller.playbackRate == rate {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Text(String(format: "%.2gx", controller.playbackRate))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
            }
            .accessibilityLabel(Text(.Strings.audioPlayerActionSpeed))

            Button {
                controller.switchEngine()
            } label: {
                Text(controller.engineKind == .native ? "AV" : "VLC")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
            }
            .accessibilityLabel(Text(.Strings.audioPlayerActionEngine))

            Spacer()

            AirPlayButtonView(
                tintColor: .white,
                activeTintColor: .systemPink,
                prioritizesVideoDevices: false
            )
            .frame(width: 36, height: 36)
            .accessibilityLabel(Text(.Strings.videoPlayerActionAirplay))

            Button {
                showQueueSheet = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.title3)
                    .frame(width: 36, height: 36)
            }
            .disabled(controller.tracks.isEmpty)
            .accessibilityLabel(Text(.Strings.audioPlayerActionQueue))
        }
        .foregroundStyle(.white.opacity(0.9))
        .frame(maxWidth: 360)
    }
}
