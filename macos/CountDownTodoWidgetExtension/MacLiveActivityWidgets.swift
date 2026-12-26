#if canImport(ActivityKit)
import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Shared Tight Timer & Action Button Helpers

/// Renders a live SwiftUI timer with exact intrinsic width by sizing against a
/// hidden digit template, preventing WidgetKit from expanding the timer view to
/// fill trailing black space in the menu bar pill or expanded card.
@available(macOS 27.3, *)
private struct TightTimerView: View {
    enum Mode {
        case paused(String)
        case countdown(start: Date, end: Date)
        case countUp(start: Date)
    }

    let mode: Mode
    let fontSize: CGFloat
    let weight: Font.Weight
    let widthBucket: Int

    private var font: Font {
        .system(size: fontSize, weight: weight, design: .rounded)
    }

    private var widthTemplate: String {
        if widthBucket >= 2 {
            return "88:88:88"
        }
        if widthBucket == 1 {
            return "8:88:88"
        }
        switch mode {
        case .paused(let text):
            return text.isEmpty ? "00:00" : text
        case .countdown(_, let end):
            let remaining = max(0, end.timeIntervalSinceNow)
            return remaining >= 36000 ? "88:88:88" : (remaining >= 3600 ? "8:88:88" : "88:88")
        case .countUp(let start):
            let elapsed = max(0, Date().timeIntervalSince(start))
            return elapsed >= 36000 ? "88:88:88" : (elapsed >= 3600 ? "8:88:88" : "88:88")
        }
    }

    var body: some View {
        Text(widthTemplate)
            .font(font)
            .monospacedDigit()
            .lineLimit(1)
            .hidden()
            .overlay(alignment: .trailing) {
                Group {
                    switch mode {
                    case .paused(let text):
                        Text(text.isEmpty ? "00:00" : text)
                    case .countdown(let start, let end):
                        if end > start {
                            Text(timerInterval: start...end, countsDown: true)
                        } else {
                            Text(timerInterval: Date()...max(Date(), end), countsDown: true)
                        }
                    case .countUp(let start):
                        Text(start, style: .timer)
                    }
                }
                .font(font)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .multilineTextAlignment(.trailing)
            }
            .fixedSize()
    }
}

@available(macOS 27.3, *)
private struct LiveActivityCircleButton<I: AppIntent>: View {
    let intent: I
    let systemName: String
    let tint: Color
    let backgroundOpacity: Double
    let size: CGFloat

    init(
        intent: I,
        systemName: String,
        tint: Color,
        backgroundOpacity: Double = 0.20,
        size: CGFloat = 28
    ) {
        self.intent = intent
        self.systemName = systemName
        self.tint = tint
        self.backgroundOpacity = backgroundOpacity
        self.size = size
    }

