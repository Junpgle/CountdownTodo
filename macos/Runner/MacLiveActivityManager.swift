import AppKit
import FlutterMacOS
import Foundation
#if canImport(ActivityKit)
import ActivityKit
#endif

/// Manages native macOS 27.3+ ActivityKit Live Activities for Pomodoro focus
/// and ongoing activities (courses, todos, plan blocks, fixed schedules).
///
/// Safe to reference on macOS versions earlier than 27.3 when ActivityKit is
/// weak-linked; all ActivityKit usage is guarded by `@available(macOS 27.3, *)`.
final class MacLiveActivityManager {
    static let shared = MacLiveActivityManager()

    private var isUserEnabled: Bool = false
    private var autoSwitchWithIsland: Bool = false
    private var isIslandCurrentlyVisible: Bool = true
    private var isEnabled: Bool {
        autoSwitchWithIsland ? !isIslandCurrentlyVisible : isUserEnabled
    }
    private weak var flutterChannel: FlutterMethodChannel?
    private var latestPomodoroArgs: [String: Any]?
    private var latestOngoingArgs: [String: Any]?
    private var lastFocusStateBox: AnyHashable?
    private var lastOngoingActivityId: String?
    private var lastOngoingStateBox: AnyHashable?
    private var recentEventIds: [String] = []
    private var actionObservers: [NSObjectProtocol] = []
    private var currentReminder: [String: Any]?
    private var reminderQueue: [[String: Any]] = []
    private var reminderIds: Set<String> = []
    private var clipboardMonitorTimer: Timer?
    private var clipboardDismissTimer: Timer?
    private var ongoingMinuteTimer: Timer?
    private var focusBoundaryTimer: Timer?
    private var lastClipboardChangeCount: Int = -1
    private var lastClipboardURLString: String = ""
    private var isClipboardAlertVisible: Bool = false

    private init() {
        #if canImport(ActivityKit)
        let handleNotification: (Notification) -> Void = { [weak self] notification in
            self?.handleLiveActivityAction(notification)
        }
        actionObservers.append(
            NotificationCenter.default.addObserver(
                forName: MacLiveActivityBridge.notificationName,
                object: nil,
                queue: .main,
                using: handleNotification
            )
        )
        actionObservers.append(
            DistributedNotificationCenter.default().addObserver(
                forName: MacLiveActivityBridge.notificationName,
                object: nil,
                queue: .main,
                using: handleNotification
            )
        )
        #endif
    }

    func setFlutterChannel(_ channel: FlutterMethodChannel) {
        flutterChannel = channel
    }

