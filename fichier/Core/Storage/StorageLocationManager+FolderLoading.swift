//
//  StorageLocationManager+FolderLoading.swift
//  fichier
//

import Foundation
import Wappn
import FichierKit

@MainActor
extension StorageLocationManager {
    // MARK: - Select Share

    /// Selects an SMB share as the active source and loads its contents.
    ///
    /// - Parameter share: The target SMB share to browse.
    public func selectShare(_ share: MediaItem) async {
        self.selectedShare = share
        await selectAndLoadFolder(share)
    }

    // MARK: - Select Folder & Load Both Subfolders + Pictures

    /// Refreshes the currently selected folder in place without clearing existing items first.
    ///
    /// Preserves the `ScrollView`/`List` content during `.refreshable` pull-to-refresh so SwiftUI
    /// does not collapse the scroll container and cancel the refresh task.
    public func refreshCurrentFolder() async {
        if let folder = selectedFolder {
            await selectAndLoadFolder(folder, clearExistingItems: false)
        } else {
            await refreshSharesAndFolders()
        }
    }

    /// Updates `selectedFolder` and `activeFolderID` when popping back in `NavigationStack`
    /// without clearing or re-scanning, since the parent `MediaGridViewModel` retains its items.
    public func activateFolderWithoutReload(_ folder: MediaItem) {
        if let locID = currentLocation?.id, !locID.isEmpty {
            lastSelectedFolderPerLocation[locID] = folder
        }
        updateSelectedShareIfNeeded(for: folder)
        folderGeneration &+= 1
        loadFolderTask?.cancel()
        loadFolderTask = nil
        selectedFolder = folder
        activeFolderID = folder.id
        isLoading = false
        errorMessage = nil
    }

    /// Selects a folder item and asynchronously enumerates its child subfolders and media files.
    ///
    /// ### Concurrency and Invalidation Strategy
    /// 1. Advances `folderGeneration` and cancels any ongoing `loadFolderTask` to prioritize the new user action.
    /// 2. Optionally clears the existing `pictures` and `currentFolders` collections to cause obsolete UI
    ///    cells to unmount and drop their active thumbnail generation tasks.
    /// 3. Signals the `worker` actor with the new `activeFolderID` to discard queued thumbnail requests.
    /// 4. Checks cooperative task cancellation and `folderGeneration` before committing state.
    ///
    /// - Parameters:
    ///   - folder: The folder item to browse.
    ///   - clearExistingItems: Whether to clear `pictures` and `currentFolders` before loading (`true` for navigation, `false` for in-place refresh).
    public func selectAndLoadFolder(_ folder: MediaItem, clearExistingItems: Bool = true) async {
        // Record this folder as the last active selection for the current location
        if let locID = currentLocation?.id, !locID.isEmpty {
            lastSelectedFolderPerLocation[locID] = folder
        }

        updateSelectedShareIfNeeded(for: folder)

        // 1. Advance generation and cancel any ongoing folder scan task immediately
        folderGeneration &+= 1
        let expectedGeneration = folderGeneration
        loadFolderTask?.cancel()
        loadFolderTask = nil

        // 2. Set newly selected folder and record active folder ID
        selectedFolder = folder
        activeFolderID = folder.id
        isLoading = true
        errorMessage = nil
        cancelBackgroundThumbnailPrefetch()

        // 3. Immediately clear out previous items when navigating to a new folder
        // so thumbnail views unmount and cancel their ongoing thumbnail tasks in SwiftUI.
        if clearExistingItems {
            pictures = []
            currentFolders = []
            loadedFolderID = nil
        }

        // 4. Notify worker actor of active folder change to immediately invalidate pending thumbnails
        await worker.setActiveFolder(id: folder.id)

        // 5. Spawn cancellable task and await its completion
        let targetID = folder.id
        guard !Task.isCancelled,
              self.folderGeneration == expectedGeneration,
              self.activeFolderID == targetID else {
            if self.folderGeneration == expectedGeneration, self.activeFolderID == targetID {
                self.isLoading = false
            }
            return
        }

        let task = Task { [weak self] in
            guard let self else { return }
            await self.performFolderScan(for: folder, expectedGeneration: expectedGeneration)
        }

        loadFolderTask = task
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        if self.folderGeneration == expectedGeneration {
            self.loadFolderTask = nil
        }
    }

