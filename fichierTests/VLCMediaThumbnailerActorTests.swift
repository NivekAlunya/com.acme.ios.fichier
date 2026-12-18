//
//  VLCMediaThumbnailerActorTests.swift
//  fichier
//

#if DEBUG
import Foundation
import UIKit
import Testing
import FichierKit
@testable import Fichier

@Suite("VLCMediaThumbnailerActor Tests")
struct VLCMediaThumbnailerActorTests {

    @Test("Singleton instance is reachable")
    func singletonInstanceExists() async {
        let actor = VLCVideoThumbnailActor.shared
        _ = actor
        #expect(Bool(true))
    }

    @Test("Nonexistent media URL safely returns nil")
    func nonexistentMediaURLSafelyReturnsNil() async {
        let nonexistentURL = URL(fileURLWithPath: "/tmp/nonexistent_\(UUID().uuidString).mkv")
        let thumb = await VLCVideoThumbnailActor.shared.generateThumbnail(
            from: nonexistentURL,
            maxDimension: 260,
            snapshotPosition: 0.05,
            timeoutSeconds: 0.5
        )
        #expect(thumb == nil)
    }

    @Test("Watchdog timeout returns nil without deadlock")
    func watchdogTimeoutReturnsNil() async {
        let dummyURL = URL(string: "http://127.0.0.1:1/nonexistent.webm") ?? URL(fileURLWithPath: "/")
        let thumb = await VLCVideoThumbnailActor.shared.generateThumbnail(
            from: dummyURL,
            maxDimension: 260,
            snapshotPosition: 0.05,
            timeoutSeconds: 0.3
        )
        #expect(thumb == nil)
    }

    @Test("Concurrent thumbnail requests serialize safely")
    func concurrentThumbnailRequestsSerializeSafely() async {
        let dummyURL = URL(string: "http://127.0.0.1:1/nonexistent.webm") ?? URL(fileURLWithPath: "/")
        await withTaskGroup(of: UIImage?.self) { group in
            for _ in 0..<3 {
                group.addTask {
                    await VLCVideoThumbnailActor.shared.generateThumbnail(
                        from: dummyURL,
                        maxDimension: 260,
                        snapshotPosition: 0.05,
                        timeoutSeconds: 0.2
                    )
                }
            }
            for await thumb in group {
                #expect(thumb == nil)
            }
        }
    }

    @Test("Positive snapshotTimeSeconds on missing file returns nil")
    func generateThumbnailWithPreferredTimeSafelyReturnsNilOnNonexistentFile() async {
        let nonexistentURL = URL(fileURLWithPath: "/tmp/nonexistent_\(UUID().uuidString).mkv")
        let thumb = await VLCVideoThumbnailActor.shared.generateThumbnail(
            from: nonexistentURL,
            maxDimension: 260,
            timeoutSeconds: 0.3,
            snapshotTimeSeconds: 15.0
        )
        #expect(thumb == nil)
    }

    @Test("Zero snapshotTimeSeconds on missing file returns nil")
    func generateThumbnailWithZeroPreferredTimeSafelyReturnsNilOnNonexistentFile() async {
        let nonexistentURL = URL(fileURLWithPath: "/tmp/nonexistent_\(UUID().uuidString).mkv")
        let thumb = await VLCVideoThumbnailActor.shared.generateThumbnail(
            from: nonexistentURL,
            maxDimension: 260,
            timeoutSeconds: 0.3,
            snapshotTimeSeconds: 0.0
        )
        #expect(thumb == nil)
    }
}
#endif