    private func handleLiveActivityAction(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let action = userInfo["action"] as? String else {
            return
        }
        if let eventId = userInfo["eventId"] as? String, !eventId.isEmpty {
            if recentEventIds.contains(eventId) {
                return
            }
            recentEventIds.append(eventId)
            if recentEventIds.count > 32 {
                recentEventIds.removeFirst(recentEventIds.count - 32)
            }
        }
        let id = userInfo["id"] as? String ?? ""
        let kind = userInfo["kind"] as? String ?? "todo"
        let minutes = Int(userInfo["minutes"] as? String ?? "") ?? 10
        let urlString = userInfo["url"] as? String ?? ""

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            switch action {
            case "togglePomodoroPause":
                self.flutterChannel?.invokeMethod("togglePomodoroPause", arguments: nil)
            case "stopPomodoroFocus":
                self.flutterChannel?.invokeMethod("stopPomodoroFocus", arguments: nil)
            case "startIslandActivityFocus":
                if id.hasPrefix("demo-") {
                    self.endOngoingActivitiesOnMain()
                    return
                }
                self.flutterChannel?.invokeMethod("startIslandActivityFocus", arguments: [
                    "kind": kind,
                    "id": id,
                ])
            case "completeIslandTodo":
                if id.hasPrefix("demo-") {
                    self.endOngoingActivitiesOnMain()
                    return
                }
                self.flutterChannel?.invokeMethod("completeIslandTodo", arguments: [
                    "kind": "todo",
                    "id": id,
                ])
            case "acknowledgeLiveReminder":
                self.handleReminderActionOnMain(snoozeMinutes: nil)
            case "snoozeLiveReminder":
                self.handleReminderActionOnMain(snoozeMinutes: minutes)
            case "openLiveClipboardUrl":
                self.openClipboardURLOnMain(urlString: urlString)
            case "dismissLiveClipboardUrl":
                self.dismissClipboardAlertOnMain()
            default:
                break
            }
        }
    }

    func setEnabled(_ enabled: Bool) {
        configure(enabled: enabled, autoSwitchWithIsland: autoSwitchWithIsland)
    }

    func configure(enabled: Bool, autoSwitchWithIsland: Bool) {
        runOnMain { [weak self] in
            guard let self = self else { return }
            let wasEnabled = self.isEnabled
            self.isUserEnabled = enabled
            self.autoSwitchWithIsland = autoSwitchWithIsland
            self.reconcileEffectiveEnablementOnMain(wasEnabled: wasEnabled)
        }
    }

    func setIslandVisible(_ visible: Bool) {
        runOnMain { [weak self] in
            guard let self = self else { return }
            let wasEnabled = self.isEnabled
            self.isIslandCurrentlyVisible = visible
            self.reconcileEffectiveEnablementOnMain(wasEnabled: wasEnabled)
        }
    }

    private func reconcileEffectiveEnablementOnMain(wasEnabled: Bool) {
        let nowEnabled = isEnabled
        guard nowEnabled != wasEnabled else { return }
        if !nowEnabled {
            stopClipboardMonitoring()
            endAllActivitiesOnMain()
        } else {
            startClipboardMonitoring()
            if let pomodoroArgs = latestPomodoroArgs {
                reconcilePomodoroOnMain(args: pomodoroArgs)
            }
            if let ongoingArgs = latestOngoingArgs {
                reconcileOngoingOnMain(args: ongoingArgs)
            }
            if let reminder = currentReminder {
                showReminderAlertOnMain(reminder)
            }
        }
    }

    func getStatus() -> [String: Any] {
        #if canImport(ActivityKit)
        if #available(macOS 27.3, *) {
            let systemEnabled = ActivityAuthorizationInfo().areActivitiesEnabled
            let focusActive = !Activity<CountDownTodoFocusAttributes>.activities.isEmpty
            let ongoingActive = !Activity<CountDownTodoOngoingAttributes>.activities.isEmpty
            return [
                "supported": true,
                "systemEnabled": systemEnabled,
                "enabled": isEnabled,
                "autoSwitchWithIsland": autoSwitchWithIsland,
                "focusActive": focusActive,
                "ongoingActive": ongoingActive,
            ]
        }
        #endif
        return [
            "supported": false,
            "systemEnabled": false,
            "enabled": false,
            "autoSwitchWithIsland": false,
            "focusActive": false,
            "ongoingActive": false,
        ]
    }

    func updatePomodoroStatus(args: [String: Any]) {
        runOnMain { [weak self] in
            guard let self = self else { return }
            self.latestPomodoroArgs = args
            guard self.isEnabled else { return }
            self.reconcilePomodoroOnMain(args: args)
        }
    }

    func clearPomodoroStatus() {
        runOnMain { [weak self] in
            guard let self = self else { return }
            self.latestPomodoroArgs = nil
            self.endFocusActivitiesOnMain()
        }
    }

    func updateOngoingActivity(args: [String: Any]) {
        runOnMain { [weak self] in
            guard let self = self else { return }
            self.latestOngoingArgs = args
            guard self.isEnabled else { return }
            self.reconcileOngoingOnMain(args: args)
        }
    }

    func clearOngoingActivity() {
        runOnMain { [weak self] in
            guard let self = self else { return }
            self.latestOngoingArgs = nil
            self.endOngoingActivitiesOnMain()
        }
    }

    func showReminder(args: [String: Any]) {
        runOnMain { [weak self] in
            guard let self = self else { return }
            let identifier = self.reminderIdentifier(args)
            guard !self.reminderIds.contains(identifier) else { return }
            self.reminderIds.insert(identifier)

            if self.currentReminder == nil {
                self.currentReminder = args
                if self.isEnabled {
                    self.showReminderAlertOnMain(args)
                }
            } else {
                self.reminderQueue.append(args)
            }
        }
    }

    func clearReminders() {
        runOnMain { [weak self] in
            guard let self = self else { return }
            self.currentReminder = nil
            self.reminderQueue.removeAll()
            self.reminderIds.removeAll()
            if !self.isClipboardAlertVisible {
                self.endAlertActivitiesOnMain()
            }
        }
    }

    func triggerDemo(kind: String) -> Bool {
        guard #available(macOS 27.3, *) else { return false }
        runOnMain { [weak self] in
            guard let self = self, self.isEnabled else { return }
            let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
            switch kind {
            case "focus_countdown":
                self.reconcilePomodoroOnMain(args: [
                    "phase": "focusing",
                    "mode": "countdown",
                    "isPaused": false,
                    "sessionUuid": "demo-focus-countdown",
                    "sessionStartMs": nowMs - 5 * 60 * 1000,
                    "targetEndMs": nowMs + 25 * 60 * 1000,
                    "plannedFocusSeconds": 30 * 60,
                    "todoTitle": "完成高数期末复习",
                    "tagNames": ["学习", "高数"],
                    "note": "重点整理第三章错题",
                    "currentCycle": 2,
                    "totalCycles": 4,
                    "isRemote": false,
                ])
            case "ongoing_course":
                let courseArgs: [String: Any] = [
                    "id": "demo-course",
                    "kind": "course",
                    "title": "计算机组成原理",
                    "subtitle": "教三 204 · 14:00-15:35",
                    "startMs": nowMs - 15 * 60 * 1000,
                    "endMs": nowMs + 45 * 60 * 1000,
                    "nextActivity": ["title": "算法实验课"],
                ]
                self.latestOngoingArgs = courseArgs
                self.reconcileOngoingOnMain(args: courseArgs)
            case "ongoing_todo":
                let todoArgs: [String: Any] = [
                    "id": "demo-todo",
                    "kind": "todo",
                    "title": "提交本周实验报告",
                    "subtitle": "学习 · 今天截止",
                    "relatedTodoId": "demo-todo",
                    "startMs": nowMs - 10 * 60 * 1000,
                    "endMs": nowMs + 30 * 60 * 1000,
                ]
                self.latestOngoingArgs = todoArgs
                self.reconcileOngoingOnMain(args: todoArgs)
            case "reminder":
                let demoReminder: [String: Any] = [
                    "notifId": 39998,
                    "triggerAtMs": nowMs,
                    "title": "高数课程即将开始",
                    "text": "10 分钟后开始 · 教三 204",
                    "isDemo": true,
                ]
                self.currentReminder = demoReminder
                self.showReminderAlertOnMain(demoReminder)
            case "clipboard":
                self.showClipboardAlertOnMain(
                    urlString: "https://developer.apple.com/documentation/activitykit"
                )
            case "clear":
                self.endAllActivitiesOnMain()
            default:
                break
            }
        }
        return true
    }

    func endAllActivities() {
        if Thread.isMainThread {
            endAllActivitiesOnMain()
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.endAllActivitiesOnMain()
            }
        }
    }

    // MARK: - Main-thread reconciliation

    private func runOnMain(_ block: @escaping () -> Void) {
        if Thread.isMainThread {
            block()
        } else {
            DispatchQueue.main.async(execute: block)
        }
    }

    private func endAllActivitiesOnMain() {
        clipboardDismissTimer?.invalidate()
        clipboardDismissTimer = nil
        isClipboardAlertVisible = false
        currentReminder = nil
        reminderQueue.removeAll()
        reminderIds.removeAll()
        endFocusActivitiesOnMain()
        endOngoingActivitiesOnMain()
        endAlertActivitiesOnMain()
    }

    private func reconcilePomodoroOnMain(args: [String: Any]) {
        #if canImport(ActivityKit)
        guard #available(macOS 27.3, *) else { return }
        let phase = (args["phase"] as? String ?? "idle").trimmingCharacters(in: .whitespacesAndNewlines)
        guard phase == "focusing" || phase == "breaking" else {
            endFocusActivitiesOnMain()
            return
        }

        let mode = args["mode"] as? String ?? "countdown"
        let isCountdown = mode == "countdown" || phase == "breaking"
        let effectiveMode = isCountdown ? "countdown" : "countUp"
        let isPaused = args["isPaused"] as? Bool ?? false
        let targetEndMs = int64Value(args["targetEndMs"])
        let sessionStartMs = int64Value(args["sessionStartMs"])
        let pausedAtMs = int64Value(args["pausedAtMs"])
        let accumulatedMs = int64Value(args["accumulatedMs"])
        let pauseStartMs = int64Value(args["pauseStartMs"])
        let plannedSeconds = max(0, int64Value(args["plannedFocusSeconds"]))
        let todoTitle = (args["todoTitle"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let currentCycle = max(1, Int(int64Value(args["currentCycle"])))
        let totalCycles = max(1, Int(int64Value(args["totalCycles"])))
        let isRemote = args["isRemote"] as? Bool ?? false
        let sourceDeviceName = (args["sourceDeviceName"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let tagNames = (args["tagNames"] as? [Any] ?? [])
            .map { String(describing: $0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .prefix(3)
            .map { $0 }
        let note = (args["note"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        let now = Date()
        let nowMs = Int64(now.timeIntervalSince1970 * 1000)

        let startDate: Date
        let endDate: Date?
        let pausedDisplayText: String
        let timerWidthBucket: Int

        if isPaused {
            cancelFocusBoundaryTimer()
            let referenceMs = pausedAtMs > 0 ? pausedAtMs : (pauseStartMs > 0 ? pauseStartMs : nowMs)
            if isCountdown {
                let remainingMs = max(0, targetEndMs - referenceMs + accumulatedMs)
                pausedDisplayText = Self.formatDuration(seconds: Int(remainingMs / 1000))
                startDate = now
                endDate = nil
            } else {
                let elapsedMs = max(0, referenceMs - sessionStartMs - accumulatedMs)
                pausedDisplayText = Self.formatDuration(seconds: Int(elapsedMs / 1000))
                startDate = now.addingTimeInterval(-Double(elapsedMs) / 1000.0)
                endDate = nil
            }
            if pausedDisplayText.count <= 5 {
                timerWidthBucket = 0
            } else if pausedDisplayText.count <= 7 {
                timerWidthBucket = 1
            } else {
                timerWidthBucket = 2
            }
        } else if isCountdown {
            cancelFocusBoundaryTimer()
            guard targetEndMs > nowMs else {
                endFocusActivitiesOnMain()
                return
            }
            let targetEnd = Date(timeIntervalSince1970: Double(targetEndMs) / 1000.0)
            let derivedStart: Date
            if plannedSeconds > 0 {
                derivedStart = targetEnd.addingTimeInterval(-Double(plannedSeconds))
            } else if sessionStartMs > 0 {
                derivedStart = Date(timeIntervalSince1970: Double(sessionStartMs) / 1000.0)
            } else {
                derivedStart = now
            }
            startDate = min(derivedStart, targetEnd)
            endDate = targetEnd
            pausedDisplayText = ""
            let remainingSeconds = max(0, (targetEndMs - nowMs) / 1000)
            timerWidthBucket = remainingSeconds >= 36000 ? 2 : (remainingSeconds >= 3600 ? 1 : 0)
        } else {
            let elapsedMs = max(0, nowMs - sessionStartMs - accumulatedMs)
            let elapsedSeconds = Double(elapsedMs) / 1000.0
            let effectiveStartMs = sessionStartMs > 0
                ? (sessionStartMs + accumulatedMs)
                : (nowMs - elapsedMs)
            let candidateStart = Date(timeIntervalSince1970: Double(effectiveStartMs) / 1000.0)
            startDate = min(candidateStart, now)
            endDate = nil
            pausedDisplayText = ""
            // Use a 1s lead so the boundary refresh fires slightly before 1:00:00 / 10:00:00
            // and expands the archived hidden template before the extra digit appears.
            if elapsedSeconds >= 35999 {
                timerWidthBucket = 2
                cancelFocusBoundaryTimer()
            } else if elapsedSeconds >= 3599 {
                timerWidthBucket = 1
                scheduleFocusBoundaryTimer(after: max(1.0, 36000.0 - elapsedSeconds - 0.5))
            } else {
                timerWidthBucket = 0
                scheduleFocusBoundaryTimer(after: max(1.0, 3600.0 - elapsedSeconds - 0.5))
            }
        }

        let state = CountDownTodoFocusAttributes.ContentState(
            phase: phase,
            mode: effectiveMode,
            title: todoTitle,
            isPaused: isPaused,
            startDate: startDate,
            endDate: endDate,
            pausedDisplayText: pausedDisplayText,
            currentCycle: currentCycle,
            totalCycles: totalCycles,
            isRemote: isRemote,
            sourceDeviceName: sourceDeviceName,
            tagNames: tagNames,
            note: note,
            timerWidthBucket: timerWidthBucket
        )

        let existing = Activity<CountDownTodoFocusAttributes>.activities
        let content = ActivityContent(state: state, staleDate: endDate)

        if let current = existing.first {
            // Skip redundant updates when content state has not changed.
            if let lastBox = lastFocusStateBox as? CountDownTodoFocusAttributes.ContentState,
               lastBox == state {
                return
            }
            lastFocusStateBox = state
            // Clean up any stray duplicates.
            let duplicates = Array(existing.dropFirst())
            Task {
                for dup in duplicates {
                    await dup.end(nil, dismissalPolicy: .immediate)
                }
                await current.update(content)
            }
        } else {
            guard ActivityAuthorizationInfo().areActivitiesEnabled else {
                NSLog("[MacLiveActivity] Live Activities disabled in system settings; skipping focus request")
                return
            }
            let sessionId = (args["sessionUuid"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "focus"
            let attributes = CountDownTodoFocusAttributes(sessionId: sessionId)
            do {
                _ = try Activity<CountDownTodoFocusAttributes>.request(
                    attributes: attributes,
                    content: content,
                    pushType: nil
                )
                lastFocusStateBox = state
            } catch {
                NSLog("[MacLiveActivity] Failed to start focus Live Activity: %@", String(describing: error))
            }
        }
        #endif
    }

    private func endFocusActivitiesOnMain() {
        cancelFocusBoundaryTimer()
        #if canImport(ActivityKit)
        guard #available(macOS 27.3, *) else { return }
        lastFocusStateBox = nil
        let activities = Activity<CountDownTodoFocusAttributes>.activities
        guard !activities.isEmpty else { return }
        Task {
            for activity in activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        #endif
    }

    private func scheduleFocusBoundaryTimer(after delay: TimeInterval) {
        cancelFocusBoundaryTimer()
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            self.focusBoundaryTimer = nil
            guard self.isEnabled, let args = self.latestPomodoroArgs else { return }
            self.reconcilePomodoroOnMain(args: args)
        }
        focusBoundaryTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func cancelFocusBoundaryTimer() {
        focusBoundaryTimer?.invalidate()
        focusBoundaryTimer = nil
    }

    private func reconcileOngoingOnMain(args: [String: Any]) {
        #if canImport(ActivityKit)
        guard #available(macOS 27.3, *) else { return }
        let activityId = (args["id"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let title = (args["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let startMs = int64Value(args["startMs"])
        let endMs = int64Value(args["endMs"])
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)

        guard !title.isEmpty, endMs > nowMs else {
            endOngoingActivitiesOnMain()
            return
        }

        let resolvedId = activityId.isEmpty ? "ongoing-\(startMs)-\(endMs)" : activityId
        let kind = (args["kind"] as? String ?? "todo").trimmingCharacters(in: .whitespacesAndNewlines)
        let subtitle = (args["subtitle"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let relatedTodoId = (args["relatedTodoId"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let next = args["nextActivity"] as? [String: Any]
        let nextTitle = (next?["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        let endDate = Date(timeIntervalSince1970: Double(endMs) / 1000.0)
        let rawStart = startMs > 0
            ? Date(timeIntervalSince1970: Double(startMs) / 1000.0)
            : Date()
        let startDate = min(rawStart, endDate)
        let remaining = Self.formatRemainingMinutes(until: endMs, nowMs: nowMs)

        let state = CountDownTodoOngoingAttributes.ContentState(
            kind: kind.isEmpty ? "todo" : kind,
            title: title,
            subtitle: subtitle,
            startDate: startDate,
            endDate: endDate,
            nextTitle: nextTitle,
            relatedTodoId: relatedTodoId,
            remainingCompactText: remaining.compact,
            remainingDisplayText: remaining.display
        )

        scheduleOngoingMinuteTimer()

        let existing = Activity<CountDownTodoOngoingAttributes>.activities
        let content = ActivityContent(state: state, staleDate: endDate)

        if let current = existing.first, current.attributes.activityId == resolvedId {
            if lastOngoingActivityId == resolvedId,
               let lastBox = lastOngoingStateBox as? CountDownTodoOngoingAttributes.ContentState,
               lastBox == state {
                return
            }
            lastOngoingActivityId = resolvedId
            lastOngoingStateBox = state
            let duplicates = Array(existing.dropFirst())
            Task {
                for dup in duplicates {
                    await dup.end(nil, dismissalPolicy: .immediate)
                }
                await current.update(content)
            }
        } else {
            guard ActivityAuthorizationInfo().areActivitiesEnabled else {
                NSLog("[MacLiveActivity] Live Activities disabled in system settings; skipping ongoing request")
                return
            }
            let attributes = CountDownTodoOngoingAttributes(activityId: resolvedId)
            lastOngoingActivityId = resolvedId
            lastOngoingStateBox = state
            Task {
                for old in existing {
                    await old.end(nil, dismissalPolicy: .immediate)
                }
                do {
                    _ = try Activity<CountDownTodoOngoingAttributes>.request(
                        attributes: attributes,
                        content: content,
                        pushType: nil
                    )
                } catch {
                    NSLog("[MacLiveActivity] Failed to start ongoing Live Activity: %@", String(describing: error))
                }
            }
        }
        #endif
    }

    private func endOngoingActivitiesOnMain() {
        ongoingMinuteTimer?.invalidate()
        ongoingMinuteTimer = nil
        #if canImport(ActivityKit)
        guard #available(macOS 27.3, *) else { return }
        lastOngoingActivityId = nil
        lastOngoingStateBox = nil
        let activities = Activity<CountDownTodoOngoingAttributes>.activities
        guard !activities.isEmpty else { return }
        Task {
            for activity in activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        #endif
    }

    private func scheduleOngoingMinuteTimer() {
        guard ongoingMinuteTimer == nil else { return }
        let timer = Timer(timeInterval: 60.0, repeats: true) { [weak self] _ in
            guard let self = self, self.isEnabled, let args = self.latestOngoingArgs else {
                self?.ongoingMinuteTimer?.invalidate()
                self?.ongoingMinuteTimer = nil
                return
            }
            self.reconcileOngoingOnMain(args: args)
        }
        ongoingMinuteTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    // MARK: - Alert (Reminder & Clipboard URL) Live Activities

    private func reminderIdentifier(_ reminder: [String: Any]) -> String {
        let trigger = String(describing: reminder["triggerAtMs"] ?? "")
        let notifId = String(describing: reminder["notifId"] ?? "")
        let title = reminder["title"] as? String ?? ""
        return "\(notifId)-\(trigger)-\(title)"
    }

    private func showReminderAlertOnMain(_ reminder: [String: Any]) {
        #if canImport(ActivityKit)
        guard #available(macOS 27.3, *) else { return }
        clipboardDismissTimer?.invalidate()
        clipboardDismissTimer = nil
        isClipboardAlertVisible = false

        let rawTitle = (reminder["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let title = rawTitle.isEmpty ? "日程提醒" : rawTitle
        let bodyParts = [
            reminder["text"] as? String ?? "",
            reminder["timeStr"] as? String ?? "",
            reminder["room"] as? String ?? "",
            reminder["teacher"] as? String ?? "",
            reminder["courseName"] as? String ?? "",
        ]
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
        let body = bodyParts.joined(separator: " · ")

        presentAlertActivityOnMain(
            alertId: "reminder-\(reminderIdentifier(reminder))",
            state: CountDownTodoAlertAttributes.ContentState(
                kind: "reminder",
                title: title,
                body: body,
                urlString: "",
                badgeLabel: "到点提醒"
            )
        )
        #endif
    }

    private func handleReminderActionOnMain(snoozeMinutes: Int?) {
        guard let reminder = currentReminder else {
            endAlertActivitiesOnMain()
            return
        }
        let isDemo = reminder["isDemo"] as? Bool ?? false
        if !isDemo {
            if let minutes = snoozeMinutes {
                flutterChannel?.invokeMethod("snoozeIslandReminder", arguments: [
                    "reminder": reminder,
                    "minutes": minutes,
                ])
            } else {
                flutterChannel?.invokeMethod("acknowledgeIslandReminder", arguments: reminder)
            }
        }

        if reminderQueue.isEmpty {
            currentReminder = nil
            endAlertActivitiesOnMain()
        } else {
            let next = reminderQueue.removeFirst()
            currentReminder = next
            showReminderAlertOnMain(next)
        }
    }

    private func startClipboardMonitoring() {
        guard clipboardMonitorTimer == nil else { return }
        lastClipboardChangeCount = NSPasteboard.general.changeCount
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.checkClipboardForURL()
        }
        clipboardMonitorTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func stopClipboardMonitoring() {
        clipboardMonitorTimer?.invalidate()
        clipboardMonitorTimer = nil
        clipboardDismissTimer?.invalidate()
        clipboardDismissTimer = nil
        isClipboardAlertVisible = false
    }

    private func checkClipboardForURL() {
        guard isEnabled else { return }
        let changeCount = NSPasteboard.general.changeCount
        guard changeCount != lastClipboardChangeCount else { return }
        lastClipboardChangeCount = changeCount

        guard let raw = NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              !host.isEmpty else {
            return
        }
        let urlString = url.absoluteString
        guard urlString != lastClipboardURLString else { return }
        // Do not interrupt an active reminder alert.
        guard currentReminder == nil else { return }
        lastClipboardURLString = urlString
        showClipboardAlertOnMain(urlString: urlString)
    }

    private func showClipboardAlertOnMain(urlString: String) {
        #if canImport(ActivityKit)
        guard #available(macOS 27.3, *) else { return }
        guard let url = URL(string: urlString) else { return }
        isClipboardAlertVisible = true

        let host = url.host ?? urlString
        let path = url.path == "/" ? "" : url.path
        let displayBody = (host + path)

        presentAlertActivityOnMain(
            alertId: "clipboard-\(Int64(Date().timeIntervalSince1970 * 1000))",
            state: CountDownTodoAlertAttributes.ContentState(
                kind: "clipboard",
                title: host,
                body: displayBody,
                urlString: urlString,
                badgeLabel: "剪贴板网址"
            )
        )

        clipboardDismissTimer?.invalidate()
        clipboardDismissTimer = Timer.scheduledTimer(withTimeInterval: 20.0, repeats: false) { [weak self] _ in
            self?.dismissClipboardAlertOnMain()
        }
        #endif
    }

    private func openClipboardURLOnMain(urlString: String) {
        defer { dismissClipboardAlertOnMain() }
        guard let url = URL(string: urlString) else { return }
        let preferredBundleId = UserDefaults.standard.string(
            forKey: "macos_island_clipboard_selected_browser"
        ) ?? ""
        if !preferredBundleId.isEmpty,
           let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: preferredBundleId) {
            let config = NSWorkspace.OpenConfiguration()
            NSWorkspace.shared.open([url], withApplicationAt: appURL, configuration: config, completionHandler: nil)
            return
        }
        NSWorkspace.shared.open(url)
    }

    private func dismissClipboardAlertOnMain() {
        clipboardDismissTimer?.invalidate()
        clipboardDismissTimer = nil
        isClipboardAlertVisible = false
        if currentReminder == nil {
            endAlertActivitiesOnMain()
        }
    }

    #if canImport(ActivityKit)
    @available(macOS 27.3, *)
    private func presentAlertActivityOnMain(
        alertId: String,
        state: CountDownTodoAlertAttributes.ContentState
    ) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            NSLog("[MacLiveActivity] Live Activities disabled in system settings; skipping alert request")
            return
        }
        let existing = Activity<CountDownTodoAlertAttributes>.activities
        let attributes = CountDownTodoAlertAttributes(alertId: alertId)
        let content = ActivityContent(state: state, staleDate: nil)
        Task {
            for old in existing {
                await old.end(nil, dismissalPolicy: .immediate)
            }
            do {
                _ = try Activity<CountDownTodoAlertAttributes>.request(
                    attributes: attributes,
                    content: content,
                    pushType: nil
                )
            } catch {
                NSLog("[MacLiveActivity] Failed to start alert Live Activity: %@", String(describing: error))
            }
        }
    }
    #endif

    private func endAlertActivitiesOnMain() {
        #if canImport(ActivityKit)
        guard #available(macOS 27.3, *) else { return }
        let activities = Activity<CountDownTodoAlertAttributes>.activities
        guard !activities.isEmpty else { return }
        Task {
            for activity in activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        #endif
    }

    // MARK: - Helpers

    private func int64Value(_ value: Any?) -> Int64 {
        if let v = value as? Int64 { return v }
        if let v = value as? Int { return Int64(v) }
        if let v = value as? Double { return Int64(v) }
        if let v = value as? NSNumber { return v.int64Value }
        if let s = value as? String, let v = Int64(s) { return v }
        return 0
    }

    private static func formatDuration(seconds: Int) -> String {
        let clamped = max(0, seconds)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let secs = clamped % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    private static func formatRemainingMinutes(until endMs: Int64, nowMs: Int64) -> (compact: String, display: String) {
        let remainingSeconds = max(0, (endMs - nowMs) / 1000)
        let totalMinutes = Int((remainingSeconds + 59) / 60)
        if totalMinutes <= 1 {
            return ("<1m", "即将结束")
        }
        if totalMinutes < 60 {
            return ("\(totalMinutes)m", "剩 \(totalMinutes) 分钟")
        }
        let hours = totalMinutes / 60
        let mins = totalMinutes % 60
        if mins == 0 {
            return ("\(hours)h", "剩 \(hours) 小时")
        }
        return ("\(hours)h\(mins)m", "剩 \(hours)h \(mins)m")
    }
}
