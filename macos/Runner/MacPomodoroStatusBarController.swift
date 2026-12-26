
import Cocoa
import SwiftUI
import FlutterMacOS
import QuartzCore
import Carbon
import CoreAudio
import CoreServices
import Darwin
import SQLite3
import QuickLook
import QuickLookThumbnailing
import QuickLookUI
import PDFKit
import UniformTypeIdentifiers
import Vision


private let islandVisibilityHotKeySignature: OSType = 0x43445449 // "CDTI"
private let islandVisibilityHotKeyID: UInt32 = 1
private let islandExpansionAnimation = Animation.timingCurve(
    0.22, 0.72, 0.18, 1.0,
    duration: 0.50
)
private let islandCollapseAnimation = Animation.timingCurve(
    0.40, 0.0, 0.60, 1.0,
    duration: 0.36
)
private let islandExpansionDuration: TimeInterval = 0.50
private let islandCollapseDuration: TimeInterval = 0.36
private let macCompactLyricsHeight: CGFloat = 24
private let macCompactMediaRotationPeriod: TimeInterval = 9
private let macCompactMediaRotationDuration: TimeInterval = 3

private struct MacLyricLine: Identifiable, Equatable {
    let timestamp: Double
    let text: String

    var id: String {
        "\(Int(timestamp * 1000)):\(text)"
    }
}

private struct MacMarqueeText: View {
    let text: String
    let fontSize: CGFloat
    let foregroundColor: Color
    let scrollProgress: CGFloat?

    private let gap: CGFloat = 28
    private let scrollSpeed: CGFloat = 26
    @State private var isScrolling = false

    init(
        text: String,
        fontSize: CGFloat,
        foregroundColor: Color,
        scrollProgress: CGFloat? = nil
    ) {
        self.text = text
        self.fontSize = fontSize
        self.foregroundColor = foregroundColor
        self.scrollProgress = scrollProgress
    }

    var body: some View {
        GeometryReader { geometry in
            let availableWidth = max(geometry.size.width, 0)
            let contentWidth = measuredTextWidth
            let needsScrolling = contentWidth > availableWidth + 0.5

            ZStack(alignment: .leading) {
                if needsScrolling {
                    if let scrollProgress = scrollProgress {
                        label
                            .offset(
                                x: -max(contentWidth - availableWidth, 0)
                                    * min(max(scrollProgress, 0), 1)
                            )
                        .animation(.linear(duration: 0.5), value: scrollProgress)
                    } else {
                        marqueeContent(
                            offset: isScrolling ? -(contentWidth + gap) : 0
                        )
                            .animation(
                                .linear(
                                    duration: max(
                                        2.0,
                                        Double(contentWidth + gap) / Double(scrollSpeed)
                                    )
                                )
                                .repeatForever(autoreverses: false),
                                value: isScrolling
                            )
                    }
                } else {
                    label
                }
            }
            .frame(width: availableWidth, alignment: .leading)
            .clipped()
            .onAppear {
                isScrolling = needsScrolling
            }
            .onChange(of: needsScrolling) { value in
                isScrolling = value
            }
        }
        .frame(height: fontSize + 4)
    }

    private func marqueeContent(offset: CGFloat) -> some View {
        HStack(spacing: gap) {
            label
            label
        }
        .offset(x: offset)
    }

    private var label: some View {
        Text(text)
            .font(.system(size: fontSize, weight: .medium))
            .foregroundColor(foregroundColor)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    private var measuredTextWidth: CGFloat {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: fontSize, weight: .medium)
        ]
        return ceil((text as NSString).size(withAttributes: attributes).width)
    }
}

private struct MacIslandTodoSummary: Identifiable, Equatable {
    let id: String
    let title: String
    let dueMs: Int64
    let isDateOnly: Bool
    let groupName: String
}

fileprivate struct MacClipboardBrowser: Identifiable, Equatable {
    let id: String
    let name: String
    let applicationURL: URL
}

private struct MacNowPlayingSnapshot {
    var sourceBundleIdentifier = ""
    var trackIdentifier = ""
    var title = ""
    var artist = ""
    var album = ""
    var artwork: NSImage?
    var duration: Double = 0
    var elapsedTime: Double = 0
    var playbackRate: Double = 0
    var updatedAt = Date()
    var isPlaying = false
    var sourceStartedAt: Date?
    var lyrics: [MacLyricLine] = []

    var isAvailable: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// 读取系统当前媒体会话。MediaRemote 没有公开 SDK，因此全部符号都在
/// 运行时按需解析；系统删除或拒绝这些能力时，灵动岛只是不显示媒体卡片。
private final class MacNowPlayingMonitor {
    private typealias InfoCallback = @convention(block) (CFDictionary?) -> Void
    private typealias PlayingCallback = @convention(block) (Bool) -> Void
    private typealias GetInfoFunction = @convention(c) (
        DispatchQueue,
        @escaping InfoCallback
    ) -> Void
    private typealias GetPlayingFunction = @convention(c) (
        DispatchQueue,
        @escaping PlayingCallback
    ) -> Void
    private typealias RegisterFunction = @convention(c) (DispatchQueue) -> Void
    private typealias SendCommandFunction = @convention(c) (UInt32, CFDictionary?) -> Void

    private struct NeteaseArtist: Decodable {
        let name: String
    }

    private struct NeteaseAlbum: Decodable {
        let name: String
        let picUrl: String?
        let cover: String?
    }

    private struct NeteaseTrack: Decodable {
        let id: String
        let name: String
        let duration: Double?
        let artists: [NeteaseArtist]
        let album: NeteaseAlbum?
    }

    private struct NeteaseLyricSection: Decodable {
        let lyric: String
    }

    private struct NeteaseLyricResponse: Decodable {
        let lrc: NeteaseLyricSection?
        let tlyric: NeteaseLyricSection?
    }

    private struct LrclibLyricResponse: Decodable {
        let syncedLyrics: String?
    }

    private struct NeteaseTrackRecord {
        let track: NeteaseTrack
        let playedAt: Date
    }

    private struct SystemPlaybackState: Decodable {
        let bundleIdentifier: String
        let title: String
        let artist: String
        let album: String
        let duration: Double
        let elapsedTime: Double
        let playbackRate: Double
    }

    private var frameworkHandle: UnsafeMutableRawPointer?
    private var getInfo: GetInfoFunction?
    private var getPlaying: GetPlayingFunction?
    private var registerNotifications: RegisterFunction?
    private var sendCommandFunction: SendCommandFunction?
    private var observers: [NSObjectProtocol] = []
    private var didRegisterMediaRemoteNotifications = false
    private var onChange: ((MacNowPlayingSnapshot) -> Void)?
    private var currentSnapshot = MacNowPlayingSnapshot()
    private var optimisticPlaybackState: (
        trackIdentifier: String,
        isPlaying: Bool,
        expiresAt: Date
    )?
    private let lifecycleLock = NSLock()
    private var started = false
    private var refreshSequence = 0
    private var lastRefreshStartedAt: TimeInterval = 0
    private var pollingTimer: Timer?
    private var activeURLTasks: [UUID: URLSessionDataTask] = [:]
    #if DEBUG
    private var lastLoggedFallbackTitle = ""
    private var didLogSystemPlaybackPosition = false
    private var didLogSystemPlaybackFailure = false
    #endif
    private let fallbackQueue = DispatchQueue(
        label: "com.junpgle.countdowntodo.now-playing-fallback",
        qos: .utility
    )
    private let artworkCache = NSCache<NSURL, NSImage>()
    private var lyricCache: [String: [MacLyricLine]] = [:]
    private var lyricRequestsInFlight: [String: Int] = [:]
    private var lyricRetryAfter: [String: Date] = [:]

