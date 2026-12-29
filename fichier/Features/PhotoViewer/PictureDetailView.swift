//
//  PictureDetailView.swift
//  fichier
//

import SwiftUI
import FichierKit

/// Full-screen photo inspection and slideshow presentation coordinator.
///
/// ### Core Capabilities
/// - **Dual Display Modes**:
///   1. *Manual Browsing*: Interactive 1:1 finger swipe `TabView` with page-style gestures.
///   2. *Automated Slideshow*: Timed auto-advancing slideshow with customizable transitions (`.slide`, `.dissolve`, `.kenBurns`).
/// - **Structured Concurrency**: Spawns a structured `TaskGroup` upon photo change (`.task(id: viewModel.currentItem.id)`)
///   to fetch EXIF metadata and download full-resolution image bytes in parallel.
/// - **Lookahead Prefetching**: Automatically schedules background download of the subsequent photo (`prefetchNext`)
///   to eliminate loading pauses during manual paging or rapid slideshow playback.
/// - **Hardware Keyboard Support**: Complete iPad / Mac keyboard shortcuts (Arrow keys, Space for play/pause, `F` for favorite, `I` for info, `Esc` to close).
public struct PictureDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.fichierTheme) private var theme

    @State private var viewModel: PictureDetailViewModel
    
    /// Duration in seconds between automatic slideshow photo transitions.
    @AppStorage("slideshow_timer_interval") private var slideshowInterval: Double = 3.0
    
    /// Visual transition animation style applied in slideshow mode.
    @AppStorage("slideshow_transition_style") private var transitionStyle: SlideshowTransitionStyle = .slide

    /// Cancellable task coordinating a one-frame direction update before backward slideshow navigation.
    @State private var pendingPreviousTask: Task<Void, Never>?

    /// Cancellable task fetching EXIF metadata before presenting the info sheet.
    @State private var pendingInfoTask: Task<Void, Never>?

    /// Controls presentation of the Save to Photos confirmation dialog.
    @State private var isConfirmingSaveToPhotos = false

    /// Designated public initializer.
    ///
    /// - Parameters:
    ///   - manager: Shared storage location manager.
    ///   - pictures: Array of candidate media items (videos are filtered out automatically).
    ///   - initialItem: Initial focused media item.
    ///   - autoStartSlideshow: Whether to immediately begin slideshow cycling (defaults to `false`).
    public init(
        manager: StorageLocationManager,
        pictures: [MediaItem],
        initialItem: MediaItem,
        autoStartSlideshow: Bool = false
    ) {
        // Note: SwiftUI view structs are transient and re-evaluated during parent updates.
        // While State(initialValue:) evaluates on every init, @State retains only the
        // original state object across renders and discards transient allocations.
        self._viewModel = State(
            initialValue: PictureDetailViewModel(
                manager: manager,   
                pictures: pictures,
                initialItem: initialItem,
                autoStartSlideshow: autoStartSlideshow
            )
        )
    }
    
    public var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()
            
            if viewModel.isPlayingSlideshow {
                // Slideshow Mode: Simultaneous cross-dissolve with subtle scale
                ZoomablePicturePageView(
                    manager: viewModel.manager,
                    item: viewModel.currentItem,
                    initialImage: viewModel.slideImageCache[viewModel.currentItem.id] ?? (viewModel.currentItem.id == viewModel.initialItem.id ? viewModel.currentImage : nil),
                    onImageLoaded: { loadedImg in
                        self.viewModel.currentImage = loadedImg
                        self.viewModel.slideImageCache[viewModel.currentItem.id] = loadedImg
                    },
                    onTap: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            viewModel.toggleControls()
                        }
                    }
                )
                .ignoresSafeArea()
                .transition(activeTransition)
                .id(viewModel.currentItem.id)
                .zIndex(1)
                .contentShape(Rectangle())
                .simultaneousGesture(
                    DragGesture(minimumDistance: 25)
                        .onEnded { value in
                            if value.translation.width < -40 {
                                // Swiped left -> Advance to next image
                                withAnimation(.easeInOut(duration: 0.8)) {
                                    goToNext()
                                }
                            } else if value.translation.width > 40 {
                                // Swiped right -> Slide previous in from leading, current out to trailing, then stop slideshow
                                goToPreviousStoppingSlideshowIfNeeded()
                            }
                        }
                )
            } else {
                // Manual Browsing Mode: Interactive 1:1 finger swipe paging ScrollView
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(viewModel.pictures) { pic in
                            ZoomablePicturePageView(
                                manager: viewModel.manager,
                                item: pic,
                                onImageLoaded: { loadedImg in
                                    if pic.id == viewModel.currentItem.id {
                                        self.viewModel.currentImage = loadedImg
                                    }
                                },
                                onTap: {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        viewModel.toggleControls()
                                    }
                                }
                            )
                            .containerRelativeFrame([.horizontal, .vertical])
                            .clipped()
                            .id(pic.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollIndicators(.hidden)
                .scrollPosition(id: Binding<MediaItem.ID?>(
                    get: { viewModel.currentItem.id },
                    set: { newID in
                        if let newID, let match = viewModel.pictures.first(where: { $0.id == newID }) {
                            viewModel.currentItem = match
                        }
                    }
                ))
                .ignoresSafeArea()
            }
        }
        .overlay(alignment: .bottom) {
            // Floating HUD Overlays
            if viewModel.showControls {
                PictureViewerBottomBarView(
                    hasMultiplePictures: viewModel.pictures.count > 1,
                    isPlayingSlideshow: Binding(
                        get: { viewModel.isPlayingSlideshow },
                        set: { _ in viewModel.toggleSlideshow() }
                    ),
                    slideshowInterval: $slideshowInterval,
                    transitionStyle: $transitionStyle,
                    isFavorite: FavoritesManager.shared.isFavorite(viewModel.currentItem),
                    canSaveToCameraRoll: !viewModel.currentItem.isPhotoAsset,
                    isSaving: viewModel.isSaving,
                    currentImage: viewModel.currentImage,
                    currentName: viewModel.currentItem.name,
                    onPrevious: { goToPreviousStoppingSlideshowIfNeeded() },
                    onNext: {
                        viewModel.scheduleAutoHideControls()
                        withAnimation(viewModel.isPlayingSlideshow ? .easeInOut(duration: 0.8) : .default) { goToNext() }
                    },
                    onShowInfo: {
                        viewModel.cancelAutoHideTimer()
                        let targetItem = viewModel.currentItem
                        pendingInfoTask?.cancel()
                        pendingInfoTask = Task { @MainActor in
                            if viewModel.activeMetadata == nil {
                                let metadata = await viewModel.manager.fetchMetadata(for: targetItem)
                                guard !Task.isCancelled else { return }
                                guard viewModel.currentItem.id == targetItem.id else {
                                    pendingInfoTask = nil
                                    viewModel.scheduleAutoHideControls()
                                    return
                                }
                                viewModel.activeMetadata = metadata
                            }
                            guard !Task.isCancelled else { return }
                            pendingInfoTask = nil
                            guard viewModel.currentItem.id == targetItem.id else {
                                viewModel.scheduleAutoHideControls()
                                return
                            }
                            viewModel.showingInfoSheet = true
                        }
                    },
                    onToggleFavorite: {
                        FavoritesManager.shared.toggleFavorite(viewModel.currentItem)
                        viewModel.scheduleAutoHideControls()
                    },
                    onSaveToCameraRoll: {
                        viewModel.cancelAutoHideTimer()
                        isConfirmingSaveToPhotos = true
                    }
                )
                .padding(.bottom, 20)
                .transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            // Visual toast banner when saved to photos
            if let message = viewModel.saveStatusMessage {
                VStack {
                    Spacer().frame(height: 70)
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(theme.playerSecondaryAccent)
                        Text(message)
                            .font(.subheadline.bold())
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(.ultraThinMaterial))
                    .transition(.move(edge: .top).combined(with: .opacity))
                    Spacer()
                }
                .zIndex(20)
            }

            // Floating HUD Overlays
            if viewModel.showControls {
                PictureViewerTopBarView(
                    item: viewModel.currentItem,
                    currentIndex: viewModel.currentIndex,
                    totalCount: viewModel.pictures.count,
                    frameSize: viewModel.activeMetadata?.dimensions,
                    onDismiss: { dismiss() }
                )
                .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .sheet(isPresented: $viewModel.showingInfoSheet) {
            if let meta = viewModel.activeMetadata {
                PictureInfoSheet(metadata: meta, item: viewModel.currentItem)
            } else {
                ProgressView(.Strings.photoViewerReadingMetadata)
                    #if !os(tvOS)
                    .presentationDetents([.medium])
                    #endif
            }
        }
        .onChange(of: viewModel.showingInfoSheet) { _, isPresented in
            if isPresented {
                viewModel.cancelAutoHideTimer()
            } else {
                viewModel.scheduleAutoHideControls()
            }
        }
        .onChange(of: isConfirmingSaveToPhotos) { _, isPresented in
            if isPresented {
                viewModel.cancelAutoHideTimer()
            } else {
                viewModel.scheduleAutoHideControls()
            }
        }
        .onChange(of: slideshowInterval) { _, _ in
            viewModel.scheduleAutoHideControls()
        }
        .onChange(of: transitionStyle) { _, _ in
            viewModel.scheduleAutoHideControls()
        }
        // Automatic Slideshow loop (Resets timer cleanly whenever user swipes or changes picture)
        .task(id: "\(viewModel.isPlayingSlideshow)-\(viewModel.currentItem.id)-\(slideshowInterval)") {
            guard viewModel.isPlayingSlideshow, viewModel.pictures.count > 1 else { return }
            do {
                try await Task.sleep(for: .seconds(slideshowInterval))
            } catch {
                return
            }
            guard viewModel.isPlayingSlideshow && !Task.isCancelled else { return }
            
            // Preload next image into cache before triggering transition to ensure zero-flicker cross-dissolve
            let nextIndex = (viewModel.currentIndex + 1) % viewModel.pictures.count
            let nextItem = viewModel.pictures[nextIndex]
            if viewModel.slideImageCache[nextItem.id] == nil, !nextItem.isVideo {
                if let loaded = await viewModel.manager.downloadImage(for: nextItem) {
                    viewModel.slideImageCache[nextItem.id] = loaded
                }
            }
            guard viewModel.isPlayingSlideshow && !Task.isCancelled else { return }

            withAnimation(.easeInOut(duration: 0.8)) {
                goToNext()
            }
        }
        // Photo loading, EXIF extraction, and prefetching with structured cancellation on photo switch
        .task(id: viewModel.currentItem.id) {
            let targetID = viewModel.currentItem.id
            viewModel.activeMetadata = nil
            viewModel.currentImage = nil
            viewModel.prefetchNext(after: viewModel.currentItem)
            
            await withTaskGroup(of: (isMeta: Bool, meta: PictureEXIFData?, image: UIImage?).self) { group in
                group.addTask {
                    let meta = await viewModel.manager.fetchMetadata(for: viewModel.currentItem)
                    return (true, meta, nil)
                }
                
                if !viewModel.currentItem.isVideo {
                    group.addTask {
                        let img = await viewModel.manager.downloadImage(for: viewModel.currentItem)
                        return (false, nil, img)
                    }
                }
                
                for await result in group {
                    guard !Task.isCancelled, self.viewModel.currentItem.id == targetID else {
                        group.cancelAll()
                        break
                    }
                    if result.isMeta {
                        self.viewModel.activeMetadata = result.meta
                    } else {
                        self.viewModel.currentImage = result.image
                        if let img = result.image {
                            self.viewModel.slideImageCache[targetID] = img
                            MediaCacheManager.shared.linkFolderIcon(
                                img,
                                childPath: self.viewModel.currentItem.path,
                                shareName: self.viewModel.currentItem.shareName,
                                connectionID: self.viewModel.currentItem.connectionID,
                                isVideo: false
                            )
                        }
                    }
                }
            }
        }
        .confirmationDialog(
            .Strings.galleryActionSaveToPhotos,
            isPresented: $isConfirmingSaveToPhotos,
            titleVisibility: .visible
        ) {
            Button(.Strings.galleryActionSaveToPhotos) {
                saveToCameraRoll()
            }
            Button(.Strings.commonCancel, role: .cancel) {}
        } message: {
            Text(.Strings.galleryConfirmSavePhotoMessage(viewModel.currentItem.name))
        }
        .onAppear {
            AppKeyboardDismissal.dismiss()
        }
        .task {
            let warnings = NotificationCenter.default.notifications(
                named: UIApplication.didReceiveMemoryWarningNotification
            )
            for await _ in warnings {
                guard !Task.isCancelled else { break }
                viewModel.handleMemoryWarning()
            }
        }
        .onDisappear {
            pendingPreviousTask?.cancel()
            pendingPreviousTask = nil
            pendingInfoTask?.cancel()
            pendingInfoTask = nil
            viewModel.cancelPrefetch()
            viewModel.cancelAutoHideTimer()
        }
        #if !os(tvOS)
        .background {
            // Hardware Keyboard Shortcuts for iPad and Mac
            Group {
                Button("") { dismiss() }
                    .keyboardShortcut(.escape, modifiers: [])
                Button("") { goToPreviousStoppingSlideshowIfNeeded() }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                Button("") { withAnimation(viewModel.isPlayingSlideshow ? .easeInOut(duration: 0.8) : .default) { goToNext() } }
                    .keyboardShortcut(.rightArrow, modifiers: [])
                Button("") { goToPreviousStoppingSlideshowIfNeeded() }
                    .keyboardShortcut("[", modifiers: [])
                Button("") { withAnimation(viewModel.isPlayingSlideshow ? .easeInOut(duration: 0.8) : .default) { goToNext() } }
                    .keyboardShortcut("]", modifiers: [])
                Button("") { withAnimation { viewModel.toggleSlideshow() } }
                    .keyboardShortcut(.space, modifiers: [])
                Button("") { FavoritesManager.shared.toggleFavorite(viewModel.currentItem) }
                    .keyboardShortcut("f", modifiers: [])
                Button("") {
                    Task {
                        if viewModel.activeMetadata == nil {
                            self.viewModel.activeMetadata = await viewModel.manager.fetchMetadata(for: viewModel.currentItem)
                        }
                        viewModel.showingInfoSheet.toggle()
                    }
                }
                .keyboardShortcut("i", modifiers: [])
            }
            .opacity(0)
            .allowsHitTesting(false)
        }
        #endif
    }
    
    /// Dynamically constructs the transition animation based on user preference and trajectory direction.
    private var activeTransition: AnyTransition {
        let base: AnyTransition
        switch transitionStyle {
        case .slide:
            base = .asymmetric(
                insertion: .move(edge: viewModel.slideDirection == .forward ? .trailing : .leading)
                    .combined(with: .opacity),
                removal: .move(edge: viewModel.slideDirection == .forward ? .leading : .trailing)
                    .combined(with: .opacity)
            )
        case .dissolve:
            base = .asymmetric(
                insertion: .opacity.combined(with: .scale(scale: 1.04)),
                removal: .opacity.combined(with: .scale(scale: 0.96))
            )
        case .kenBurns:
            base = .asymmetric(
                insertion: .opacity.combined(with: .scale(scale: 1.08)),
                removal: .opacity.combined(with: .scale(scale: 0.92))
            )
        }
        return base.animation(.easeInOut(duration: 0.8))
    }
    
    // MARK: - Actions & Navigation Helpers
    
    /// Saves the currently rendered image to the system Photos library with progress feedback and toast banner.
    private func saveToCameraRoll() {
        guard let img = viewModel.currentImage else { return }
        viewModel.isSaving = true
        Task {
            do {
                try await PhotoLibrarySaver.saveImageToPhotos(img)
                withAnimation {
                    viewModel.saveStatusMessage = String(localized: .Strings.gallerySavedToPhotosSingle)
                }
            } catch {
                withAnimation {
                    viewModel.saveStatusMessage = String(localized: .Strings.commonErrorFailedToSave(error.localizedDescription))
                }
            }
            viewModel.isSaving = false
            try? await Task.sleep(for: .seconds(2.5))
            withAnimation {
                viewModel.saveStatusMessage = nil
            }
        }
    }
    
    /// Navigates forward to the next image in the sequence, wrapping to index 0 at the end.
    private func goToNext() {
        pendingPreviousTask?.cancel()
        pendingPreviousTask = nil
        viewModel.advanceToNext()
    }
    
    /// Navigates backward to the previous image in the sequence, wrapping to the last item at the start.
    private func goToPrevious() {
        viewModel.goToPrevious()
    }

    /// Slides to the previous image (arming `.backward` transition for one frame so the outgoing image exits trailing)
    /// and stops the slideshow once the transition completes.
    private func goToPreviousStoppingSlideshowIfNeeded() {
        pendingPreviousTask?.cancel()
        pendingPreviousTask = nil

        guard viewModel.isPlayingSlideshow else {
            withAnimation(.default) {
                goToPrevious()
            }
            return
        }

        viewModel.slideDirection = .backward
        pendingPreviousTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(16))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.35)) {
                goToPrevious()
            } completion: {
                viewModel.stopSlideshow()
            }
            pendingPreviousTask = nil
        }
    }
}
