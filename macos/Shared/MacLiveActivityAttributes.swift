#if canImport(ActivityKit)
import ActivityKit
import Foundation

@available(macOS 27.3, *)
public struct CountDownTodoFocusAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public let phase: String
        public let mode: String
        public let title: String
        public let isPaused: Bool
        public let startDate: Date
        public let endDate: Date?
        public let pausedDisplayText: String
        public let currentCycle: Int
        public let totalCycles: Int
        public let isRemote: Bool
        public let sourceDeviceName: String
        public let tagNames: [String]
        public let note: String
        public let timerWidthBucket: Int

        public init(
            phase: String,
            mode: String,
            title: String,
            isPaused: Bool,
            startDate: Date,
            endDate: Date?,
            pausedDisplayText: String,
            currentCycle: Int,
            totalCycles: Int,
            isRemote: Bool,
            sourceDeviceName: String,
            tagNames: [String] = [],
            note: String = "",
            timerWidthBucket: Int = 0
        ) {
            self.phase = phase
            self.mode = mode
            self.title = title
            self.isPaused = isPaused
            self.startDate = startDate
            self.endDate = endDate
            self.pausedDisplayText = pausedDisplayText
            self.currentCycle = currentCycle
            self.totalCycles = totalCycles
            self.isRemote = isRemote
            self.sourceDeviceName = sourceDeviceName
            self.tagNames = tagNames
            self.note = note
            self.timerWidthBucket = timerWidthBucket
        }
    }

    public let sessionId: String

    public init(sessionId: String) {
        self.sessionId = sessionId
    }
}

@available(macOS 27.3, *)
public struct CountDownTodoOngoingAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public let kind: String
        public let title: String
        public let subtitle: String
        public let startDate: Date
        public let endDate: Date
        public let nextTitle: String
        public let relatedTodoId: String
        public let remainingCompactText: String
        public let remainingDisplayText: String

        public init(
            kind: String,
            title: String,
            subtitle: String,
            startDate: Date,
            endDate: Date,
            nextTitle: String,
            relatedTodoId: String = "",
            remainingCompactText: String = "",
            remainingDisplayText: String = ""
        ) {
            self.kind = kind
            self.title = title
            self.subtitle = subtitle
            self.startDate = startDate
            self.endDate = endDate
            self.nextTitle = nextTitle
            self.relatedTodoId = relatedTodoId
            self.remainingCompactText = remainingCompactText
            self.remainingDisplayText = remainingDisplayText
        }
    }

    public let activityId: String

    public init(activityId: String) {
        self.activityId = activityId
    }
}

@available(macOS 27.3, *)
public struct CountDownTodoAlertAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public let kind: String
        public let title: String
        public let body: String
        public let urlString: String
        public let badgeLabel: String

        public init(
            kind: String,
            title: String,
            body: String,
            urlString: String = "",
            badgeLabel: String = ""
        ) {
            self.kind = kind
            self.title = title
            self.body = body
            self.urlString = urlString
            self.badgeLabel = badgeLabel
        }
    }

    public let alertId: String

    public init(alertId: String) {
        self.alertId = alertId
    }
}
#endif
