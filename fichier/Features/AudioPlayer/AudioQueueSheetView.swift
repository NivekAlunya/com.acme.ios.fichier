//
//  AudioQueueSheetView.swift
//  fichier
//
//

import SwiftUI
import FichierKit

/// Sheet presenting the playable audio track queue for the current folder.
struct AudioQueueSheetView: View {
    var controller: AudioPlayerController
    @Environment(\.dismiss) private var dismiss
    @Environment(\.fichierTheme) private var theme

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(controller.tracks.enumerated()), id: \.element.id) { index, track in
                    Button {
                        controller.playTrack(track)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            Text("\(index + 1)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 24, alignment: .trailing)

                            VStack(alignment: .leading, spacing: 2) {
                                Text((track.name as NSString).deletingPathExtension)
                                    .font(.body)
                                    .fontWeight(track.id == controller.currentItem.id ? .semibold : .regular)
                                    .foregroundStyle(track.id == controller.currentItem.id ? theme.playerAccent : Color.primary)
                                    .lineLimit(1)

                                Text(MediaItemFormatStyle.label(for: track))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            if track.id == controller.currentItem.id {
                                Image(systemName: controller.playbackState.isPlaying ? "speaker.wave.2.fill" : "speaker.fill")
                                    .foregroundStyle(theme.playerAccent)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle(Text(.Strings.audioPlayerQueueTitle))
            #if !os(tvOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(.Strings.commonDone) {
                        dismiss()
                    }
                }
            }
        }
    }
}
