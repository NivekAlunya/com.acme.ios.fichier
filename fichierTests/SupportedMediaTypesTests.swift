//
//  SupportedMediaTypesTests.swift
//  fichier
//

#if DEBUG
import Testing
import FichierKit
@testable import Fichier

@Suite("SupportedMediaTypes Tests")
struct SupportedMediaTypesTests {

    @Test("PDF and document type detection")
    func pdfTypeSupport() {
        #expect(SupportedMediaTypes.isPDF(extension: "pdf"))
        #expect(SupportedMediaTypes.isPDF(extension: "PDF"))
        #expect(SupportedMediaTypes.isDocument(extension: "pdf"))
        #expect(!SupportedMediaTypes.isPDF(extension: "png"))
        #expect(!SupportedMediaTypes.isDocument(extension: "jpg"))
        #expect(SupportedMediaTypes.allExtensions.contains("pdf"))
    }

    @Test("Native video type detection including leading dots")
    func nativeVideoTypeSupport() {
        #expect(SupportedMediaTypes.isNativeVideo(extension: "mp4"))
        #expect(SupportedMediaTypes.isNativeVideo(extension: ".mp4"))
        #expect(SupportedMediaTypes.isNativeVideo(extension: "MOV"))
        #expect(SupportedMediaTypes.isNativeVideo(extension: "m4v"))
        #expect(SupportedMediaTypes.isNativeVideo(extension: "3gp"))
        #expect(SupportedMediaTypes.isVideo(extension: "mp4"))
        #expect(SupportedMediaTypes.isVideo(extension: ".mp4"))
        #expect(!SupportedMediaTypes.isExtendedVideo(extension: "mp4"))
    }

    @Test("Extended video type detection")
    func extendedVideoTypeSupport() {
        let extendedExts = [
            "mkv", "avi", "webm", "flv", "f4v", "wmv", "asf",
            "ts", "m2ts", "mts", "m2v", "mpg", "mpeg", "vob",
            "ogv", "rm", "mxf", "wtv", "hevc", "mjpeg"
        ]
        for ext in extendedExts {
            #expect(SupportedMediaTypes.isVideo(extension: ext))
            #expect(SupportedMediaTypes.isExtendedVideo(extension: ext))
            #expect(!SupportedMediaTypes.isNativeVideo(extension: ext))
            #expect(SupportedMediaTypes.isSupported(extension: ext))
        }
    }

    @Test("MIME type resolution across video, audio, and documents")
    func mimeTypeResolution() {
        #expect(SupportedMediaTypes.mimeType(for: "mkv") == "video/x-matroska")
        #expect(SupportedMediaTypes.mimeType(for: ".mkv") == "video/x-matroska")
        #expect(SupportedMediaTypes.mimeType(for: "MKV") == "video/x-matroska")

        #expect(SupportedMediaTypes.mimeType(for: "webm") == "video/webm")
        #expect(SupportedMediaTypes.mimeType(for: ".webm") == "video/webm")
        #expect(SupportedMediaTypes.mimeType(for: "WEBM") == "video/webm")

        #expect(SupportedMediaTypes.mimeType(for: "avi") == "video/x-msvideo")
        #expect(SupportedMediaTypes.mimeType(for: ".avi") == "video/x-msvideo")
        #expect(SupportedMediaTypes.mimeType(for: "AVI") == "video/x-msvideo")

        #expect(SupportedMediaTypes.mimeType(for: "mp4") == "video/mp4")
        #expect(SupportedMediaTypes.mimeType(for: ".mp4") == "video/mp4")
        #expect(SupportedMediaTypes.mimeType(for: "mov") == "video/quicktime")
        #expect(SupportedMediaTypes.mimeType(for: ".mov") == "video/quicktime")
        #expect(SupportedMediaTypes.mimeType(for: "m4v") == "video/x-m4v")
        #expect(SupportedMediaTypes.mimeType(for: "3gp") == "video/3gpp")

        #expect(SupportedMediaTypes.mimeType(for: "wmv") == "video/x-ms-wmv")
        #expect(SupportedMediaTypes.mimeType(for: "asf") == "video/x-ms-wmv")
        #expect(SupportedMediaTypes.mimeType(for: "flv") == "video/x-flv")
        #expect(SupportedMediaTypes.mimeType(for: "f4v") == "video/x-flv")
        #expect(SupportedMediaTypes.mimeType(for: "ts") == "video/mp2t")
        #expect(SupportedMediaTypes.mimeType(for: "m2ts") == "video/mp2t")
        #expect(SupportedMediaTypes.mimeType(for: "mts") == "video/mp2t")
        #expect(SupportedMediaTypes.mimeType(for: "ogv") == "video/ogg")
        #expect(SupportedMediaTypes.mimeType(for: "rm") == "application/vnd.rn-realmedia")
        #expect(SupportedMediaTypes.mimeType(for: "mxf") == "application/mxf")

        #expect(SupportedMediaTypes.mimeType(for: "pdf") == "application/pdf")
        #expect(SupportedMediaTypes.mimeType(for: ".pdf") == "application/pdf")

        #expect(SupportedMediaTypes.mimeType(for: "mp3") == "audio/mpeg")
        #expect(SupportedMediaTypes.mimeType(for: "flac") == "audio/flac")
        #expect(SupportedMediaTypes.mimeType(for: "opus") == "audio/opus")
    }

    @Test("Native and extended audio type support")
    func nativeAndExtendedAudioTypeSupport() {
        let nativeExts = ["mp3", "m4a", "aac", "wav", "aiff", "flac", "alac"]
        for ext in nativeExts {
            #expect(SupportedMediaTypes.isAudio(extension: ext))
            #expect(SupportedMediaTypes.isNativeAudio(extension: ext))
            #expect(!SupportedMediaTypes.isExtendedAudio(extension: ext))
            #expect(MediaItemType.from(extension: ext) == .audio)
            #expect(SupportedMediaTypes.isSupported(extension: ext))
        }

        let extendedExts = ["ogg", "opus", "wma", "ape", "wv", "mka", "dsf"]
        for ext in extendedExts {
            #expect(SupportedMediaTypes.isAudio(extension: ext))
            #expect(SupportedMediaTypes.isExtendedAudio(extension: ext))
            #expect(!SupportedMediaTypes.isNativeAudio(extension: ext))
            #expect(MediaItemType.from(extension: ext) == .audio)
            #expect(SupportedMediaTypes.isSupported(extension: ext))
        }
    }
}
#endif
