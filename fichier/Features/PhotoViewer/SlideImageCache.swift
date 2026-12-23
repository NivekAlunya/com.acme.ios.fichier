//
//  SlideImageCache.swift
//  fichier
//
//

import UIKit
import FichierKit

/// Bounded in-memory image cache with cost-based eviction to prevent OOM crashes during photo browsing.
///
/// Marked `@unchecked Sendable` because `NSCache` is thread-safe and `storage` is an immutable `let` reference.
public final class SlideImageCache: @unchecked Sendable {
    private let storage: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 16
        cache.totalCostLimit = 120 * 1024 * 1024 // 120 MB maximum
        return cache
    }()

    public init() {}

    public subscript(id: String) -> UIImage? {
        get {
            storage.object(forKey: id as NSString)
        }
        set {
            if let newValue {
                storage.setObject(newValue, forKey: id as NSString, cost: newValue.estimatedDecodedByteCost)
            } else {
                storage.removeObject(forKey: id as NSString)
            }
        }
    }

    public func removeAll() {
        storage.removeAllObjects()
    }
}