    var body: some View {
        Button(intent: intent) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundColor(tint)
                .frame(width: size, height: size)
                .background(tint.opacity(backgroundOpacity), in: Circle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Focus / Pomodoro Live Activity

@available(macOS 27.3, *)
struct CountDownTodoFocusLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CountDownTodoFocusAttributes.self) { context in
            FocusLiveActivityBannerView(state: context.state)
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .widgetURL(URL(string: "countdowntodo://pomodoro"))
        } dynamicIsland: { context in
            let state = context.state
            let style = FocusPhaseStyle(state: state)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 5) {
                        Image(systemName: style.symbolName)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(style.tintColor)
                        Text(style.statusLabel)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(style.tintColor)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    FocusTimerText(state: state, fontSize: 15, weight: .semibold)
                        .foregroundColor(style.tintColor)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                FocusTitleRow(state: state, style: style)
                                HStack(spacing: 6) {
                                    if state.isRemote && !state.sourceDeviceName.isEmpty {
                                        Text(state.sourceDeviceName)
                                            .font(.system(size: 10, weight: .medium))
                                            .foregroundColor(.secondary)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1.5)
                                            .background(Color.secondary.opacity(0.16), in: Capsule())
                                    }
                                    if state.showsCycle {
                                        Text("第 \(max(state.currentCycle, 1))/\(state.totalCycles) 轮")
                                            .font(.system(size: 11, weight: .medium))
                                            .monospacedDigit()
                                            .foregroundColor(.secondary)
                                            .fixedSize(horizontal: true, vertical: false)
                                    }
                                    if !state.tagNames.isEmpty {
                                        Text(state.tagNames.prefix(2).map { "#\($0)" }.joined(separator: " "))
                                            .font(.system(size: 11))
                                            .foregroundColor(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                            }
                            Spacer(minLength: 8)
                            FocusActionButtons(state: state, style: style)
                        }
                        if !state.note.isEmpty {
                            FocusNoteRow(note: state.note)
                        }
                        if !state.isPaused, state.mode == "countdown", let endDate = state.endDate, endDate > state.startDate {
                            ProgressView(timerInterval: state.startDate...endDate, countsDown: true)
                                .progressViewStyle(.linear)
                                .tint(style.tintColor)
                                .labelsHidden()
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
                }
            } compactLeading: {
                Image(systemName: style.symbolName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(style.tintColor)
                    .frame(width: 16, height: 16)
                    .fixedSize()
            } compactTrailing: {
                FocusTimerText(state: state, fontSize: 12, weight: .semibold)
                    .foregroundColor(style.tintColor)
                    .fixedSize()
            } minimal: {
                Image(systemName: style.symbolName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(style.tintColor)
                    .frame(width: 16, height: 16)
                    .fixedSize()
            }
            .widgetURL(URL(string: "countdowntodo://pomodoro"))
            .keylineTint(style.tintColor)
        }
    }
}

@available(macOS 27.3, *)
private extension CountDownTodoFocusAttributes.ContentState {
    var showsCycle: Bool {
        mode != "countUp" && totalCycles > 1
    }
}

@available(macOS 27.3, *)
private struct FocusTitleRow: View {
    let state: CountDownTodoFocusAttributes.ContentState
    let style: FocusPhaseStyle

    var body: some View {
        if state.title.isEmpty {
            Text(style.fallbackTitle)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
        } else {
            HStack(spacing: 4) {
                Image(systemName: "checklist")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(style.tintColor)
                Text(state.title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
            }
        }
    }
}

@available(macOS 27.3, *)
private struct FocusNoteRow: View {
    let note: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "note.text")
                .font(.system(size: 10))
                .foregroundColor(.secondary)
            Text(note)
                .font(.system(size: 10.5))
                .foregroundColor(.secondary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
    }
}

@available(macOS 27.3, *)
private struct FocusPhaseStyle {
    let symbolName: String
    let tintColor: Color
    let statusLabel: String
    let fallbackTitle: String

    init(state: CountDownTodoFocusAttributes.ContentState) {
        let isBreak = state.phase == "breaking"
        let tint: Color = isBreak ? .green : .orange
        if state.isPaused {
            self.symbolName = "pause.circle.fill"
            self.tintColor = tint
            self.statusLabel = "已暂停"
            self.fallbackTitle = isBreak ? "休息已暂停" : "专注已暂停"
        } else if isBreak {
            self.symbolName = "cup.and.saucer.fill"
            self.tintColor = tint
            self.statusLabel = "休息中"
            self.fallbackTitle = "番茄休息"
        } else if state.mode == "countUp" {
            self.symbolName = "timer"
            self.tintColor = tint
            self.statusLabel = "正计时"
            self.fallbackTitle = "自由专注"
        } else {
            self.symbolName = "timer"
            self.tintColor = tint
            self.statusLabel = "专注中"
            self.fallbackTitle = "番茄专注"
        }
    }
}

@available(macOS 27.3, *)
private struct FocusTimerText: View {
    let state: CountDownTodoFocusAttributes.ContentState
    let fontSize: CGFloat
    let weight: Font.Weight

    var body: some View {
        let mode: TightTimerView.Mode = {
            if state.isPaused {
                return .paused(state.pausedDisplayText)
            } else if state.mode == "countdown", let endDate = state.endDate {
                return .countdown(start: state.startDate, end: endDate)
            } else {
                return .countUp(start: state.startDate)
            }
        }()
        TightTimerView(
            mode: mode,
            fontSize: fontSize,
            weight: weight,
            widthBucket: state.timerWidthBucket
        )
    }
}

@available(macOS 27.3, *)
private struct FocusActionButtons: View {
    let state: CountDownTodoFocusAttributes.ContentState
    let style: FocusPhaseStyle