    func start(onChange: @escaping (MacNowPlayingSnapshot) -> Void) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.start(onChange: onChange)
            }
            return
        }
        self.onChange = onChange
        guard activateMonitoring() else {
            refresh()
            return
        }

        let path = "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote"
        if frameworkHandle == nil, let handle = dlopen(path, RTLD_NOW) {
            frameworkHandle = handle
            getInfo = loadSymbol("MRMediaRemoteGetNowPlayingInfo", from: handle)
            getPlaying = loadSymbol(
                "MRMediaRemoteGetNowPlayingApplicationIsPlaying",
                from: handle
            )
            registerNotifications = loadSymbol(
                "MRMediaRemoteRegisterForNowPlayingNotifications",
                from: handle
            )
            sendCommandFunction = loadSymbol("MRMediaRemoteSendCommand", from: handle)
        }

        if getInfo != nil {
            if !didRegisterMediaRemoteNotifications {
                registerNotifications?(.main)
                didRegisterMediaRemoteNotifications = true
            }
            let names = [
                "kMRMediaRemoteNowPlayingInfoDidChangeNotification",
                "kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
                "kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
            ]
            observers = names.map { rawName in
                NotificationCenter.default.addObserver(
                    forName: Notification.Name(rawName),
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    self?.refresh()
                }
            }
        }

        // MediaRemote 会主动通知 Apple Music 等播放器；网易云 3.x 在部分
        // macOS 版本不会注册系统媒体会话，因此用低频轮询刷新兼容数据。
        let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        pollingTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        refresh(force: true)
    }

    func stop() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.stop() }
            return
        }
        guard deactivateMonitoring() else { return }

        pollingTimer?.invalidate()
        pollingTimer = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        onChange = nil
        currentSnapshot = MacNowPlayingSnapshot()
        optimisticPlaybackState = nil
        lyricCache.removeAll()
        lyricRetryAfter.removeAll()
        lyricRequestsInFlight.removeAll()
        artworkCache.removeAllObjects()

        let requests = Array(activeURLTasks.values)
        activeURLTasks.removeAll()
        requests.forEach { $0.cancel() }
    }

    private func activateMonitoring() -> Bool {
        lifecycleLock.lock()
        defer { lifecycleLock.unlock() }
        guard !started else { return false }
        started = true
        refreshSequence += 1
        return true
    }

    private func deactivateMonitoring() -> Bool {
        lifecycleLock.lock()
        defer { lifecycleLock.unlock() }
        guard started else { return false }
        started = false
        refreshSequence += 1
        return true
    }

    private func nextRefreshSequence() -> Int? {
        lifecycleLock.lock()
        defer { lifecycleLock.unlock() }
        guard started else { return nil }
        refreshSequence += 1
        return refreshSequence
    }

    private func invalidateCurrentRefreshes() {
        lifecycleLock.lock()
        defer { lifecycleLock.unlock() }
        guard started else { return }
        refreshSequence += 1
    }

    private func isMonitoring() -> Bool {
        lifecycleLock.lock()
        defer { lifecycleLock.unlock() }
        return started
    }

    private func isCurrent(sequence: Int) -> Bool {
        lifecycleLock.lock()
        defer { lifecycleLock.unlock() }
        return started && refreshSequence == sequence
    }

    private func startURLTask(_ task: URLSessionDataTask, id: UUID) {
        assert(Thread.isMainThread)
        guard isMonitoring() else {
            task.cancel()
            return
        }
        activeURLTasks[id] = task
        task.resume()
    }

    private func finishURLTask(id: UUID) {
        let removeTask: () -> Void = { [weak self] in
            _ = self?.activeURLTasks.removeValue(forKey: id)
        }
        if Thread.isMainThread {
            removeTask()
        } else {
            DispatchQueue.main.async(execute: removeTask)
        }
    }

    private func finishLyricRequest(_ key: String, sequence: Int) {
        assert(Thread.isMainThread)
        guard lyricRequestsInFlight[key] == sequence else { return }
        lyricRequestsInFlight.removeValue(forKey: key)
    }

    func refresh(force: Bool = false) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.refresh() }
            return
        }
        guard isMonitoring() else { return }
        let now = Date().timeIntervalSinceReferenceDate
        guard force || now - lastRefreshStartedAt >= 0.5 else { return }
        lastRefreshStartedAt = now
        guard let sequence = nextRefreshSequence() else { return }
        guard let getInfo = getInfo else {
            refreshSystemPlaybackOrNetease(sequence: sequence)
            return
        }
        let callback: InfoCallback = { [weak self] rawInfo in
            guard let self = self, self.isCurrent(sequence: sequence) else { return }
            let info = (rawInfo as NSDictionary?) as? [String: Any] ?? [:]
            let title = self.stringValue(info["kMRMediaRemoteNowPlayingInfoTitle"])
            guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                self.refreshSystemPlaybackOrNetease(sequence: sequence)
                return
            }

            let artist = self.stringValue(info["kMRMediaRemoteNowPlayingInfoArtist"])
            let album = self.stringValue(info["kMRMediaRemoteNowPlayingInfoAlbum"])
            let duration = self.doubleValue(info["kMRMediaRemoteNowPlayingInfoDuration"])
            let elapsed = self.doubleValue(info["kMRMediaRemoteNowPlayingInfoElapsedTime"])
            let rate = self.doubleValue(info["kMRMediaRemoteNowPlayingInfoPlaybackRate"])
            let timestamp = info["kMRMediaRemoteNowPlayingInfoTimestamp"] as? Date ?? Date()
            let artworkData = info["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data
            let artwork = artworkData.flatMap(NSImage.init(data:))

            let deliver: (Bool) -> Void = { [weak self] isPlaying in
                let applySnapshot = { [weak self] in
                    guard let self = self, self.isCurrent(sequence: sequence) else { return }
                    let snapshot = MacNowPlayingSnapshot(
                        trackIdentifier: "\(title)\u{001F}\(artist)",
                        title: title,
                        artist: artist,
                        album: album,
                        artwork: artwork,
                        duration: max(0, duration),
                        elapsedTime: max(0, elapsed),
                        playbackRate: rate,
                        updatedAt: timestamp,
                        isPlaying: isPlaying
                    )
                    self.publish(snapshot, sequence: sequence)
                    self.loadAppleMusicLyricsIfNeeded(
                        for: snapshot,
                        sequence: sequence
                    )
                }
                if Thread.isMainThread {
                    applySnapshot()
                } else {
                    DispatchQueue.main.async(execute: applySnapshot)
                }
            }

            if let getPlaying = self.getPlaying {
                let playingCallback: PlayingCallback = { isPlaying in
                    deliver(isPlaying)
                }
                getPlaying(.main, playingCallback)
            } else {
                deliver(rate > 0)
            }
        }
        getInfo(.main, callback)
    }

    /// MediaRemote 在新系统上可能拒绝第三方读取。先尝试读取系统媒体状态，
    /// 再尝试 Apple Music 的公开 AppleScript 接口，最后才进入网易云兼容层。
    private func refreshSystemPlaybackOrNetease(sequence: Int) {
        fallbackQueue.async { [weak self] in
            guard let self = self, self.isCurrent(sequence: sequence) else { return }
            let systemPlayback = self.readSystemPlaybackState()
            guard self.isCurrent(sequence: sequence) else { return }
            if let systemPlayback = systemPlayback {
                if systemPlayback.bundleIdentifier != "com.netease.163music" {
                    self.publishSystemPlaybackState(systemPlayback, sequence: sequence)
                    return
                }
                self.refreshNeteaseFallback(
                    sequence: sequence,
                    systemPlayback: systemPlayback
                )
                return
            }

            let appleMusicPlayback = self.readAppleMusicState()
            guard self.isCurrent(sequence: sequence) else { return }
            if let appleMusicPlayback = appleMusicPlayback {
                self.publishSystemPlaybackState(
                    appleMusicPlayback,
                    sequence: sequence
                )
                return
            }
            self.refreshNeteaseFallback(sequence: sequence)
        }
    }

    /// 网易云音乐 3.x 有时会正常更新自己的 MPNowPlayingInfoCenter，却不
    /// 出现在系统 MediaRemote 客户端列表中。读取其本地最近播放记录，并用
    /// CoreAudio 判断该进程是否仍在输出声音。
    private func refreshNeteaseFallback(
        sequence: Int,
        systemPlayback: SystemPlaybackState? = nil
    ) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.refreshNeteaseFallback(
                    sequence: sequence,
                    systemPlayback: systemPlayback
                )
            }
            return
        }
        guard isCurrent(sequence: sequence) else { return }
        guard let app = NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.netease.163music"
        ).first(where: { !$0.isTerminated }) else {
            publish(MacNowPlayingSnapshot(), sequence: sequence)
            return
        }
        let processIdentifier = app.processIdentifier
        let previousSnapshot = currentSnapshot
        let optimisticState = optimisticPlaybackState
        let providedSystemPlayback = systemPlayback

        fallbackQueue.async { [weak self] in
            guard let self = self, self.isCurrent(sequence: sequence) else { return }
            let systemPlayback = providedSystemPlayback ?? self.readSystemPlaybackState()
            guard self.isCurrent(sequence: sequence) else { return }
            if let systemPlayback = systemPlayback,
               systemPlayback.bundleIdentifier != "com.netease.163music" {
                self.publishSystemPlaybackState(systemPlayback, sequence: sequence)
                return
            }

            let record = systemPlayback.flatMap {
                self.readNeteaseTrack(matching: $0)
            } ?? self.readLatestNeteaseTrack()
            guard self.isCurrent(sequence: sequence) else { return }
            guard let record = record else {
                if let systemPlayback = systemPlayback {
                    self.publishSystemPlaybackState(systemPlayback, sequence: sequence)
                    return
                }
                DispatchQueue.main.async { [weak self] in
                    self?.publish(MacNowPlayingSnapshot(), sequence: sequence)
                }
                return
            }

            let matchingSystemPlayback = systemPlayback.flatMap { state -> SystemPlaybackState? in
                guard state.bundleIdentifier == "com.netease.163music",
                      self.mediaTitlesMatch(state.title, record.track.name) else {
                    return nil
                }
                return state
            }
            let audioState = self.isProducingAudio(processIdentifier: processIdentifier)
            let recordAge = Date().timeIntervalSince(record.playedAt)
            // 网易云的系统媒体状态偶尔会在仍有声音输出时短暂返回
            // playbackRate = 0。只要该进程仍被 CoreAudio 识别为输出，
            // 就不能把这一次瞬时的系统状态当成暂停，否则歌词会冻结/隐藏，
            // 直到用户重新打开网易云才重新发布播放状态。
            let detectedPlaying: Bool
            let systemReportsPlaying = (matchingSystemPlayback?.playbackRate ?? 0) > 0
            if audioState == true || systemReportsPlaying {
                detectedPlaying = true
            } else if let audioState {
                detectedPlaying = audioState
            } else if let matchingSystemPlayback {
                detectedPlaying = matchingSystemPlayback.playbackRate > 0
            } else {
                detectedPlaying = recordAge >= 0 && recordAge < 10 * 60
            }
            let isPlaying: Bool
            if let optimisticState = optimisticState,
               optimisticState.trackIdentifier == record.track.id,
               optimisticState.expiresAt > Date() {
                isPlaying = optimisticState.isPlaying
            } else {
                isPlaying = detectedPlaying
            }
            // 暂停后的曲目继续保留半小时，之后不再把历史记录伪装成
            // 当前媒体；真正仍在输出声音的曲目不受这个时间限制。
            guard matchingSystemPlayback != nil
                    || isPlaying
                    || (recordAge >= 0 && recordAge < 30 * 60) else {
                DispatchQueue.main.async { [weak self] in
                    self?.publish(MacNowPlayingSnapshot(), sequence: sequence)
                }
                return
            }

            let artist = record.track.artists
                .map(\.name)
                .filter { !$0.isEmpty }
                .joined(separator: "、")
            let storedDuration = max(0, (record.track.duration ?? 0) / 1000)
            let duration = matchingSystemPlayback.map { max(0, $0.duration) }
                .flatMap { $0 > 0 ? $0 : nil }
                ?? storedDuration
            let samePlayback = previousSnapshot.trackIdentifier == record.track.id
                && previousSnapshot.sourceStartedAt.map {
                    abs($0.timeIntervalSince(record.playedAt)) < 1
                } == true
            let now = Date()
            let elapsedTime: Double
            if let matchingSystemPlayback = matchingSystemPlayback {
                elapsedTime = min(
                    duration > 0 ? duration : .greatestFiniteMagnitude,
                    max(0, matchingSystemPlayback.elapsedTime)
                )
                #if DEBUG
                if !self.didLogSystemPlaybackPosition {
                    self.didLogSystemPlaybackPosition = true
                    NSLog("[MacIsland] 已启用系统媒体实时进度锚点")
                }
                #endif
            } else if samePlayback {
                elapsedTime = self.elapsedTime(for: previousSnapshot, at: now)
            } else {
                let rawElapsed = max(0, now.timeIntervalSince(record.playedAt))
                if duration > 0, rawElapsed > duration {
                    elapsedTime = isPlaying
                        ? rawElapsed.truncatingRemainder(dividingBy: duration)
                        : duration
                } else {
                    elapsedTime = duration > 0 ? min(duration, rawElapsed) : 0
                }
            }
            var snapshot = MacNowPlayingSnapshot(
                sourceBundleIdentifier: "com.netease.163music",
                trackIdentifier: record.track.id,
                title: matchingSystemPlayback?.title ?? record.track.name,
                artist: matchingSystemPlayback?.artist ?? artist,
                album: matchingSystemPlayback?.album
                    ?? record.track.album?.name
                    ?? "网易云音乐",
                duration: duration,
                elapsedTime: elapsedTime,
                playbackRate: isPlaying ? 1 : 0,
                updatedAt: now,
                isPlaying: isPlaying,
                sourceStartedAt: record.playedAt
            )
            let artworkURL = self.neteaseArtworkURL(for: record.track)

            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.isCurrent(sequence: sequence) else { return }
                if let artworkURL = artworkURL,
                   let cached = self.artworkCache.object(forKey: artworkURL as NSURL) {
                    snapshot.artwork = cached
                }
                snapshot.lyrics = self.lyricCache[record.track.id] ?? []
                #if DEBUG
                if snapshot.title != self.lastLoggedFallbackTitle {
                    self.lastLoggedFallbackTitle = snapshot.title
                    NSLog("[MacIsland] 网易云媒体兼容层已读取：%@", snapshot.title)
                }
                #endif
                self.publish(snapshot, sequence: sequence)
                if snapshot.artwork == nil, let artworkURL = artworkURL {
                    self.loadArtwork(
                        from: artworkURL,
                        for: snapshot,
                        sequence: sequence
                    )
                }
                if self.lyricCache[record.track.id] == nil,
                   self.lyricRetryAfter[record.track.id, default: .distantPast] <= Date() {
                    self.loadLyrics(
                        trackIdentifier: record.track.id,
                        for: snapshot,
                        sequence: sequence
                    )
                }
            }
        }
    }

    private func readLatestNeteaseTrack() -> NeteaseTrackRecord? {
        // 沙盒中的 homeDirectoryForCurrentUser 会被重定向到本 App 容器；
        // 临时只读例外对应的却是真实用户主目录，必须从 passwd 取得。
        guard let passwordEntry = getpwuid(getuid()),
              let homePath = passwordEntry.pointee.pw_dir else {
            return nil
        }
        let databaseURL = URL(fileURLWithPath: String(cString: homePath), isDirectory: true)
            .appendingPathComponent(
                "Library/Containers/com.netease.163music/Data/Documents/storage/"
                    + "sqlite_storage.sqlite3"
            )
        var database: OpaquePointer?
        guard sqlite3_open_v2(
            databaseURL.path,
            &database,
            SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX,
            nil
        ) == SQLITE_OK, let database = database else {
            if database != nil { sqlite3_close(database) }
            return nil
        }
        defer { sqlite3_close(database) }
        sqlite3_busy_timeout(database, 150)

        let sql = """
            SELECT playtime, jsonStr
            FROM historyTracks
            ORDER BY playtime DESC
            LIMIT 1
            """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
              let statement = statement else {
            if statement != nil { sqlite3_finalize(statement) }
            return nil
        }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW,
              let jsonBytes = sqlite3_column_text(statement, 1) else {
            return nil
        }

        let playedAtMilliseconds = sqlite3_column_int64(statement, 0)
        let json = Data(String(cString: jsonBytes).utf8)
        guard let track = try? JSONDecoder().decode(NeteaseTrack.self, from: json),
              !track.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return NeteaseTrackRecord(
            track: track,
            playedAt: Date(
                timeIntervalSince1970: Double(playedAtMilliseconds) / 1000
            )
        )
    }

    private func readNeteaseTrack(
        matching systemPlayback: SystemPlaybackState
    ) -> NeteaseTrackRecord? {
        guard let passwordEntry = getpwuid(getuid()),
              let homePath = passwordEntry.pointee.pw_dir else {
            return nil
        }
        let databaseURL = URL(fileURLWithPath: String(cString: homePath), isDirectory: true)
            .appendingPathComponent(
                "Library/Containers/com.netease.163music/Data/Documents/storage/"
                    + "sqlite_storage.sqlite3"
            )
        var database: OpaquePointer?
        guard sqlite3_open_v2(
            databaseURL.path,
            &database,
            SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX,
            nil
        ) == SQLITE_OK, let database = database else {
            if database != nil { sqlite3_close(database) }
            return nil
        }
        defer { sqlite3_close(database) }
        sqlite3_busy_timeout(database, 150)

        let sql = """
            SELECT d.jsonStr, COALESCE(h.playtime, 0)
            FROM dbTrack d
            LEFT JOIN historyTracks h ON h.id = d.id
            WHERE json_extract(d.jsonStr, '$.name') = ? COLLATE NOCASE
            ORDER BY CASE
                WHEN json_extract(d.jsonStr, '$.artists[0].name') = ? COLLATE NOCASE
                THEN 0 ELSE 1
            END
            LIMIT 1
            """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
              let statement = statement else {
            if statement != nil { sqlite3_finalize(statement) }
            return nil
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        _ = systemPlayback.title.withCString {
            sqlite3_bind_text(statement, 1, $0, -1, transient)
        }
        _ = systemPlayback.artist.withCString {
            sqlite3_bind_text(statement, 2, $0, -1, transient)
        }
        guard sqlite3_step(statement) == SQLITE_ROW,
              let jsonBytes = sqlite3_column_text(statement, 0) else {
            return nil
        }

        let json = Data(String(cString: jsonBytes).utf8)
        guard let track = try? JSONDecoder().decode(NeteaseTrack.self, from: json) else {
            return nil
        }
        let playedAtMilliseconds = sqlite3_column_int64(statement, 1)
        return NeteaseTrackRecord(
            track: track,
            playedAt: Date(
                timeIntervalSince1970: Double(playedAtMilliseconds) / 1000
            )
        )
    }

    private func publishSystemPlaybackState(
        _ state: SystemPlaybackState,
        sequence: Int
    ) {
        let snapshot = MacNowPlayingSnapshot(
            sourceBundleIdentifier: state.bundleIdentifier,
            trackIdentifier: "\(state.title)\u{001F}\(state.artist)",
            title: state.title,
            artist: state.artist,
            album: state.album,
            duration: max(0, state.duration),
            elapsedTime: min(
                state.duration > 0 ? state.duration : .greatestFiniteMagnitude,
                max(0, state.elapsedTime)
            ),
            playbackRate: max(0, state.playbackRate),
            updatedAt: Date(),
            isPlaying: state.playbackRate > 0
        )
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.isCurrent(sequence: sequence) else { return }
            var snapshotWithLyrics = snapshot
            if state.bundleIdentifier == "com.apple.Music" {
                let cacheKey = self.appleMusicLyricCacheKey(for: snapshot)
                snapshotWithLyrics.lyrics = self.lyricCache[cacheKey] ?? []
                self.publish(snapshotWithLyrics, sequence: sequence)
                if self.lyricCache[cacheKey] == nil,
                   self.lyricRetryAfter[cacheKey, default: .distantPast] <= Date() {
                    self.loadAppleMusicLyrics(
                        for: snapshotWithLyrics,
                        cacheKey: cacheKey,
                        sequence: sequence
                    )
                }
            } else {
                self.publish(snapshotWithLyrics, sequence: sequence)
            }
        }
    }

    private struct ProcessRunResult {
        let timedOut: Bool
        let terminationStatus: Int32
        let stdout: Data
        let stderr: Data
    }

    private func runProcess(
        executablePath: String,
        arguments: [String],
        timeout: TimeInterval = 1.5
    ) throws -> ProcessRunResult {
        let process = Process()
        let outputPipe = Pipe()
        let errorPipe = Pipe()
        let exitSemaphore = DispatchSemaphore(value: 0)
        let drainGroup = DispatchGroup()
        let dataLock = NSLock()
        var stdoutData = Data()
        var stderrData = Data()

        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        process.standardOutput = outputPipe
        process.standardError = errorPipe
        process.terminationHandler = { _ in exitSemaphore.signal() }

        try process.run()

        // Drain stdout/stderr concurrently before waiting for termination to avoid
        // a 64 KiB pipe buffer deadlock if osascript emits large output or errors.
        drainGroup.enter()
        DispatchQueue.global(qos: .utility).async {
            let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
            dataLock.lock()
            stdoutData = data
            dataLock.unlock()
            drainGroup.leave()
        }

        drainGroup.enter()
        DispatchQueue.global(qos: .utility).async {
            let data = errorPipe.fileHandleForReading.readDataToEndOfFile()
            dataLock.lock()
            stderrData = data
            dataLock.unlock()
            drainGroup.leave()
        }

        let timedOut = exitSemaphore.wait(timeout: .now() + timeout) != .success
        if timedOut {
            process.terminate()
        }
        _ = drainGroup.wait(timeout: .now() + 0.25)

        dataLock.lock()
        let finalStdout = stdoutData
        let finalStderr = stderrData
        dataLock.unlock()

        return ProcessRunResult(
            timedOut: timedOut,
            terminationStatus: timedOut ? -1 : process.terminationStatus,
            stdout: finalStdout,
            stderr: finalStderr
        )
    }

    /// macOS 15.4 起 mediaremoted 会拒绝未持有 Apple 私有 entitlement 的
    /// 第三方进程直接读取 Now Playing。由系统签名的 osascript 读取同一份
    /// 本机媒体状态，可以得到播放器拖动后的 calculatedPlaybackPosition。
    /// 这里只取一帧 JSON，界面仍用 snapshot.updatedAt 在采样间平滑补间。
    private func readSystemPlaybackState() -> SystemPlaybackState? {
        let script = #"""
        ObjC.import('Foundation');
        (() => {
          const framework = $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/');
          if (!framework || !framework.load) return '{}';
          const request = $.NSClassFromString('MRNowPlayingRequest');
          const item = request ? request.localNowPlayingItem : null;
          const path = request ? request.localNowPlayingPlayerPath : null;
          const client = path ? path.client : null;
          const info = item ? item.nowPlayingInfo : null;
          if (!item || !client || !info) return '{}';

          const value = key => {
            const raw = info.valueForKey(key);
            return raw ? ObjC.unwrap(raw) : null;
          };
          const text = key => {
            const raw = value(key);
            return raw == null ? '' : String(raw);
          };
          const number = raw => {
            const parsed = Number(raw);
            return Number.isFinite(parsed) ? parsed : 0;
          };

          return JSON.stringify({
            bundleIdentifier: client.bundleIdentifier ? String(ObjC.unwrap(client.bundleIdentifier)) : '',
            title: text('kMRMediaRemoteNowPlayingInfoTitle'),
            artist: text('kMRMediaRemoteNowPlayingInfoArtist'),
            album: text('kMRMediaRemoteNowPlayingInfoAlbum'),
            duration: number(value('kMRMediaRemoteNowPlayingInfoDuration')),
            elapsedTime: number(item.metadata.calculatedPlaybackPosition),
            playbackRate: number(value('kMRMediaRemoteNowPlayingInfoPlaybackRate'))
          });
        })();
        """#

        let result: ProcessRunResult
        do {
            result = try runProcess(
                executablePath: "/usr/bin/osascript",
                arguments: ["-l", "JavaScript", "-e", script]
            )
        } catch {
            logSystemPlaybackFailureOnce(error.localizedDescription)
            return nil
        }
        guard !result.timedOut else {
            logSystemPlaybackFailureOnce("读取超时")
            return nil
        }
        guard result.terminationStatus == 0 else {
            let errorText = String(decoding: result.stderr, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            logSystemPlaybackFailureOnce(errorText.isEmpty ? "退出码 \(result.terminationStatus)" : errorText)
            return nil
        }

        guard let state = try? JSONDecoder().decode(SystemPlaybackState.self, from: result.stdout),
              !state.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            logSystemPlaybackFailureOnce("系统未返回有效媒体状态")
            return nil
        }
        return state
    }

    /// Apple Music 提供了公开的 AppleScript 字典。它不依赖 MediaRemote 的
    /// 私有读取权限，作为新系统上的媒体信息与播放进度兜底；首次使用时
    /// macOS 可能会要求允许 CountDownTodo 控制 Music。
    private func readAppleMusicState() -> SystemPlaybackState? {
        guard NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.apple.Music"
        ).contains(where: { !$0.isTerminated }) else {
            return nil
        }

        let script = #"""
        tell application id "com.apple.Music"
          try
            set currentTrack to current track
            set trackTitle to name of currentTrack as text
            set trackArtist to artist of currentTrack as text
            set trackAlbum to album of currentTrack as text
            set trackDuration to duration of currentTrack as real
            set trackPosition to player position as real
            set trackRate to 0
            if player state is playing then set trackRate to 1

            set previousDelimiters to AppleScript's text item delimiters
            set AppleScript's text item delimiters to (ASCII character 31)
            set payload to {trackTitle, trackArtist, trackAlbum, trackDuration as text, trackPosition as text, trackRate as text}
            set output to payload as text
            set AppleScript's text item delimiters to previousDelimiters
            return output
          on error
            return ""
          end try
        end tell
        """#

        guard let result = try? runProcess(
            executablePath: "/usr/bin/osascript",
            arguments: ["-e", script]
        ),
        !result.timedOut,
        result.terminationStatus == 0 else {
            return nil
        }

        let output = String(decoding: result.stdout, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let fields = output
            .split(separator: "\u{001F}", omittingEmptySubsequences: false)
            .map(String.init)
        guard fields.count >= 6 else { return nil }

        let title = fields[0].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        let duration = Double(fields[3].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let elapsedTime = Double(fields[4].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let playbackRate = Double(fields[5].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        return SystemPlaybackState(
            bundleIdentifier: "com.apple.Music",
            title: title,
            artist: fields[1],
            album: fields[2],
            duration: max(0, duration),
            elapsedTime: max(0, elapsedTime),
            playbackRate: max(0, playbackRate)
        )
    }

    private func mediaTitlesMatch(_ lhs: String, _ rhs: String) -> Bool {
        let normalize: (String) -> String = {
            $0.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return normalize(lhs) == normalize(rhs)
    }

    private func logSystemPlaybackFailureOnce(_ reason: String) {
        #if DEBUG
        guard !didLogSystemPlaybackFailure else { return }
        didLogSystemPlaybackFailure = true
        NSLog("[MacIsland] 系统媒体实时进度暂不可用：%@", reason)
        #endif
    }

    private func isProducingAudio(processIdentifier: pid_t) -> Bool? {
        var pid = processIdentifier
        var processObject = AudioObjectID(kAudioObjectUnknown)
        var processObjectSize = UInt32(MemoryLayout.size(ofValue: processObject))
        var processAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: 0
        )
        let translateStatus = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &processAddress,
            UInt32(MemoryLayout.size(ofValue: pid)),
            &pid,
            &processObjectSize,
            &processObject
        )
        guard translateStatus == noErr, processObject != kAudioObjectUnknown else {
            return nil
        }

        var isRunning: UInt32 = 0
        var isRunningSize = UInt32(MemoryLayout.size(ofValue: isRunning))
        var runningAddress = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyIsRunningOutput,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: 0
        )
        let runningStatus = AudioObjectGetPropertyData(
            processObject,
            &runningAddress,
            0,
            nil,
            &isRunningSize,
            &isRunning
        )
        guard runningStatus == noErr else { return nil }
        return isRunning != 0
    }

    private func neteaseArtworkURL(for track: NeteaseTrack) -> URL? {
        let rawValue = track.album?.picUrl ?? track.album?.cover ?? ""
        guard var components = URLComponents(string: rawValue) else { return nil }
        if components.scheme?.lowercased() == "http" {
            components.scheme = "https"
        }
        return components.url
    }

    private func loadArtwork(
        from url: URL,
        for snapshot: MacNowPlayingSnapshot,
        sequence: Int
    ) {
        guard isCurrent(sequence: sequence) else { return }
        let taskID = UUID()
        let task = URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let self = self else { return }
            self.finishURLTask(id: taskID)
            guard self.isMonitoring(),
                  let data = data,
                  let artwork = NSImage(data: data) else { return }
            self.artworkCache.setObject(artwork, forKey: url as NSURL)
            var snapshotWithArtwork = snapshot
            snapshotWithArtwork.artwork = artwork
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.isCurrent(sequence: sequence) else { return }
                self.publish(snapshotWithArtwork, sequence: sequence)
            }
        }
        startURLTask(task, id: taskID)
    }

    private func appleMusicLyricCacheKey(
        for snapshot: MacNowPlayingSnapshot
    ) -> String {
        let values = [
            snapshot.title,
            snapshot.artist,
            snapshot.album,
            String(Int(snapshot.duration.rounded())),
        ].map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
                .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
                .lowercased()
        }
        return "apple:\(values.joined(separator: "\u{001F}"))"
    }

    /// MediaRemote 直接返回的媒体信息没有播放器 bundle id。若 Apple Music
    /// 正在运行，额外用 AppleScript 核对当前歌曲，确保歌词不会错配到其他
    /// 播放器的同名歌曲。
    private func loadAppleMusicLyricsIfNeeded(
        for snapshot: MacNowPlayingSnapshot,
        sequence: Int
    ) {
        guard isCurrent(sequence: sequence), snapshot.isAvailable else { return }
        if snapshot.sourceBundleIdentifier == "com.apple.Music" {
            let cacheKey = appleMusicLyricCacheKey(for: snapshot)
            guard lyricCache[cacheKey] == nil,
                  lyricRetryAfter[cacheKey, default: .distantPast] <= Date() else {
                return
            }
            loadAppleMusicLyrics(
                for: snapshot,
                cacheKey: cacheKey,
                sequence: sequence
            )
            return
        }
        guard snapshot.sourceBundleIdentifier.isEmpty else { return }

        fallbackQueue.async { [weak self] in
            guard let self = self, self.isCurrent(sequence: sequence) else { return }
            let appleMusicState = self.readAppleMusicState()
            guard self.isCurrent(sequence: sequence),
                  let appleMusicState = appleMusicState,
                  self.mediaTitlesMatch(appleMusicState.title, snapshot.title),
                  (snapshot.artist.isEmpty
                      || self.mediaTitlesMatch(appleMusicState.artist, snapshot.artist)) else {
                return
            }
            DispatchQueue.main.async { [weak self] in
                guard let self = self,
                      self.isCurrent(sequence: sequence),
                      self.currentSnapshot.trackIdentifier == snapshot.trackIdentifier else {
                    return
                }
                var appleMusicSnapshot = snapshot
                appleMusicSnapshot.sourceBundleIdentifier = "com.apple.Music"
                let cacheKey = self.appleMusicLyricCacheKey(for: appleMusicSnapshot)
                guard self.lyricCache[cacheKey] == nil,
                      self.lyricRetryAfter[cacheKey, default: .distantPast] <= Date() else {
                    return
                }
                self.loadAppleMusicLyrics(
                    for: appleMusicSnapshot,
                    cacheKey: cacheKey,
                    sequence: sequence
                )
            }
        }
    }

    /// LRCLIB 根据歌曲元数据返回带时间戳的 LRC 歌词。歌词来源独立于
    /// Apple Music 播放控制，因此 Apple Music 仍只需要授予音乐自动化权限。
    private func loadAppleMusicLyrics(
        for snapshot: MacNowPlayingSnapshot,
        cacheKey: String,
        sequence: Int
    ) {
        guard isCurrent(sequence: sequence) else { return }
        guard !cacheKey.isEmpty,
              lyricRequestsInFlight[cacheKey] == nil else { return }
        let title = snapshot.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = snapshot.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let album = snapshot.album.trimmingCharacters(in: .whitespacesAndNewlines)
        let duration = Int(snapshot.duration.rounded())
        guard !title.isEmpty, !artist.isEmpty, !album.isEmpty, duration > 0 else {
            return
        }

        lyricRequestsInFlight[cacheKey] = sequence
        lyricRetryAfter[cacheKey] = Date().addingTimeInterval(60)

        var components = URLComponents()
        components.scheme = "https"
        components.host = "lrclib.net"
        components.path = "/api/get"
        components.queryItems = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist),
            URLQueryItem(name: "album_name", value: album),
            URLQueryItem(name: "duration", value: String(duration)),
        ]
        guard let url = components.url else {
            finishLyricRequest(cacheKey, sequence: sequence)
            return
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue(
            "CountDownTodo macOS (https://github.com/Junpgle/CountdownTodo)",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let taskID = UUID()
        let task = URLSession.shared.dataTask(with: request) { [weak self] data, response, _ in
            guard let self = self else { return }
            self.finishURLTask(id: taskID)
            guard self.isMonitoring() else { return }
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            let decodedResponse = data.flatMap {
                try? JSONDecoder().decode(LrclibLyricResponse.self, from: $0)
            }
            let lines = decodedResponse?.syncedLyrics.map {
                self.parseLyrics($0, translation: "")
            } ?? []

            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.finishLyricRequest(cacheKey, sequence: sequence)
                guard self.isMonitoring() else { return }
                guard statusCode == 200,
                      decodedResponse != nil,
                      !lines.isEmpty else {
                    return
                }
                self.lyricCache[cacheKey] = lines
                if self.lyricCache.count > 32,
                   let oldestKey = self.lyricCache.keys.first(where: {
                       $0 != cacheKey
                   }) {
                    self.lyricCache.removeValue(forKey: oldestKey)
                }
                guard self.isCurrent(sequence: sequence),
                      self.currentSnapshot.trackIdentifier == snapshot.trackIdentifier else {
                    return
                }
                var snapshotWithLyrics = snapshot
                snapshotWithLyrics.lyrics = lines
                self.publish(snapshotWithLyrics, sequence: sequence)
                #if DEBUG
                NSLog("[MacIsland] Apple Music 歌词已加载：%d 行", lines.count)
                #endif
            }
        }
        startURLTask(task, id: taskID)
    }

    private func loadLyrics(
        trackIdentifier: String,
        for snapshot: MacNowPlayingSnapshot,
        sequence: Int
    ) {
        guard isCurrent(sequence: sequence) else { return }
        guard !trackIdentifier.isEmpty,
              lyricRequestsInFlight[trackIdentifier] == nil else { return }
        lyricRequestsInFlight[trackIdentifier] = sequence
        lyricRetryAfter[trackIdentifier] = Date().addingTimeInterval(60)

        var components = URLComponents()
        components.scheme = "https"
        components.host = "music.163.com"
        components.path = "/api/song/lyric"
        components.queryItems = [
            URLQueryItem(name: "id", value: trackIdentifier),
            URLQueryItem(name: "lv", value: "1"),
            URLQueryItem(name: "kv", value: "1"),
            URLQueryItem(name: "tv", value: "-1"),
        ]
        guard let url = components.url else {
            finishLyricRequest(trackIdentifier, sequence: sequence)
            return
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")
        let taskID = UUID()
        let task = URLSession.shared.dataTask(with: request) { [weak self] data, response, _ in
            guard let self = self else { return }
            self.finishURLTask(id: taskID)
            guard self.isMonitoring() else { return }
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            let decodedResponse = data.flatMap {
                try? JSONDecoder().decode(NeteaseLyricResponse.self, from: $0)
            }
            let lines = decodedResponse.map {
                self.parseLyrics(
                    $0.lrc?.lyric ?? "",
                    translation: $0.tlyric?.lyric ?? ""
                )
            } ?? []

            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.finishLyricRequest(trackIdentifier, sequence: sequence)
                guard self.isMonitoring() else { return }
                guard statusCode == 200, decodedResponse != nil else { return }
                self.lyricCache[trackIdentifier] = lines
                #if DEBUG
                NSLog("[MacIsland] 网易云歌词已加载：%d 行", lines.count)
                #endif
                if self.lyricCache.count > 24,
                   let oldestKey = self.lyricCache.keys.first(where: {
                       $0 != trackIdentifier
                   }) {
                    self.lyricCache.removeValue(forKey: oldestKey)
                }
                guard self.isCurrent(sequence: sequence),
                      self.currentSnapshot.trackIdentifier == trackIdentifier else {
                    return
                }
                var snapshotWithLyrics = snapshot
                snapshotWithLyrics.lyrics = lines
                // 封面或播放状态可能在歌词请求期间已更新，publish 会合并
                // 同一首歌的这些较新字段。
                self.publish(snapshotWithLyrics, sequence: sequence)
            }
        }
        startURLTask(task, id: taskID)
    }

    private func parseLyrics(
        _ rawLyrics: String,
        translation rawTranslation: String
    ) -> [MacLyricLine] {
        var translations: [Int: String] = [:]
        for line in parseLRC(rawTranslation) {
            translations[Int(line.timestamp * 1000)] = line.text
        }
        return parseLRC(rawLyrics).map { line in
            let translated = translations[Int(line.timestamp * 1000)] ?? ""
            guard !translated.isEmpty, translated != line.text else { return line }
            return MacLyricLine(
                timestamp: line.timestamp,
                text: "\(line.text) · \(translated)"
            )
        }
    }

    private func parseLRC(_ rawValue: String) -> [MacLyricLine] {
        var result: [MacLyricLine] = []
        for rawLine in rawValue.components(separatedBy: .newlines) {
            var remainder = rawLine[...]
            var timestamps: [Double] = []
            while remainder.first == "[",
                  let closingIndex = remainder.firstIndex(of: "]") {
                let tagStart = remainder.index(after: remainder.startIndex)
                let tag = String(remainder[tagStart..<closingIndex])
                if let timestamp = lyricTimestamp(tag) {
                    timestamps.append(timestamp)
                }
                remainder = remainder[remainder.index(after: closingIndex)...]
            }
            let text = remainder.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            result.append(contentsOf: timestamps.map {
                MacLyricLine(timestamp: $0, text: text)
            })
        }
        return result.sorted { lhs, rhs in
            if lhs.timestamp == rhs.timestamp { return lhs.text < rhs.text }
            return lhs.timestamp < rhs.timestamp
        }
    }

    private func lyricTimestamp(_ rawValue: String) -> Double? {
        let components = rawValue.split(separator: ":", maxSplits: 1)
        guard components.count == 2,
              let minutes = Double(components[0]),
              let seconds = Double(components[1]) else {
            return nil
        }
        return max(0, minutes * 60 + seconds)
    }

    private func elapsedTime(
        for snapshot: MacNowPlayingSnapshot,
        at date: Date
    ) -> Double {
        var elapsed = snapshot.elapsedTime
        if snapshot.isPlaying {
            let rate = snapshot.playbackRate > 0 ? snapshot.playbackRate : 1
            elapsed += max(0, date.timeIntervalSince(snapshot.updatedAt)) * rate
        }
        guard snapshot.duration > 0 else { return max(0, elapsed) }
        return min(snapshot.duration, max(0, elapsed))
    }

    private func publish(_ snapshot: MacNowPlayingSnapshot, sequence: Int) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.publish(snapshot, sequence: sequence)
            }
            return
        }
        guard isCurrent(sequence: sequence) else { return }
        var mergedSnapshot = snapshot
        if snapshot.trackIdentifier == currentSnapshot.trackIdentifier {
            if mergedSnapshot.artwork == nil {
                mergedSnapshot.artwork = currentSnapshot.artwork
            }
            if mergedSnapshot.lyrics.isEmpty, !currentSnapshot.lyrics.isEmpty {
                mergedSnapshot.lyrics = currentSnapshot.lyrics
            }
        }
        currentSnapshot = mergedSnapshot
        onChange?(mergedSnapshot)
    }

    func previous() {
        guard isMonitoring() else { return }
        if currentSnapshot.sourceBundleIdentifier == "com.apple.Music" {
            sendAppleMusicCommand("previous track")
            scheduleCommandRefreshes()
        } else {
            send(command: 5)
        }
    }

    func togglePlayPause() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.togglePlayPause() }
            return
        }
        guard isMonitoring() else { return }
        invalidateCurrentRefreshes()
        if currentSnapshot.isAvailable {
            let now = Date()
            var optimisticSnapshot = currentSnapshot
            optimisticSnapshot.elapsedTime = elapsedTime(
                for: currentSnapshot,
                at: now
            )
            optimisticSnapshot.updatedAt = now
            optimisticSnapshot.isPlaying.toggle()
            optimisticSnapshot.playbackRate = optimisticSnapshot.isPlaying ? 1 : 0
            currentSnapshot = optimisticSnapshot
            optimisticPlaybackState = (
                trackIdentifier: optimisticSnapshot.trackIdentifier,
                isPlaying: optimisticSnapshot.isPlaying,
                expiresAt: now.addingTimeInterval(3)
            )
            onChange?(optimisticSnapshot)
        }
        if currentSnapshot.sourceBundleIdentifier == "com.apple.Music" {
            sendAppleMusicCommand("playpause")
        } else {
            sendCommandFunction?(2, nil)
        }
        scheduleCommandRefreshes()
    }

    func next() {
        guard isMonitoring() else { return }
        if currentSnapshot.sourceBundleIdentifier == "com.apple.Music" {
            sendAppleMusicCommand("next track")
            scheduleCommandRefreshes()
        } else {
            send(command: 4)
        }
    }

    private func send(command: UInt32) {
        guard isMonitoring() else { return }
        sendCommandFunction?(command, nil)
        scheduleCommandRefreshes()
    }

    private func sendAppleMusicCommand(_ command: String) {
        guard NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.apple.Music"
        ).contains(where: { !$0.isTerminated }) else {
            return
        }
        let script = """
        tell application id "com.apple.Music"
          \(command)
        end tell
        """
        _ = try? runProcess(
            executablePath: "/usr/bin/osascript",
            arguments: ["-e", script]
        )
    }

    private func scheduleCommandRefreshes() {
        for delay in [0.65, 1.6] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.refresh(force: true)
            }
        }
    }

    private func loadSymbol<T>(_ name: String, from handle: UnsafeMutableRawPointer) -> T? {
        guard let symbol = dlsym(handle, name) else { return nil }
        return unsafeBitCast(symbol, to: T.self)
    }

    private func stringValue(_ value: Any?) -> String {
        if let value = value as? String { return value }
        return value.map { String(describing: $0) } ?? ""
    }

    private func doubleValue(_ value: Any?) -> Double {
        if let number = value as? NSNumber { return number.doubleValue }
        if let value = value as? Double { return value }
        return 0
    }

    deinit {
        pollingTimer?.invalidate()
        observers.forEach(NotificationCenter.default.removeObserver)
        activeURLTasks.values.forEach { $0.cancel() }
        if let frameworkHandle = frameworkHandle {
            dlclose(frameworkHandle)
        }
    }
}

private func islandVisibilityHotKeyHandler(
    _ nextHandler: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event = event, let userData = userData else {
        return OSStatus(eventNotHandledErr)
    }

    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )
    guard status == noErr,
          hotKeyID.signature == islandVisibilityHotKeySignature,
          hotKeyID.id == islandVisibilityHotKeyID else {
        return OSStatus(eventNotHandledErr)
    }

    let controller = Unmanaged<MacPomodoroStatusBarController>
        .fromOpaque(userData)
        .takeUnretainedValue()
    controller.toggleIslandVisibilityFromHotKey()
    return noErr
}

fileprivate var cdtAppIconImage: NSImage {
    if let icon = NSApp.applicationIconImage {
        return icon
    }
    return NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
}

fileprivate func localizedMusicAppName(for rawName: String, bundleId: String) -> String {
    let lower = (bundleId + " " + rawName).lowercased()
    if lower.contains("163") || lower.contains("netease") {
        return "网易云音乐"
    }
    if lower.contains("qqmusic") || lower.contains("tencent") {
        return "QQ音乐"
    }
    if lower.contains("apple") || (lower.contains("music") && bundleId == "com.apple.Music") {
        return "Apple Music"
    }
    if lower.contains("spotify") {
        return "Spotify"
    }
    if lower.contains("kugou") {
        return "酷狗音乐"
    }
    if lower.contains("kuwo") {
        return "酷我音乐"
    }
    if lower.contains("iina") {
        return "IINA"
    }
    if lower.contains("vlc") {
        return "VLC"
    }
    return rawName.isEmpty ? "音乐播放器" : rawName
}

fileprivate func detectPlayingMusicApp(bundleIdentifier: String) -> (name: String, icon: NSImage?, bundleId: String) {
    var targetBundleId = bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
    
    if targetBundleId.isEmpty {
        let knownMusicBundles = [
            "com.netease.163music",
            "com.apple.Music",
            "com.tencent.QQMusicMac",
            "com.kugou.mac",
            "com.kuwo.mac",
            "com.spotify.client",
            "com.colliderli.iina",
            "org.videolan.vlc"
        ]
        for candidate in knownMusicBundles {
            if !NSRunningApplication.runningApplications(withBundleIdentifier: candidate).isEmpty {
                targetBundleId = candidate
                break
            }
        }
    }
    
    if !targetBundleId.isEmpty,
       let runningApp = NSRunningApplication.runningApplications(withBundleIdentifier: targetBundleId).first {
        let rawName = runningApp.localizedName ?? ""
        let friendlyName = localizedMusicAppName(for: rawName, bundleId: targetBundleId)
        let icon = runningApp.icon ?? (NSWorkspace.shared.urlForApplication(withBundleIdentifier: targetBundleId).map { NSWorkspace.shared.icon(forFile: $0.path) })
        return (friendlyName, icon, targetBundleId)
    }
    
    if !targetBundleId.isEmpty,
       let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: targetBundleId) {
        let rawName = FileManager.default.displayName(atPath: appURL.path)
            .replacingOccurrences(of: ".app", with: "")
        let friendlyName = localizedMusicAppName(for: rawName, bundleId: targetBundleId)
        let icon = NSWorkspace.shared.icon(forFile: appURL.path)
        return (friendlyName, icon, targetBundleId)
    }
    
    return ("音乐播放器", nil, "")
}

fileprivate func systemIcon(forFilePath path: String, fileExtension: String) -> NSImage {
    if !path.isEmpty && FileManager.default.fileExists(atPath: path) {
        return NSWorkspace.shared.icon(forFile: path)
    }
    let lower = fileExtension.lowercased()
    if #available(macOS 12.0, *), let uti = UTType(filenameExtension: lower) {
        return NSWorkspace.shared.icon(for: uti)
    }
    if #available(macOS 12.0, *) {
        return NSWorkspace.shared.icon(for: .data)
    } else {
        return NSWorkspace.shared.icon(forFileType: lower)
    }
}

fileprivate func generateThumbnailForURL(_ url: URL, completion: @escaping (NSImage?) -> Void) {
    let ext = url.pathExtension.lowercased()
    let imageExts: Set<String> = ["png", "jpg", "jpeg", "webp", "gif", "heic", "tiff", "bmp"]
    if imageExts.contains(ext), let img = NSImage(contentsOf: url) {
        completion(img)
        return
    }

    let fallback = systemIcon(forFilePath: url.path, fileExtension: url.pathExtension)
    let size = CGSize(width: 120, height: 120)
    let scale = NSScreen.main?.backingScaleFactor ?? 2.0
    let request = QLThumbnailGenerator.Request(
        fileAt: url,
        size: size,
        scale: scale,
        representationTypes: .thumbnail
    )
    QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { rep, _ in
        if let rep = rep {
            DispatchQueue.main.async { completion(rep.nsImage) }
        } else {
            DispatchQueue.main.async { completion(fallback) }
        }
    }
}

enum MacShelfItemType: String, Codable {
    case file
    case image
    case audio
    case video
    case document
    case textSnippet
    case folder

    static func detect(url: URL) -> MacShelfItemType {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            return .folder
        }
        let ext = url.pathExtension.lowercased()
        let imageExts: Set<String> = ["png", "jpg", "jpeg", "webp", "gif", "heic", "tiff", "bmp", "svg", "ico"]
        let videoExts: Set<String> = ["mp4", "mov", "m4v", "avi", "mkv", "webm"]
        let audioExts: Set<String> = ["mp3", "m4a", "wav", "flac", "aac", "ogg"]
        let docExts: Set<String> = ["pdf", "doc", "docx", "pages", "xls", "xlsx", "numbers", "ppt", "pptx", "key", "txt", "md", "csv", "json"]

        if imageExts.contains(ext) { return .image }
        if videoExts.contains(ext) { return .video }
        if audioExts.contains(ext) { return .audio }
        if docExts.contains(ext) { return .document }
        return .file
    }

    var systemIconName: String {
        switch self {
        case .folder: return "folder.fill"
        case .image: return "photo.fill"
        case .video: return "film.fill"
        case .audio: return "music.note"
        case .document: return "doc.text.fill"
        case .textSnippet: return "note.text"
        case .file: return "doc.fill"
        }
    }
}

fileprivate struct MacShelfPersistedRecord: Codable {
    let id: String
    let bookmarkDataBase64: String
    let fallbackPath: String
    let name: String
    let fileExtension: String
    let fileSize: Int64
    let formattedSize: String
    let contentType: String
    let createdAtTimestamp: Double
    let textSnippet: String?
}

final class MacShelfItem: Identifiable, ObservableObject, Equatable {
    let id: String
    var url: URL
    let bookmarkData: Data?
    let name: String
    let fileExtension: String
    let fileSize: Int64
    let formattedSize: String
    let contentType: MacShelfItemType
    @Published var thumbnail: NSImage?
    let createdAt: Date
    @Published var isAvailable: Bool
    var textSnippet: String?

    init(
        id: String = UUID().uuidString,
        url: URL,
        bookmarkData: Data?,
        name: String,
        fileExtension: String,
        fileSize: Int64,
        formattedSize: String,
        contentType: MacShelfItemType,
        thumbnail: NSImage? = nil,
        createdAt: Date = Date(),
        isAvailable: Bool = true,
        textSnippet: String? = nil
    ) {
        self.id = id
        self.url = url
        self.bookmarkData = bookmarkData
        self.name = name
        self.fileExtension = fileExtension
        self.fileSize = fileSize
        self.formattedSize = formattedSize
        self.contentType = contentType
        self.thumbnail = thumbnail
        self.createdAt = createdAt
        self.isAvailable = isAvailable
        self.textSnippet = textSnippet
    }

    static func == (lhs: MacShelfItem, rhs: MacShelfItem) -> Bool {
        lhs.id == rhs.id && lhs.url == rhs.url && lhs.isAvailable == rhs.isAvailable
    }

    static let recognizableFileExtensions: Set<String> = [
        "pdf", "txt", "md", "markdown", "csv", "json", "log",
        "yaml", "yml", "xml", "html", "htm", "rtf", "doc", "docx"
    ]

    static let recognizableImageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "webp", "gif", "heic", "tiff", "bmp", "svg", "ico"
    ]

    static func isAiRecognizableFileURL(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return recognizableImageExtensions.contains(ext) || recognizableFileExtensions.contains(ext)
    }

    var isAiRecognizable: Bool {
        switch contentType {
        case .image, .textSnippet:
            return true
        case .document, .file:
            return Self.recognizableFileExtensions.contains(fileExtension.lowercased())
        default:
            return false
        }
    }
}

private func formatShelfFileSize(_ bytes: Int64) -> String {
    if bytes <= 0 { return "0 B" }
    if bytes < 1024 { return "\(bytes) B" }
    let kb = Double(bytes) / 1024.0
    if kb < 1024 { return String(format: "%.1f KB", kb) }
    let mb = kb / 1024.0
    if mb < 1024 { return String(format: "%.1f MB", mb) }
    let gb = mb / 1024.0
    return String(format: "%.2f GB", gb)
}

final class MacShelfManager: ObservableObject {
    static let shared = MacShelfManager()

    @Published var items: [MacShelfItem] = []
    var onItemsChanged: (([MacShelfItem]) -> Void)?
    private var undoStack: [MacShelfItem] = []
    private let queue = DispatchQueue(label: "me.junpgle.countdowntodo.macShelfManager", qos: .utility)

    var canUndo: Bool {
        !undoStack.isEmpty
    }

    private var storageDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("CountdownTodo/IslandShelf", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
        }
        return dir
    }

    private var snippetsDirectory: URL {
        let dir = storageDirectory.appendingPathComponent("Snippets", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
        }
        return dir
    }

    private var jsonFileURL: URL {
        storageDirectory.appendingPathComponent("shelf_items.json")
    }

    private init() {
        loadPersistedItems()
    }

    func loadPersistedItems() {
        queue.async { [weak self] in
            guard let self = self else { return }
            guard FileManager.default.fileExists(atPath: self.jsonFileURL.path),
                  let data = try? Data(contentsOf: self.jsonFileURL),
                  let records = try? JSONDecoder().decode([MacShelfPersistedRecord].self, from: data) else {
                return
            }

            var loaded: [MacShelfItem] = []
            var didRefreshBookmark = false
            for record in records {
                var resolvedURL: URL?
                var isStale = false
                let storedBookmarkData = Data(base64Encoded: record.bookmarkDataBase64)
                var resolvedBookmarkData = storedBookmarkData
                if let bookmarkData = storedBookmarkData {
                    resolvedURL = (try? URL(
                        resolvingBookmarkData: bookmarkData,
                        options: [.withSecurityScope],
                        relativeTo: nil,
                        bookmarkDataIsStale: &isStale
                    )) ?? (try? URL(
                        resolvingBookmarkData: bookmarkData,
                        options: [],
                        relativeTo: nil,
                        bookmarkDataIsStale: &isStale
                    ))
                    if let resolved = resolvedURL {
                        _ = resolved.startAccessingSecurityScopedResource()
                        if isStale {
                            let refreshed = (try? resolved.bookmarkData(
                                options: [.withSecurityScope],
                                includingResourceValuesForKeys: nil,
                                relativeTo: nil
                            )) ?? (try? resolved.bookmarkData(
                                options: [],
                                includingResourceValuesForKeys: nil,
                                relativeTo: nil
                            ))
                            if let refreshed = refreshed {
                                resolvedBookmarkData = refreshed
                                didRefreshBookmark = true
                            }
                        }
                    }
                }
                let fileURL = resolvedURL ?? URL(fileURLWithPath: record.fallbackPath)
                let exists = FileManager.default.fileExists(atPath: fileURL.path)
                let type = MacShelfItemType(rawValue: record.contentType) ?? .file
                let item = MacShelfItem(
                    id: record.id,
                    url: fileURL,
                    bookmarkData: resolvedBookmarkData,
                    name: record.name,
                    fileExtension: record.fileExtension,
                    fileSize: record.fileSize,
                    formattedSize: record.formattedSize,
                    contentType: type,
                    thumbnail: systemIcon(forFilePath: fileURL.path, fileExtension: record.fileExtension),
                    createdAt: Date(timeIntervalSince1970: record.createdAtTimestamp),
                    isAvailable: exists,
                    textSnippet: record.textSnippet
                )
                loaded.append(item)
                if exists {
                    self.generateThumbnail(for: item)
                }
            }

            DispatchQueue.main.async {
                self.items = loaded
                if didRefreshBookmark {
                    self.savePersistedItems()
                }
                self.onItemsChanged?(self.items)
            }
        }
    }

    func savePersistedItems() {
        let currentItems = self.items
        queue.async { [weak self] in
            guard let self = self else { return }
            let records = currentItems.map { item -> MacShelfPersistedRecord in
                let b64 = item.bookmarkData?.base64EncodedString() ?? ""
                return MacShelfPersistedRecord(
                    id: item.id,
                    bookmarkDataBase64: b64,
                    fallbackPath: item.url.path,
                    name: item.name,
                    fileExtension: item.fileExtension,
                    fileSize: item.fileSize,
                    formattedSize: item.formattedSize,
                    contentType: item.contentType.rawValue,
                    createdAtTimestamp: item.createdAt.timeIntervalSince1970,
                    textSnippet: item.textSnippet
                )
            }
            if let data = try? JSONEncoder().encode(records) {
                try? data.write(to: self.jsonFileURL, options: .atomic)
            }
        }
    }

    private func insertItem(_ item: MacShelfItem) {
        let apply = {
            self.items.insert(item, at: 0)
            self.savePersistedItems()
            self.onItemsChanged?(self.items)
        }
        if Thread.isMainThread {
            apply()
        } else {
            DispatchQueue.main.async(execute: apply)
        }
    }

    @discardableResult
    func addURLs(_ urls: [URL]) -> [MacShelfItem] {
        urls.compactMap { addURL($0) }
    }

    @discardableResult
    func addURL(_ url: URL) -> MacShelfItem? {
        if let existing = items.first(where: { $0.url.standardizedFileURL.path == url.standardizedFileURL.path }) {
            return existing
        }

        let name = url.lastPathComponent
        let ext = url.pathExtension
        let type = MacShelfItemType.detect(url: url)

        var size: Int64 = 0
        if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) {
            size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        }

        let bookmark = (try? url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )) ?? (try? url.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ))

        let item = MacShelfItem(
            url: url,
            bookmarkData: bookmark,
            name: name,
            fileExtension: ext,
            fileSize: size,
            formattedSize: formatShelfFileSize(size),
            contentType: type,
            thumbnail: systemIcon(forFilePath: url.path, fileExtension: ext),
            createdAt: Date(),
            isAvailable: true
        )

        insertItem(item)
        generateThumbnail(for: item)
        return item
    }

    @discardableResult
    func addScreenshot(_ image: NSImage) -> MacShelfItem? {
        let id = UUID().uuidString
        let fileURL = snippetsDirectory.appendingPathComponent("screenshot_\(id).png")
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let pngData = bitmap.representation(using: .png, properties: [:]) else {
            return nil
        }
        try? pngData.write(to: fileURL, options: .atomic)
        let size = Int64(pngData.count)
        let bookmark = try? fileURL.bookmarkData()
        let item = MacShelfItem(
            id: id,
            url: fileURL,
            bookmarkData: bookmark,
            name: "截图 \(DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)).png",
            fileExtension: "png",
            fileSize: size,
            formattedSize: formatShelfFileSize(size),
            contentType: .image,
            thumbnail: image,
            createdAt: Date(),
            isAvailable: true
        )

        insertItem(item)
        return item
    }

    @discardableResult
    func addTextSnippet(_ text: String) -> MacShelfItem? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let id = UUID().uuidString
        let fileURL = snippetsDirectory.appendingPathComponent("note_\(id).txt")
        try? trimmed.write(to: fileURL, atomically: true, encoding: .utf8)
        let size = Int64(trimmed.utf8.count)
        let firstLine = trimmed.components(separatedBy: .newlines).first ?? "便签"
        let displayName = String(firstLine.prefix(20)) + ".txt"
        let bookmark = try? fileURL.bookmarkData()
        let item = MacShelfItem(
            id: id,
            url: fileURL,
            bookmarkData: bookmark,
            name: displayName,
            fileExtension: "txt",
            fileSize: size,
            formattedSize: formatShelfFileSize(size),
            contentType: .textSnippet,
            thumbnail: systemIcon(forFilePath: "", fileExtension: "txt"),
            createdAt: Date(),
            isAvailable: true,
            textSnippet: trimmed
        )

        insertItem(item)
        return item
    }

    func removeItem(id: String) {
        if let idx = items.firstIndex(where: { $0.id == id }) {
            let removed = items.remove(at: idx)
            undoStack.append(removed)
            savePersistedItems()
            onItemsChanged?(items)
        }
    }

    func undoRemove() {
        guard let last = undoStack.popLast() else { return }
        items.insert(last, at: 0)
        savePersistedItems()
        onItemsChanged?(items)
    }

    func clearAll() {
        guard !items.isEmpty else { return }
        undoStack.append(contentsOf: items)
        items.removeAll()
        savePersistedItems()
        onItemsChanged?(items)
    }

    private func generateThumbnail(for item: MacShelfItem) {
        if item.thumbnail == nil {
            item.thumbnail = systemIcon(forFilePath: item.url.path, fileExtension: item.fileExtension)
        }
        let size = CGSize(width: 120, height: 120)
        let scale = NSScreen.main?.backingScaleFactor ?? 2.0
        let request = QLThumbnailGenerator.Request(
            fileAt: item.url,
            size: size,
            scale: scale,
            representationTypes: .thumbnail
        )
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak item] rep, _ in
            guard let rep = rep else { return }
            DispatchQueue.main.async {
                item?.thumbnail = rep.nsImage
            }
        }
    }
}

private final class MacIslandHostingView: NSHostingView<AnyView> {
    var onMouseEntered: (() -> Void)?
    var onMouseExited: (() -> Void)?
    var onDraggingEntered: ((NSDraggingInfo) -> NSDragOperation)?
    var onDraggingUpdated: ((NSDraggingInfo, NSPoint, NSRect) -> NSDragOperation)?
    var onDraggingExited: ((NSDraggingInfo?) -> Void)?
    var onPerformDragOperation: ((NSDraggingInfo) -> Bool)?
    
    private var trackingArea: NSTrackingArea?
    
    required init(rootView: AnyView) {
        super.init(rootView: rootView)
        self.wantsLayer = true
        self.layer?.backgroundColor = NSColor.clear.cgColor
        // 窗口高度动画时不要缩放一张旧的居中快照，否则顶部会短暂
        // 离开菜单栏。逐帧重绘可以让新增高度只向下显露。
        self.layerContentsRedrawPolicy = .duringViewResize
        registerForDraggedTypes([
            .fileURL,
            .string,
            .png,
            .tiff,
            .rtf
        ])
    }

    // 灵动岛本身已经按真实刘海高度预留了 topInset。NSHostingView 再
    // 注入系统安全区会造成展开途中出现第二段顶部空隙。
    override var safeAreaInsets: NSEdgeInsets {
        NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
    }
    
    @MainActor required dynamic init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea = trackingArea {
            removeTrackingArea(trackingArea)
        }
        let options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeAlways, .inVisibleRect]
        trackingArea = NSTrackingArea(rect: bounds, options: options, owner: self, userInfo: nil)
        addTrackingArea(trackingArea!)
    }
    
    override func mouseEntered(with event: NSEvent) {
        onMouseEntered?()
    }
    
    override func mouseExited(with event: NSEvent) {
        onMouseExited?()
    }

    // 灵动岛是 nonactivatingPanel，必须显式接受 first mouse，否则用户
    // 从其他 App 点击按钮时，第一次点击可能只被窗口系统吞掉。
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        onDraggingEntered?(sender) ?? []
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        let location = convert(sender.draggingLocation, from: nil)
        return onDraggingUpdated?(sender, location, bounds) ?? []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        onDraggingExited?(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        onPerformDragOperation?(sender) ?? false
    }
}

private final class MacIslandPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool {
        true
    }

    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = MacPomodoroStatusBarController.shared
        panel.delegate = MacPomodoroStatusBarController.shared
    }

    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49 { // Spacebar for QuickLook
            if let item = MacShelfManager.shared.items.first {
                MacPomodoroStatusBarController.shared.toggleQuickLook(for: item.url)
                return
            }
        }
        super.keyDown(with: event)
    }
}

class IslandStateModel: ObservableObject {
    @Published var phase: String = "idle"
    @Published var timeText: String = ""
    @Published var todoTitle: String = ""
    @Published var isPaused = false
    @Published var isRemote = false
    @Published var expanded = false
    @Published var detailed = false
    @Published var hasNotch = false
    @Published var topInset: CGFloat = 0
    @Published var notchWidth: CGFloat = 0
    @Published var isIdle = true
    @Published var focusCurrentCycle = 1
    @Published var focusTotalCycles = 1
    @Published var focusPlannedSeconds: Int64 = 0
    @Published var focusTargetEndMs: Int64 = 0
    @Published var focusSessionStartMs: Int64 = 0
    @Published var focusAccumulatedMs: Int64 = 0
    @Published var focusPauseStartMs: Int64 = 0
    @Published var focusPausedAtMs: Int64 = 0
    @Published var focusMode = "countdown"
    @Published var focusNote = ""
    @Published var focusTagNames: [String] = []
    @Published var focusTodoId = ""
    @Published var focusPlanBlockId = ""
    @Published var sourceDeviceName = ""
    @Published var reminderActive = false
    @Published var reminderTitle = ""
    @Published var reminderBody = ""
    @Published var reminderType = ""
    @Published var reminderCountdownCategory = ""
    @Published var reminderCountdownTitle = ""
    @Published var reminderQueueCount = 0
    @Published var activityActive = false
    @Published var activityKind = ""
    @Published var activityTitle = ""
    @Published var activityId = ""
    @Published var activitySubtitle = ""
    @Published var activityDetail = ""
    @Published var activityRelatedTodoId = ""
    @Published var activityGroupName = ""
    @Published var activityStartMs: Int64 = 0
    @Published var activityEndMs: Int64 = 0
    @Published var nextActivityId = ""
    @Published var nextActivityKind = ""
    @Published var nextActivityTitle = ""
    @Published var nextActivitySubtitle = ""
    @Published var nextActivityStartMs: Int64 = 0
    @Published var nextActivityEndMs: Int64 = 0
    @Published fileprivate var todayTodos: [MacIslandTodoSummary] = []
    @Published var todayTodosExpanded = false
    @Published var reminderTimeText = ""
    @Published var reminderDetailText = ""
    @Published var reminderNextTitle = ""
    @Published var reminderNextTimeText = ""
    @Published var reminderEntityKind = ""
    @Published var reminderEntityId = ""
    @Published var overviewLoaded = false
    @Published var todayFocusBaseSeconds: Int64 = 0
    @Published var todayFocusBaseCount = 0
    @Published var includeCurrentFocus = false
    @Published var countdownTitle = ""
    @Published var countdownTargetMs: Int64 = 0
    @Published var countdownDays = -1
    @Published var clipboardLinkActive = false
    @Published var clipboardLinkDisplay = ""
    @Published fileprivate var clipboardBrowsers: [MacClipboardBrowser] = []
    @Published var selectedClipboardBrowserID = ""
    @Published var nowPlayingActive = false
    @Published var nowPlayingTitle = ""
    @Published var nowPlayingArtist = ""
    @Published var nowPlayingAlbum = ""
    @Published var nowPlayingArtwork: NSImage?
    @Published var nowPlayingDuration: Double = 0
    @Published var nowPlayingElapsedTime: Double = 0
    @Published var nowPlayingPlaybackRate: Double = 0
    @Published var nowPlayingUpdatedAt = Date()
    @Published var nowPlayingIsPlaying = false
    @Published var nowPlayingAppName = ""
    @Published var nowPlayingAppIcon: NSImage?
    @Published fileprivate var nowPlayingLyrics: [MacLyricLine] = []
    @Published var revealHeight: CGFloat = 0

    // MARK: - Shelf & Clipboard Extension
    @Published var isDragActive: Bool = false
    @Published var activeDropZone: Int = 0 // 0: none, 1: shelf, 2: aiTodo
    @Published var shelfExpanded: Bool = false
    @Published var shelfItems: [MacShelfItem] = []
    @Published var shelfCanUndo: Bool = false
    @Published var clipboardHasFiles: Bool = false
    @Published var clipboardFileCount: Int = 0
    @Published var clipboardFiles: [URL] = []
    @Published var clipboardFirstFileName: String = ""
    @Published var clipboardFirstFileExtension: String = ""
    @Published var clipboardFirstFileSize: String = ""
    @Published var clipboardFirstFileThumbnail: NSImage?
    @Published var clipboardFirstFileIsAiRecognizable: Bool = false
    @Published var clipboardHasImage: Bool = false
    @Published var clipboardImage: NSImage?
    @Published var clipboardHasText: Bool = false
    @Published var clipboardText: String = ""
    @Published var clipboardTextPreview: String = ""
    @Published var clipboardTextExtension: String = "txt"
    @Published var clipboardTextCharCount: Int = 0

    var onExpansionChanged: ((Bool, Bool) -> Void)?
    var onTodayTodosExpansionChanged: ((Bool) -> Void)?
    var onTogglePause: (() -> Void)?
    var onStop: (() -> Void)?
    var onOpenApp: (() -> Void)?
    var onOpenEntity: ((String, String) -> Void)?
    var onStartFocus: ((String, String) -> Void)?
    var onCompleteTodo: ((String) -> Void)?
    var onAcknowledgeReminder: (() -> Void)?
    var onSnoozeReminder: (() -> Void)?
    var onOpenClipboardLink: (() -> Void)?
    var onDismissClipboardLink: (() -> Void)?
    var onSelectClipboardBrowser: ((String) -> Void)?
    var onPreviousTrack: (() -> Void)?
    var onToggleMediaPlayback: (() -> Void)?
    var onNextTrack: (() -> Void)?
    var onOpenMusicApp: (() -> Void)?
    var onAddShelfURLs: (([URL]) -> Void)?
    var onRemoveShelfItem: ((String) -> Void)?
    var onUndoRemoveShelfItem: (() -> Void)?
    var onClearShelf: (() -> Void)?
    var onTriggerAiRecognition: ((MacShelfItem) -> Void)?
    var onPinClipboardFiles: (() -> Void)?
    var onDismissClipboardFiles: (() -> Void)?
    var onTriggerAiRecognitionForClipboardFiles: (() -> Void)?
    var onPinClipboardImage: (() -> Void)?
    var onTriggerAiRecognitionForClipboardImage: (() -> Void)?
    var onDismissClipboardImage: (() -> Void)?
    var onPinClipboardText: (() -> Void)?
    var onTriggerAiRecognitionForClipboardText: (() -> Void)?
    var onDismissClipboardText: (() -> Void)?
    var onQuickLookItem: ((MacShelfItem) -> Void)?

    var isFocusActive: Bool {
        phase == "focusing" || phase == "breaking"
    }

    var focusCycleText: String {
        let cycle = max(1, focusCurrentCycle)
        let total = max(cycle, focusTotalCycles)
        return "第 \(cycle)/\(total) 轮"
    }

    var focusEndText: String {
        if focusMode == "countUp" || focusTargetEndMs <= 0 { return "正计时" }
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let date = Date(timeIntervalSince1970: Double(focusTargetEndMs) / 1000)
        return "\(formatter.string(from: date)) 结束"
    }

    var focusPausedText: String {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let current = isPaused && focusPauseStartMs > 0 ? max(0, now - focusPauseStartMs) : 0
        let minutes = (focusAccumulatedMs + current) / 60_000
        if minutes <= 0 { return isPaused ? "已暂停" : "未暂停" }
        return "已暂停 \(minutes) 分钟"
    }

    var currentFocusElapsedSeconds: Int64 {
        guard includeCurrentFocus, phase == "focusing", focusSessionStartMs > 0 else { return 0 }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let frozenNow = isPaused
            ? max(focusSessionStartMs, max(focusPausedAtMs, focusPauseStartMs))
            : now
        return max(0, frozenNow - focusSessionStartMs - focusAccumulatedMs) / 1000
    }

    var todayFocusDisplayCount: Int {
        todayFocusBaseCount + (currentFocusElapsedSeconds > 0 ? 1 : 0)
    }

    var todayFocusDurationText: String {
        let totalMinutes = max(0, todayFocusBaseSeconds + currentFocusElapsedSeconds) / 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours <= 0 { return "\(minutes) 分钟" }
        if minutes == 0 { return "\(hours) 小时" }
        return "\(hours) 小时 \(minutes) 分"
    }

    var countdownRemainingText: String {
        if countdownDays < 0 { return "暂无" }
        if countdownDays == 0 { return "就在今天" }
        return "还有 \(countdownDays) 天"
    }

    var countdownDateText: String {
        guard countdownTargetMs > 0 else { return "" }
        let formatter = DateFormatter()
        formatter.dateFormat = "M月d日"
        return formatter.string(from: Date(timeIntervalSince1970: Double(countdownTargetMs) / 1000))
    }

    var selectedClipboardBrowserName: String {
        clipboardBrowsers.first(where: {
            $0.id == selectedClipboardBrowserID
        })?.name ?? "系统默认浏览器"
    }
}


struct BottomRoundedRectangle: Shape {
    var cornerRadius: CGFloat
    
    func path(in rect: CGRect) -> Path {
        var path = Path()
        
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - cornerRadius))
        path.addArc(center: CGPoint(x: rect.maxX - cornerRadius, y: rect.maxY - cornerRadius),
                    radius: cornerRadius,
                    startAngle: Angle(degrees: 0),
                    endAngle: Angle(degrees: 90),
                    clockwise: false)
        path.addLine(to: CGPoint(x: rect.minX + cornerRadius, y: rect.maxY))
        path.addArc(center: CGPoint(x: rect.minX + cornerRadius, y: rect.maxY - cornerRadius),
                    radius: cornerRadius,
                    startAngle: Angle(degrees: 90),
                    endAngle: Angle(degrees: 180),
                    clockwise: false)
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        
        return path
    }
}

struct MacIslandSwiftUIView: View {
    @ObservedObject var model: IslandStateModel
    @Namespace private var focusTimerNamespace
    @State private var compactMediaRotationStart = Date()
    
    var body: some View {
        ZStack(alignment: .top) {
            Color.black
                .frame(maxWidth: .infinity)
                .frame(height: max(0, model.revealHeight))
                .clipShape(BottomRoundedRectangle(cornerRadius: model.expanded ? 22 : 18))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .edgesIgnoringSafeArea(.all)
                // 黑色底板必须跟随宿主窗口逐帧立即铺满。若继承 expanded
                // 的弹簧事务，它会以自身中心插值尺寸，出现从中间向上下
                // 生长、刘海连接处短暂缺块的问题。
                .transaction { transaction in
                    transaction.animation = nil
                    transaction.disablesAnimations = true
                }
            
            // 顶部补黑层只用于展开态。是否有实时内容不能作为条件：
            // 有“当前事项”的界面虽然不是 idle，视觉上仍是收起态；此时
            // 若叠加矩形补黑层，它会从圆角后面伸出两条直边。
            if model.hasNotch && model.expanded {
                Color.black
                    .frame(maxWidth: .infinity)
                    .frame(height: max(model.topInset, 28))
                    .frame(maxHeight: .infinity, alignment: .top)
                    .edgesIgnoringSafeArea(.all)
                    .transaction { transaction in
                        transaction.animation = nil
                        transaction.disablesAnimations = true
                    }
            }

            Group {
                if model.hasNotch && !model.expanded {
                    if showsCompactContent {
                        VStack(spacing: 0) {
                            compactNotchView
                                .frame(height: max(model.topInset, 28))
                            if showsCompactLyrics {
                                compactLyricsView
                            }
                        }
                            .padding(.horizontal, 8)
                            .onTapGesture { expandFromCompact() }
                    }
                } else {
                    VStack(spacing: 0) {
                        if model.hasNotch {
                            Color.clear.frame(height: max(model.topInset, 28))
                        } else {
                            Color.clear.frame(height: 6)
                        }

                        VStack(spacing: 0) {
                            if model.isDragActive {
                                shelfDropZoneView
                            } else if model.expanded {
                                if model.isFocusActive {
                                    expandedFocusView
                                    if model.reminderActive {
                                        reminderCard.padding(.top, 12)
                                    } else if model.clipboardLinkActive {
                                        clipboardLinkCard.padding(.top, 12)
                                    } else if model.activityActive {
                                        activityCard.padding(.top, 12)
                                    }
                                } else if model.reminderActive {
                                    expandedReminderView
                                } else if model.clipboardLinkActive {
                                    expandedClipboardLinkView
                                } else {
                                    expandedActivityView
                                }

                                if !model.shelfItems.isEmpty || model.clipboardHasFiles || model.clipboardHasImage || model.clipboardHasText {
                                    if model.isFocusActive || model.reminderActive || model.clipboardLinkActive || hasActiveActivity {
                                        shelfDrawerCard.padding(.top, 10)
                                    }
                                }

                                if model.detailed && !model.isIdle {
                                    overviewCards.padding(.top, 12)
                                }
                            } else {
                                if model.isFocusActive {
                                    VStack(spacing: 0) {
                                        compactFocusView
                                            .onTapGesture { expandFromCompact() }
                                        if showsCompactLyrics {
                                            compactLyricsView
                                        }
                                    }
                                } else {
                                    VStack(spacing: 0) {
                                        compactActivityView
                                            .onTapGesture { expandFromCompact() }
                                        if showsCompactLyrics {
                                            compactLyricsView
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.bottom, 16)
                        .padding(.top, 8)
                    }
                }
            }
            // 只裁切移动中的文字/按钮，黑色底板和刘海顶部连接层不参与
            // 遮罩，避免展开过程中屏幕顶部再次出现透明缺口。
            .mask(
                VStack(spacing: 0) {
                    Rectangle()
                        .frame(height: max(0, model.revealHeight))
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
        .colorScheme(.dark)
        .onChange(of: shouldRotateCompactMedia) { isRotating in
            if isRotating {
                compactMediaRotationStart = Date()
            }
        }
    }

    private func expandFromCompact() {
        guard !model.expanded else { return }
        withAnimation(islandExpansionAnimation) {
            model.expanded = true
            model.detailed = false
        }
        model.onExpansionChanged?(true, false)
    }

    private func toggleDetailed() {
        guard model.expanded else { return }
        let nextDetailed = !model.detailed
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            model.detailed = nextDetailed
        }
        model.onExpansionChanged?(true, nextDetailed)
    }
    
    @ViewBuilder
    var compactNotchView: some View {
        if shouldRotateCompactMedia {
            if #available(macOS 12.0, *) {
                TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                    compactNotchContent(
                        showingMedia: shouldShowCompactMedia(at: timeline.date)
                    )
                }
            } else {
                compactNotchContent(showingMedia: false)
            }
        } else {
            compactNotchContent(
                showingMedia: compactHasMedia && !hasCompactPriorityActivity
            )
        }
    }

    private func compactNotchContent(showingMedia: Bool) -> some View {
        let contextTitle = showingMedia ? model.nowPlayingTitle : compactContextTitle
        let contextDetail = showingMedia ? nowPlayingSubtitle : compactContextDetail
        let leadingIconName = showingMedia ? "music.note" : compactLeadingIconName
        let leadingIconColor: Color = showingMedia ? .purple : compactLeadingIconColor
        let rightTopText = showingMedia
            ? (model.nowPlayingIsPlaying ? "播放中" : "已暂停")
            : compactRightTopText
        let rightBottomText = showingMedia ? "音乐" : compactRightBottomText

        return HStack(spacing: 0) {
            HStack(spacing: 7) {
                if !showingMedia && model.reminderActive && model.reminderType == "countdown" {
                    MacAnimatedCountdownSymbolView(
                        category: model.reminderCountdownCategory,
                        size: 12
                    )
                } else {
                    Image(systemName: leadingIconName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(leadingIconColor)
                }

                VStack(alignment: .leading, spacing: 1) {
                    if model.isFocusActive {
                        Text(compactContextTitle)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .matchedGeometryEffect(
                                id: "focusEventTitle",
                                in: focusTimerNamespace,
                                properties: .position,
                                anchor: .center
                            )
                            .zIndex(9)
                    } else {
                        MacMarqueeText(
                            text: contextTitle,
                            fontSize: 10.5,
                            foregroundColor: .white
                        )
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id("compact-title-\(contextTitle)")
                    }
                    if model.isFocusActive && !focusTagSummary.isEmpty {
                        Text(focusTagSummary)
                            .font(.system(size: 8.5, weight: .medium))
                            .foregroundColor(.purple)
                            .lineLimit(1)
                            .matchedGeometryEffect(
                                id: "focusTags",
                                in: focusTimerNamespace,
                                properties: .position,
                                anchor: .center
                            )
                            .zIndex(8)
                    } else {
                        MacMarqueeText(
                            text: contextDetail,
                            fontSize: 8.5,
                            foregroundColor: model.isFocusActive ? .purple : .white.opacity(0.48)
                        )
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id("compact-detail-\(contextDetail)")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Color.clear
                .frame(width: max(model.notchWidth, 160))

            HStack(spacing: 6) {
                if !model.shelfItems.isEmpty
                    && (model.isFocusActive || hasCompactPriorityActivity || compactHasMedia) {
                    HStack(spacing: 3) {
                        Image(systemName: "paperclip")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundColor(.cyan)
                        Text("\(model.shelfItems.count)")
                            .font(.system(size: 9.5, weight: .bold).monospacedDigit())
                            .foregroundColor(.cyan)
                    }
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.cyan.opacity(0.18))
                    .clipShape(Capsule())
                }

                VStack(alignment: .trailing, spacing: 1) {
                    if model.isFocusActive {
                        Text(model.timeText)
                            .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                            .foregroundColor(.white)
                            .fixedSize(horizontal: true, vertical: true)
                            .matchedGeometryEffect(
                                id: "focusTimer",
                                in: focusTimerNamespace,
                                properties: .position,
                                anchor: .center
                            )
                            .zIndex(10)
                    } else {
                        Text(rightTopText)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                    }
                    Text(rightBottomText)
                        .font(.system(size: 8.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.5))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var shouldRotateCompactMedia: Bool {
        !model.isFocusActive && hasCompactPriorityActivity && compactHasMedia
    }

    private func shouldShowCompactMedia(at date: Date) -> Bool {
        guard shouldRotateCompactMedia else {
            return compactHasMedia && !hasCompactPriorityActivity
        }

        let elapsed = max(0, date.timeIntervalSince(compactMediaRotationStart))
        let phase = elapsed.truncatingRemainder(dividingBy: macCompactMediaRotationPeriod)
        return phase >= macCompactMediaRotationPeriod - macCompactMediaRotationDuration
    }

    private var compactLeadingIconName: String {
        if model.isFocusActive {
            return model.phase == "breaking"
                ? "cup.and.saucer.fill"
                : "hourglass.tophalf.filled"
        }
        if hasCompactPriorityActivity {
            return activityIconName(compactPriorityActivityKind)
        }
        if compactHasMedia {
            return "music.note"
        }
        if !model.shelfItems.isEmpty {
            return "tray.full.fill"
        }
        return "checklist"
    }

    private var compactLeadingIconColor: Color {
        if model.isFocusActive {
            return model.phase == "breaking" ? .blue : .orange
        }
        if !model.shelfItems.isEmpty && !hasCompactPriorityActivity && !compactHasMedia {
            return .cyan
        }
        return hasCompactPriorityActivity ? .orange : .purple
    }

    private var compactRightTopText: String {
        if model.reminderActive && model.reminderType == "countdown" {
            return "就在今天"
        }
        if hasCompactPriorityActivity {
            return model.activityActive ? "进行中" : "下一项"
        }
        if compactHasMedia {
            return model.nowPlayingIsPlaying ? "播放中" : "已暂停"
        }
        if !model.shelfItems.isEmpty {
            return "\(model.shelfItems.count) 个文件"
        }
        return "进行中"
    }

    private var compactRightBottomText: String {
        if model.isFocusActive {
            return compactStatusText
        }
        if model.reminderActive && model.reminderType == "countdown" {
            return "倒数日"
        }
        if hasCompactPriorityActivity {
            return compactPriorityActivityKind == "todo"
                ? (model.activityActive ? "待办" : "待处理")
                : activityKindLabel(compactPriorityActivityKind)
        }
        if !model.shelfItems.isEmpty && !compactHasMedia {
            return "中转暂存"
        }
        return compactHasMedia ? "音乐" : compactStatusText
    }

    private var compactContextTitle: String {
        if model.isFocusActive {
            return model.todoTitle.isEmpty ? "自由专注" : model.todoTitle
        }
        if model.reminderActive && model.reminderType == "countdown" {
            return model.reminderCountdownTitle.isEmpty
                ? model.reminderTitle
                : model.reminderCountdownTitle
        }
        if hasCompactPriorityActivity {
            return compactPriorityActivityTitle
        }
        if compactHasMedia {
            return model.nowPlayingTitle
        }
        if !model.shelfItems.isEmpty {
            return "中转暂存"
        }
        return "CountDownTodo"
    }

    private func countdownCategoryColor(_ category: String) -> Color {
        switch category {
        case "birthday": return .orange
        case "anniversary": return .pink
        case "exam": return .indigo
        case "holiday": return .cyan
        case "travel": return .blue
        case "deadline": return .red
        default: return .orange
        }
    }

    private func countdownCategoryLabel(_ category: String) -> String {
        switch category {
        case "birthday": return "生日"
        case "anniversary": return "纪念日"
        case "exam": return "考试"
        case "holiday": return "假期"
        case "travel": return "出行"
        case "deadline": return "重要节点"
        default: return "倒数日"
        }
    }

    private var compactContextDetail: String {
        if model.isFocusActive {
            return focusTagSummary.isEmpty
                ? (model.phase == "breaking" ? "休息阶段" : "未设置标签")
                : focusTagSummary
        }
        if model.reminderActive && model.reminderType == "countdown" {
            return "\(countdownCategoryLabel(model.reminderCountdownCategory)) · 今天"
        }
        if hasCompactPriorityActivity {
            return compactPriorityActivityDetail
        }
        if compactHasMedia {
            return nowPlayingSubtitle
        }
        if !model.shelfItems.isEmpty {
            return "已暂存 \(model.shelfItems.count) 项 · 随时拖出"
        }
        return "当前事项"
    }

    private var compactHasMedia: Bool {
        model.nowPlayingActive
            && !model.nowPlayingTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var hasActiveActivity: Bool {
        model.activityActive
            && !model.activityTitle
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty
    }

    private var compactPriorityActivityTitle: String {
        if model.activityActive,
           !model.activityTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return model.activityTitle
        }
        if !model.nextActivityTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return model.nextActivityTitle
        }
        return model.todayTodos.first?.title ?? ""
    }

    private var compactPriorityActivityKind: String {
        if model.activityActive,
           !model.activityTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return model.activityKind
        }
        if !model.nextActivityTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return model.nextActivityKind
        }
        return "todo"
    }

    private var hasCompactPriorityActivity: Bool {
        !compactPriorityActivityTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var compactPriorityActivityDetail: String {
        if model.activityActive,
           !model.activityTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let group = model.activityGroupName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !group.isEmpty { return group }
            let subtitle = model.activitySubtitle.trimmingCharacters(in: .whitespacesAndNewlines)
            if !subtitle.isEmpty { return subtitle }
            return activityKindLabel(model.activityKind)
        }
        if !model.nextActivityTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "下一项 · " + activityKindLabel(model.nextActivityKind)
        }
        let group = model.todayTodos.first?.groupName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return group.isEmpty ? "待处理" : "待办 · " + group
    }

    private var showsCompactContent: Bool {
        // 有实时活动或暂存文件时展示两侧内容；只有完全空闲时才收回原刘海尺寸。
        return !model.isIdle || !model.shelfItems.isEmpty
    }

    private var focusTagSummary: String {
        model.focusTagNames.prefix(2).joined(separator: " · ")
    }

    private var compactStatusText: String {
        if model.isFocusActive {
            if model.isPaused { return "已暂停" }
            if model.phase == "breaking" { return "休息中" }
            if model.isRemote { return "其他设备" }
            return "专注中"
        }
        if hasCompactPriorityActivity {
            return model.activityActive ? "进行中" : "待处理"
        }
        if compactHasMedia {
            return model.nowPlayingIsPlaying ? "播放中" : "已暂停"
        }
        if model.isRemote { return "其他设备" }
        return "正在发生"
    }

    private var showsCompactLyrics: Bool {
        compactMediaIsPlaying && !model.nowPlayingLyrics.isEmpty
    }

    private var compactMediaIsPlaying: Bool {
        compactHasMedia && model.nowPlayingIsPlaying
    }

    @ViewBuilder
    private var compactLyricsView: some View {
        if #available(macOS 12.0, *) {
            TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                compactLyricRow(at: timeline.date)
            }
        } else {
            compactLyricRow(at: Date())
        }
    }

    private func compactLyricRow(at date: Date) -> some View {
        let elapsed = nowPlayingElapsed(at: date)
        let lines = model.nowPlayingLyrics
        let currentIndex = lines.lastIndex { $0.timestamp <= elapsed }
        let currentLine = currentIndex.map { lines[$0] } ?? lines.first
        let nextIndex = currentIndex.map { $0 + 1 } ?? 1
        let nextLine = nextIndex < lines.count ? lines[nextIndex] : nil
        let transitionIdentifier = currentLine?.id ?? "compact-lyrics-waiting"

        return HStack(spacing: 6) {
            Image(systemName: "quote.bubble.fill")
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(.white.opacity(0.42))
                .frame(width: 13)

            MacMarqueeText(
                text: currentLine?.text ?? "即将播放歌词",
                fontSize: 11,
                foregroundColor: .white.opacity(currentLine == nil ? 0.52 : 0.9),
                scrollProgress: compactLyricScrollProgress(
                    currentLine: currentLine,
                    nextLine: nextLine,
                    elapsed: elapsed
                )
            )
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(transitionIdentifier)
                .transition(.asymmetric(
                    insertion: .move(edge: .bottom).combined(with: .opacity),
                    removal: .move(edge: .top).combined(with: .opacity)
                ))
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .frame(height: macCompactLyricsHeight)
        .clipped()
        .animation(.easeInOut(duration: 0.28), value: transitionIdentifier)
    }

    private func compactLyricScrollProgress(
        currentLine: MacLyricLine?,
        nextLine: MacLyricLine?,
        elapsed: Double
    ) -> CGFloat? {
        guard let currentLine else { return nil }

        let endTimestamp: Double
        if let nextLine, nextLine.timestamp > currentLine.timestamp {
            endTimestamp = nextLine.timestamp
        } else if model.nowPlayingDuration > currentLine.timestamp {
            endTimestamp = model.nowPlayingDuration
        } else {
            endTimestamp = currentLine.timestamp + 5
        }

        let duration = max(0.25, endTimestamp - currentLine.timestamp)
        let rawProgress = min(
            max((elapsed - currentLine.timestamp) / duration, 0),
            1
        )
        // 给每句歌词留出开头约四分之一的时间，先完整看见句首；
        // 中段加速，末尾减速并在下一句开始前到达句尾。
        let holdFraction = duration >= 2.5 ? 0.22 : 0.10
        let scrollProgress = min(
            max((rawProgress - holdFraction) / (1 - holdFraction), 0),
            1
        )
        let easedProgress = scrollProgress * scrollProgress
            * (3 - 2 * scrollProgress)
        return CGFloat(easedProgress)
    }

    
    var overviewCards: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("今日专注")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.5))
                    Spacer()
                    Text(model.overviewLoaded
                         ? "\(model.todayFocusDisplayCount) 次"
                         : "同步中")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.5))
                }
                .frame(height: 14)
                
                Text(model.overviewLoaded ? model.todayFocusDurationText : "—")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(Color(red: 1.0, green: 0.6, blue: 0.0))
                    .frame(height: 18)
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(Color.white.opacity(0.06))
            .cornerRadius(11)
            
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(!model.overviewLoaded || model.countdownTitle.isEmpty
                         ? "倒数日"
                         : model.countdownTitle)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.5))
                        .lineLimit(1)
                    Spacer()
                    Text(model.overviewLoaded ? model.countdownDateText : "同步中")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.5))
                }
                .frame(height: 14)
                
                Text(model.overviewLoaded ? model.countdownRemainingText : "—")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(Color.purple)
                    .frame(height: 18)
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(Color.white.opacity(0.06))
            .cornerRadius(11)
        }
        .frame(height: 56)
    }

    var nowPlayingCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Group {
                    if let artwork = model.nowPlayingArtwork {
                        Image(nsImage: artwork)
                            .resizable()
                            .scaledToFill()
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.white.opacity(0.08))
                            Image(systemName: "music.note")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.white.opacity(0.65))
                        }
                    }
                }
                .frame(width: 38, height: 38)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 3) {
                    Text(model.nowPlayingTitle)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)

                    Text(nowPlayingSubtitle)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.48))
                        .lineLimit(1)

                    nowPlayingProgressView
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 4) {
                    mediaControlButton(
                        systemName: "backward.fill",
                        action: { model.onPreviousTrack?() }
                    )
                    mediaControlButton(
                        systemName: model.nowPlayingIsPlaying ? "pause.fill" : "play.fill",
                        emphasized: true,
                        action: { model.onToggleMediaPlayback?() }
                    )
                    mediaControlButton(
                        systemName: "forward.fill",
                        action: { model.onNextTrack?() }
                    )
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 52)

            if !model.nowPlayingLyrics.isEmpty {
                Rectangle()
                    .fill(Color.white.opacity(0.07))
                    .frame(height: 1)
                    .padding(.horizontal, 10)

                nowPlayingLyricsView
            }
        }
        .frame(height: model.nowPlayingLyrics.isEmpty ? 52 : 92)
        .background(Color.white.opacity(0.06))
        .cornerRadius(11)
    }

    @ViewBuilder
    private var nowPlayingLyricsView: some View {
        if #available(macOS 12.0, *) {
            TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                lyricRows(at: timeline.date)
            }
        } else {
            lyricRows(at: Date())
        }
    }

    private func lyricRows(at date: Date) -> some View {
        let elapsed = nowPlayingElapsed(at: date)
        let lines = model.nowPlayingLyrics
        let currentIndex = lines.lastIndex { $0.timestamp <= elapsed }
        let currentLine = currentIndex.map { lines[$0] }
        let nextIndex = currentIndex.map { $0 + 1 } ?? 0
        let nextLine = nextIndex < lines.count ? lines[nextIndex] : nil
        let transitionIdentifier = currentLine?.id ?? "lyrics-waiting"

        return HStack(spacing: 8) {
            Image(systemName: "quote.bubble.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.white.opacity(0.5))
                .frame(width: 14)

            VStack(alignment: .leading, spacing: 2) {
                Text(currentLine?.text ?? "即将播放歌词")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(.white.opacity(currentLine == nil ? 0.55 : 0.92))
                    .lineLimit(1)
                    .id(transitionIdentifier)
                    .transition(.asymmetric(
                        insertion: .move(edge: .bottom).combined(with: .opacity),
                        removal: .move(edge: .top).combined(with: .opacity)
                    ))

                if let nextLine = nextLine {
                    Text(nextLine.text)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.36))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .frame(height: 39)
        .clipped()
        .animation(.easeInOut(duration: 0.28), value: transitionIdentifier)
    }

    @ViewBuilder
    private var nowPlayingProgressView: some View {
        if model.nowPlayingDuration > 0 {
            if #available(macOS 12.0, *) {
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    mediaProgressBar(at: timeline.date)
                }
            } else {
                mediaProgressBar(at: Date())
            }
        } else {
            Color.clear.frame(height: 3)
        }
    }

    private func mediaProgressBar(at date: Date) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.12))
                Capsule()
                    .fill(Color.white.opacity(0.58))
                    .frame(width: geometry.size.width * nowPlayingProgress(at: date))
            }
        }
        .frame(height: 3)
    }

    private func nowPlayingProgress(at date: Date) -> CGFloat {
        guard model.nowPlayingDuration > 0 else { return 0 }
        return CGFloat(min(
            1,
            max(0, nowPlayingElapsed(at: date) / model.nowPlayingDuration)
        ))
    }

    private func nowPlayingElapsed(at date: Date) -> Double {
        var elapsed = model.nowPlayingElapsedTime
        if model.nowPlayingIsPlaying {
            let rate = model.nowPlayingPlaybackRate > 0
                ? model.nowPlayingPlaybackRate
                : 1
            elapsed += max(0, date.timeIntervalSince(model.nowPlayingUpdatedAt)) * rate
        }
        guard model.nowPlayingDuration > 0 else { return max(0, elapsed) }
        return min(model.nowPlayingDuration, max(0, elapsed))
    }

    private var nowPlayingSubtitle: String {
        let artist = model.nowPlayingArtist.trimmingCharacters(in: .whitespacesAndNewlines)
        let album = model.nowPlayingAlbum.trimmingCharacters(in: .whitespacesAndNewlines)
        let metadata = [artist, album]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        if !metadata.isEmpty { return metadata }
        return model.nowPlayingIsPlaying ? "正在播放" : "已暂停"
    }

    private func mediaControlButton(
        systemName: String,
        size: CGFloat = 10.5,
        buttonSize: CGFloat = 26,
        emphasized: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: buttonSize, height: buttonSize)
                .background(Color.white.opacity(emphasized ? 0.16 : 0.06))
                .clipShape(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private var compactNowPlayingBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    ZStack(alignment: .bottomTrailing) {
                        Group {
                            if let artwork = model.nowPlayingArtwork {
                                Image(nsImage: artwork)
                                    .resizable()
                                    .scaledToFill()
                            } else {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(Color.white.opacity(0.08))
                                    Image(systemName: "music.note")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(.white.opacity(0.7))
                                }
                            }
                        }
                        .frame(width: 28, height: 28)
                        .clipShape(RoundedRectangle(cornerRadius: 6))

                        if let appIcon = model.nowPlayingAppIcon {
                            Image(nsImage: appIcon)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 11, height: 11)
                                .clipShape(RoundedRectangle(cornerRadius: 2.5))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 2.5)
                                        .stroke(Color.black.opacity(0.65), lineWidth: 0.8)
                                    )
                                    .offset(x: 2.5, y: 2.5)
                            }
                        }
                        .frame(width: 30, height: 30)

                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 3) {
                                Text(model.nowPlayingTitle)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Image(systemName: "arrow.up.forward")
                                    .font(.system(size: 7.5, weight: .bold))
                                    .foregroundColor(.white.opacity(0.45))
                            }

                            HStack(spacing: 4) {
                                if !model.nowPlayingAppName.isEmpty {
                                    Text(model.nowPlayingAppName)
                                        .font(.system(size: 8.5, weight: .semibold))
                                        .foregroundColor(.white.opacity(0.85))
                                        .padding(.horizontal, 3.5)
                                        .padding(.vertical, 0.5)
                                        .background(Color.white.opacity(0.12))
                                        .cornerRadius(3)
                                }
                                Text(nowPlayingSubtitle)
                                    .font(.system(size: 9.5))
                                    .foregroundColor(.white.opacity(0.48))
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        model.onOpenMusicApp?()
                    }
                    .help("打开 \(model.nowPlayingAppName)")

                HStack(spacing: 3) {
                    mediaControlButton(
                        systemName: "backward.fill",
                        size: 8.5,
                        buttonSize: 22,
                        action: { model.onPreviousTrack?() }
                    )
                    mediaControlButton(
                        systemName: model.nowPlayingIsPlaying ? "pause.fill" : "play.fill",
                        size: 10,
                        buttonSize: 24,
                        emphasized: true,
                        action: { model.onToggleMediaPlayback?() }
                    )
                    mediaControlButton(
                        systemName: "forward.fill",
                        size: 8.5,
                        buttonSize: 22,
                        action: { model.onNextTrack?() }
                    )
                }
            }
            .padding(.horizontal, 9)
            .frame(height: 38)

            if !model.nowPlayingLyrics.isEmpty {
                Rectangle()
                    .fill(Color.white.opacity(0.07))
                    .frame(height: 0.5)
                    .padding(.horizontal, 8)

                nowPlayingLyricsView
                    .frame(height: 36)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        model.onOpenMusicApp?()
                    }
            }
        }
        .frame(maxWidth: .infinity)
        .background(Color.white.opacity(0.06))
        .cornerRadius(11)
    }

    var compactFocusView: some View {
        HStack(spacing: 8) {
            let color = model.phase == "breaking" ? Color.blue : Color.purple
            Image(systemName: model.phase == "breaking" ? "cup.and.saucer.fill" : "hourglass.tophalf.filled")
                .foregroundColor(color)
                .font(.system(size: 12))
                .frame(width: 16, alignment: .center)

            VStack(alignment: .leading, spacing: 1) {
                Text(compactContextTitle)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .matchedGeometryEffect(
                        id: "focusEventTitle",
                        in: focusTimerNamespace,
                        properties: .position,
                        anchor: .center
                    )
                    .zIndex(9)
                if !focusTagSummary.isEmpty {
                    Text(focusTagSummary)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(color.opacity(0.85))
                        .lineLimit(1)
                        .matchedGeometryEffect(
                            id: "focusTags",
                            in: focusTimerNamespace,
                            properties: .position,
                            anchor: .center
                        )
                        .zIndex(8)
                } else {
                    Text(compactContextDetail)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(color.opacity(0.85))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 1) {
                Text(model.timeText)
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundColor(.white)
                    .fixedSize(horizontal: true, vertical: true)
                    .matchedGeometryEffect(
                        id: "focusTimer",
                        in: focusTimerNamespace,
                        properties: .position,
                        anchor: .center
                    )
                    .zIndex(10)
                Text(compactStatusText)
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.5))
                }
        }
        .frame(height: 34)
    }
    
    @ViewBuilder
    var compactActivityView: some View {
        if shouldRotateCompactMedia {
            if #available(macOS 12.0, *) {
                TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                    compactActivityContent(
                        showingMedia: shouldShowCompactMedia(at: timeline.date)
                    )
                }
            } else {
                compactActivityContent(showingMedia: false)
            }
        } else {
            compactActivityContent(
                showingMedia: compactHasMedia && !hasCompactPriorityActivity
            )
        }
    }

    private func compactActivityContent(showingMedia: Bool) -> some View {
        let contextTitle = showingMedia ? model.nowPlayingTitle : compactContextTitle
        let contextDetail = showingMedia ? nowPlayingSubtitle : compactContextDetail
        let leadingIconName = showingMedia ? "music.note" : compactLeadingIconName
        let leadingIconColor: Color = showingMedia ? .purple : compactLeadingIconColor
        let statusText = showingMedia
            ? (model.nowPlayingIsPlaying ? "播放中" : "已暂停")
            : compactStatusText

        return HStack(spacing: 8) {
            Image(systemName: leadingIconName)
                .foregroundColor(leadingIconColor)
                .font(.system(size: 12))

            VStack(alignment: .leading, spacing: 1) {
                MacMarqueeText(
                    text: contextTitle,
                    fontSize: 11,
                    foregroundColor: .white
                )
                    .id("compact-title-\(contextTitle)")
                MacMarqueeText(
                    text: contextDetail,
                    fontSize: 9,
                    foregroundColor: .white.opacity(0.48)
                )
                    .id("compact-detail-\(contextDetail)")
            }

            Spacer()

            Text(statusText)
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(.white.opacity(0.5))
        }
        .frame(height: 34)
    }
    
    var expandedFocusView: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                let color = model.phase == "breaking" ? Color.blue : Color.purple
                let title = model.phase == "breaking" ? "休息时间" : (model.isRemote ? "其他设备正在专注" : "正在专注")
                Image(systemName: model.phase == "breaking" ? "cup.and.saucer.fill" : "hourglass.tophalf.filled")
                    .foregroundColor(color)
                    .font(.system(size: 13, weight: .semibold))
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                Text(model.focusCycleText)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(color)

                Button(action: { model.onOpenApp?() }) {
                    HStack(spacing: 4) {
                        Image(nsImage: cdtAppIconImage)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 12, height: 12)
                            .cornerRadius(2.5)
                        Text("打开 CDT")
                            .font(.system(size: 11, weight: .medium))
                        Image(systemName: "arrow.up.forward")
                            .font(.system(size: 7.5, weight: .bold))
                            .foregroundColor(.white.opacity(0.6))
                    }
                    .foregroundColor(.white.opacity(0.85))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("打开倒数待办 (CountdownTodo)")
            }
            .frame(height: 22)
            .contentShape(Rectangle())
            .onTapGesture { toggleDetailed() }

            // 紧凑横向双栏专注卡片：左侧任务与标签，右侧计时与状态
            VStack(spacing: 8) {
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(compactContextTitle)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .matchedGeometryEffect(
                                id: "focusEventTitle",
                                in: focusTimerNamespace,
                                properties: .position,
                                anchor: .center
                            )
                            .zIndex(9)

                        HStack(spacing: 6) {
                            if !focusTagSummary.isEmpty {
                                let tagText = model.focusTagNames.count > 2
                                    ? "\(focusTagSummary) +\(model.focusTagNames.count - 2)"
                                    : focusTagSummary
                                Text(tagText)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(model.phase == "breaking" ? .blue : .purple)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background((model.phase == "breaking" ? Color.blue : Color.purple).opacity(0.18))
                                    .cornerRadius(5)
                                    .lineLimit(1)
                                    .matchedGeometryEffect(
                                        id: "focusTags",
                                        in: focusTimerNamespace,
                                        properties: .position,
                                        anchor: .center
                                    )
                                    .zIndex(8)
                            }

                            let device = model.sourceDeviceName.isEmpty ? (model.isRemote ? "其他设备" : "本机") : model.sourceDeviceName
                            Text("\(device) · \(model.focusPausedText)")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.52))
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(model.timeText)
                            .font(.system(size: 26, weight: .bold).monospacedDigit())
                            .foregroundColor(.white)
                            .fixedSize(horizontal: true, vertical: true)
                            .matchedGeometryEffect(
                                id: "focusTimer",
                                in: focusTimerNamespace,
                                properties: .position,
                                anchor: .center
                            )
                            .zIndex(10)

                        Text(model.focusEndText)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.48))
                            .lineLimit(1)
                    }
                }

                progressView
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.06))
            .cornerRadius(12)
            .contentShape(Rectangle())
            .onTapGesture { model.onOpenApp?() }
            .help("点击打开倒数待办 (CountdownTodo)")

            if model.detailed {
                if !model.focusNote.isEmpty {
                    Text(model.focusNote)
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.8))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(Color.white.opacity(0.05))
                        .cornerRadius(8)
                }
            }
            
            if model.nowPlayingActive {
                if !model.isRemote {
                    let mediaRowHeight: CGFloat = model.nowPlayingLyrics.isEmpty ? 38 : 74.5
                    HStack(spacing: 10) {
                        compactNowPlayingBar

                        VStack(spacing: 6) {
                            Button(action: { model.onTogglePause?() }) {
                                Text(model.isPaused ? "继续" : "暂停")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .frame(height: model.nowPlayingLyrics.isEmpty ? 38 : 34)
                            .background(Color.white.opacity(0.15))
                            .cornerRadius(10)

                            if !model.nowPlayingLyrics.isEmpty {
                                Button(action: { model.onStop?() }) {
                                    Text("结束")
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundColor(.white)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .frame(height: 34)
                                .background(Color.red.opacity(0.8))
                                .cornerRadius(10)
                            }
                        }
                        .frame(width: 75)

                        if model.nowPlayingLyrics.isEmpty {
                            Button(action: { model.onStop?() }) {
                                Text("结束")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .frame(width: 75, height: 38)
                            .background(Color.red.opacity(0.8))
                            .cornerRadius(10)
                        }
                    }
                    .frame(height: mediaRowHeight)
                } else {
                    compactNowPlayingBar
                }
            } else if !model.isRemote {
                HStack(spacing: 10) {
                    Button(action: { model.onTogglePause?() }) {
                        Text(model.isPaused ? "继续" : "暂停")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(height: 38)
                    .background(Color.white.opacity(0.15))
                    .cornerRadius(11)

                    Button(action: { model.onStop?() }) {
                        Text("结束")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(height: 38)
                    .background(Color.red.opacity(0.8))
                    .cornerRadius(11)
                }
            }
        }
    }
    

    var progressView: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.white.opacity(0.12))
                
                let accent = model.phase == "breaking" ? Color.blue : Color.purple
                if model.focusPlannedSeconds <= 0 {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(accent.opacity(0.7))
                        .frame(width: geometry.size.width * 0.32)
                } else {
                    let now = Int64(Date().timeIntervalSince1970 * 1000)
                    let duration = max(1, Double(model.focusPlannedSeconds) * 1000)
                    let progress: Double = {
                        if model.focusSessionStartMs <= 0 {
                            let remaining = max(0, Double(model.focusTargetEndMs - now))
                            return max(0, duration - remaining) / duration
                        } else {
                            let frozenNow = model.isPaused ? max(model.focusPausedAtMs, model.focusPauseStartMs) : now
                            let currentPause = model.isPaused && model.focusPauseStartMs > 0 ? max(0, frozenNow - model.focusPauseStartMs) : 0
                            let elapsed = max(0, Double(frozenNow - model.focusSessionStartMs - model.focusAccumulatedMs - currentPause))
                            return min(duration, elapsed) / duration
                        }
                    }()
                    RoundedRectangle(cornerRadius: 2)
                        .fill(accent)
                        .frame(width: geometry.size.width * CGFloat(progress))
                }
            }
        }
        .frame(height: 6)
    }

    var expandedActivityView: some View {
        Group {
            // Media playback also makes the compact island non-idle. It must
            // not make an empty activity payload render as an ongoing task.
            if !hasActiveActivity {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                            .font(.system(size: 16, weight: .semibold))
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("当前暂无进行中的事项")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundColor(.white)
                            Text(model.nextActivityTitle.isEmpty
                                 ? (model.todayTodos.isEmpty
                                    ? "现在没有需要立即处理的内容"
                                    : "今日待办仍在等你处理")
                                 : "下一项安排已为你准备好")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.5))
                        }
                        Spacer()

                        Button(action: { model.onOpenApp?() }) {
                            HStack(spacing: 5) {
                                Image(nsImage: cdtAppIconImage)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 14, height: 14)
                                    .cornerRadius(3)
                                Text("打开 CDT")
                                    .font(.system(size: 11.5, weight: .medium))
                                Image(systemName: "arrow.up.forward")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.7))
                            }
                            .foregroundColor(.white.opacity(0.88))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.12))
                            .cornerRadius(8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("打开倒数待办 (CountdownTodo)")
                    }
                    .frame(height: 34)

                    if !model.nextActivityTitle.isEmpty && !model.todayTodosExpanded {
                        HStack(spacing: 10) {
                            nextActivityCard
                            todayTodosCard
                        }
                    } else {
                        if !model.nextActivityTitle.isEmpty {
                            nextActivityCard
                        }
                        todayTodosCard
                    }

                    if !model.shelfItems.isEmpty || model.clipboardHasFiles || model.clipboardHasImage || model.clipboardHasText {
                        shelfDrawerCard
                    }

                    if model.nowPlayingActive {
                        compactNowPlayingBar
                    }

                    overviewCards
                }
            } else {
                VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: activityIconName(model.activityKind))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.orange)
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 4) {
                    Text(model.activityTitle)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text(activityKindLabel(model.activityKind))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.orange)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.14))
                            .cornerRadius(6)

                        if !model.activityGroupName.isEmpty {
                            Text(model.activityGroupName)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.5))
                                .lineLimit(1)
                        }
                    }
                }

                Spacer()

                Text(activityRemainingText)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.orange)
            }
            .frame(minHeight: 36)
            .contentShape(Rectangle())
            .onTapGesture { toggleDetailed() }

            HStack(spacing: 8) {
                Image(systemName: "clock")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.55))
                Text(activityTimeRangeText)
                    .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                    .foregroundColor(.white.opacity(0.8))
                Spacer()
                Text("正在进行")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.orange)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.07))
            .cornerRadius(10)
            .padding(.top, 12)

            if !activitySecondaryText.isEmpty {
                Text(activitySecondaryText)
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.62))
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 10)
            }

            if !model.nextActivityTitle.isEmpty {
                HStack(spacing: 9) {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white.opacity(0.4))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("下一项")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.42))
                        Text(model.nextActivityTitle)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white.opacity(0.82))
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(nextActivityTimeText)
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundColor(.white.opacity(0.48))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.05))
                .cornerRadius(10)
                .padding(.top, 10)
            }

            let mediaRowHeight: CGFloat = model.nowPlayingActive
                ? (model.nowPlayingLyrics.isEmpty ? 38 : 74.5)
                : 38
            HStack(spacing: 10) {
                if model.nowPlayingActive {
                    compactNowPlayingBar
                }

                if model.nowPlayingActive && !model.nowPlayingLyrics.isEmpty && canStartActivityFocus {
                    VStack(spacing: 6) {
                        Button(action: {
                            if model.activityId.isEmpty {
                                model.onOpenApp?()
                            } else {
                                model.onOpenEntity?(model.activityKind, model.activityId)
                            }
                        }) {
                            Text("打开详情")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .frame(height: 34)
                        .background(Color.white.opacity(0.15))
                        .cornerRadius(10)

                        Button(action: {
                            model.onStartFocus?(activityFocusKind, activityFocusId)
                        }) {
                            Text("开始专注")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .frame(height: 34)
                        .background(Color.orange.opacity(0.85))
                        .cornerRadius(10)
                    }
                    .frame(width: 75)
                } else {
                    Button(action: {
                        if model.activityId.isEmpty {
                            model.onOpenApp?()
                        } else {
                            model.onOpenEntity?(model.activityKind, model.activityId)
                        }
                    }) {
                        Text("打开详情")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white)
                            .frame(maxWidth: model.nowPlayingActive ? (canStartActivityFocus ? 75 : 95) : .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(height: mediaRowHeight)
                    .background(Color.white.opacity(0.15))
                    .cornerRadius(11)

                    if canStartActivityFocus {
                        Button(action: {
                            model.onStartFocus?(activityFocusKind, activityFocusId)
                        }) {
                            Text("开始专注")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.white)
                                .frame(maxWidth: model.nowPlayingActive ? 75 : .infinity, maxHeight: .infinity)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .frame(height: mediaRowHeight)
                        .background(Color.orange.opacity(0.85))
                        .cornerRadius(11)
                    }
                }
            }
            .frame(height: mediaRowHeight)
            .padding(.top, 12)
                }
            }
        }
    }

    private var nextActivityCard: some View {
        Button(action: {
            if model.nextActivityId.isEmpty {
                model.onOpenApp?()
            } else {
                model.onOpenEntity?(model.nextActivityKind, model.nextActivityId)
            }
        }) {
            HStack(spacing: 8) {
                Image(systemName: activityIconName(model.nextActivityKind))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.orange)
                    .frame(width: 18)

                VStack(alignment: .leading, spacing: 2) {
                    Text("下一项 · \(activityKindLabel(model.nextActivityKind))")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.45))
                        .lineLimit(1)
                    Text(model.nextActivityTitle)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(nextActivityStartText)
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundColor(.orange)
                        .lineLimit(1)
                    Text(nextActivityLeadText)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.42))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 46, maxHeight: 46)
            .background(Color.white.opacity(0.06))
            .cornerRadius(11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var todayTodosCard: some View {
        VStack(spacing: 0) {
            Button(action: {
                guard !model.todayTodos.isEmpty else { return }
                let expanded = !model.todayTodosExpanded
                // 列表本身立即切换布局，由宿主面板保持顶部锚定并逐帧增加
                // revealHeight。若在这里使用 SwiftUI 布局动画，整个 VStack
                // 会从中心重新插值，看起来像整座岛再次展开。
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    model.todayTodosExpanded = expanded
                }
                model.onTodayTodosExpansionChanged?(expanded)
            }) {
                HStack(spacing: 8) {
                    Image(systemName: "checklist")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(model.todayTodos.isEmpty ? .green : .orange)
                        .frame(width: 18)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("今日待办")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.45))
                        Text(model.todayTodos.isEmpty ? "全部已完成" : "还有 \(model.todayTodos.count) 项")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Text(model.todayTodos.isEmpty
                         ? "已完成"
                         : (model.todayTodosExpanded ? "收起" : "展开"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(model.todayTodos.isEmpty ? .green.opacity(0.85) : .white.opacity(0.42))
                        .lineLimit(1)

                    if !model.todayTodos.isEmpty {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundColor(.white.opacity(0.45))
                            .rotationEffect(.degrees(model.todayTodosExpanded ? 180 : 0))
                    }
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 46, maxHeight: 46)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if model.todayTodosExpanded {
                Divider()
                    .overlay(Color.white.opacity(0.08))

                ScrollView(.vertical, showsIndicators: model.todayTodos.count > 4) {
                    VStack(spacing: 0) {
                        ForEach(model.todayTodos) { todo in
                            Button(action: {
                                model.onOpenEntity?("todo", todo.id)
                            }) {
                                HStack(spacing: 9) {
                                    Image(systemName: "circle")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(.orange.opacity(0.85))
                                        .frame(width: 16)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(todo.title)
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundColor(.white.opacity(0.88))
                                            .lineLimit(1)
                                        if !todo.groupName.isEmpty {
                                            Text(todo.groupName)
                                                .font(.system(size: 9.5, weight: .medium))
                                                .foregroundColor(.white.opacity(0.38))
                                                .lineLimit(1)
                                        }
                                    }

                                    Spacer(minLength: 8)

                                    Text(todayTodoTimeText(todo))
                                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                                        .foregroundColor(.white.opacity(0.45))
                                }
                                .padding(.horizontal, 12)
                                .frame(maxWidth: .infinity, minHeight: 40, maxHeight: 40)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(height: min(CGFloat(model.todayTodos.count) * 40, 160))
            }
        }
        .background(Color.white.opacity(0.06))
        .cornerRadius(11)
    }

    private func todayTodoTimeText(_ todo: MacIslandTodoSummary) -> String {
        if todo.isDateOnly { return "全天" }
        let due = Date(timeIntervalSince1970: Double(todo.dueMs) / 1000)
        if due <= Date() { return "已到期" }
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: due)
    }

    private var activityTimeRangeText: String {
        timeRangeText(startMs: model.activityStartMs, endMs: model.activityEndMs)
    }

    private var nextActivityTimeText: String {
        timeRangeText(startMs: model.nextActivityStartMs, endMs: model.nextActivityEndMs)
    }

    private var nextActivityStartText: String {
        guard model.nextActivityStartMs > 0 else { return "时间待定" }
        let date = Date(timeIntervalSince1970: Double(model.nextActivityStartMs) / 1000)
        let timeFormatter = DateFormatter()
        timeFormatter.dateFormat = "HH:mm"
        let time = timeFormatter.string(from: date)
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "今天 \(time)" }
        if calendar.isDateInTomorrow(date) { return "明天 \(time)" }
        let formatter = DateFormatter()
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter.string(from: date)
    }

    private var nextActivityLeadText: String {
        guard model.nextActivityStartMs > 0 else { return "尚未设置时间" }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let minutes = max(0, (model.nextActivityStartMs - now + 59_999) / 60_000)
        if minutes <= 1 { return "即将开始" }
        if minutes < 60 { return "\(minutes) 分钟后" }
        if minutes < 24 * 60 {
            let hours = minutes / 60
            let rest = minutes % 60
            return rest == 0 ? "\(hours) 小时后" : "\(hours) 小时 \(rest) 分后"
        }
        return nextActivityTimeText
    }

    private var activityRemainingText: String {
        guard model.activityEndMs > 0 else { return "进行中" }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let minutes = max(0, (model.activityEndMs - now + 59_999) / 60_000)
        if minutes <= 1 { return "即将结束" }
        if minutes < 60 { return "剩 \(minutes) 分钟" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "剩 \(hours) 小时" : "剩 \(hours) 小时 \(rest) 分"
    }

    private var activitySecondaryText: String {
        var seen = Set<String>()
        // 分组已经显示在标题行，这里只补充地点、教师、备注等详情。
        let values = [model.activitySubtitle, model.activityDetail]
        return values.compactMap { value in
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  trimmed != model.activityTitle,
                  seen.insert(trimmed).inserted else { return nil }
            return trimmed
        }.joined(separator: " · ")
    }

    private var activityFocusKind: String {
        model.activityKind == "plan_block" ? "plan_block" : "todo"
    }

    private var activityFocusId: String {
        if model.activityKind == "plan_block" { return model.activityId }
        return model.activityRelatedTodoId.isEmpty
            ? model.activityId
            : model.activityRelatedTodoId
    }

    private var canStartActivityFocus: Bool {
        (model.activityKind == "todo" || model.activityKind == "plan_block")
            && !activityFocusId.isEmpty
    }

    private func activityKindLabel(_ kind: String) -> String {
        switch kind {
        case "fixed_schedule": return "固定日程"
        case "course": return "课程"
        case "plan_block": return "计划"
        case "todo": return "待办"
        default: return "事项"
        }
    }

    private func activityIconName(_ kind: String) -> String {
        switch kind {
        case "fixed_schedule": return "calendar.badge.exclamationmark"
        case "course": return "book.closed.fill"
        case "plan_block": return "calendar.badge.clock"
        case "todo": return "checklist"
        default: return "circle.fill"
        }
    }

    private func timeRangeText(startMs: Int64, endMs: Int64) -> String {
        guard startMs > 0 else { return "时间未设置" }
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let start = formatter.string(from: Date(timeIntervalSince1970: Double(startMs) / 1000))
        // 新版待办使用单一截止时刻，不伪造为 12:00–12:00 的时间段。
        guard endMs > startMs else { return start }
        let end = formatter.string(from: Date(timeIntervalSince1970: Double(endMs) / 1000))
        return "\(start)–\(end)"
    }
    
    var expandedReminderView: some View {
        Group {
            if model.reminderType == "countdown" {
                expandedCountdownReminderView
            } else {
                VStack(spacing: 12) {
                    HStack {
                        Image(systemName: "bell.fill")
                            .foregroundColor(.orange)
                        Text(model.reminderTitle)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                        Spacer()
                        Button(action: { model.onAcknowledgeReminder?() }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white.opacity(0.72))
                                .frame(width: 28, height: 28)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("关闭提醒")
                        .accessibilityLabel("关闭提醒")
                    }

                    Text(model.reminderBody)
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.7))
                        .multilineTextAlignment(.center)

                    HStack(spacing: 12) {
                        Button(action: { model.onSnoozeReminder?() }) {
                            Text("稍后")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(Color.white.opacity(0.15))
                                .cornerRadius(12)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button(action: { model.onAcknowledgeReminder?() }) {
                            Text("好的")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(Color.orange)
                                .cornerRadius(12)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 8)
                }
            }
        }
    }

    private var expandedCountdownReminderView: some View {
        let category = model.reminderCountdownCategory
        let accent = countdownCategoryColor(category)
        let displayTitle = model.reminderCountdownTitle.isEmpty
            ? model.reminderTitle
            : model.reminderCountdownTitle
        return VStack(spacing: 12) {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text("\(countdownCategoryLabel(category)) · 就在今天")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(accent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(accent.opacity(0.16))
                            .cornerRadius(999)
                    }

                    Text(displayTitle)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(2)

                    Text(model.reminderBody.isEmpty ? "倒数日已到达" : model.reminderBody)
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.65))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                ZStack(alignment: .topTrailing) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(accent.opacity(0.16))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(accent.opacity(0.32), lineWidth: 1)
                            )
                        MacAnimatedCountdownSymbolView(
                            category: category,
                            size: 28
                        )
                    }
                    .frame(width: 58, height: 58)

                    Button(action: { model.onAcknowledgeReminder?() }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white.opacity(0.72))
                            .frame(width: 18, height: 18)
                            .background(Color.black.opacity(0.65))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .offset(x: 6, y: -6)
                    .help("关闭提醒")
                    .accessibilityLabel("关闭提醒")
                }
            }

            HStack(spacing: 12) {
                Button(action: { model.onSnoozeReminder?() }) {
                    Text("稍后")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.14))
                        .cornerRadius(11)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button(action: { model.onAcknowledgeReminder?() }) {
                    Text("好的")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(accent)
                        .cornerRadius(11)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    var expandedClipboardLinkView: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "link")
                    .foregroundColor(.blue)
                Text("检测到剪贴板链接")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
            }

            Text(model.clipboardLinkDisplay)
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.7))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !model.clipboardBrowsers.isEmpty {
                clipboardBrowserSelector
            }

            HStack(spacing: 12) {
                Button(action: { model.onDismissClipboardLink?() }) {
                    Text("忽略")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.15))
                        .cornerRadius(12)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button(action: { model.onOpenClipboardLink?() }) {
                    Text("打开网址")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Color.blue.opacity(0.85))
                        .cornerRadius(12)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 8)
        }
    }
    
    var reminderCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if model.reminderType == "countdown" {
                    MacAnimatedCountdownSymbolView(
                        category: model.reminderCountdownCategory,
                        size: 13
                    )
                } else {
                    Image(systemName: "bell.fill").foregroundColor(.orange)
                }
                Text(model.reminderTitle).font(.system(size: 12, weight: .semibold))
                Spacer(minLength: 8)
                Button(action: { model.onAcknowledgeReminder?() }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white.opacity(0.72))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("关闭提醒")
                .accessibilityLabel("关闭提醒")
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.1))
        .cornerRadius(12)
    }

    var clipboardLinkCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "link")
                    .foregroundColor(.blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("剪贴板链接")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                    Text(model.clipboardLinkDisplay)
                        .font(.system(size: 10.5))
                        .foregroundColor(.white.opacity(0.55))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 8)
                Button(action: { model.onDismissClipboardLink?() }) {
                    Text("忽略")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.85))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.15))
                        .cornerRadius(9)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button(action: { model.onOpenClipboardLink?() }) {
                    Text("打开网址")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.blue.opacity(0.85))
                        .cornerRadius(9)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if !model.clipboardBrowsers.isEmpty {
                clipboardBrowserSelector
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.1))
        .cornerRadius(12)
    }

    // MARK: - Shelf Views

    var shelfDropZoneView: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                // Zone 1: 暂存中转站
                VStack(spacing: 6) {
                    Image(systemName: "tray.and.arrow.down.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(model.activeDropZone == 1 ? .blue : .white.opacity(0.8))
                    Text("暂存中转站")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                    Text("拖入即存 · 支持任意大文件")
                        .font(.system(size: 9.5, weight: .regular))
                        .foregroundColor(.white.opacity(0.6))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 84)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(model.activeDropZone == 1 ? Color.blue.opacity(0.2) : Color.white.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(
                            model.activeDropZone == 1 ? Color.blue : Color.white.opacity(0.12),
                            lineWidth: model.activeDropZone == 1 ? 2 : 1
                        )
                )
                .animation(.easeInOut(duration: 0.18), value: model.activeDropZone)

                // Zone 2: AI 识别转待办
                VStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(model.activeDropZone == 2 ? .purple : .white.opacity(0.8))
                    Text("AI 识别转待办")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                    Text("图片 / 文档提取行动项")
                        .font(.system(size: 9.5, weight: .regular))
                        .foregroundColor(.white.opacity(0.6))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 84)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(model.activeDropZone == 2 ? Color.purple.opacity(0.25) : Color.white.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(
                            model.activeDropZone == 2 ? Color.purple : Color.white.opacity(0.12),
                            lineWidth: model.activeDropZone == 2 ? 2 : 1
                        )
                )
                .animation(.easeInOut(duration: 0.18), value: model.activeDropZone)
            }
        }
        .padding(.vertical, 4)
    }

fileprivate struct MacFileIconView: View {
    let extensionName: String
    let fallbackIconName: String
    var thumbnail: NSImage? = nil
    var width: CGFloat = 64
    var height: CGFloat = 46

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.black.opacity(0.45))

            if let thumb = thumbnail {
                Image(nsImage: thumb)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: width - 8, maxHeight: height - 8)
                    .cornerRadius(5)
            } else {
                let ext = extensionName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let badgeColor = extensionColor(ext)

                VStack(spacing: 2) {
                    Image(systemName: fallbackIconName.isEmpty ? systemIconName(for: ext) : fallbackIconName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(badgeColor.opacity(0.9))

                    if !ext.isEmpty && ext.count <= 5 {
                        Text(ext.uppercased())
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(badgeColor)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(badgeColor.opacity(0.2))
                            .clipShape(Capsule())
                    }
                }
            }
        }
        .frame(width: width, height: height)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.white.opacity(0.12), lineWidth: 0.5)
        )
    }

    private func systemIconName(for ext: String) -> String {
        let type = MacShelfItemType.detect(url: URL(fileURLWithPath: "dummy.\(ext)"))
        return type.systemIconName
    }

    private func extensionColor(_ ext: String) -> Color {
        switch ext {
        case "pdf": return .red
        case "doc", "docx", "pages": return .blue
        case "xls", "xlsx", "csv", "numbers": return .green
        case "ppt", "pptx", "key": return .orange
        case "md", "markdown": return .purple
        case "txt", "text", "log": return .gray
        case "zip", "rar", "7z", "tar", "gz": return .yellow
        case "swift", "dart", "py", "js", "ts", "json", "html", "css", "c", "cpp", "h", "java", "kt", "sh", "sql": return .cyan
        case "png", "jpg", "jpeg", "webp", "gif", "svg", "heic": return .pink
        case "mp3", "wav", "m4a", "flac": return .indigo
        case "mp4", "mov", "mkv", "avi": return .purple
        default: return .cyan
        }
    }
}

    var shelfDrawerCard: some View {
        VStack(spacing: 8) {
            // Header
            HStack(spacing: 8) {
                Image(systemName: "tray.full.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.cyan)
                Text("中转暂存")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                Text("\(model.shelfItems.count) 项")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.white.opacity(0.45))
                
                Spacer()

                if !model.shelfItems.isEmpty {
                    Button(action: {
                        model.onClearShelf?()
                    }) {
                        Text("清空")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white.opacity(0.55))
                    }
                    .buttonStyle(PlainButtonStyle())
                }

                if model.shelfCanUndo {
                    Button(action: {
                        model.onUndoRemoveShelfItem?()
                    }) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white.opacity(0.55))
                    }
                    .buttonStyle(PlainButtonStyle())
                    .help("撤销删除 (⌘Z)")
                }
            }
            .frame(height: 16)

            // Clipboard Banner if any
            if model.clipboardHasImage {
                HStack(spacing: 10) {
                    MacFileIconView(
                        extensionName: "png",
                        fallbackIconName: "photo",
                        thumbnail: model.clipboardImage,
                        width: 64,
                        height: 46
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Text("剪贴板截图")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                            Image(systemName: "sparkles")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(.purple)
                        }

                        if let image = model.clipboardImage {
                            let w = Int(image.size.width)
                            let h = Int(image.size.height)
                            Text("\(w) × \(h) 像素 · 随时暂存或识别")
                                .font(.system(size: 10))
                                .foregroundColor(.white.opacity(0.5))
                                .lineLimit(1)
                        } else {
                            Text("已捕获截图 · 随时暂存或识别")
                                .font(.system(size: 10))
                                .foregroundColor(.white.opacity(0.5))
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 8)

                    HStack(spacing: 6) {
                        Button(action: {
                            model.onTriggerAiRecognitionForClipboardImage?()
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 9.5, weight: .bold))
                                Text("AI识别")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundColor(.purple)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(Color.purple.opacity(0.2))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(PlainButtonStyle())
                        .help("使用 AI 提取待办与要点")

                        Button(action: {
                            model.onPinClipboardImage?()
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "pin.fill")
                                    .font(.system(size: 9, weight: .bold))
                                Text("暂存")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundColor(.white.opacity(0.85))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.12))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(PlainButtonStyle())
                        .help("保存至中转暂存抽屉")

                        Button(action: {
                            model.onDismissClipboardImage?()
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(.white.opacity(0.45))
                                .frame(width: 20, height: 20)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PlainButtonStyle())
                        .help("忽略截图")
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(height: 56)
                .background(Color.white.opacity(0.04))
                .cornerRadius(10)
            } else if model.clipboardHasFiles {
                HStack(spacing: 10) {
                    MacFileIconView(
                        extensionName: model.clipboardFirstFileExtension,
                        fallbackIconName: "doc.fill",
                        thumbnail: model.clipboardFirstFileThumbnail,
                        width: 64,
                        height: 46
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        Text(model.clipboardFirstFileName.isEmpty ? "剪贴板文件" : model.clipboardFirstFileName)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        let detailText = model.clipboardFileCount > 1
                            ? "\(model.clipboardFirstFileSize) · 共 \(model.clipboardFileCount) 个文件"
                            : "\(model.clipboardFirstFileSize) · 复制的文件"
                        Text(detailText)
                            .font(.system(size: 10))
                            .foregroundColor(.white.opacity(0.5))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    HStack(spacing: 6) {
                        if model.clipboardFirstFileIsAiRecognizable {
                            Button(action: {
                                model.onTriggerAiRecognitionForClipboardFiles?()
                            }) {
                                HStack(spacing: 4) {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 9.5, weight: .bold))
                                    Text("AI识别")
                                        .font(.system(size: 11, weight: .semibold))
                                }
                                .foregroundColor(.purple)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(Color.purple.opacity(0.2))
                                .clipShape(Capsule())
                            }
                            .buttonStyle(PlainButtonStyle())
                            .help("使用 AI 提取待办与要点")
                        }

                        Button(action: {
                            model.onPinClipboardFiles?()
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "pin.fill")
                                    .font(.system(size: 9, weight: .bold))
                                Text("暂存")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundColor(.cyan)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(Color.cyan.opacity(0.18))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(PlainButtonStyle())
                        .help("保存至中转暂存抽屉")

                        Button(action: {
                            model.onDismissClipboardFiles?()
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(.white.opacity(0.45))
                                .frame(width: 20, height: 20)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PlainButtonStyle())
                        .help("忽略文件")
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(height: 56)
                .background(Color.white.opacity(0.04))
                .cornerRadius(10)
            } else if model.clipboardHasText {
                HStack(spacing: 10) {
                    MacFileIconView(
                        extensionName: model.clipboardTextExtension,
                        fallbackIconName: "note.text",
                        thumbnail: nil,
                        width: 64,
                        height: 46
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        let headerTitle: String = {
                            if model.clipboardTextExtension != "txt" {
                                return "剪贴板文本 (\(model.clipboardTextExtension.uppercased()))"
                            }
                            return "剪贴板文本便签"
                        }()
                        Text(headerTitle)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)

                        Text("\"\(model.clipboardTextPreview)\" · \(model.clipboardTextCharCount) 字")
                            .font(.system(size: 10))
                            .foregroundColor(.white.opacity(0.5))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    HStack(spacing: 6) {
                        Button(action: {
                            model.onTriggerAiRecognitionForClipboardText?()
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 9.5, weight: .bold))
                                Text("AI识别")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundColor(.purple)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(Color.purple.opacity(0.2))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(PlainButtonStyle())
                        .help("使用 AI 提取待办与要点")

                        Button(action: {
                            model.onPinClipboardText?()
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "pin.fill")
                                    .font(.system(size: 9, weight: .bold))
                                Text("存便签")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundColor(.white.opacity(0.85))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.12))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(PlainButtonStyle())
                        .help("保存为文本便签")

                        Button(action: {
                            model.onDismissClipboardText?()
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(.white.opacity(0.45))
                                .frame(width: 20, height: 20)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PlainButtonStyle())
                        .help("忽略文本")
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(height: 56)
                .background(Color.white.opacity(0.04))
                .cornerRadius(10)
            }

            // Staged Items Scroll List
            if !model.shelfItems.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(model.shelfItems) { item in
                            shelfItemCard(item: item)
                        }
                    }
                    .padding(.horizontal, 2)
                    .padding(.vertical, 2)
                }
                .frame(height: 98)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.white.opacity(0.1), lineWidth: 0.5)
        )
    }

    private func shelfItemCard(item: MacShelfItem) -> some View {
        VStack(spacing: 4) {
            ZStack(alignment: .topTrailing) {
                // Thumbnail or Icon
                MacFileIconView(
                    extensionName: item.fileExtension,
                    fallbackIconName: item.contentType.systemIconName,
                    thumbnail: item.thumbnail,
                    width: 86,
                    height: 48
                )

                // Delete Button
                Button(action: {
                    model.onRemoveShelfItem?(item.id)
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.65))
                        .background(Color.black.opacity(0.4).clipShape(Circle()))
                }
                .buttonStyle(PlainButtonStyle())
                .offset(x: 3, y: -3)
            }

            // Name
            Text(item.name)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(item.isAvailable ? .white : .white.opacity(0.4))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 86)

            // Bottom Actions & Size
            HStack(spacing: 4) {
                Text(item.isAvailable ? item.formattedSize : "已离线")
                    .font(.system(size: 8.5))
                    .foregroundColor(item.isAvailable ? .white.opacity(0.45) : .red.opacity(0.7))
                    .lineLimit(1)

                Spacer()

                if item.isAiRecognizable {
                    Button(action: {
                        model.onTriggerAiRecognition?(item)
                    }) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.purple)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .help("AI 识别待办")
                }

                Button(action: {
                    model.onQuickLookItem?(item)
                }) {
                    Image(systemName: "eye")
                        .font(.system(size: 9))
                        .foregroundColor(.white.opacity(0.6))
                }
                .buttonStyle(PlainButtonStyle())
                .help("空格预览 (QuickLook)")
            }
            .frame(width: 86)
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.white.opacity(0.08), lineWidth: 0.5)
        )
        .onDrag {
            let provider = NSItemProvider(object: item.url as NSURL)
            let suggested = item.name.isEmpty ? item.url.lastPathComponent : item.name
            provider.suggestedName = suggested
            if item.contentType == .textSnippet, let snippet = item.textSnippet, !snippet.isEmpty {
                provider.registerObject(snippet as NSString, visibility: .all)
            }
            return provider
        }
    }

    @ViewBuilder
    private var clipboardBrowserSelector: some View {
        HStack(spacing: 8) {
            Image(systemName: "globe")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white.opacity(0.65))
            Text("打开方式")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white.opacity(0.7))
            Spacer(minLength: 8)
            Menu {
                ForEach(model.clipboardBrowsers) { browser in
                    Button(action: {
                        model.onSelectClipboardBrowser?(browser.id)
                    }) {
                        HStack {
                            Text(browser.name)
                            if browser.id == model.selectedClipboardBrowserID {
                                Spacer()
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(model.selectedClipboardBrowserName)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.14))
                .cornerRadius(8)
            }
            .menuStyle(.borderlessButton)
        }
    }
    
    var activityCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "checklist").foregroundColor(.blue)
                Text(model.activityTitle).font(.system(size: 12, weight: .semibold))
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.1))
        .cornerRadius(12)
    }
}

/// macOS 刘海灵动岛控制器。
///
/// 保留原类名以兼容现有 Flutter MethodChannel，展示层不再创建 NSStatusItem。
class MacPomodoroStatusBarController: NSObject {
    static let shared = MacPomodoroStatusBarController()

    private let nowPlayingMonitor = MacNowPlayingMonitor()
    private var nowPlayingSnapshot = MacNowPlayingSnapshot()
    private var islandWindow: MacIslandPanel?
    private var islandModel: IslandStateModel?
    private var timer: Timer?
    private var islandFrameAnimationTimer: Timer?
    private var clipboardMonitorTimer: Timer?
    private var appChannel: FlutterMethodChannel?
    private var flutterChannel: FlutterMethodChannel?
    private var observers: [NSObjectProtocol] = []
    private var backgroundSyncActivity: NSObjectProtocol?
    private var backgroundSyncScheduler: NSBackgroundActivityScheduler?

    private var islandEnabled = true
    private var isShortcutHidden = false
    private var showOnNotchlessDisplay = true
    private var remindersEnabled = true
    private var clipboardLinksEnabled = false
    private var isExpanded = false
    private var isPinnedExpanded = false
    private var isPointerInsideIsland = false
    private var currentReminder: [String: Any]?
    private var reminderQueue: [[String: Any]] = []
    private var reminderIds: Set<String> = []
    private var lastScreenNumber: NSNumber?
    private var lastMinuteRefreshKey: Int64 = -1
    private var visibilityHotKeyRef: EventHotKeyRef?
    private var visibilityHotKeyHandlerRef: EventHandlerRef?
    private var registeredVisibilityShortcut: (keyCode: UInt32, modifiers: UInt32)?
    private var lastClipboardChangeCount = -1
    private var clipboardURL: URL?
    private var clipboardLinkExpiresAt: TimeInterval = 0
    private var clipboardDidForceExpansion = false
    private var clipboardBrowsers: [MacClipboardBrowser] = []
    private var selectedClipboardBrowserID = ""
    private var clipboardBannerExpiresAt: TimeInterval = 0
    private var dragDidForceExpansion = false

    private let selectedClipboardBrowserPreferenceKey =
        "macos_island_clipboard_selected_browser"

    private var phase = "idle"
    private var targetEndMs: Int64 = 0
    private var sessionStartMs: Int64 = 0
    private var mode = "countdown"
    private var isPaused = false
    private var pausedAtMs: Int64 = 0
    private var accumulatedMs: Int64 = 0
    private var pauseStartMs: Int64 = 0
    private var todoTitle = ""
    private var focusCurrentCycle = 1
    private var focusTotalCycles = 1
    private var focusPlannedSeconds: Int64 = 0
    private var focusTagNames: [String] = []
    private var focusNote = ""
    private var focusTodoId = ""
    private var focusPlanBlockId = ""
    private var sourceDeviceName = ""
    private var isRemote = false
    private var activityId = ""
    private var activityKind = ""
    private var activityTitle = ""
    private var activitySubtitle = ""
    private var activityDetail = ""
    private var activityRelatedTodoId = ""
    private var activityGroupName = ""
    private var activityStartMs: Int64 = 0
    private var activityEndMs: Int64 = 0
    private var nextActivityId = ""
    private var nextActivityKind = ""
    private var nextActivityTitle = ""
    private var nextActivitySubtitle = ""
    private var nextActivityStartMs: Int64 = 0
    private var nextActivityEndMs: Int64 = 0
    private var todayTodos: [MacIslandTodoSummary] = []
    private var overviewLoaded = false
    private var todayFocusBaseSeconds: Int64 = 0
    private var todayFocusBaseCount = 0
    private var includeCurrentFocus = false
    private var countdownTitle = ""
    private var countdownTargetMs: Int64 = 0
    private var countdownDays = -1

    private override init() {
        selectedClipboardBrowserID = UserDefaults.standard.string(
            forKey: selectedClipboardBrowserPreferenceKey
        ) ?? ""
        super.init()
    }

    func setup() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshDisplay()
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshDisplay()
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshDisplay()
            self?.scheduleNextUpdate()
            self?.flutterChannel?.invokeMethod("syncFocusAfterWake", arguments: nil)
        })
        for name in [
            NSWindow.didEnterFullScreenNotification,
            NSWindow.didExitFullScreenNotification,
        ] {
            observers.append(center.addObserver(
                forName: name,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    self?.refreshDisplay()
                }
            })
        }

        // 避开冷启动关键路径，应用稳定后再预热当前媒体。这样空闲态首次
        // 移入就能直接拿到缓存，不必在已经展开后等待卡片突然出现。
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            guard let self = self, self.islandEnabled, !self.isShortcutHidden else { return }
            self.ensureNowPlayingMonitoring()
        }

        MacShelfManager.shared.onItemsChanged = { [weak self] items in
            guard let self = self else { return }
            self.islandModel?.shelfItems = items
            self.islandModel?.shelfCanUndo = MacShelfManager.shared.canUndo
            self.refreshDisplay()
        }
        updateBackgroundSyncActivity()
    }

    private func updateBackgroundSyncActivity() {
        let shouldPreventAppNap = islandEnabled && isPomodoroActive
        if shouldPreventAppNap {
            if backgroundSyncActivity == nil {
                backgroundSyncActivity = ProcessInfo.processInfo.beginActivity(
                    options: .userInitiatedAllowingIdleSystemSleep,
                    reason: "Keep macOS Dynamic Island focus status synchronized"
                )
            }
        } else if let activity = backgroundSyncActivity {
            ProcessInfo.processInfo.endActivity(activity)
            backgroundSyncActivity = nil
        }

        let shouldSchedulePeriodicWake = islandEnabled && !isPomodoroActive
        if shouldSchedulePeriodicWake {
            if backgroundSyncScheduler == nil {
                let scheduler = NSBackgroundActivityScheduler(
                    identifier: "com.junpgle.countdowntodo.island.focusSync"
                )
                scheduler.repeats = true
                scheduler.interval = 60
                scheduler.tolerance = 30
                scheduler.qualityOfService = .utility
                scheduler.schedule { [weak self] completion in
                    DispatchQueue.main.async { [weak self] in
                        if let self = self, self.islandEnabled, !self.isPomodoroActive {
                            self.flutterChannel?.invokeMethod(
                                "syncFocusPeriodically",
                                arguments: nil
                            )
                        }
                        completion(.finished)
                    }
                }
                backgroundSyncScheduler = scheduler
            }
        } else if let scheduler = backgroundSyncScheduler {
            scheduler.invalidate()
            backgroundSyncScheduler = nil
        }
    }

    func setAppFlutterChannel(_ channel: FlutterMethodChannel) {
        appChannel = channel
    }

    func setFlutterChannel(_ channel: FlutterMethodChannel) {
        flutterChannel = channel
    }

    func configureIsland(
        enabled: Bool,
        showOnNotchlessDisplay: Bool,
        remindersEnabled: Bool,
        clipboardLinksEnabled: Bool
    ) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let wasEnabled = self.islandEnabled
            if enabled && !wasEnabled {
                self.isShortcutHidden = false
            }
            self.islandEnabled = enabled
            self.showOnNotchlessDisplay = showOnNotchlessDisplay
            self.remindersEnabled = remindersEnabled
            self.clipboardLinksEnabled = clipboardLinksEnabled
            MacLiveActivityManager.shared.setIslandVisible(self.islandEnabled && !self.isShortcutHidden)
            self.updateBackgroundSyncActivity()
            if !remindersEnabled {
                self.clearIslandReminders()
            }
            if enabled && !wasEnabled {
                self.ensureNowPlayingMonitoring()
            } else if !enabled {
                self.nowPlayingMonitor.stop()
                self.clearNowPlayingDisplayState()
            }
            if enabled && clipboardLinksEnabled {
                self.startClipboardMonitoring()
            } else {
                self.stopClipboardMonitoring(clearLink: true)
            }
            self.refreshDisplay()
            self.scheduleNextUpdate()
        }
    }

    func configureVisibilityShortcut(
        key: String,
        command: Bool,
        option: Bool,
        control: Bool,
        shift: Bool
    ) -> Bool {
        let normalizedKey = key.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if normalizedKey.isEmpty {
            unregisterVisibilityHotKey()
            registeredVisibilityShortcut = nil
            return true
        }

        guard let keyCode = carbonKeyCode(for: normalizedKey) else { return false }
        // 只允许 Shift 会劫持正常的大写字母输入，必须至少包含一个
        // Command / Option / Control 修饰键。
        guard command || option || control else { return false }
        var modifiers: UInt32 = 0
        if command { modifiers |= UInt32(cmdKey) }
        if option { modifiers |= UInt32(optionKey) }
        if control { modifiers |= UInt32(controlKey) }
        if shift { modifiers |= UInt32(shiftKey) }
        guard modifiers != 0 else { return false }

        if let current = registeredVisibilityShortcut,
           current.keyCode == keyCode,
           current.modifiers == modifiers,
           visibilityHotKeyRef != nil {
            return true
        }

        guard installVisibilityHotKeyHandlerIfNeeded() else { return false }
        let previousShortcut = registeredVisibilityShortcut
        unregisterVisibilityHotKey()

        if registerVisibilityHotKey(keyCode: keyCode, modifiers: modifiers) {
            registeredVisibilityShortcut = (keyCode, modifiers)
            return true
        }

        if let previous = previousShortcut,
           registerVisibilityHotKey(
               keyCode: previous.keyCode,
               modifiers: previous.modifiers
           ) {
            registeredVisibilityShortcut = previous
        } else {
            registeredVisibilityShortcut = nil
        }
        return false
    }

    fileprivate func toggleIslandVisibilityFromHotKey() {
        guard islandEnabled else { return }
        isShortcutHidden.toggle()
        MacLiveActivityManager.shared.setIslandVisible(islandEnabled && !isShortcutHidden)
        if isShortcutHidden {
            hideIsland()
        } else {
            refreshDisplay()
            scheduleNextUpdate()
        }
    }

    private func installVisibilityHotKeyHandlerIfNeeded() -> Bool {
        if visibilityHotKeyHandlerRef != nil { return true }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let userData = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            islandVisibilityHotKeyHandler,
            1,
            &eventType,
            userData,
            &visibilityHotKeyHandlerRef
        )
        if status != noErr {
            NSLog("[MacIsland] Failed to install hot key handler: %d", status)
        }
        return status == noErr
    }

    private func registerVisibilityHotKey(keyCode: UInt32, modifiers: UInt32) -> Bool {
        let hotKeyID = EventHotKeyID(
            signature: islandVisibilityHotKeySignature,
            id: islandVisibilityHotKeyID
        )
        let status = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &visibilityHotKeyRef
        )
        if status != noErr {
            visibilityHotKeyRef = nil
            NSLog("[MacIsland] Failed to register visibility hot key: %d", status)
        }
        return status == noErr
    }

    private func unregisterVisibilityHotKey() {
        if let hotKeyRef = visibilityHotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            visibilityHotKeyRef = nil
        }
    }

    private func carbonKeyCode(for key: String) -> UInt32? {
        let keyCodes: [String: Int] = [
            "A": kVK_ANSI_A, "B": kVK_ANSI_B, "C": kVK_ANSI_C,
            "D": kVK_ANSI_D, "E": kVK_ANSI_E, "F": kVK_ANSI_F,
            "G": kVK_ANSI_G, "H": kVK_ANSI_H, "I": kVK_ANSI_I,
            "J": kVK_ANSI_J, "K": kVK_ANSI_K, "L": kVK_ANSI_L,
            "M": kVK_ANSI_M, "N": kVK_ANSI_N, "O": kVK_ANSI_O,
            "P": kVK_ANSI_P, "Q": kVK_ANSI_Q, "R": kVK_ANSI_R,
            "S": kVK_ANSI_S, "T": kVK_ANSI_T, "U": kVK_ANSI_U,
            "V": kVK_ANSI_V, "W": kVK_ANSI_W, "X": kVK_ANSI_X,
            "Y": kVK_ANSI_Y, "Z": kVK_ANSI_Z,
            "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2,
            "3": kVK_ANSI_3, "4": kVK_ANSI_4, "5": kVK_ANSI_5,
            "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8,
            "9": kVK_ANSI_9,
            "F1": kVK_F1, "F2": kVK_F2, "F3": kVK_F3,
            "F4": kVK_F4, "F5": kVK_F5, "F6": kVK_F6,
            "F7": kVK_F7, "F8": kVK_F8, "F9": kVK_F9,
            "F10": kVK_F10, "F11": kVK_F11, "F12": kVK_F12,
        ]
        guard let code = keyCodes[key] else { return nil }
        return UInt32(code)
    }

    // 兼容旧通道调用；应用图标不再显示到菜单栏。
    func setAppStatusVisible(_ visible: Bool, iconSize: Int) {
        NSLog("[MacIsland] Ignoring legacy status item visibility request")
    }

    func updatePomodoroStatus(args: [String: Any]) {
        phase = args["phase"] as? String ?? "idle"
        targetEndMs = int64Value(args["targetEndMs"])
        sessionStartMs = int64Value(args["sessionStartMs"])
        mode = args["mode"] as? String ?? "countdown"
        isPaused = args["isPaused"] as? Bool ?? false
        pausedAtMs = int64Value(args["pausedAtMs"])
        accumulatedMs = int64Value(args["accumulatedMs"])
        pauseStartMs = int64Value(args["pauseStartMs"])
        todoTitle = args["todoTitle"] as? String ?? ""
        focusCurrentCycle = Int(int64Value(args["currentCycle"]))
        focusTotalCycles = Int(int64Value(args["totalCycles"]))
        focusPlannedSeconds = int64Value(args["plannedFocusSeconds"])
        focusTagNames = (args["tagNames"] as? [Any])?.map { String(describing: $0) } ?? []
        focusNote = args["note"] as? String ?? ""
        focusTodoId = args["todoId"] as? String ?? ""
        focusPlanBlockId = args["planBlockId"] as? String ?? ""
        sourceDeviceName = args["sourceDeviceName"] as? String ?? ""
        isRemote = args["isRemote"] as? Bool ?? false

        DispatchQueue.main.async { [weak self] in
            self?.updateBackgroundSyncActivity()
            self?.refreshDisplay()
            self?.scheduleNextUpdate()
        }
    }

    func clearPomodoroStatus() {
        phase = "idle"
        isRemote = false
        focusCurrentCycle = 1
        focusTotalCycles = 1
        focusPlannedSeconds = 0
        focusTagNames = []
        focusNote = ""
        focusTodoId = ""
        focusPlanBlockId = ""
        sourceDeviceName = ""
        DispatchQueue.main.async { [weak self] in
            self?.updateBackgroundSyncActivity()
            self?.cancelTimer()
            self?.refreshDisplay()
            self?.scheduleNextUpdate()
        }
    }

    func updateOngoingActivity(args: [String: Any]) {
        activityId = args["id"] as? String ?? ""
        activityKind = args["kind"] as? String ?? "todo"
        activityTitle = args["title"] as? String ?? ""
        activitySubtitle = args["subtitle"] as? String ?? ""
        activityDetail = args["detail"] as? String ?? ""
        activityRelatedTodoId = args["relatedTodoId"] as? String ?? ""
        activityGroupName = args["groupName"] as? String ?? ""
        activityStartMs = int64Value(args["startMs"])
        activityEndMs = int64Value(args["endMs"])
        let next = args["nextActivity"] as? [String: Any]
        nextActivityId = next?["id"] as? String ?? ""
        nextActivityKind = next?["kind"] as? String ?? ""
        nextActivityTitle = next?["title"] as? String ?? ""
        nextActivitySubtitle = next?["subtitle"] as? String ?? ""
        nextActivityStartMs = int64Value(next?["startMs"])
        nextActivityEndMs = int64Value(next?["endMs"])
        todayTodos = (args["todayTodos"] as? [Any] ?? []).compactMap { value in
            guard let todo = value as? [String: Any] else { return nil }
            let id = todo["id"] as? String ?? ""
            let title = todo["title"] as? String ?? ""
            guard !id.isEmpty, !title.isEmpty else { return nil }
            return MacIslandTodoSummary(
                id: id,
                title: title,
                dueMs: int64Value(todo["dueMs"]),
                isDateOnly: todo["isDateOnly"] as? Bool ?? false,
                groupName: todo["groupName"] as? String ?? ""
            )
        }
        DispatchQueue.main.async { [weak self] in
            self?.refreshDisplay()
            self?.scheduleNextUpdate()
        }
    }

    func clearOngoingActivity() {
        activityId = ""
        activityKind = ""
        activityTitle = ""
        activitySubtitle = ""
        activityDetail = ""
        activityRelatedTodoId = ""
        activityGroupName = ""
        activityStartMs = 0
        activityEndMs = 0
        nextActivityId = ""
        nextActivityKind = ""
        nextActivityTitle = ""
        nextActivitySubtitle = ""
        nextActivityStartMs = 0
        nextActivityEndMs = 0
        todayTodos = []
        DispatchQueue.main.async { [weak self] in
            self?.refreshDisplay()
            self?.scheduleNextUpdate()
        }
    }

    func updateIslandOverview(args: [String: Any]) {
        overviewLoaded = true
        todayFocusBaseSeconds = int64Value(args["todayFocusBaseSeconds"])
        todayFocusBaseCount = Int(int64Value(args["todayFocusBaseCount"]))
        includeCurrentFocus = args["includeCurrentFocus"] as? Bool ?? false
        countdownTitle = args["countdownTitle"] as? String ?? ""
        countdownTargetMs = int64Value(args["countdownTargetMs"])
        countdownDays = Int(int64Value(args["countdownDays"]))
        DispatchQueue.main.async { [weak self] in
            self?.refreshDisplay()
        }
    }

    func showIslandReminder(args: [String: Any]) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.islandEnabled, self.remindersEnabled else { return }
            let identifier = self.reminderIdentifier(args)
            guard !self.reminderIds.contains(identifier) else { return }
            self.reminderIds.insert(identifier)

            if self.currentReminder == nil {
                self.currentReminder = args
            } else {
                self.reminderQueue.append(args)
            }
            self.isExpanded = true
            self.isPinnedExpanded = false
            self.flutterChannel?.invokeMethod("requestIslandOverview", arguments: nil)
            self.refreshDisplay()
            self.scheduleNextUpdate()
        }
    }

    func clearIslandReminders() {
        currentReminder = nil
        reminderQueue.removeAll()
        reminderIds.removeAll()
        isExpanded = false
        isPinnedExpanded = false
        refreshDisplay()
    }

    private var isPomodoroActive: Bool {
        phase == "focusing" || phase == "breaking"
    }



    private var isOngoingActivityActive: Bool {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        return !activityTitle.isEmpty && activityStartMs <= now && now < activityEndMs
    }

    private func shelfCardContentHeight(for view: IslandStateModel) -> CGFloat {
        let hasClipboardBanner = view.clipboardHasFiles || view.clipboardHasImage || view.clipboardHasText
        if view.shelfItems.isEmpty {
            return hasClipboardBanner ? 100 : 36
        } else {
            return 142 + (hasClipboardBanner ? 64 : 0)
        }
    }

    private func refreshDisplay() {
        expireStartedReminders()
        lastMinuteRefreshKey = Int64(Date().timeIntervalSince1970) / 60
        let hasReminder = remindersEnabled && currentReminder != nil
        let hasActivity = isOngoingActivityActive
        let hasClipboardLink = clipboardLinksEnabled && clipboardURL != nil
        let hasShelfContent = !MacShelfManager.shared.items.isEmpty
        let hasNowPlaying = nowPlayingSnapshot.isAvailable
        let hasLiveContent = isPomodoroActive || hasReminder || hasActivity || hasClipboardLink || hasShelfContent
        let hasPlayingMedia = hasNowPlaying && nowPlayingSnapshot.isPlaying
        let hasUpcomingActivity = !nextActivityTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !todayTodos.isEmpty
        let hasDisplayContent = hasLiveContent || hasUpcomingActivity || hasNowPlaying
        // Upcoming items and paused media remain available in the expanded
        // overview, but they must not grow the collapsed notch. Live content,
        // including focus, and actively playing media use the side wings.
        let hasCompactContent = hasLiveContent || hasPlayingMedia
        let hasCompactLyrics = hasPlayingMedia && !nowPlayingSnapshot.lyrics.isEmpty
        guard islandEnabled, !isShortcutHidden else {
            hideIsland()
            return
        }

        guard let screen = preferredScreen() else {
            hideIsland()
            return
        }

        let geometry = screenGeometry(screen)
        guard geometry.hasNotch || showOnNotchlessDisplay else {
            hideIsland()
            return
        }
        // 普通屏幕没有可供空闲态收纳的物理刘海；没有媒体、待办或实时内容时隐藏。
        guard hasDisplayContent || geometry.hasNotch else {
            hideIsland()
            return
        }

        // 实时内容刚结束时不能沿用之前的点击/提醒展开状态。空闲态只在
        // 指针位于刘海交互区域内时展开，移出后一定完全缩回刘海。
        if !hasCompactContent {
            isPinnedExpanded = false
            isExpanded = isPointerInsideIsland
        }
        let view = ensureIslandModel()
        view.shelfItems = MacShelfManager.shared.items
        view.shelfCanUndo = MacShelfManager.shared.canUndo
        let expanded = hasReminder || hasClipboardLink || isExpanded || view.isDragActive
        let detailed = hasReminder || isPinnedExpanded
        if expanded {
            ensureNowPlayingMonitoring()
        }
        view.phase = phase
        view.timeText = calculateTimeText()
        view.todoTitle = todoTitle
        view.isPaused = isPaused
        view.isRemote = isRemote
        view.hasNotch = geometry.hasNotch
        view.topInset = geometry.topInset
        view.notchWidth = geometry.notchWidth
        view.isIdle = !hasCompactContent
        view.focusCurrentCycle = max(1, focusCurrentCycle)
        view.focusTotalCycles = max(1, focusTotalCycles)
        view.focusPlannedSeconds = focusPlannedSeconds
        view.focusTargetEndMs = targetEndMs
        view.focusSessionStartMs = sessionStartMs
        view.focusAccumulatedMs = accumulatedMs
        view.focusPauseStartMs = pauseStartMs
        view.focusPausedAtMs = pausedAtMs
        view.focusMode = mode
        view.focusNote = focusNote
        view.focusTagNames = focusTagNames
        view.focusTodoId = focusTodoId
        view.focusPlanBlockId = focusPlanBlockId
        view.sourceDeviceName = sourceDeviceName
        view.reminderActive = hasReminder
        view.reminderTitle = currentReminder?["title"] as? String ?? ""
        view.reminderBody = currentReminder?["text"] as? String ?? ""
        view.reminderType = currentReminder?["type"] as? String ?? ""
        view.reminderCountdownCategory =
            currentReminder?["countdownCategory"] as? String ?? ""
        view.reminderCountdownTitle =
            currentReminder?["countdownTitle"] as? String ?? ""
        view.reminderQueueCount = reminderQueue.count
        view.reminderTimeText = reminderTimeText(currentReminder)
        view.reminderDetailText = reminderDetailText(currentReminder)
        view.reminderNextTitle = reminderQueue.first?["title"] as? String ?? ""
        view.reminderNextTimeText = reminderQueue.first?["timeStr"] as? String ?? ""
        let reminderEntity = reminderEntity(currentReminder)
        view.reminderEntityKind = reminderEntity.kind
        view.reminderEntityId = reminderEntity.id
        view.activityActive = hasActivity
        view.activityId = activityId
        view.activityKind = activityKind
        view.activityTitle = activityTitle
        view.activitySubtitle = activitySubtitle
        view.activityDetail = activityDetail
        view.activityRelatedTodoId = activityRelatedTodoId
        view.activityGroupName = activityGroupName
        view.activityStartMs = activityStartMs
        view.activityEndMs = activityEndMs
        view.nextActivityId = nextActivityId
        view.nextActivityKind = nextActivityKind
        view.nextActivityTitle = nextActivityTitle
        view.nextActivitySubtitle = nextActivitySubtitle
        view.nextActivityStartMs = nextActivityStartMs
        view.nextActivityEndMs = nextActivityEndMs
        view.todayTodos = todayTodos
        if (!expanded || todayTodos.isEmpty) && view.todayTodosExpanded {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                view.todayTodosExpanded = false
            }
        }
        view.overviewLoaded = overviewLoaded
        view.todayFocusBaseSeconds = todayFocusBaseSeconds
        view.todayFocusBaseCount = todayFocusBaseCount
        view.includeCurrentFocus = includeCurrentFocus
        view.countdownTitle = countdownTitle
        view.countdownTargetMs = countdownTargetMs
        view.countdownDays = countdownDays
        view.clipboardLinkActive = hasClipboardLink
        view.clipboardLinkDisplay = clipboardURL.map(clipboardDisplayText) ?? ""
        view.clipboardBrowsers = clipboardBrowsers
        view.selectedClipboardBrowserID = selectedClipboardBrowserID
        view.nowPlayingActive = hasNowPlaying
        view.nowPlayingTitle = nowPlayingSnapshot.title
        view.nowPlayingArtist = nowPlayingSnapshot.artist
        view.nowPlayingAlbum = nowPlayingSnapshot.album
        view.nowPlayingArtwork = nowPlayingSnapshot.artwork
        view.nowPlayingDuration = nowPlayingSnapshot.duration
        view.nowPlayingElapsedTime = nowPlayingSnapshot.elapsedTime
        view.nowPlayingPlaybackRate = nowPlayingSnapshot.playbackRate
        view.nowPlayingUpdatedAt = nowPlayingSnapshot.updatedAt
        view.nowPlayingIsPlaying = nowPlayingSnapshot.isPlaying
        view.nowPlayingLyrics = nowPlayingSnapshot.lyrics
        let musicApp = detectPlayingMusicApp(bundleIdentifier: nowPlayingSnapshot.sourceBundleIdentifier)
        view.nowPlayingAppName = musicApp.name
        view.nowPlayingAppIcon = musicApp.icon
        updateExpansionState(view, expanded: expanded, detailed: detailed)

        let collapsedNotchWidth = geometry.notchWidth > 0 ? geometry.notchWidth : 180
        // 收起态只在物理刘海两侧各保留约 80pt。旧的 430pt 下限会覆盖
        // Android Studio 等菜单项较多的应用，且远宽于实际刘海区域。
        let liveCompactWidth = max(320, collapsedNotchWidth + 160)
        let compactWidth: CGFloat = geometry.hasNotch
            ? (hasCompactContent ? liveCompactWidth : collapsedNotchWidth)
            : (hasDisplayContent ? 320 : 280)
        let compactBaseHeight: CGFloat = geometry.hasNotch
            ? (hasCompactContent ? max(geometry.topInset, 28) + 4 : max(geometry.topInset, 28))
            : 68
        let compactHeight = compactBaseHeight
            + (hasCompactLyrics ? macCompactLyricsHeight : 0)
        let hasShelf = !view.shelfItems.isEmpty || view.clipboardHasFiles || view.clipboardHasImage || view.clipboardHasText
        let expandedTargetWidth: CGFloat = 540
        let expandedWidthFloor: CGFloat = geometry.hasNotch
            ? max(expandedTargetWidth, geometry.notchWidth + 120)
            : expandedTargetWidth
        let width = (expanded || view.isDragActive)
            ? expandedWidthFloor
            : compactWidth
        let height: CGFloat

        let hasNotch = geometry.hasNotch
        let topInset = hasNotch ? max(geometry.topInset, 28) : 6
        
        let topPadding: CGFloat = 8
        let bottomPadding: CGFloat = 16
        var contentHeight: CGFloat = 0

        if view.isDragActive {
            contentHeight = 92
            height = topInset + topPadding + contentHeight + bottomPadding
        } else if !expanded {
            height = compactHeight
        } else {
            if isPomodoroActive {
                let hasBottomRow = !isRemote || hasNowPlaying
                contentHeight = hasBottomRow ? 156 : 110
                if hasNowPlaying && !view.nowPlayingLyrics.isEmpty {
                    contentHeight += 36.5
                }
                if detailed && !view.focusNote.isEmpty {
                    contentHeight += 8 + 38
                }
                if hasReminder && !view.reminderTitle.isEmpty {
                    contentHeight += 12 + 48
                } else if hasClipboardLink {
                    contentHeight += 12 + 112
                } else if hasActivity && !view.activityTitle.isEmpty {
                    contentHeight += 12 + 40
                }
            } else if hasReminder {
                contentHeight = 116
            } else if hasClipboardLink {
                contentHeight = 164
            } else if hasActivity {
                contentHeight = 134
                let secondaryValues = [
                    view.activitySubtitle,
                    view.activityDetail,
                ]
                if secondaryValues.contains(where: {
                    let value = $0.trimmingCharacters(in: .whitespacesAndNewlines)
                    return !value.isEmpty && value != view.activityTitle
                }) {
                    contentHeight += 40
                }
                if !view.nextActivityTitle.isEmpty {
                    contentHeight += 54
                }
                if hasNowPlaying && !view.nowPlayingLyrics.isEmpty {
                    contentHeight += 36.5
                }
            } else {
                // 空闲展开态 (Idle Dashboard)
                // 顶部状态栏（包含右侧打开应用按钮）: 34pt
                contentHeight = 34
                
                let hasNext = !view.nextActivityTitle.isEmpty
                if hasNext && view.todayTodosExpanded {
                    // 待办展开时，纵向堆叠展示
                    contentHeight += 10 + 46 // 下一项卡片
                    contentHeight += 10 + 46 + 1 + min(CGFloat(view.todayTodos.count) * 40, 160) // 待办卡片 + 列表
                } else if hasNext {
                    // 下一项与待办折叠态并排双栏展示
                    contentHeight += 10 + 46
                } else {
                    // 仅待办卡片
                    contentHeight += 10 + 46
                    if view.todayTodosExpanded {
                        contentHeight += 1 + min(CGFloat(view.todayTodos.count) * 40, 160)
                    }
                }

                // 中转暂存抽屉卡片（位于日程与媒体之间）
                if hasShelf {
                    contentHeight += 10 + shelfCardContentHeight(for: view)
                }

                // 媒体播放卡片（38pt 或带歌词 74.5pt）
                if hasNowPlaying {
                    let mediaHeight: CGFloat = view.nowPlayingLyrics.isEmpty ? 38 : 74.5
                    contentHeight += 10 + mediaHeight
                }

                // 今日专注与倒数日概览
                contentHeight += 10 + 56
            }

            // 非空闲态下若有暂存抽屉，计算追加高度
            if hasShelf && (isPomodoroActive || hasReminder || hasClipboardLink || hasActivity) {
                contentHeight += 10 + shelfCardContentHeight(for: view)
            }
            if detailed && !view.isIdle {
                contentHeight += 12 + 56
            }
            height = topInset + topPadding + contentHeight + bottomPadding
        }
        let frame = NSRect(
            x: screen.frame.midX - width / 2,
            y: screen.frame.maxY - height,
            width: width,
            height: height
        )

        let windowWasVisible = islandWindow?.isVisible == true
        if view.revealHeight <= 0 {
            setIslandRevealHeight(
                view,
                expanded && !windowWasVisible ? compactHeight : height
            )
        }
        let window = ensureIslandWindow(frame: frame, view: view)
        // NSPanel 的系统阴影始终按矩形窗口边界绘制，无法跟随岛体的
        // BottomRoundedRectangle。开启后会在圆角外露出一圈直角轮廓。
        // 岛体自身已经提供了完整的不透明背景，因此这里始终关闭原生阴影。
        window.hasShadow = false
        let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let shouldAnimate = window.isVisible && !reduceMotion && lastScreenNumber == screenNumber
        let shouldAnimateFirstExpansion = !window.isVisible && expanded && !reduceMotion
        if shouldAnimateFirstExpansion {
            window.orderFrontRegardless()
            animateIslandFrame(
                window,
                view: view,
                to: frame,
                topEdge: screen.frame.maxY,
                duration: islandExpansionDuration
            )
        } else if shouldAnimate
                    && (!NSEqualRects(window.frame, frame)
                        || abs(view.revealHeight - height) > 0.5) {
            animateIslandFrame(
                window,
                view: view,
                to: frame,
                topEdge: screen.frame.maxY,
                duration: expanded
                    ? islandExpansionDuration
                    : islandCollapseDuration
            )
        } else {
            islandFrameAnimationTimer?.invalidate()
            islandFrameAnimationTimer = nil
            window.setFrame(frame, display: true)
            setIslandRevealHeight(view, height)
        }
        lastScreenNumber = screenNumber
        // ObservableObject triggers UI update
        window.orderFrontRegardless()
    }

    /// 展开时先把窗口画布扩到足够高度，再从顶部逐帧增加可见高度。
    /// matched-geometry 文字因此始终有完整画布，不会像旧实现那样在
    /// 展开途中被矮窗口裁掉；收回结束后才真正缩小窗口。
    private func animateIslandFrame(
        _ window: MacIslandPanel,
        view: IslandStateModel,
        to targetFrame: NSRect,
        topEdge: CGFloat,
        duration: TimeInterval
    ) {
        islandFrameAnimationTimer?.invalidate()

        let currentFrame = window.frame
        let startFrame = NSRect(
            x: currentFrame.origin.x,
            y: topEdge - currentFrame.height,
            width: currentFrame.width,
            height: currentFrame.height
        )
        let startRevealHeight = view.revealHeight > 0
            ? view.revealHeight
            : min(startFrame.height, targetFrame.height)
        let canvasHeight = max(max(startFrame.height, targetFrame.height), startRevealHeight)
        let canvasStartFrame = NSRect(
            x: startFrame.origin.x,
            y: topEdge - canvasHeight,
            width: startFrame.width,
            height: canvasHeight
        )
        // 先建立完整的纵向画布；此时遮罩仍保持旧高度，视觉上不会跳变。
        window.setFrame(canvasStartFrame, display: true)
        setIslandRevealHeight(view, startRevealHeight)

        let startTime = CACurrentMediaTime()
        let startMidX = canvasStartFrame.midX
        let targetMidX = targetFrame.midX
        var animationTimer: Timer?
        animationTimer = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self, weak window] timer in
            guard let self = self, let window = window else {
                timer.invalidate()
                return
            }

            let elapsed = CACurrentMediaTime() - startTime
            let progress = min(1, max(0, elapsed / max(duration, 0.001)))
            // smootherstep：比普通 ease-in-out 的起落更柔和，面板不会像
            // 突然弹出，也不会在动画末尾生硬刹停。
            let easedValue = progress * progress * progress
                * (progress * (progress * 6 - 15) + 10)
            let eased = CGFloat(easedValue)
            let width = canvasStartFrame.width
                + (targetFrame.width - canvasStartFrame.width) * eased
            let revealHeight = startRevealHeight
                + (targetFrame.height - startRevealHeight) * eased
            let midX = startMidX + (targetMidX - startMidX) * eased
            let nextFrame = NSRect(
                x: midX - width / 2,
                y: topEdge - canvasHeight,
                width: width,
                height: canvasHeight
            )
            window.setFrame(nextFrame, display: true)
            self.setIslandRevealHeight(view, revealHeight)

            if progress >= 1 {
                timer.invalidate()
                window.setFrame(targetFrame, display: true)
                self.setIslandRevealHeight(view, targetFrame.height)
                if self.islandFrameAnimationTimer === timer {
                    self.islandFrameAnimationTimer = nil
                }
            }
        }

        if let animationTimer = animationTimer {
            islandFrameAnimationTimer = animationTimer
            RunLoop.main.add(animationTimer, forMode: .common)
        }
    }

    private func setIslandRevealHeight(_ view: IslandStateModel, _ height: CGFloat) {
        guard abs(view.revealHeight - height) > 0.01 else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            view.revealHeight = height
        }
    }

    private func updateExpansionState(
        _ view: IslandStateModel,
        expanded: Bool,
        detailed: Bool
    ) {
        guard view.expanded != expanded || view.detailed != detailed else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            view.expanded = expanded
            view.detailed = detailed
        } else {
            let isGrowing = (!view.expanded && expanded)
                || (!view.detailed && detailed)
            withAnimation(isGrowing ? islandExpansionAnimation : islandCollapseAnimation) {
                view.expanded = expanded
                view.detailed = detailed
            }
        }
    }

    private func ensureIslandModel() -> IslandStateModel {
        if let islandModel = islandModel { return islandModel }
        let view = IslandStateModel()
        view.onExpansionChanged = { [weak self] expanded, detailed in
            guard let self = self else { return }
            self.isExpanded = expanded
            self.isPinnedExpanded = detailed
            // 空闲概览在普通悬停展开态就会显示，不能再等到用户点击进入
            // detailed 才请求数据，否则今日专注和倒数日会一直停在默认值。
            if expanded {
                self.flutterChannel?.invokeMethod("requestIslandOverview", arguments: nil)
            }
            self.refreshDisplay()
        }
        view.onTodayTodosExpansionChanged = { [weak self] _ in
            self?.refreshDisplay()
        }
        view.onTogglePause = { [weak self] in
            guard let self = self, !self.isRemote else { return }
            self.flutterChannel?.invokeMethod("togglePomodoroPause", arguments: nil)
        }
        view.onStop = { [weak self] in
            guard let self = self, !self.isRemote else { return }
            self.flutterChannel?.invokeMethod("stopPomodoroFocus", arguments: nil)
        }
        view.onOpenApp = { [weak self] in self?.showMainWindow() }
        view.onOpenEntity = { [weak self] kind, id in
            self?.sendIslandCommand("openIslandEntity", kind: kind, id: id)
        }
        view.onStartFocus = { [weak self] kind, id in
            self?.sendIslandCommand("startIslandActivityFocus", kind: kind, id: id)
        }
        view.onCompleteTodo = { [weak self] id in
            self?.sendIslandCommand("completeIslandTodo", kind: "todo", id: id)
        }
        view.onAcknowledgeReminder = { [weak self] in
            self?.handleCurrentReminder(snoozeMinutes: nil)
        }
        view.onSnoozeReminder = { [weak self] in
            self?.handleCurrentReminder(snoozeMinutes: 10)
        }
        view.onOpenClipboardLink = { [weak self] in
            self?.openClipboardLink()
        }
        view.onDismissClipboardLink = { [weak self] in
            self?.dismissClipboardLink()
        }
        view.onSelectClipboardBrowser = { [weak self] browserID in
            self?.selectClipboardBrowser(browserID)
        }
        view.onPreviousTrack = { [weak self] in
            self?.nowPlayingMonitor.previous()
        }
        view.onToggleMediaPlayback = { [weak self] in
            self?.nowPlayingMonitor.togglePlayPause()
        }
        view.onNextTrack = { [weak self] in
            self?.nowPlayingMonitor.next()
        }
        view.shelfItems = MacShelfManager.shared.items
        view.shelfCanUndo = MacShelfManager.shared.canUndo
        view.onRemoveShelfItem = { [weak self, weak view] id in
            MacShelfManager.shared.removeItem(id: id)
            view?.shelfItems = MacShelfManager.shared.items
            view?.shelfCanUndo = MacShelfManager.shared.canUndo
            self?.refreshDisplay()
        }
        view.onUndoRemoveShelfItem = { [weak self, weak view] in
            MacShelfManager.shared.undoRemove()
            view?.shelfItems = MacShelfManager.shared.items
            view?.shelfCanUndo = MacShelfManager.shared.canUndo
            self?.refreshDisplay()
        }
        view.onClearShelf = { [weak self, weak view] in
            MacShelfManager.shared.clearAll()
            view?.shelfItems = MacShelfManager.shared.items
            view?.shelfCanUndo = MacShelfManager.shared.canUndo
            self?.refreshDisplay()
        }
        view.onTriggerAiRecognition = { [weak self] item in
            if item.contentType == .textSnippet {
                self?.triggerAiRecognition(for: item.textSnippet ?? item.url.path, isImage: false, isText: true)
            } else if item.contentType == .image {
                self?.triggerAiRecognition(for: item.url.path, isImage: true)
            } else {
                self?.triggerAiRecognitionForFile(url: item.url)
            }
        }
        view.onPinClipboardFiles = { [weak self, weak view] in
            guard let self = self, let view = view, !view.clipboardFiles.isEmpty else { return }
            MacShelfManager.shared.addURLs(view.clipboardFiles)
            self.clearClipboardShelfBanner(view: view, refresh: false)
            view.shelfItems = MacShelfManager.shared.items
            view.shelfCanUndo = MacShelfManager.shared.canUndo
            self.refreshDisplay()
        }
        view.onTriggerAiRecognitionForClipboardFiles = { [weak self, weak view] in
            guard let self = self, let view = view, !view.clipboardFiles.isEmpty else { return }
            let files = view.clipboardFiles
            let added = MacShelfManager.shared.addURLs(files)
            self.clearClipboardShelfBanner(view: view, refresh: false)
            view.shelfItems = MacShelfManager.shared.items
            view.shelfCanUndo = MacShelfManager.shared.canUndo
            if let first = added.first?.url ?? files.first {
                if MacShelfItemType.detect(url: first) == .image {
                    self.triggerAiRecognition(for: first.path, isImage: true)
                } else {
                    self.triggerAiRecognitionForFile(url: first)
                }
            }
            self.refreshDisplay()
        }
        view.onDismissClipboardFiles = { [weak self, weak view] in
            self?.clearClipboardShelfBanner(view: view, refresh: true)
        }
        view.onPinClipboardImage = { [weak self, weak view] in
            guard let self = self, let view = view, let image = view.clipboardImage else { return }
            MacShelfManager.shared.addScreenshot(image)
            self.clearClipboardShelfBanner(view: view, refresh: false)
            view.shelfItems = MacShelfManager.shared.items
            view.shelfCanUndo = MacShelfManager.shared.canUndo
            self.refreshDisplay()
        }
        view.onTriggerAiRecognitionForClipboardImage = { [weak self, weak view] in
            guard let self = self, let view = view, let image = view.clipboardImage else { return }
            let item = MacShelfManager.shared.addScreenshot(image)
            self.clearClipboardShelfBanner(view: view, refresh: false)
            view.shelfItems = MacShelfManager.shared.items
            view.shelfCanUndo = MacShelfManager.shared.canUndo
            if let item = item {
                self.triggerAiRecognition(for: item.url.path, isImage: true)
            }
            self.refreshDisplay()
        }
        view.onDismissClipboardImage = { [weak self, weak view] in
            self?.clearClipboardShelfBanner(view: view, refresh: true)
        }
        view.onPinClipboardText = { [weak self, weak view] in
            guard let self = self, let view = view, !view.clipboardText.isEmpty else { return }
            MacShelfManager.shared.addTextSnippet(view.clipboardText)
            self.clearClipboardShelfBanner(view: view, refresh: false)
            view.shelfItems = MacShelfManager.shared.items
            view.shelfCanUndo = MacShelfManager.shared.canUndo
            self.refreshDisplay()
        }
        view.onTriggerAiRecognitionForClipboardText = { [weak self, weak view] in
            guard let self = self, let view = view, !view.clipboardText.isEmpty else { return }
            let text = view.clipboardText
            MacShelfManager.shared.addTextSnippet(text)
            self.clearClipboardShelfBanner(view: view, refresh: false)
            view.shelfItems = MacShelfManager.shared.items
            view.shelfCanUndo = MacShelfManager.shared.canUndo
            self.triggerAiRecognition(for: text, isImage: false, isText: true)
            self.refreshDisplay()
        }
        view.onDismissClipboardText = { [weak self, weak view] in
            self?.clearClipboardShelfBanner(view: view, refresh: true)
        }
        view.onQuickLookItem = { [weak self] item in
            self?.toggleQuickLook(for: item.url)
        }
        view.onOpenMusicApp = { [weak self] in
            self?.openNowPlayingApp()
        }
        islandModel = view
        return view
    }

    private func ensureNowPlayingMonitoring() {
        guard islandEnabled else { return }
        nowPlayingMonitor.start { [weak self] snapshot in
            guard let self = self, self.islandEnabled else { return }
            let hadNowPlaying = self.nowPlayingSnapshot.isAvailable
            self.nowPlayingSnapshot = snapshot
            // 收起态也显示媒体信息和当前歌词；切歌、停止或歌词异步加载
            // 后都要立即更新窗口高度和内容。
            if self.isExpanded
                || self.isPointerInsideIsland
                || self.isPomodoroActive
                || self.isOngoingActivityActive
                || self.currentReminder != nil
                || self.clipboardURL != nil
                || snapshot.isAvailable
                || hadNowPlaying {
                self.refreshDisplay()
            }
        }
    }

    private func clearNowPlayingDisplayState() {
        nowPlayingSnapshot = MacNowPlayingSnapshot()
        guard let view = islandModel else { return }
        view.nowPlayingActive = false
        view.nowPlayingTitle = ""
        view.nowPlayingArtist = ""
        view.nowPlayingAlbum = ""
        view.nowPlayingArtwork = nil
        view.nowPlayingDuration = 0
        view.nowPlayingElapsedTime = 0
        view.nowPlayingPlaybackRate = 0
        view.nowPlayingUpdatedAt = Date()
        view.nowPlayingIsPlaying = false
        view.nowPlayingLyrics = []
    }

    private func handleCurrentReminder(snoozeMinutes: Int?) {
        guard let reminder = currentReminder else { return }
        if let minutes = snoozeMinutes {
            flutterChannel?.invokeMethod("snoozeIslandReminder", arguments: [
                "reminder": reminder,
                "minutes": minutes,
            ])
        } else {
            flutterChannel?.invokeMethod("acknowledgeIslandReminder", arguments: reminder)
        }

        currentReminder = reminderQueue.isEmpty ? nil : reminderQueue.removeFirst()
        isExpanded = currentReminder != nil
        if currentReminder == nil {
            isPinnedExpanded = false
        }
        refreshDisplay()
        if currentReminder == nil, (isPomodoroActive && !isPaused) || isOngoingActivityActive {
            scheduleNextUpdate()
        }
    }

    private func reminderIdentifier(_ reminder: [String: Any]) -> String {
        let trigger = String(describing: reminder["triggerAtMs"] ?? "")
        if let number = reminder["notifId"] as? NSNumber {
            return "\(number.stringValue)@\(trigger)"
        }
        if let value = reminder["notifId"] {
            return "\(String(describing: value))@\(trigger)"
        }
        return "\(reminder["title"] ?? "")@\(trigger)"
    }

    private func sendIslandCommand(_ method: String, kind: String, id: String) {
        guard !kind.isEmpty, !id.isEmpty else {
            showMainWindow()
            return
        }
        showMainWindow()
        flutterChannel?.invokeMethod(method, arguments: [
            "kind": kind,
            "id": id,
        ])
    }

    private func reminderEntity(_ reminder: [String: Any]?) -> (kind: String, id: String) {
        guard let reminder = reminder else { return ("", "") }
        let type = reminder["type"] as? String ?? ""
        if type == "course" {
            return ("course", reminder["courseId"] as? String ?? "")
        }
        if type == "plan_block" {
            return ("plan_block", reminder["planBlockId"] as? String ?? "")
        }
        if type == "fixed_schedule" {
            return ("fixed_schedule", reminder["fixedScheduleId"] as? String ?? "")
        }
        if type == "countdown" {
            return ("countdown", reminder["countdownId"] as? String ?? "")
        }
        return ("todo", reminder["todoId"] as? String ?? "")
    }

    private func reminderTimeText(_ reminder: [String: Any]?) -> String {
        guard let reminder = reminder else { return "" }
        let startMs = int64Value(reminder["startAtMs"] ?? reminder["courseStartMs"])
        let timeRange = reminder["timeStr"] as? String ?? ""
        guard startMs > 0 else { return timeRange }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let minutes = max(0, (startMs - now + 59_999) / 60_000)
        let countdown = minutes <= 1 ? "马上开始" : "\(minutes) 分钟后开始"
        return timeRange.isEmpty ? countdown : "\(countdown) · \(timeRange)"
    }

    private func reminderDetailText(_ reminder: [String: Any]?) -> String {
        guard let reminder = reminder else { return "" }
        let details = [
            reminder["room"] as? String ?? "",
            reminder["teacher"] as? String ?? "",
            reminder["courseName"] as? String ?? "",
        ].filter { !$0.isEmpty }
        return details.joined(separator: " · ")
    }

    private func startClipboardMonitoring() {
        guard clipboardMonitorTimer == nil else { return }
        lastClipboardChangeCount = NSPasteboard.general.changeCount
        let monitor = Timer(
            timeInterval: 1,
            target: self,
            selector: #selector(clipboardMonitorFired),
            userInfo: nil,
            repeats: true
        )
        monitor.tolerance = 0.2
        RunLoop.main.add(monitor, forMode: .common)
        clipboardMonitorTimer = monitor
    }

    private func clearClipboardShelfBanner(view: IslandStateModel?, refresh: Bool = false) {
        clipboardBannerExpiresAt = 0
        guard let view = view else {
            if refresh { refreshDisplay() }
            return
        }
        view.clipboardFiles = []
        view.clipboardHasFiles = false
        view.clipboardFileCount = 0
        view.clipboardFirstFileName = ""
        view.clipboardFirstFileExtension = ""
        view.clipboardFirstFileSize = ""
        view.clipboardFirstFileThumbnail = nil
        view.clipboardFirstFileIsAiRecognizable = false
        view.clipboardImage = nil
        view.clipboardHasImage = false
        view.clipboardText = ""
        view.clipboardTextPreview = ""
        view.clipboardTextExtension = "txt"
        view.clipboardTextCharCount = 0
        view.clipboardHasText = false
        if refresh {
            refreshDisplay()
        }
    }

    private func stopClipboardMonitoring(clearLink: Bool) {
        clipboardMonitorTimer?.invalidate()
        clipboardMonitorTimer = nil
        lastClipboardChangeCount = NSPasteboard.general.changeCount
        if clearLink {
            clearClipboardLink(restoreExpansion: true, refresh: false)
            clearClipboardShelfBanner(view: islandModel, refresh: false)
        }
    }

    @objc private func clipboardMonitorFired() {
        guard islandEnabled, clipboardLinksEnabled else { return }

        if clipboardURL != nil,
           Date().timeIntervalSince1970 >= clipboardLinkExpiresAt {
            dismissClipboardLink()
        }

        if let view = islandModel,
           (view.clipboardHasFiles || view.clipboardHasImage || view.clipboardHasText),
           clipboardBannerExpiresAt > 0,
           Date().timeIntervalSince1970 >= clipboardBannerExpiresAt,
           !isPointerInsideIsland,
           !view.isDragActive {
            clearClipboardShelfBanner(view: view, refresh: true)
        }

        let pasteboard = NSPasteboard.general
        let changeCount = pasteboard.changeCount
        guard changeCount != lastClipboardChangeCount else { return }
        lastClipboardChangeCount = changeCount
        guard !isShortcutHidden else { return }

        let view = ensureIslandModel()

        // Enhanced clipboard monitoring: files, images, and text
        if pasteboard.canReadItem(withDataConformingToTypes: [NSPasteboard.PasteboardType.fileURL.rawValue]),
           let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            view.clipboardFiles = urls
            view.clipboardFileCount = urls.count
            view.clipboardHasFiles = true
            view.clipboardHasImage = false
            view.clipboardImage = nil
            view.clipboardHasText = false
            view.clipboardText = ""
            view.clipboardTextPreview = ""
            view.clipboardTextExtension = "txt"
            view.clipboardTextCharCount = 0
            clipboardBannerExpiresAt = Date().timeIntervalSince1970 + 30

            if let first = urls.first {
                let name = first.lastPathComponent
                let ext = first.pathExtension.lowercased()
                let sizeBytes = (try? FileManager.default.attributesOfItem(atPath: first.path)[.size] as? Int64) ?? 0
                let formattedSize = ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
                let isAi = MacShelfItem.isAiRecognizableFileURL(first)
                let initialThumb = systemIcon(forFilePath: first.path, fileExtension: ext)

                view.clipboardFirstFileName = name
                view.clipboardFirstFileExtension = ext
                view.clipboardFirstFileSize = formattedSize
                view.clipboardFirstFileThumbnail = initialThumb
                view.clipboardFirstFileIsAiRecognizable = isAi

                generateThumbnailForURL(first) { [weak view] thumb in
                    if let thumb = thumb {
                        view?.clipboardFirstFileThumbnail = thumb
                    }
                }
            }

            if clipboardURL != nil {
                dismissClipboardLink()
            } else {
                refreshDisplay()
            }
            return
        } else if pasteboard.canReadItem(withDataConformingToTypes: [NSPasteboard.PasteboardType.png.rawValue, NSPasteboard.PasteboardType.tiff.rawValue]) {
            if let image = NSImage(pasteboard: pasteboard) {
                view.clipboardImage = image
                view.clipboardHasImage = true
                view.clipboardHasFiles = false
                view.clipboardFiles = []
                view.clipboardFileCount = 0
                view.clipboardHasText = false
                view.clipboardText = ""
                view.clipboardTextPreview = ""
                view.clipboardTextExtension = "txt"
                view.clipboardTextCharCount = 0
                clipboardBannerExpiresAt = Date().timeIntervalSince1970 + 30
                if clipboardURL != nil {
                    dismissClipboardLink()
                } else {
                    refreshDisplay()
                }
                return
            }
        }

        let rawValue = pasteboard.string(forType: .URL)
            ?? pasteboard.string(forType: .string)
        guard let rawValue = rawValue,
              let url = normalizedClipboardURL(rawValue) else {
            if clipboardURL != nil {
                dismissClipboardLink()
            }
            let hadBanner = view.clipboardHasFiles || view.clipboardHasImage || view.clipboardHasText
            let trimmed = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if trimmed.count >= 2 {
                clearClipboardShelfBanner(view: view, refresh: false)
                view.clipboardHasText = true
                view.clipboardText = trimmed
                view.clipboardTextExtension = "txt"
                view.clipboardTextCharCount = trimmed.count
                let firstLine = trimmed.components(separatedBy: .newlines).first ?? trimmed
                let preview = firstLine.count > 45 ? String(firstLine.prefix(45)) + "…" : firstLine
                view.clipboardTextPreview = preview
                clipboardBannerExpiresAt = Date().timeIntervalSince1970 + 30
                refreshDisplay()
            } else {
                clearClipboardShelfBanner(view: view, refresh: hadBanner)
            }
            return
        }

        clearClipboardShelfBanner(view: view, refresh: false)

        if clipboardURL == nil {
            clipboardDidForceExpansion = !isExpanded
        }
        clipboardURL = url
        updateClipboardBrowsers(for: url)
        clipboardLinkExpiresAt = Date().timeIntervalSince1970 + 15
        isExpanded = true
        refreshDisplay()
    }

    private func updateClipboardBrowsers(for url: URL) {
        clipboardBrowsers = discoverClipboardBrowsers(for: url)
        normalizeSelectedClipboardBrowser()
    }

    func clipboardBrowserSettings() -> [String: Any] {
        guard let sampleURL = URL(string: "https://example.com") else {
            return ["browsers": [], "selectedId": selectedClipboardBrowserID]
        }
        let browsers = discoverClipboardBrowsers(for: sampleURL)
        if clipboardURL == nil {
            clipboardBrowsers = browsers
        }
        normalizeSelectedClipboardBrowser(using: browsers)
        return [
            "browsers": browsers.map { browser in
                ["id": browser.id, "name": browser.name]
            },
            "selectedId": selectedClipboardBrowserID,
        ]
    }

    func setPreferredClipboardBrowser(_ browserID: String) -> Bool {
        let browsers: [MacClipboardBrowser]
        if clipboardBrowsers.isEmpty {
            guard let sampleURL = URL(string: "https://example.com") else { return false }
            browsers = discoverClipboardBrowsers(for: sampleURL)
        } else {
            browsers = clipboardBrowsers
        }
        guard browsers.contains(where: { $0.id == browserID }) else { return false }
        selectedClipboardBrowserID = browserID
        UserDefaults.standard.set(browserID, forKey: selectedClipboardBrowserPreferenceKey)
        if clipboardURL != nil {
            refreshDisplay()
        }
        return true
    }

    private func discoverClipboardBrowsers(for url: URL) -> [MacClipboardBrowser] {
        let defaultApplicationURL = NSWorkspace.shared.urlForApplication(toOpen: url)
        var applicationURLs: [URL] = []
        if let defaultApplicationURL = defaultApplicationURL {
            applicationURLs.append(defaultApplicationURL)
        }
        if #available(macOS 12.0, *) {
            applicationURLs.append(contentsOf: NSWorkspace.shared.urlsForApplications(toOpen: url))
        } else {
            // urlsForApplications(toOpen:) was introduced in macOS 12.
            // LaunchServices provides the equivalent URL-based lookup on the
            // app's macOS 11 deployment target and also finds browser variants
            // that do not have a fixed bundle identifier in our code.
            if let legacyURLs = LSCopyApplicationURLsForURL(
                url as CFURL,
                LSRolesMask(rawValue: UInt32.max)
            )?.takeRetainedValue() as? [URL] {
                applicationURLs.append(contentsOf: legacyURLs)
            }
        }

        var seenPaths = Set<String>()
        var seenBundleIdentifiers = Set<String>()
        let browsers: [MacClipboardBrowser] = applicationURLs.compactMap { applicationURL in
            let standardizedURL = applicationURL.standardizedFileURL
            let path = standardizedURL.path
            guard seenPaths.insert(path).inserted else { return nil }

            let bundle = Bundle(url: standardizedURL)
            let bundleIdentifier = bundle?.bundleIdentifier ?? path
            guard seenBundleIdentifiers.insert(bundleIdentifier).inserted else {
                return nil
            }
            let isDefaultApplication = defaultApplicationURL?.standardizedFileURL == standardizedURL
            guard isDefaultApplication || declaresWebURLScheme(bundle) else {
                return nil
            }
            let name = (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? standardizedURL.deletingPathExtension().lastPathComponent
            return MacClipboardBrowser(
                id: bundleIdentifier,
                name: name,
                applicationURL: standardizedURL
            )
        }
        return browsers
    }

    private func declaresWebURLScheme(_ bundle: Bundle?) -> Bool {
        guard let urlTypes = bundle?.object(forInfoDictionaryKey: "CFBundleURLTypes")
                as? [[String: Any]] else {
            return false
        }
        return urlTypes.contains { urlType in
            guard let schemes = urlType["CFBundleURLSchemes"] as? [String] else {
                return false
            }
            return schemes.contains { scheme in
                let normalizedScheme = scheme.lowercased()
                return normalizedScheme == "http" || normalizedScheme == "https"
            }
        }
    }

    private func normalizeSelectedClipboardBrowser(
        using browsers: [MacClipboardBrowser]? = nil
    ) {
        let availableBrowsers = browsers ?? clipboardBrowsers
        if !availableBrowsers.contains(where: {
            $0.id == selectedClipboardBrowserID
        }) {
            selectedClipboardBrowserID = availableBrowsers.first?.id ?? ""
            if !selectedClipboardBrowserID.isEmpty {
                UserDefaults.standard.set(
                    selectedClipboardBrowserID,
                    forKey: selectedClipboardBrowserPreferenceKey
                )
            }
        }
    }

    private func selectClipboardBrowser(_ browserID: String) {
        _ = setPreferredClipboardBrowser(browserID)
    }

    private static let nonWebSchemelessExtensions: Set<String> = [
        // 文档、笔记与文本
        "md", "markdown", "mdown", "mkd", "txt", "text", "rtf", "doc", "docx", "pdf",
        "pages", "xls", "xlsx", "csv", "tsv", "numbers", "ppt", "pptx", "key", "keynote",
        // 图片
        "png", "jpg", "jpeg", "webp", "gif", "heic", "heif", "tiff", "tif", "bmp", "svg", "ico", "psd",
        // 音视频
        "mp3", "wav", "m4a", "flac", "aac", "ogg", "wma",
        "mp4", "mov", "m4v", "avi", "mkv", "webm", "wmv", "flv",
        // 归档压缩包
        "zip", "tar", "gz", "tgz", "bz2", "7z", "rar", "xz", "iso", "dmg", "pkg",
        // 代码与配置
        "c", "cpp", "cc", "cxx", "h", "hpp", "m", "mm", "swift", "dart", "java", "kt", "kts",
        "py", "pyw", "go", "rs", "rb", "php", "sh", "bash", "zsh", "fish", "bat", "cmd", "ps1",
        "js", "jsx", "ts", "tsx", "vue", "html", "htm", "css", "scss", "sass", "less",
        "json", "xml", "yaml", "yml", "toml", "ini", "conf", "config", "log", "sql",
        "exe", "dll", "dylib", "bin", "apk", "aab", "ipa"
    ]

    private func normalizedClipboardURL(_ value: String) -> URL? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 2048 else { return nil }
        guard trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
            return nil
        }

        // 本地绝对路径、家目录路径或 Windows 反斜杠路径一律不视作网址
        guard !trimmed.hasPrefix("/"), !trimmed.hasPrefix("~"), !trimmed.contains("\\") else {
            return nil
        }

        let lowercased = trimmed.lowercased()
        let hasExplicitWebScheme = lowercased.hasPrefix("http://") || lowercased.hasPrefix("https://")

        let candidate: String
        if hasExplicitWebScheme {
            candidate = trimmed
        } else {
            // file://, mailto:, vscode:// 等显式非 Web 协议一律拒绝
            guard !trimmed.contains("://") else { return nil }
            candidate = "https://\(trimmed)"
        }

        guard let components = URLComponents(string: candidate),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              components.user == nil,
              components.password == nil,
              let rawHost = components.host,
              !rawHost.isEmpty else {
            return nil
        }

        let host = rawHost.lowercased()

        if host == "localhost" {
            let hasPort = components.port != nil
            let hasPath = !components.path.isEmpty && components.path != "/"
            return (hasExplicitWebScheme || hasPort || hasPath) ? components.url : nil
        }

        // IPv4 格式检查
        let ipv4Parts = host.split(separator: ".")
        if ipv4Parts.count == 4 && ipv4Parts.allSatisfy({ Int($0) != nil && (0...255).contains(Int($0)!) }) {
            return components.url
        }

        // 域名必须是纯 ASCII 字符：字母、数字、连字符、点。不可含中文、空格或下划线
        guard host.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == ".") }) else {
            return nil
        }

        let labels = host.split(separator: ".")
        guard labels.count >= 2 else { return nil }

        for label in labels {
            guard !label.isEmpty, !label.hasPrefix("-"), !label.hasSuffix("-") else {
                return nil
            }
        }

        guard let tld = labels.last.map(String.init) else { return nil }
        guard tld.allSatisfy({ $0.isLetter && $0.isASCII }), (2...24).contains(tld.count) else {
            return nil
        }

        // 无显式协议时，若顶级域名与常见文件扩展名重名（如 .md, .txt, .sh, .rs），
        // 仅当包含路径、查询参数、片段或端口时才视为网址，避免将纯文件名误判为链接。
        if !hasExplicitWebScheme && Self.nonWebSchemelessExtensions.contains(tld) {
            let hasWebContext = components.port != nil
                || (!components.path.isEmpty && components.path != "/")
                || components.query != nil
                || components.fragment != nil
            guard hasWebContext else { return nil }
        }

        return components.url
    }

    private func clipboardDisplayText(_ url: URL) -> String {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let host = components.host else {
            return url.absoluteString
        }
        var display = host
        if let port = components.port {
            display += ":\(port)"
        }
        if !components.path.isEmpty && components.path != "/" {
            display += components.path.removingPercentEncoding ?? components.path
        }
        if components.query != nil {
            display += "?…"
        }
        if display.count > 160 {
            return String(display.prefix(78)) + "…" + String(display.suffix(78))
        }
        return display
    }

    private func openClipboardLink() {
        guard let url = clipboardURL else { return }
        guard let browser = clipboardBrowsers.first(where: {
            $0.id == selectedClipboardBrowserID
        }) else {
            NSWorkspace.shared.open(url)
            dismissClipboardLink()
            return
        }

        let configuration = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.open(
            [url],
            withApplicationAt: browser.applicationURL,
            configuration: configuration
        ) { [weak self] _, error in
            guard error == nil else { return }
            DispatchQueue.main.async {
                self?.dismissClipboardLink()
            }
        }
    }

    private func dismissClipboardLink() {
        clearClipboardLink(restoreExpansion: true, refresh: true)
    }

    private func clearClipboardLink(restoreExpansion: Bool, refresh: Bool) {
        guard clipboardURL != nil else { return }
        clipboardURL = nil
        clipboardLinkExpiresAt = 0
        clipboardBrowsers = []
        if restoreExpansion,
           clipboardDidForceExpansion,
           currentReminder == nil,
           !isPinnedExpanded {
            isExpanded = isPointerInsideIsland
        }
        clipboardDidForceExpansion = false
        if refresh {
            refreshDisplay()
            scheduleNextUpdate()
        }
    }

    private func expireStartedReminders() {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        func hasStarted(_ reminder: [String: Any]) -> Bool {
            let startAt = int64Value(reminder["startAtMs"] ?? reminder["courseStartMs"])
            return startAt > 0 && now >= startAt
        }

        var expiredCurrentReminder = false
        if let current = currentReminder, hasStarted(current) {
            currentReminder = nil
            expiredCurrentReminder = true
        }
        reminderQueue.removeAll(where: hasStarted)
        if currentReminder == nil, !reminderQueue.isEmpty {
            currentReminder = reminderQueue.removeFirst()
        }
        // 没有提醒本身不是收起条件，否则鼠标移入设置的展开状态会在
        // refreshDisplay() 开头被立即清空，看起来就像悬停事件没有触发。
        if expiredCurrentReminder && currentReminder == nil {
            isExpanded = false
            isPinnedExpanded = false
        }
    }

    private func ensureIslandWindow(frame: NSRect, view: IslandStateModel) -> MacIslandPanel {
        if let islandWindow = islandWindow { return islandWindow }

        let window = MacIslandPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.title = "CountDownTodo 灵动岛"
        window.hasShadow = false
        window.animationBehavior = .utilityWindow
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        window.collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .ignoresCycle,
            .fullScreenAuxiliary,
        ]
        window.hidesOnDeactivate = false
        window.isMovable = false
        window.becomesKeyOnlyIfNeeded = true
        window.acceptsMouseMovedEvents = true
        
        
                let rootView = AnyView(MacIslandSwiftUIView(model: view))
        let hostingView = MacIslandHostingView(rootView: rootView)
        hostingView.onMouseEntered = { [weak self, weak view] in
            guard let self = self, let view = view else { return }
            self.isPointerInsideIsland = true
            guard !view.expanded else { return }
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                view.expanded = true
            } else {
                withAnimation(islandExpansionAnimation) {
                    view.expanded = true
                }
            }
            view.onExpansionChanged?(true, view.detailed)
        }
        hostingView.onMouseExited = { [weak self, weak view] in
            guard let self = self, let view = view else { return }
            self.isPointerInsideIsland = false
            if view.isIdle || (!view.detailed && view.expanded && !view.reminderActive) {
                if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                    view.expanded = false
                } else {
                    withAnimation(islandCollapseAnimation) {
                        view.expanded = false
                    }
                }
                view.onExpansionChanged?(false, false)
            }
        }
        hostingView.onDraggingEntered = { [weak self, weak view] sender in
            guard let self = self, let view = view else { return [] }
            if let sourceView = sender.draggingSource as? NSView,
               sourceView.window === self.islandWindow {
                return []
            }
            let pasteboard = sender.draggingPasteboard
            if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
               !urls.isEmpty {
                let existingPaths = Set(MacShelfManager.shared.items.map { $0.url.standardizedFileURL.path })
                if urls.allSatisfy({ existingPaths.contains($0.standardizedFileURL.path) }) {
                    return []
                }
            }
            let hasFiles = pasteboard.canReadItem(withDataConformingToTypes: [NSPasteboard.PasteboardType.fileURL.rawValue])
            let hasStrings = pasteboard.canReadItem(withDataConformingToTypes: [NSPasteboard.PasteboardType.string.rawValue])
            let hasImages = pasteboard.canReadItem(withDataConformingToTypes: [
                NSPasteboard.PasteboardType.png.rawValue,
                NSPasteboard.PasteboardType.tiff.rawValue
            ])
            guard hasFiles || hasStrings || hasImages else { return [] }

            self.dragDidForceExpansion = !self.isExpanded
            view.isDragActive = true
            view.activeDropZone = 1
            self.isExpanded = true
            self.refreshDisplay()
            return .copy
        }
        hostingView.onDraggingUpdated = { [weak view] sender, location, bounds in
            guard let view = view else { return [] }
            let midX = bounds.width / 2.0
            let nextZone = (location.x >= midX) ? 2 : 1
            if view.activeDropZone != nextZone {
                view.activeDropZone = nextZone
            }
            return .copy
        }
        hostingView.onDraggingExited = { [weak self, weak view] _ in
            guard let self = self, let view = view else { return }
            view.isDragActive = false
            view.activeDropZone = 0
            self.isPointerInsideIsland = false
            let hasActiveReminder = self.remindersEnabled && self.currentReminder != nil
            let hasActiveClipboard = self.clipboardLinksEnabled && self.clipboardURL != nil
            if !self.isPinnedExpanded && !hasActiveReminder && !hasActiveClipboard {
                self.isExpanded = false
            }
            self.dragDidForceExpansion = false
            self.refreshDisplay()
        }
        hostingView.onPerformDragOperation = { [weak self, weak view] sender in
            guard let self = self, let view = view else { return false }
            let pasteboard = sender.draggingPasteboard
            var handled = false
            let dropZone = view.activeDropZone

            if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
                let added = MacShelfManager.shared.addURLs(urls)
                if dropZone == 2, let first = added.first?.url ?? urls.first {
                    if MacShelfItemType.detect(url: first) == .image {
                        self.triggerAiRecognition(for: first.path, isImage: true)
                    } else {
                        self.triggerAiRecognitionForFile(url: first)
                    }
                }
                handled = true
            } else if let str = pasteboard.string(forType: .string), !str.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if dropZone == 2 {
                    self.triggerAiRecognition(for: str, isImage: false, isText: true)
                } else {
                    MacShelfManager.shared.addTextSnippet(str)
                }
                handled = true
            } else if let image = NSImage(pasteboard: pasteboard) {
                let item = MacShelfManager.shared.addScreenshot(image)
                if dropZone == 2, let item = item {
                    self.triggerAiRecognition(for: item.url.path, isImage: true)
                }
                handled = true
            }

            view.isDragActive = false
            view.activeDropZone = 0
            view.shelfItems = MacShelfManager.shared.items
            view.shelfCanUndo = MacShelfManager.shared.canUndo
            let mouseInWindow = self.islandWindow?.frame.contains(NSEvent.mouseLocation) ?? false
            if mouseInWindow {
                self.isPointerInsideIsland = true
            } else if self.dragDidForceExpansion && !self.isPinnedExpanded {
                self.isExpanded = false
            }
            self.dragDidForceExpansion = false
            self.refreshDisplay()
            return handled
        }
        window.contentView = hostingView
        islandWindow = window
        return window
    }

    private func hideIsland() {
        islandFrameAnimationTimer?.invalidate()
        islandFrameAnimationTimer = nil
        if let islandModel = islandModel {
            setIslandRevealHeight(islandModel, 0)
        }
        isExpanded = false
        isPinnedExpanded = false
        isPointerInsideIsland = false
        cancelTimer()
        islandWindow?.orderOut(nil)
    }

    private func preferredScreen() -> NSScreen? {
        if #available(macOS 12.0, *) {
            if let notched = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) {
                return notched
            }
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    private func screenGeometry(_ screen: NSScreen) -> (hasNotch: Bool, topInset: CGFloat, notchWidth: CGFloat) {
        if #available(macOS 12.0, *) {
            let topInset = screen.safeAreaInsets.top
            if topInset > 0 {
                // safeAreaInsets.top 才是刘海是否存在的可靠信号。部分系统状态下
                // auxiliaryTopLeft/RightArea 会暂时返回 nil，不能因此把刘海屏误判
                // 成普通屏幕，否则提醒正文只会预留 6pt 并被刘海遮挡。
                if let left = screen.auxiliaryTopLeftArea,
                   let right = screen.auxiliaryTopRightArea {
                    return (true, topInset, max(0, right.minX - left.maxX))
                }
                return (true, topInset, 180)
            }
        }
        return (false, 0, 0)
    }

    private func calculateTimeText() -> String {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let milliseconds: Int64

        if isPaused {
            let frozen = pausedAtMs > 0 ? pausedAtMs : (pauseStartMs > 0 ? pauseStartMs : now)
            if mode == "countdown" || phase == "breaking" {
                milliseconds = max(0, targetEndMs - frozen + accumulatedMs)
            } else {
                milliseconds = max(0, frozen - sessionStartMs - accumulatedMs)
            }
        } else if mode == "countdown" || phase == "breaking" {
            milliseconds = max(0, targetEndMs - now)
        } else {
            milliseconds = max(0, now - sessionStartMs - accumulatedMs)
        }

        let totalSeconds = milliseconds / 1000
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%02lld:%02lld:%02lld", hours, minutes, seconds)
        }
        return String(format: "%02lld:%02lld", minutes, seconds)
    }

    private func scheduleNextUpdate() {
        cancelTimer()
        guard islandEnabled,
              (isPomodoroActive && !isPaused) ||
              isOngoingActivityActive ||
              (remindersEnabled && currentReminder != nil) else { return }
        let timer = Timer(timeInterval: 1, target: self, selector: #selector(timerFired), userInfo: nil, repeats: true)
        timer.tolerance = 0.15
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func cancelTimer() {
        timer?.invalidate()
        timer = nil
    }

    @objc private func timerFired() {
        let previousReminderId = currentReminder.map(reminderIdentifier)
        let activityWasActive = isOngoingActivityActive
        expireStartedReminders()
        let reminderId = currentReminder.map(reminderIdentifier)
        let activityIsActive = isOngoingActivityActive

        // 提醒切换、提醒结束或活动跨过结束边界时，仍需完整刷新布局。
        if previousReminderId != reminderId || activityWasActive != activityIsActive {
            refreshDisplay()
            return
        }

        let minuteKey = Int64(Date().timeIntervalSince1970) / 60
        if minuteKey != lastMinuteRefreshKey {
            // 课程倒计时、活动剩余时间和今日统计只需按分钟刷新。
            refreshDisplay()
            return
        }

        // 番茄钟每秒只更新一个固定尺寸的文本，避免重写整个 SwiftUI 模型
        // 以及重复计算窗口尺寸造成视觉抖动。
        guard isPomodoroActive, let islandModel = islandModel else { return }
        let nextTimeText = calculateTimeText()
        if islandModel.timeText != nextTimeText {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                islandModel.timeText = nextTimeText
            }
        }
    }

    private func showMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first(where: { !($0 is MacIslandPanel) })?.makeKeyAndOrderFront(nil)
    }

    private func int64Value(_ value: Any?) -> Int64 {
        if let number = value as? NSNumber { return number.int64Value }
        if let value = value as? Int64 { return value }
        if let value = value as? Int { return Int64(value) }
        return 0
    }

    // MARK: - Shelf & QuickLook & AI Recognition
    private var currentQuickLookURL: URL?

    func toggleQuickLook(for url: URL) {
        if let panel = QLPreviewPanel.shared(), panel.isVisible && currentQuickLookURL == url {
            panel.orderOut(nil)
            currentQuickLookURL = nil
        } else {
            currentQuickLookURL = url
            if let panel = QLPreviewPanel.shared() {
                if #available(macOS 14.0, *) {
                    NSApp.activate()
                } else {
                    NSApp.activate(ignoringOtherApps: true)
                }
                panel.updateController()
                panel.dataSource = self
                panel.delegate = self
                panel.reloadData()
                panel.makeKeyAndOrderFront(nil)
            }
        }
    }

    private func extractRecognizableContent(from url: URL) -> (isImage: Bool, value: String)? {
        let ext = url.pathExtension.lowercased()
        let isTrackedInShelf = MacShelfManager.shared.items.contains {
            $0.url.standardizedFileURL.path == url.standardizedFileURL.path
        }
        var didStartTemporaryAccess = false
        if !isTrackedInShelf {
            didStartTemporaryAccess = url.startAccessingSecurityScopedResource()
        }
        defer {
            if didStartTemporaryAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        if MacShelfItem.recognizableImageExtensions.contains(ext) {
            return (true, url.path)
        }

        let maxCharacters = 15_000
        func clampText(_ raw: String) -> String? {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return trimmed.count > maxCharacters ? String(trimmed.prefix(maxCharacters)) : trimmed
        }

        if ext == "pdf" {
            if let document = PDFDocument(url: url),
               let rawText = document.string,
               let text = clampText(rawText) {
                return (false, text)
            }
            return nil
        }

        if ["rtf", "doc", "docx", "html", "htm"].contains(ext) {
            if let attributed = try? NSAttributedString(
                url: url,
                options: [:],
                documentAttributes: nil
            ), let text = clampText(attributed.string) {
                return (false, text)
            }
            if ["html", "htm"].contains(ext),
               let rawText = try? String(contentsOf: url, encoding: .utf8),
               let text = clampText(rawText) {
                return (false, text)
            }
            return nil
        }

        if MacShelfItem.recognizableFileExtensions.contains(ext) {
            if let rawText = try? String(contentsOf: url, encoding: .utf8),
               let text = clampText(rawText) {
                return (false, text)
            }
            var detectedEncoding = String.Encoding.utf8
            if let rawText = try? String(contentsOf: url, usedEncoding: &detectedEncoding),
               let text = clampText(rawText) {
                return (false, text)
            }
            return nil
        }

        return nil
    }

    func triggerAiRecognitionForFile(url: URL) {
        if let extracted = extractRecognizableContent(from: url) {
            if extracted.isImage {
                triggerAiRecognition(for: extracted.value, isImage: true, isText: false)
            } else {
                triggerAiRecognition(for: extracted.value, isImage: false, isText: true)
            }
        } else {
            // 无法提取正文（如不支持的二进制文件或纯扫描件/空文件），传 path 交由 Dart 端拦截提示
            triggerAiRecognition(for: url.path, isImage: false, isText: false)
        }
    }

    func triggerAiRecognition(for pathOrText: String, isImage: Bool, isText: Bool = false) {
        showMainWindow()
        flutterChannel?.invokeMethod("startIslandAiRecognition", arguments: [
            "path": isText ? "" : pathOrText,
            "text": isText ? pathOrText : "",
            "isImage": isImage
        ])
    }

    func openNowPlayingApp() {
        let musicApp = detectPlayingMusicApp(bundleIdentifier: nowPlayingSnapshot.sourceBundleIdentifier)
        let bundleId = musicApp.bundleId
        if !bundleId.isEmpty {
            // 1. 如果已在运行，确保 unhide 并请求激活
            if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first {
                running.unhide()
                if #available(macOS 14.0, *) {
                    running.activate()
                } else {
                    running.activate(options: [.activateIgnoringOtherApps, .activateAllWindows])
                }
            }

            // 2. 通过 LaunchServices 打开或激活目标 App
            if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
                let config = NSWorkspace.OpenConfiguration()
                config.activates = true
                config.createsNewApplicationInstance = false
                NSWorkspace.shared.openApplication(at: appURL, configuration: config, completionHandler: nil)
            }

            // 3. AppleScript 保底：能直接解冻并置顶最小化至 Dock 的窗口
            if Self.isSafeBundleIdentifier(bundleId) {
                let escapedBundleId = Self.escapeAppleScriptString(bundleId)
                DispatchQueue.global(qos: .userInitiated).async {
                    let script = NSAppleScript(source: "tell application id \"\(escapedBundleId)\" to activate")
                    var error: NSDictionary?
                    script?.executeAndReturnError(&error)
                }
            }
            return
        }

        // 兜底至 Apple Music
        if let running = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").first {
            running.unhide()
            if #available(macOS 14.0, *) {
                running.activate()
            } else {
                running.activate(options: [.activateIgnoringOtherApps, .activateAllWindows])
            }
        }
        if let musicURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Music") {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            config.createsNewApplicationInstance = false
            NSWorkspace.shared.openApplication(at: musicURL, configuration: config, completionHandler: nil)
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let script = NSAppleScript(source: "tell application \"Music\" to activate")
            var error: NSDictionary?
            script?.executeAndReturnError(&error)
        }
    }

    private static func isSafeBundleIdentifier(_ bundleId: String) -> Bool {
        guard !bundleId.isEmpty else { return false }
        return bundleId.unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 0x30 && scalar.value <= 0x39) || // 0-9
            (scalar.value >= 0x41 && scalar.value <= 0x5A) || // A-Z
            (scalar.value >= 0x61 && scalar.value <= 0x7A) || // a-z
            scalar == "." || scalar == "-" || scalar == "_"
        }
    }

    private static func escapeAppleScriptString(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}

extension MacPomodoroStatusBarController: QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        currentQuickLookURL != nil ? 1 : 0
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        guard let url = currentQuickLookURL else { return nil }
        return url as NSURL
    }
}

private struct MacAnimatedCountdownSymbolView: View {
    let category: String
    let size: CGFloat

    @State private var animate = false

    private var symbolName: String {
        switch category {
        case "birthday":
            if #available(macOS 13.0, *) {
                return "birthday.cake.fill"
            }
            return "gift.fill"
        case "anniversary":
            return "heart.fill"
        case "exam":
            return "graduationcap.fill"
        case "holiday":
            return "sun.max.fill"
        case "travel":
            return "airplane"
        case "deadline":
            return "flag.fill"
        default:
            return "hourglass"
        }
    }

    private var symbolColor: Color {
        switch category {
        case "birthday":
            return .orange
        case "anniversary":
            return .pink
        case "exam":
            return .indigo
        case "holiday":
            return .cyan
        case "travel":
            return .blue
        case "deadline":
            return .red
        default:
            return .orange
        }
    }

    private var rotationAngle: Double {
        switch category {
        case "holiday":
            return animate ? 22 : -22
        case "exam":
            return animate ? -7 : 7
        case "deadline":
            return animate ? 8 : -5
        case "default", "":
            return animate ? 12 : -12
        default:
            return 0
        }
    }

    private var scaleFactor: CGFloat {
        switch category {
        case "anniversary":
            return animate ? 1.18 : 0.92
        case "birthday":
            return animate ? 1.12 : 0.96
        default:
            return animate ? 1.08 : 0.96
        }
    }

    private var offsetX: CGFloat {
        category == "travel" ? (animate ? 2.0 : -2.0) : 0
    }

    private var offsetY: CGFloat {
        switch category {
        case "birthday":
            return animate ? -1.8 : 1.0
        case "travel":
            return animate ? -1.5 : 1.5
        default:
            return 0
        }
    }

    private var animationDuration: Double {
        switch category {
        case "anniversary":
            return 0.65
        case "holiday":
            return 1.6
        case "travel":
            return 1.2
        default:
            return 0.95
        }
    }

    var body: some View {
        Image(systemName: symbolName)
            .font(.system(size: size, weight: .semibold))
            .foregroundColor(symbolColor)
            .scaleEffect(scaleFactor)
            .rotationEffect(.degrees(rotationAngle))
            .offset(x: offsetX, y: offsetY)
            .opacity(category == "anniversary" ? (animate ? 1.0 : 0.8) : 1.0)
            .onAppear {
                animate = false
                withAnimation(
                    .easeInOut(duration: animationDuration)
                        .repeatForever(autoreverses: true)
                ) {
                    animate = true
                }
            }
            .onChange(of: category) { _ in
                animate = false
                withAnimation(
                    .easeInOut(duration: animationDuration)
                        .repeatForever(autoreverses: true)
                ) {
                    animate = true
                }
            }
    }
}
