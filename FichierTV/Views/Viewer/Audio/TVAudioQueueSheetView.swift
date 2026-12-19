//
//  TVAudioQueueSheetView.swift
//  FichierTV
//

import SwiftUI
import FichierKit

/// Modal track-list sheet allowing tvOS users to jump to any audio track in the current queue.
public struct TVAudioQueueSheetView: View {
    public let tracks: [MediaSourceItem]
    public let currentIndex: Int
    public let onSelectTrack: (Int) -> Void

    @Environment(\.dismiss) private var dismiss

    public init(
        tracks: [MediaSourceItem],
        currentIndex: Int,
        onSelectTrack: @escaping (Int) -> Void
    ) {
        self.tracks = tracks
        self.currentIndex = currentIndex
        self.onSelectTrack = onSelectTrack
    }

    public var body: some View {
        NavigationStack {
            List {
                ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                    Button {
                        onSelectTrack(index)
                        dismiss()
                    } label: {
                        HStack(spacing: 18) {
                            Text("\(index + 1)")
                                .font(.body.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 44, alignment: .trailing)

                            Text((track.name as NSString).deletingPathExtension)
                                .lineLimit(1)

                            Spacer()

                            if index == currentIndex {
                                Image(systemName: "waveform")
                                    .foregroundStyle(.tint)
                            }
                        }
                    }
                }
            }
            .navigationTitle(.Strings.audioPlayerQueueTitle)
        }
    }
}