    var body: some View {
        HStack(spacing: 8) {
            LiveActivityCircleButton(
                intent: TogglePomodoroPauseLiveActivityIntent(),
                systemName: state.isPaused ? "play.fill" : "pause.fill",
                tint: style.tintColor,
                backgroundOpacity: 0.22,
                size: 28
            )
            LiveActivityCircleButton(
                intent: StopPomodoroLiveActivityIntent(),
                systemName: "stop.fill",
                tint: .red,
                backgroundOpacity: 0.18,
                size: 28
            )
        }
    }
}

@available(macOS 27.3, *)
private struct FocusLiveActivityBannerView: View {
    let state: CountDownTodoFocusAttributes.ContentState

    var body: some View {
        let style = FocusPhaseStyle(state: state)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: style.symbolName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(style.tintColor)
                    .frame(width: 30, height: 30)
                    .background(style.tintColor.opacity(0.18), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    FocusTitleRow(state: state, style: style)

                    HStack(spacing: 4) {
                        Text(style.statusLabel)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(style.tintColor)
                            .fixedSize(horizontal: true, vertical: false)
                        if state.showsCycle {
                            Text("· \(max(state.currentCycle, 1))/\(state.totalCycles)")
                                .font(.system(size: 11))
                                .monospacedDigit()
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        if !state.tagNames.isEmpty {
                            Text("· \(state.tagNames.prefix(2).map { "#\($0)" }.joined(separator: " "))")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                        if state.isRemote && !state.sourceDeviceName.isEmpty {
                            Text("· \(state.sourceDeviceName)")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)

                FocusTimerText(state: state, fontSize: 17, weight: .bold)
                    .foregroundColor(style.tintColor)

                FocusActionButtons(state: state, style: style)
                    .fixedSize(horizontal: true, vertical: false)
            }

            if !state.note.isEmpty {
                FocusNoteRow(note: state.note)
            }

            if !state.isPaused, state.mode == "countdown", let endDate = state.endDate, endDate > state.startDate {
                ProgressView(timerInterval: state.startDate...endDate, countsDown: true)
                    .progressViewStyle(.linear)
                    .tint(style.tintColor)
                    .labelsHidden()
            }
        }
    }
}

// MARK: - Ongoing Activity (Course / Todo / Plan / Schedule) Live Activity

@available(macOS 27.3, *)
struct CountDownTodoOngoingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CountDownTodoOngoingAttributes.self) { context in
            OngoingLiveActivityBannerView(
                activityId: context.attributes.activityId,
                state: context.state
            )
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .widgetURL(ongoingDeepLink(for: context.state.kind))
        } dynamicIsland: { context in
            let activityId = context.attributes.activityId
            let state = context.state
            let style = OngoingKindStyle(kind: state.kind)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 5) {
                        Image(systemName: style.symbolName)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(style.tintColor)
                        Text(style.label)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(style.tintColor)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    OngoingTimerText(state: state, fontSize: 14, weight: .semibold)
                        .foregroundColor(style.tintColor)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(state.title)
                                    .font(.system(size: 13, weight: .medium))
                                    .lineLimit(1)
                                if !state.subtitle.isEmpty {
                                    Text(state.subtitle)
                                        .font(.system(size: 11))
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            Spacer(minLength: 8)
                            OngoingActionButtons(
                                activityId: activityId,
                                state: state,
                                style: style
                            )
                        }
                        if state.endDate > state.startDate {
                            ProgressView(timerInterval: state.startDate...state.endDate, countsDown: false)
                                .progressViewStyle(.linear)
                                .tint(style.tintColor)
                                .labelsHidden()
                        }
                        if !state.nextTitle.isEmpty {
                            Text("下一项：\(state.nextTitle)")
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
                }
            } compactLeading: {
                Image(systemName: style.symbolName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(style.tintColor)
                    .frame(width: 16, height: 16)
                    .fixedSize()
            } compactTrailing: {
                Text(state.remainingCompactText.isEmpty ? "进行中" : state.remainingCompactText)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(style.tintColor)
                    .lineLimit(1)
                    .fixedSize()
            } minimal: {
                Image(systemName: style.symbolName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(style.tintColor)
                    .frame(width: 16, height: 16)
                    .fixedSize()
            }
            .widgetURL(ongoingDeepLink(for: state.kind))
            .keylineTint(style.tintColor)
        }
    }
}

@available(macOS 27.3, *)
private func ongoingDeepLink(for kind: String) -> URL? {
    if kind == "course" {
        return URL(string: "countdowntodo://course")
    }
    return URL(string: "countdowntodo://todo")
}

@available(macOS 27.3, *)
private struct OngoingKindStyle {
    let symbolName: String
    let tintColor: Color
    let label: String

