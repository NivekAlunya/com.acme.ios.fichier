//
//  VideoFormatStyleTests.swift
//  fichier
//

#if DEBUG
import Testing
import SwiftUI
@testable import Fichier

@Suite("VideoFormatStyle Tests")
@MainActor
struct VideoFormatStyleTests {

    @Test("Format labels normalize extensions and fallback")
    func formatLabels() {
        #expect(VideoFormatStyle.label(for: "mkv") == "MKV")
        #expect(VideoFormatStyle.label(for: "mp4") == "MP4")
        #expect(VideoFormatStyle.label(for: "avi") == "AVI")
        #expect(VideoFormatStyle.label(for: "webm") == "WEBM")
        #expect(VideoFormatStyle.label(for: ".mov") == "MOV")
        #expect(VideoFormatStyle.label(for: ".mkv") == "MKV")
        #expect(VideoFormatStyle.label(for: "flv") == "FLV")
        #expect(VideoFormatStyle.label(for: "wmv") == "WMV")
        #expect(VideoFormatStyle.label(for: "") == "VIDEO")
        #expect(VideoFormatStyle.label(for: "...") == "VIDEO")
    }

    @Test("Container color mappings match palette")
    func containerColorMapping() {
        let purple = Color(red: 0.58, green: 0.28, blue: 0.88)
        let emeraldGreen = Color(red: 0.16, green: 0.68, blue: 0.38)
        let coralRed = Color(red: 0.90, green: 0.25, blue: 0.25)
        let warmAmber = Color(red: 0.94, green: 0.62, blue: 0.12)
        let seaGreen = Color(red: 0.20, green: 0.70, blue: 0.50)
        let fallback = Color(white: 0.30)

        #expect(VideoFormatStyle.color(for: "mkv") == purple)
        #expect(VideoFormatStyle.color(for: ".mkv") == purple)
        #expect(VideoFormatStyle.color(for: "MKV") == purple)

        #expect(VideoFormatStyle.color(for: "mp4") == Color.blue)
        #expect(VideoFormatStyle.color(for: ".mp4") == Color.blue)
        #expect(VideoFormatStyle.color(for: "MP4") == Color.blue)

        #expect(VideoFormatStyle.color(for: "mov") == Color.cyan)
        #expect(VideoFormatStyle.color(for: "m4v") == Color.indigo)
        #expect(VideoFormatStyle.color(for: "avi") == Color.orange)
        #expect(VideoFormatStyle.color(for: "webm") == emeraldGreen)
        #expect(VideoFormatStyle.color(for: "flv") == coralRed)
        #expect(VideoFormatStyle.color(for: "f4v") == coralRed)
        #expect(VideoFormatStyle.color(for: "wmv") == warmAmber)
        #expect(VideoFormatStyle.color(for: "asf") == warmAmber)
        #expect(VideoFormatStyle.color(for: "ts") == Color.mint)
        #expect(VideoFormatStyle.color(for: "m2ts") == Color.mint)
        #expect(VideoFormatStyle.color(for: "mts") == Color.mint)
        #expect(VideoFormatStyle.color(for: "ogv") == seaGreen)
        #expect(VideoFormatStyle.color(for: "3gp") == Color.teal)
        #expect(VideoFormatStyle.color(for: "unknown") == fallback)
        #expect(VideoFormatStyle.color(for: "") == fallback)
    }

    @Test("Container formats map to distinct colors")
    func distinctColorsPerFormat() {
        let mkvColor = VideoFormatStyle.color(for: "mkv")
        let mp4Color = VideoFormatStyle.color(for: "mp4")
        let aviColor = VideoFormatStyle.color(for: "avi")
        let webmColor = VideoFormatStyle.color(for: "webm")
        let movColor = VideoFormatStyle.color(for: "mov")
        let flvColor = VideoFormatStyle.color(for: "flv")

        #expect(mp4Color == Color.blue)
        #expect(movColor == Color.cyan)
        #expect(aviColor == Color.orange)
        #expect(mkvColor != mp4Color)
        #expect(aviColor != webmColor)
        #expect(flvColor != mkvColor)
    }
}
#endif