    private func performFolderScan(for folder: MediaItem, expectedGeneration: UInt64) async {
        let targetID = folder.id
        do {
            try Task.checkCancellation()
            let (subfolders, foundPictures) = try await fetchFolderContents(for: folder)
            try Task.checkCancellation()

            guard !Task.isCancelled,
                  folderGeneration == expectedGeneration,
                  activeFolderID == targetID else {
                return
            }

            currentFolders = subfolders
            pictures = foundPictures
            loadedFolderID = targetID
            folderTree = updateTreeNodes(in: folderTree, targetID: targetID, children: subfolders)
            isLoading = false
            scheduleBackgroundThumbnailPrefetch()
            logi("Folder '\(folder.shareName)' path '\(folder.path)': \(subfolders.count) subfolders, \(foundPictures.count) items")
        } catch is CancellationError {
            // Clean up loading flag only if this folder was not superseded by a newer selection
            if folderGeneration == expectedGeneration, activeFolderID == targetID {
                isLoading = false
            }
        } catch {
            guard !Task.isCancelled,
                  folderGeneration == expectedGeneration,
                  activeFolderID == targetID else {
                return
            }
            errorMessage = String(localized: .Strings.networkingErrorLoadFolderFailed(folder.name, error.localizedDescription))
            isLoading = false
            loge("Error scanning folder \(folder.shareName)/\(folder.path): \(error.localizedDescription)")
        }
    }

    private func fetchFolderContents(for folder: MediaItem) async throws -> ([MediaItem], [MediaItem]) {
        if folder.localURL != nil {
            return try await localWorker.listContents(at: folder, locationID: folder.connectionID)
        }
        if folder.locationID == StorageLocation.photosLocationID {
            return try await photosWorker.listContents(at: folder)
        }
        return try await worker.scanFolder(shareName: folder.shareName, at: folder.path)
    }

    private func updateSelectedShareIfNeeded(for folder: MediaItem) {
        guard currentLocation?.kind == .smb,
              selectedShare == nil || selectedShare?.shareName != folder.shareName else {
            return
        }
        if let matchingShare = folderTree.first(where: { $0.shareName == folder.shareName }) {
            selectedShare = matchingShare
        } else if folder.path.isEmpty {
            selectedShare = folder
        } else if !folder.shareName.isEmpty {
            selectedShare = MediaItem(
                locationID: folder.locationID,
                name: folder.shareName,
                rootName: folder.shareName,
                path: "",
                isDirectory: true
            )
        }
    }

    /// Lazily populates child subfolders in the sidebar tree without altering the active grid selection.
    ///
    /// - Parameter folder: The folder node being expanded in the sidebar.
    public func loadSubfoldersForTree(at folder: MediaItem) async {
        do {
            let subfolders: [MediaItem]
            if folder.localURL != nil {
                let (subs, _) = try await localWorker.listContents(at: folder, locationID: folder.connectionID)
                subfolders = subs
            } else if folder.locationID == StorageLocation.photosLocationID {
                let (subs, _) = try await photosWorker.listContents(at: folder)
                subfolders = subs
            } else {
                let (subs, _) = try await worker.scanFolder(shareName: folder.shareName, at: folder.path)
                subfolders = subs
            }
            self.folderTree = updateTreeNodes(in: self.folderTree, targetID: folder.id, children: subfolders)
        } catch {
            loge("Failed to expand tree at \(folder.shareName)/\(folder.path): \(error.localizedDescription)")
        }
    }

    /// Refreshes all currently expanded branches in the folder tree hierarchy without collapsing nodes.
    public func refreshExpandedTreeBranches() async {
        let expandedNodes = collectNodesWithChildren(in: folderTree)
        for node in expandedNodes {
            await loadSubfoldersForTree(at: node)
        }
    }

    /// Recursively collects all folder nodes within the tree that currently maintain loaded child subfolders.
    private func collectNodesWithChildren(in nodes: [MediaItem]) -> [MediaItem] {
        nodes.flatMap { node -> [MediaItem] in
            guard let children = node.children else { return [] }
            return [node] + (children.isEmpty ? [] : collectNodesWithChildren(in: children))
        }
    }