    init(kind: String) {
        switch kind {
        case "course":
            self.symbolName = "book.closed.fill"
            self.tintColor = .blue
            self.label = "课程"
        case "plan":
            self.symbolName = "calendar.badge.clock"
            self.tintColor = .purple
            self.label = "计划"
        case "schedule":
            self.symbolName = "clock.badge.checkmark"
            self.tintColor = .indigo
            self.label = "日程"
        default:
            self.symbolName = "checklist"
            self.tintColor = .teal
            self.label = "进行中"
        }
    }
}

@available(macOS 27.3, *)
private struct OngoingTimerText: View {
    let state: CountDownTodoOngoingAttributes.ContentState
    let fontSize: CGFloat
    let weight: Font.Weight

    var body: some View {
        Text(state.remainingDisplayText.isEmpty ? "进行中" : state.remainingDisplayText)
            .font(.system(size: fontSize, weight: weight, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
}

@available(macOS 27.3, *)
private struct OngoingActionButtons: View {
    let activityId: String
    let state: CountDownTodoOngoingAttributes.ContentState
    let style: OngoingKindStyle

    private var completableTodoId: String? {
        if !state.relatedTodoId.isEmpty {
            return state.relatedTodoId
        }
        if state.kind == "todo" && !activityId.isEmpty {
            return activityId
        }
        return nil
    }

    var body: some View {
        HStack(spacing: 8) {
            LiveActivityCircleButton(
                intent: StartOngoingFocusLiveActivityIntent(
                    activityId: activityId,
                    kind: state.kind
                ),
                systemName: "play.fill",
                tint: style.tintColor,
                backgroundOpacity: 0.22,
                size: 28
            )
            if let todoId = completableTodoId {
                LiveActivityCircleButton(
                    intent: CompleteOngoingTodoLiveActivityIntent(todoId: todoId),
                    systemName: "checkmark",
                    tint: .green,
                    backgroundOpacity: 0.20,
                    size: 28
                )
            }
        }
    }
}

@available(macOS 27.3, *)
private struct OngoingLiveActivityBannerView: View {
    let activityId: String
    let state: CountDownTodoOngoingAttributes.ContentState

    var body: some View {
        let style = OngoingKindStyle(kind: state.kind)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: style.symbolName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(style.tintColor)
                    .frame(width: 32, height: 32)
                    .background(style.tintColor.opacity(0.18), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(state.title)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Text(style.label)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(style.tintColor)
                            .fixedSize(horizontal: true, vertical: false)
                        if !state.subtitle.isEmpty {
                            Text("· \(state.subtitle)")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)

                OngoingTimerText(state: state, fontSize: 13, weight: .semibold)
                    .foregroundColor(style.tintColor)

                OngoingActionButtons(
                    activityId: activityId,
                    state: state,
                    style: style
                )
                .fixedSize(horizontal: true, vertical: false)
            }

            if state.endDate > state.startDate {
                ProgressView(timerInterval: state.startDate...state.endDate, countsDown: false)
                    .progressViewStyle(.linear)
                    .tint(style.tintColor)
                    .labelsHidden()
            }

            if !state.nextTitle.isEmpty {
                Text("下一项：\(state.nextTitle)")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - Alert (Reminder & Clipboard URL) Live Activity

@available(macOS 27.3, *)
struct CountDownTodoAlertLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CountDownTodoAlertAttributes.self) { context in
            AlertLiveActivityBannerView(state: context.state)
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .widgetURL(alertDeepLink(for: context.state))
        } dynamicIsland: { context in
            let state = context.state
            let style = AlertKindStyle(state: state)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 5) {
                        Image(systemName: style.symbolName)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(style.tintColor)
                        Text(style.label)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(style.tintColor)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    AlertActionButtons(state: state)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(state.title)
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(1)
                        if !state.body.isEmpty {
                            Text(state.body)
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .lineLimit(2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
                }
            } compactLeading: {
                Image(systemName: style.symbolName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(style.tintColor)
                    .frame(width: 16, height: 16)
                    .fixedSize()
            } compactTrailing: {
                Text(style.compactText)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundColor(style.tintColor)
                    .lineLimit(1)
                    .fixedSize()
            } minimal: {
                Image(systemName: style.symbolName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(style.tintColor)
                    .frame(width: 16, height: 16)
                    .fixedSize()
            }
            .widgetURL(alertDeepLink(for: state))
            .keylineTint(style.tintColor)
        }
    }
}

@available(macOS 27.3, *)
private func alertDeepLink(for state: CountDownTodoAlertAttributes.ContentState) -> URL? {
    if state.kind == "clipboard", let url = URL(string: state.urlString) {
        return url
    }
    return URL(string: "countdowntodo://todo")
}

@available(macOS 27.3, *)
private struct AlertKindStyle {
    let symbolName: String
    let tintColor: Color
    let label: String
    let compactText: String

    init(state: CountDownTodoAlertAttributes.ContentState) {
        if state.kind == "clipboard" {
            self.symbolName = "link"
            self.tintColor = .blue
            self.label = state.badgeLabel.isEmpty ? "剪贴板网址" : state.badgeLabel
            self.compactText = "链接"
        } else {
            self.symbolName = "bell.badge.fill"
            self.tintColor = .orange
            self.label = state.badgeLabel.isEmpty ? "到点提醒" : state.badgeLabel
            self.compactText = "提醒"
        }
    }
}

@available(macOS 27.3, *)
private struct AlertActionButtons: View {
    let state: CountDownTodoAlertAttributes.ContentState

    var body: some View {
        HStack(spacing: 8) {
            if state.kind == "clipboard" {
                LiveActivityCircleButton(
                    intent: OpenClipboardUrlLiveActivityIntent(urlString: state.urlString),
                    systemName: "arrow.up.right",
                    tint: .blue,
                    backgroundOpacity: 0.22,
                    size: 28
                )
                LiveActivityCircleButton(
                    intent: DismissClipboardUrlLiveActivityIntent(),
                    systemName: "xmark",
                    tint: .secondary,
                    backgroundOpacity: 0.22,
                    size: 28
                )
            } else {
                LiveActivityCircleButton(
                    intent: SnoozeReminderLiveActivityIntent(minutes: 10),
                    systemName: "clock.arrow.circlepath",
                    tint: .orange,
                    backgroundOpacity: 0.20,
                    size: 28
                )
                LiveActivityCircleButton(
                    intent: AcknowledgeReminderLiveActivityIntent(),
                    systemName: "checkmark",
                    tint: .green,
                    backgroundOpacity: 0.20,
                    size: 28
                )
            }
        }
    }
}

@available(macOS 27.3, *)
private struct AlertLiveActivityBannerView: View {
    let state: CountDownTodoAlertAttributes.ContentState

    var body: some View {
        let style = AlertKindStyle(state: state)
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: style.symbolName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(style.tintColor)
                .frame(width: 32, height: 32)
                .background(style.tintColor.opacity(0.18), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(state.title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Text(style.label)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(style.tintColor)
                        .fixedSize(horizontal: true, vertical: false)
                    if !state.body.isEmpty {
                        Text("· \(state.body)")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            AlertActionButtons(state: state)
                .fixedSize(horizontal: true, vertical: false)
        }
    }
}
#endif
