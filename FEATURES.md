# Fichier - Features Specification

This document provides a comprehensive catalog of all features and capabilities in **Fichier**, detailing network connectivity, browsing, photo viewing, advanced video streaming, audio/subtitles playback, and system integrations.

---

## 📑 Table of Contents
1. [Network Discovery & Connection Management](#1-network-discovery--connection-management)
2. [Media Browsing & Gallery Explorer](#2-media-browsing--gallery-explorer)
3. [Photo Viewer & Slideshow Engine](#3-photo-viewer--slideshow-engine)
4. [Video Player & Streaming Engine](#4-video-player--streaming-engine)
5. [PDF & Document Viewer Engine](#5-pdf--document-viewer-engine)
6. [Playback Options: Audio, Subtitles & Speed](#6-playback-options-audio-subtitles--speed)
7. [System & External Display Integrations](#7-system--external-display-integrations)
8. [Storage, Caching & Performance](#8-storage-caching--performance)
9. [Swift 6 & Concurrency Architecture](#9-swift-6--concurrency-architecture)

---

## 1. Network Discovery & Connection Management

- **Bonjour / mDNS Zero-Config Discovery**:
  - Automatically probes the local area network for Samba and SMB servers (`_smb._tcp`) via Apple's `Network` framework (`NWBrowser`).
  - Discovered hosts are displayed in real time with hostnames and network addresses.
- **Manual Host Connection**:
  - Direct connection to network storage by entering hostname / IP address, port, share name, and credentials.
  - Supports guest/anonymous access as well as authenticated access.
- **Secure Keychain Storage (`SMBPasswordStore`)**:
  - Credentials (usernames and passwords) are securely stored in the Keychain Services API via `FichierKit.SMBPasswordStore`.
  - Credentials persist securely across device restarts without plain-text exposure.
- **Multiple Server & Share Mounting**:
  - Seamlessly switch between different mounted SMB shares and storage partitions on the fly.
  - Remembers recent connections for instant one-tap reconnect.
- **Local Photo Library Mode (`PhotoLibraryActor`)**:
  - Seamless toggle between remote SMB shares and the device's local Apple Photos library (`PHPhotoLibrary`).

---

## 2. Media Browsing & Gallery Explorer

- **Hierarchical Sidebar Tree Navigation**:
  - Recursive folder directory tree (`SidebarFolderTreeView` and `FolderTreeNodeView`) for deep directory structures.
  - Collapsible/expandable nodes showing directory hierarchy and nested file counts.
  - Automatic expansion of ancestor nodes to synchronize tree state with selected gallery paths.
- **Parent Folder Navigation**:
  - Blue-tinted parent folder button (`arrow.up.folder`) located at the first position in the gallery toolbar to immediately traverse up to the parent directory.
  - Automatically disabled at the root level of SMB shares, local storage, and the Photos library to eliminate layout jitter.
- **Dual Presentation Modes (`ViewMode`)**:
  - **Grid View**: Multi-column visual gallery optimized for quick thumbnail scanning.
  - **List View**: Detailed row-based layout displaying filename, file size, modified date, and media format.
- **Pinch-to-Resize Grid Density (`GridSize`)**:
  - Interactive pinch gestures seamlessly transition between **Small**, **Medium**, and **Large** tile densities.
- **Sorting & Filtering Engine**:
  - **Filters**: *All Media*, *Photos Only*, *Videos Only*, *Documents Only*, or *Favorites*.
  - **Sorting**: Order files by *Name*, *Date Modified*, or *File Size* in *Ascending* or *Descending* order.
- **Visual Badges & Type Indicators**:
  - Distinctive badges on gallery cells: Color-coded video format capsules displaying the container type (MKV in purple, MP4 in blue, MOV in cyan, AVI in orange, WebM in green, WMV in amber, FLV in red, TS in mint) paired with watch-progress rings and completion checkmarks (`VideoFormatStyle`), **GIF** tags for animated media, and bright red **PDF** badges for documents.
- **Non-Blocking Thumbnail Failure & Playback Fallback (`MediaThumbnailView`)**:
  - Resilient thumbnail failure handling: when a preview cannot be decoded, displays a non-interactive centered placeholder with a direct "Play Video" prompt (`allowsHitTesting(false)`).
  - Tapping anywhere on the cell surface immediately opens and plays the video, eliminating touch interception bugs.
  - A compact, dedicated retry button is neatly isolated in the top-leading corner for manual preview regeneration without blocking playback.
- **Multi-Selection & Batch Operations (`MediaSelectionBottomBar`)**:
  - Tap "Select" to enter multi-select mode.
  - Batch export to Apple Photos or share via system share sheet.
- **Scroll Performance & Cancellation**:
  - **0ms Immediate Scrolling**: In-memory `NSCache` provides instant thumbnail rendering on ProMotion (120Hz) displays.
  - **150ms Scroll Debounce**: Avoids unnecessary server requests during rapid scrolling.
  - **Active Scroll Cancellation**: Disappearing grid cells cancel in-flight SMB thumbnail decode tasks immediately, preserving network bandwidth.

---

## 3. Photo Viewer & Slideshow Engine

- **High-Fidelity Zoom & Pan (`ZoomableImageView`)**:
  - `UIScrollView`-backed rendering engine supporting pinch-to-zoom, pan, and double-tap zoom to 1:1 pixel rendering.
  - Smooth deceleration and physics-based inertia.
- **Fluid Paging & Background Prefetching**:
  - Horizontal swipe pagination between images in the current album.
  - Asynchronous background prefetching caches preceding and succeeding images to eliminate loading lag.
- **Automated Slideshow Mode**:
  - Hands-free slideshow playback with customizable transition intervals (**2s, 3s, 5s, 10s, 15s, 30s**).
  - Configurable visual transition styles: *Slide*, *Dissolve*, and *Ken Burns* motion.
- **On-Demand EXIF Inspector (`PictureInfoSheet`)**:
  - Extracts camera metadata on the fly via `ImageIO` without downloading the full image file:
    - Camera Make & Model
    - Lens Model & Focal Length
    - Exposure Time (Shutter Speed) & Aperture (f-number)
    - ISO Sensitivity
    - Image Dimensions & File Size
    - Date and Time of Capture
- **Animated Media Decoding**:
  - Full playback support for animated **GIF** and animated **WebP** formats via frame-by-frame `ImageIO` decoding.
- **Decoupled Liquid Glass HUD Architecture (`PictureViewerTopBarView`, `PictureViewerBottomBarView`)**:
  - **Top Bar**: Floating liquid glass layout placing the close button on its own isolated spot at the top-leading corner, paired with a metadata capsule displaying filename, item counter (`X of Y`), and formatted file size.
  - **Bottom Toolbar**: Sleek single-row liquid glass action pill hosting slideshow play/pause, duration & style menu, EXIF inspector, favorites toggle, Camera Roll export, and native ShareLink, flanked by full-height previous/next chevrons.
  - **Single-Tap HUD Toggle**: Tapping anywhere on the image canvas smoothly toggles all HUD controls with animation (`easeInOut(duration: 0.2)`).
- **Export & Sharing**:
  - Export pictures directly to iOS Camera Roll with permission management.
  - Share via native `UIActivityViewController` / `ShareLink`.

---

## 4. Video Player & Streaming Engine

- **Hybrid Dual-Engine Architecture (`FichierKit.PlayerEngine`)**:
  - Automatically identifies whether a media file is native to Apple (`.mp4`, `.mov`, `.m4v`, `.3gp`) or an extended open format (`.mkv`, `.avi`, `.webm`, `.flv`, `.wmv`, `.ts`, `.ogv`, `.rm`, etc.).
  - **Native Engine (`FichierKit.AVPlayerEngine`)**: Powered by `AVFoundation` with `AVPlayer` and hardware acceleration for standard Apple-supported codecs (H.264, HEVC, ProRes, AAC, ALAC).
  - **Extended Engine (`FichierKit.TVVLCPlayerEngine`)**: Powered by VideoLAN `VLCKit` (LibVLC) for wide open-format container and codec compatibility (VP8, VP9, Vorbis, AC-3, E-AC-3, DTS, TrueHD, ASS/SSA subtitles).
  - **Unified Canvas (`VideoPlayerCanvasView`)**: Seamlessly switches between `CustomVideoPlayerRepresentable` (AVPlayerLayer) and `VLCPlayerCanvasRepresentable` (UIView drawable) with 0 UI divergence for controls, gestures, scrubbing, and timeline updates.
- **Pure Swift 6 HTTP Loopback Streaming (`FichierKit.SMBStreamingServer`)**:
  - Runs a lightweight loopback HTTP server on `127.0.0.1` powered by Apple's `Network` framework (`NWListener`).
  - Bridges LibVLC's HTTP stream client to the async `SMBClientProtocol.readMediaRange` interface without downloading or staging the media file on disk.
  - Automatically translates HTTP `Range: bytes=start-end` headers into SMB range fetches with persistent connection reuse and structured task cancellation.
- **Decoupled Architecture (Video Player 2.0)**:
  - **Playback Controller (`VideoPlayerController`)**: `@Observable @MainActor` coordinator managing engine lifecycle, SMB range streaming, periodic time observation, volume/mute state, and audio session configuration.
  - **Explicit State Machine (`FichierKit.PlayerPlaybackState`)**: Strict `Sendable` enum (`.idle`, `.loading`, `.buffering`, `.playing`, `.paused`, `.failed`) preventing race conditions and contradictory playback flags.
  - **Seek Coordinator (`VideoSeekCoordinator`)**: Dedicated seeking pipeline isolating generational seek invalidation (`seekGeneration`), adaptive keyframe snapping (0.5s–1.5s), 100ms throttle pacing, 250ms stationary frame debounce, and 2.5s watchdog protection.
  - **Single-Responsibility View Layer**: Decoupled into `VideoPlayerCanvasView`, `VideoPlayerHUDView`, `VideoPlayerTopBarView`, `VideoPlayerCenterControlsView`, `VideoPlayerBottomBarView`, `VideoPlayerToastBannerView`, and a lightweight container `VideoDetailView`. High-frequency time observer ticks (2 Hz) only invalidate the timeline progress bar rather than re-evaluating the video canvas or HUD.
- **Progressive Byte-Range SMB Streaming**:
  - Custom `AVAssetResourceLoaderDelegate` (`SMBAVAssetResourceLoaderDelegate`) intercepts AVFoundation streaming queries and fetches raw byte ranges directly from the SMB server over TCP port 445.
  - Instant playback startup for large files (including 50GB+ 4K HDR videos) without downloading the complete file.
- **Instant Local File Playback**:
  - Detects if a video is already stored in local cache and plays directly from file storage with 0ms buffering.
- **Full-Screen Swipe Gesture Seeking**:
  - Direct horizontal swipe anywhere on the video screen to scrub forward or backward.
  - **Adaptive Duration Sensitivity**: Automatically scales seeking sensitivity based on video length (> 1 hour = 2.0×, > 10 min = 1.0×, shorter = 0.5×).
- **Stationary Exact-Frame Preview**:
  - Pausing finger movement without releasing touch initiates a zero-tolerance seek (`toleranceBefore: .zero, toleranceAfter: .zero`), rendering the exact target frame on screen for precise scrubbing inspection.
- **Interactive Timeline Bar (`VideoTimelineBar`)**:
  - Draggable scrubber knob with live elapsed time indicator.
  - Tap the duration label to toggle between total video duration and remaining time countdown (`-MM:SS`).
- **Video Seeking & Scrubbing Workflow**:
  - Comprehensive 6-stage lifecycle managing touch input, live preview, SMB range requests, generational seek invalidation, and playback resumption without state corruption:

```mermaid
flowchart TD
    subgraph Inputs["1. Seeking Triggers"]
        A1["Timeline Bar Scrubbing<br/>(Drag on VideoTimelineBar)"]
        A2["Timeline Bar Jump<br/>(Tap on VideoTimelineBar)"]
        A3["Screen Swipe Scrubbing<br/>(Horizontal drag on video)"]
        A4["Relative Jump<br/>(Keyboard arrows or +/-10s buttons)"]
    end

    subgraph StateCapture["2. State Capture & Pause"]
        B1["Capture Initial State<br/>wasPlaying = (status != .paused) || isPlaying"]
        B2{"Is continuous drag<br/>scrubbing?"}
        B3["Pause AVPlayer temporarily<br/>(Mute audio & save bandwidth)"]
        B4["Keep playing state<br/>(Direct seek without pause)"]
    end

    subgraph LiveScrub["3. Live Frame Scrubbing Pipeline"]
        C1["requestLiveFrameSeek(target)"]
        C2["Calculate Adaptive Tolerance<br/>(&lt;1s: 0.5s | &lt;5s: 1.5s | &gt;5s: inf)"]
        C3["Pacing Gate<br/>(100ms throttle & 250ms stationary hold)"]
        C4["executeLiveSeek(targetCM, tolerance)"]
    end

    subgraph Commit["4. Seek Finalization (finishSeeking)"]
        D1["Cancel Pending Scrub Tasks"]
        D2["Increment seekGeneration<br/>(Invalidates stale in-flight seeks)"]
        D3{"resumePlaying<br/>true?"}
        D4["Tolerance: 1.0s (Fast I-frame snap)<br/>Set isFinishingSeek = true<br/>Set isPlaying = true<br/>Trigger player.play()<br/>Show buffering spinner"]
        D5["Tolerance: .zero (Exact frame inspection)<br/>Leave player paused<br/>isPlaying = false"]
        D6["Dispatch player.seek(targetCM, tolerance)"]
    end

    subgraph Network["5. SMB Network Layer"]
        E1["AVAssetResourceLoaderDelegate"]
        E2["SMBClientActor.fetchMediaRange<br/>(512 KB streaming chunks)"]
        E3["2.0s Pre-buffer Target<br/>(preferredForwardBufferDuration)"]
    end

    subgraph Resumption["6. Playback Synchronization"]
        F1["Seek Completion Callback"]
        F2{"thisGeneration ==<br/>seekGeneration?"}
        F3["Ignore obsolete seek"]
        F4["Release isFinishingSeek lock<br/>Cancel 2.5s watchdog"]
        F5{"resumePlaying<br/>true?"}
        F6["Confirm player.play()<br/>Ensure isPlaying = true"]
        F7["timeControlStatus reaches .playing<br/>Dismiss buffering spinner<br/>Schedule controls auto-hide (3.5s)"]
    end

    A1 --> B1
    A2 --> B1
    A3 --> B1
    A4 --> B1
    B1 --> B2
    B2 -- "Yes (Timeline/Swipe Drag)" --> B3
    B2 -- "No (Tap / Relative Skip)" --> B4

    B3 --> C1
    C1 --> C2 --> C3 --> C4
    C4 -.->|"User moves finger"| C1

    C4 -- "Finger lifted (onEnded)" --> D1
    B4 --> D1
    D1 --> D2 --> D3
    D3 -- "Yes" --> D4 --> D6
    D3 -- "No" --> D5 --> D6

    D6 --> E1 --> E2 --> E3 --> F1

    F1 --> F2
    F2 -- "No (Superseded)" --> F3
    F2 -- "Yes" --> F4 --> F5
    F5 -- "Yes" --> F6 --> F7
    F5 -- "No" --> F7
```
- **Continuous Playlist Navigation**:
  - Automatically advances to the next video in the folder upon playback completion.
  - **Smart EOF Rewind**: If a restored video reaches the end within 2 seconds of opening, it automatically rewinds to 0:00 rather than skipping ahead.
- **Persistent Playback History & Resume (`VideoPlaybackStore`)**:
  - Automatically saves the user's playback position to disk.
  - Automatically prompts to resume playback if position > 3 seconds.
  - Displays a floating toast banner showing *"Resumed at MM:SS"* with a one-tap **Restart** button to return to the beginning.
  - Automatically marks videos as finished once watched past 90% or within the final 4 seconds.
- **Two-Finger Tap**:
  - Double-finger tap anywhere on the video player triggers immediate play/pause with tactile haptic feedback (`UIImpactFeedbackGenerator`).
- **Smart Auto-Hide Controls**:
  - Custom controls automatically fade out after 3.5 seconds of inactivity.
  - Auto-hide timer is intelligently suppressed while scrubbing, buffering, or paused.
- **Error Recovery & Stall Detection**:
  - Automatic detection of network drops or decode errors (`AVPlayerItem.failedToPlayToEndTimeNotification`) with an error message and a dedicated **Retry** button.

---

## 5. PDF & Document Viewer Engine

- **Dual Presentation Modes**:
  - **Single Page Continuous Scroll Mode (`PDFKitRepresentedView`)**:
    - Hardware-accelerated vector document rendering via Apple's `PDFKit` (`PDFView`).
    - Seamless continuous vertical page flow (`.singlePageContinuous`, `.vertical`) with auto-scaling to device width (`autoScales = true`).
    - Native gesture support for pinch-to-zoom and multi-level zoom without vector quality degradation.
  - **Two-Page Book View Mode (`PDFSpreadPageView`, `PDFSpread`)**:
    - Dual-page spread display rendered side-by-side using high-precision vector canvas views (`PDFPageCanvasView`, `PDFPageCanvasRepresentable`).
    - Interactive 1:1 finger swipe carousel (`TabView` with `.page(indexDisplayMode: .never)`), matching the fluid feel of `PictureDetailView`.
    - Spread builder algorithm (`PDFSpread.buildSpreads`) pairing pages into spreads with an optional **First Page as Cover** toggle (`displaysAsBook`).
    - Multi-page dynamic spread indicator: displays `Pages X–Y of Z` (or `Page 1 of Z` for cover) in a glassmorphic bottom pill.
- **Leading-Edge Thumbnail Navigation (`PDFLeadingThumbnailSidebarView`, `PDFThumbnailItemCell`)**:
  - Vertically scrolling glassmorphic sidebar floating along the leading (left) edge.
  - Asynchronously renders crisp thumbnails for each page via `PDFPage.thumbnail(of:for:)`.
  - Automatically synchronizes scroll position to center the active page thumbnail as the user swipes or scrolls (`ScrollViewReader`).
  - Active page or spread is visually highlighted with a vibrant blue outline and rounded indicator ring.
  - Direct tap-to-navigate with tactile haptic feedback (`UISelectionFeedbackGenerator`).
- **Persistent Reading Mode & Preferences**:
  - Reading mode selection (`isBookMode`) and cover page preference (`displaysAsBook`) automatically persist across app launches and document changes via `@AppStorage` (`pdf_is_book_mode`, `pdf_displays_as_book`).
  - Dedicated **PDF Reader** section in global app settings (`AppSettingsView`) allowing users to configure default presentation mode and cover layout.
- **Dynamic Glassmorphic HUD & Controls (`PDFDetailView`)**:
  - **Top Bar**: Semi-transparent dark gradient bar displaying filename, file size, live page/spread indicator, reading mode quick-toggle menu, favorite bookmarking toggle, and close button.
  - **Centered Bottom Pill**: Minimalist glassmorphic capsule displaying live page status (`Page X of Y` or `Pages X–Y of Z`).
  - **Single-Tap HUD Toggle**: Tapping anywhere on the document canvas smoothly toggles all controls and sidebars with animation (`easeInOut(duration: 0.2)`).
- **Full Keyboard Navigation**:
  - `b`: Toggle between Single Page and Book View modes.
  - `←` / `→`: Navigate to previous / next page or spread.
  - `Esc`: Dismiss the viewer.
- **Native Document Export & Sharing**:
  - Direct integration with native `ShareLink` allowing one-tap AirDrop, Mail, or Files export of cached PDF files.
- **On-Demand Progressive SMB Caching**:
  - Remote documents download atomically to a dedicated local directory (`SMBDocuments`) using temporary file staging (`.part`) to avoid corrupt cache states.
  - Centered visual progress ring displaying live percentage completion and downloaded byte count.
  - Once cached, future opens load instantly with zero network roundtrips.
- **Master First-Page Thumbnail Generation**:
  - Generates high-fidelity 440px first-page previews upon first discovery, cached in `MediaCacheManager` for 0ms gallery grid rendering.

---

## 6. Playback Options: Audio, Subtitles & Speed

- **In-App Volume Control (`VideoVolumeBar`)**:
  - Custom draggable volume slider with live level feedback.
  - One-tap mute/unmute button featuring dynamic speaker wave glyphs (muted, low, medium, high).
- **Multi-Track Audio Selection**:
  - Lists and switches between alternate embedded audio streams and language tracks via the settings menu.
- **Embedded Subtitles Support (`VideoTrackManager`)**:
  - Discovers all embedded legible text subtitle streams with an "Off" toggle.
  - Live subtitle text extraction rendering high-contrast, shadowed subtitle overlays directly above player controls.
- **Variable Playback Speed**:
  - Selectable playback rates: **0.5×**, **0.75×**, **1.0×**, **1.25×**, **1.5×**, and **2.0×**.
  - Selected playback rate automatically persists when advancing to subsequent playlist videos.

---

## 7. System & External Display Integrations

- **Picture-in-Picture (PiP)**:
  - Native PiP powered by `AVPictureInPictureController`.
  - Floating PiP window allows continuous video playback while navigating elsewhere or using other iOS apps.
  - Player teardown is safely bypassed when PiP is active.
- **AirPlay Streaming (`AirPlayButtonView`)**:
  - Integrated native `AVRoutePickerView` for wireless video and audio casting to Apple TV and AirPlay 2-compatible receivers.
  - Save remote SMB videos directly into the iOS Camera Roll with real-time progress indicators and confirmation toasts.
- **Native Share Sheet**:
  - Share cached videos and media files using Apple's standard system share sheet.
- **Favorites Integration**:
  - Persistent favorite bookmarking synchronized with `FavoritesManager`.

---

## 8. Storage, Caching & Performance

- **Two-Tier Cache Architecture**:
  - **Thread-Safe Memory Cache (`ThreadSafeMemoryCache`)**: Fast LRU in-memory RAM cache with `@unchecked Sendable` isolation over `NSCache` for immediate scrolling and instantaneous UI updates.
  - **Standardized Master Disk Cache (`MediaCacheManager`)**: Persistent disk cache standardizing on a single 440px master HEIC thumbnail dimension (`standardThumbnailDimension`) to eliminate redundant re-encodings across grid sizes, with background FIFO eviction (thumbnails 300 MB, videos 2 GB, documents 1 GB, reduced automatically on low disk space; stale `.part` downloads are purged during the same sweep) and one-tap manual cache clearing.
  - **Persisted Media Details (`MediaDetailStore`, `MediaDetailDiskStore`)**: Durations, image resolutions and page counts are cached in memory and persisted to disk (debounced, capped at 5,000 entries) so folder re-entries do not re-probe over SMB.
- **Extended Video Thumbnailing (`FichierKit.VLCVideoThumbnailActor`, `FichierKit.VLCVideoThumbnailSession`)**:
  - Full thumbnail frame extraction for open containers and non-Apple codecs (`.mkv`, `.avi`, `.webm`, `.flv`, `.wmv`, `.ts`, `.ogv`, etc.) powered by VLCKit (`VLCMediaThumbnailer`).
  - Serialized actor execution prevents memory spikes and LibVLC thread contention, with watchdog timeouts preventing hangs on corrupt files.
  - Seamlessly bridges loopback HTTP streaming (`FichierKit.SMBStreamingServer`) to extract keyframes directly from remote SMB shares on demand.
- **Actor-Isolated SMB Concurrency (`FichierKit.AMSMB2Client` & `SMBClientActor`)**:
  - Encapsulates C-based SMB protocol engine (`libsmb2`) within a dedicated Swift Actor to guarantee absolute thread safety without deadlocks or race conditions.
- **Concurrency Throttling (`FichierKit.SMBVideoThumbnailLimiter`)**:
  - Prevents network saturation by limiting concurrent video thumbnail generation requests (1 for SMB, 2 for local), ensuring the SMB socket remains responsive for active playback.

---

## 9. Swift 6 & Concurrency Architecture

- **Modern Swift Concurrency**:
  - Built using `actor`, `async/await`, `Task`, `@MainActor`, and `Sendable`, with `FichierResourceLoaderQueue` isolated strictly for `AVAssetResourceLoader.setDelegate(_:queue:)` (which has no async Apple API).
- **Strict Single Definition Rule**:
  - Every Swift `struct`, `class`, `actor`, and `enum` resides in its own dedicated source file (**131** `fichier` files, **85** `FichierTV` files, and **137** `FichierKit` library source files).