    /// Pure functional recursive tree traversal that injects loaded child nodes into the corresponding parent.
    ///
    /// Preserves existing loaded sub-children of descendants so deeper expanded branches are not discarded.
    ///
    /// - Parameters:
    ///   - nodes: The current subtree list.
    ///   - targetID: The identifier of the parent node to receive children.
    ///   - children: The discovered child subfolders.
    /// - Returns: A newly constructed tree reflecting the updated child hierarchy.
    func updateTreeNodes(in nodes: [MediaItem], targetID: String, children: [MediaItem]) -> [MediaItem] {
        nodes.map { node in
            var updated = node
            if node.id == targetID {
                let existingChildrenMap = Dictionary(
                    (node.children ?? []).compactMap { child in
                        child.children.map { (child.id, $0) }
                    },
                    uniquingKeysWith: { first, _ in first }
                )
                let mergedChildren = children.map { child -> MediaItem in
                    var updatedChild = child
                    if let existingDescendants = existingChildrenMap[child.id] {
                        updatedChild.children = existingDescendants
                    }
                    return updatedChild
                }
                updated.children = mergedChildren
            } else if let existingChildren = node.children {
                updated.children = updateTreeNodes(in: existingChildren, targetID: targetID, children: children)
            }
            return updated
        }
    }

    /// Updates the child subfolders of a specific node within an in-memory tree hierarchy.
    ///
    /// - Parameters:
    ///   - nodes: Current folder tree.
    ///   - targetID: Identifier of the parent folder being populated.
    ///   - children: The discovered subfolders.
    /// - Returns: A new tree with updated children.
    public func updateSubfoldersInTree(in nodes: [MediaItem], targetID: String, children: [MediaItem]) -> [MediaItem] {
        updateTreeNodes(in: nodes, targetID: targetID, children: children)
    }

    /// Pure functional recursive tree traversal that removes nodes matching the target identifiers.
    ///
    /// - Parameters:
    ///   - nodes: Current folder subtree.
    ///   - targetIDs: Set of identifiers for folder nodes to remove.
    /// - Returns: Updated tree without the target nodes.
    public func removeNodesFromTree(in nodes: [MediaItem], targetIDs: Set<String>) -> [MediaItem] {
        nodes.compactMap { node in
            if targetIDs.contains(node.id) {
                return nil
            }
            var updated = node
            if let children = node.children {
                updated.children = removeNodesFromTree(in: children, targetIDs: targetIDs)
            }
            return updated
        }
    }

    // MARK: - Parent Folder Navigation

    /// Determines whether a folder represents the top-level root of its storage backend.
    ///
    /// - Parameter item: The media item folder to inspect.
    /// - Returns: `true` if the folder cannot be navigated above; `false` otherwise.
    public func isRootFolder(_ item: MediaItem) -> Bool {
        navigationCoordinator.isRootFolder(item)
    }

    /// Recomputes and caches the parent folder of the currently selected folder.
    public func updateParentFolder() {
        parentFolder = navigationCoordinator.resolveParentFolder(for: selectedFolder, in: folderTree)
    }

    /// Recursively searches the expanded tree hierarchy to locate the immediate parent of a target node.
    ///
    /// - Parameters:
    ///   - target: The child item whose parent is sought.
    ///   - nodes: The tree nodes to search.
    /// - Returns: The parent `MediaItem` if discovered in the tree, or `nil`.
    public func findParentInTree(for target: MediaItem, in nodes: [MediaItem]) -> MediaItem? {
        navigationCoordinator.findParentInTree(for: target, in: nodes)
    }

    /// Synthesizes a parent `MediaItem` using path-based string surgery when tree metadata is unavailable.
    ///
    /// - Parameter item: The child folder item.
    /// - Returns: The derived parent `MediaItem`, or `nil` if already at root.
    public func deriveParentFolder(for item: MediaItem) -> MediaItem? {
        navigationCoordinator.deriveParentFolder(for: item, in: folderTree)
    }
}
