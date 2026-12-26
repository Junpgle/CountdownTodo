#if canImport(ActivityKit)
import ActivityKit
import AppIntents
import Foundation

enum MacLiveActivityBridge {
    static let notificationName = Notification.Name("com.junpgle.countdowntodo.liveActivityAction")

    static func post(action: String, payload: [String: String] = [:]) {
        var userInfo: [String: String] = payload
        userInfo["action"] = action
        userInfo["eventId"] = UUID().uuidString

        NotificationCenter.default.post(
            name: notificationName,
            object: nil,
            userInfo: userInfo
        )
        DistributedNotificationCenter.default().postNotificationName(
            notificationName,
            object: nil,
            userInfo: userInfo,
            deliverImmediately: true
        )
    }
}

@available(macOS 27.3, *)
struct TogglePomodoroPauseLiveActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "暂停或继续专注"
    static var openAppWhenRun: Bool = false

    init() {}

    func perform() async throws -> some IntentResult {
        MacLiveActivityBridge.post(action: "togglePomodoroPause")
        return .result()
    }
}

@available(macOS 27.3, *)
struct StopPomodoroLiveActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "结束专注"
    static var openAppWhenRun: Bool = false

    init() {}

    func perform() async throws -> some IntentResult {
        MacLiveActivityBridge.post(action: "stopPomodoroFocus")
        return .result()
    }
}

@available(macOS 27.3, *)
struct StartOngoingFocusLiveActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "开始专注"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "活动 ID")
    var activityId: String

    @Parameter(title: "活动类型")
    var kind: String

    init() {
        self.activityId = ""
        self.kind = "todo"
    }

    init(activityId: String, kind: String) {
        self.activityId = activityId
        self.kind = kind
    }

    func perform() async throws -> some IntentResult {
        MacLiveActivityBridge.post(
            action: "startIslandActivityFocus",
            payload: ["id": activityId, "kind": kind]
        )
        return .result()
    }
}

@available(macOS 27.3, *)
struct CompleteOngoingTodoLiveActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "完成待办"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "待办 ID")
    var todoId: String

    init() {
        self.todoId = ""
    }

    init(todoId: String) {
        self.todoId = todoId
    }

    func perform() async throws -> some IntentResult {
        MacLiveActivityBridge.post(
            action: "completeIslandTodo",
            payload: ["id": todoId, "kind": "todo"]
        )
        return .result()
    }
}

@available(macOS 27.3, *)
struct AcknowledgeReminderLiveActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "确认提醒"
    static var openAppWhenRun: Bool = false

    init() {}

    func perform() async throws -> some IntentResult {
        MacLiveActivityBridge.post(action: "acknowledgeLiveReminder")
        return .result()
    }
}

@available(macOS 27.3, *)
struct SnoozeReminderLiveActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "稍后提醒"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "推迟分钟")
    var minutes: Int

    init() {
        self.minutes = 10
    }

    init(minutes: Int = 10) {
        self.minutes = minutes
    }

    func perform() async throws -> some IntentResult {
        MacLiveActivityBridge.post(
            action: "snoozeLiveReminder",
            payload: ["minutes": "\(minutes)"]
        )
        return .result()
    }
}

@available(macOS 27.3, *)
struct OpenClipboardUrlLiveActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "打开剪贴板链接"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "链接地址")
    var urlString: String

    init() {
        self.urlString = ""
    }

    init(urlString: String) {
        self.urlString = urlString
    }

    func perform() async throws -> some IntentResult {
        MacLiveActivityBridge.post(
            action: "openLiveClipboardUrl",
            payload: ["url": urlString]
        )
        return .result()
    }
}

@available(macOS 27.3, *)
struct DismissClipboardUrlLiveActivityIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "忽略剪贴板链接"
    static var openAppWhenRun: Bool = false

    init() {}

    func perform() async throws -> some IntentResult {
        MacLiveActivityBridge.post(action: "dismissLiveClipboardUrl")
        return .result()
    }
}
#endif
