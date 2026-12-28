//
//  DisconnectTrackingSMBClient.swift
//  FichierTVTests
//

import Foundation
import FichierKit

/// Actor-backed `SMBClientProtocol` double that records how many times `disconnect()` is called.
actor DisconnectTrackingSMBClient: SMBClientProtocol {
    private(set) var disconnectCalls: Int = 0

    func listShares() async throws -> [String] {
        ["Media"]
    }

    func listDirectory(share: String, path: String) async throws -> [MediaSourceItem] {
        []
    }

    func readFileData(share: String, path: String, maxBytes: Int64?) async throws -> Data {
        Data()
    }

    func readMediaRange(share: String, path: String, offset: Int64, length: Int) async throws -> Data {
        Data()
    }

    func fileSize(share: String, path: String) async throws -> Int64 {
        0
    }

    func disconnect() async {
        disconnectCalls += 1
    }
}
