//
//  MediaGridViewModel+FileOperations.swift
//  fichier
//

import SwiftUI
import Wappn

extension MediaGridViewModel {
    // MARK: - File Management Operations

    /// Indicates whether the currently pending delete batch targets items on an SMB network share.
    var isDeletingFromSMB: Bool {
        itemsPendingDelete?.contains(where: { $0.localURL == nil && !$0.shareName.isEmpty }) ?? false
    }

    /// Title presented inside the trash deletion confirmation dialog.
    var deleteConfirmationTitle: String {
        guard let items = itemsPendingDelete, !items.isEmpty else { return "" }
        if isDeletingFromSMB {
            if items.count == 1, let first = items.first {
                return String(localized: .Strings.galleryConfirmDeleteSinglePermanentTitle(first.name))
            }
            return String(localized: .Strings.galleryConfirmDeleteMultiplePermanentTitle(items.count))
        }
        if items.count == 1, let first = items.first {
            return String(localized: .Strings.galleryConfirmMoveSingleToTrashTitle(first.name))
        }
        return String(localized: .Strings.galleryConfirmMoveMultipleToTrashTitle(items.count))
    }

    /// Button title for confirming deletion.
    var deleteConfirmationButtonTitle: String {
        isDeletingFromSMB
            ? String(localized: .Strings.galleryActionDeletePermanently)
            : String(localized: .Strings.galleryActionMoveToTrash)
    }

    /// Message explaining the permanent or trash nature of the pending delete.
    var deleteConfirmationMessage: String {
        isDeletingFromSMB
            ? String(localized: .Strings.galleryWarningPermanentDeleteSmb)
            : String(localized: .Strings.galleryInfoMoveToTrash)
    }

    /// Executes deletion across selected or targeted items.
    func executeDelete(items: [MediaItem]) async {
        do {
            let wasSMB = items.contains(where: { $0.localURL == nil && !$0.shareName.isEmpty })
            try await manager.deleteItems(items)
            if isSelectionMode {
                withAnimation {
                    isSelectionMode = false
                    selectedItems.removeAll()
                }
            }
            if wasSMB {
                showToastMessage(items.count == 1 ? String(localized: .Strings.galleryToastSingleItemPermanentlyDeleted) : String(localized: .Strings.galleryToastMultipleItemsPermanentlyDeleted(items.count)))
            } else {
                showToastMessage(items.count == 1 ? String(localized: .Strings.galleryToastSingleItemMovedToTrash) : String(localized: .Strings.galleryToastMultipleItemsMovedToTrash(items.count)))
            }
        } catch {
            fileOpErrorMessage = error.localizedDescription
        }
    }

    /// Dispatches moving items to the selected destination folder.
    func executeMove(items: [MediaItem], to destination: MediaItem) {
        Task {
            do {
                try await manager.moveItems(items, to: destination)
                if isSelectionMode {
                    withAnimation {
                        isSelectionMode = false
                        selectedItems.removeAll()
                    }
                }
                let destName = destination.name.isEmpty ? destination.rootName : destination.name
                showToastMessage(items.count == 1 ? String(localized: .Strings.galleryToastSingleItemMoved(destName)) : String(localized: .Strings.galleryToastMultipleItemsMoved(items.count, destName)))
            } catch {
                fileOpErrorMessage = error.localizedDescription
            }
        }
    }

    /// Creates a new directory inside the current folder.
    func executeCreateFolder() {
        let trimmed = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        Task {
            do {
                try await manager.createFolder(named: trimmed)
                showToastMessage(String(localized: .Strings.galleryToastFolderCreated(trimmed)))
            } catch {
                fileOpErrorMessage = error.localizedDescription
            }
        }
    }

    /// Renames a file or folder and updates selection and toast notification.
    func executeRename(item: MediaItem, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        Task {
            do {
                let renamed = try await manager.renameItem(item, to: trimmed)
                if isSelectionMode {
                    withAnimation {
                        selectedItems.remove(item)
                        selectedItems.insert(renamed)
                    }
                }
                showToastMessage(
                    item.isDirectory
                        ? String(localized: .Strings.galleryToastFolderRenamed(renamed.name))
                        : String(localized: .Strings.galleryToastFileRenamed(renamed.name))
                )
            } catch {
                fileOpErrorMessage = error.localizedDescription
            }
        }
    }

    /// Displays a transient animated notification pill at the top of the gallery.
    func showToastMessage(_ message: String) {
        toastTask?.cancel()
        withAnimation {
            batchStatusToast = message
        }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            withAnimation {
                batchStatusToast = nil
            }
        }
    }
}
