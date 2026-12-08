import 'package:flutter/foundation.dart';

bool _readBool(Map<String, dynamic> json, String key, bool fallback) {
  final value = json[key];
  return value is bool ? value : fallback;
}

Map<String, dynamic> _readMap(Map<String, dynamic> json, String key) {
  final value = json[key];
  return value is Map ? Map<String, dynamic>.from(value) : const {};
}

@immutable
class CountdownDisplayOptions {
  final bool showTeamFilterTabs;
  final bool showTeamAttribution;
  final bool showTargetDate;
  final bool showUrgentPulse;
  final bool showDeleteButton;
  final bool useMutedColors;

  const CountdownDisplayOptions({
    this.showTeamFilterTabs = true,
    this.showTeamAttribution = true,
    this.showTargetDate = true,
    this.showUrgentPulse = true,
    this.showDeleteButton = true,
    this.useMutedColors = false,
  });

  static const CountdownDisplayOptions standard = CountdownDisplayOptions();

  static const CountdownDisplayOptions minimal = CountdownDisplayOptions(
    showTeamFilterTabs: false,
    showTeamAttribution: false,
    showTargetDate: false,
    showUrgentPulse: false,
    showDeleteButton: false,
    useMutedColors: true,
  );

  bool get isStandard => this == standard;
  bool get isMinimal => this == minimal;
  bool get isSimplified => !isStandard;

  int get simplifiedItemCount {
    var count = 0;
    if (!showTeamFilterTabs) count++;
    if (!showTeamAttribution) count++;
    if (!showTargetDate) count++;
    if (!showUrgentPulse) count++;
    if (!showDeleteButton) count++;
    if (useMutedColors) count++;
    return count;
  }

  CountdownDisplayOptions copyWith({
    bool? showTeamFilterTabs,
    bool? showTeamAttribution,
    bool? showTargetDate,
    bool? showUrgentPulse,
    bool? showDeleteButton,
    bool? useMutedColors,
  }) {
    return CountdownDisplayOptions(
      showTeamFilterTabs: showTeamFilterTabs ?? this.showTeamFilterTabs,
      showTeamAttribution: showTeamAttribution ?? this.showTeamAttribution,
      showTargetDate: showTargetDate ?? this.showTargetDate,
      showUrgentPulse: showUrgentPulse ?? this.showUrgentPulse,
      showDeleteButton: showDeleteButton ?? this.showDeleteButton,
      useMutedColors: useMutedColors ?? this.useMutedColors,
    );
  }

  Map<String, dynamic> toJson() => {
    'showTeamFilterTabs': showTeamFilterTabs,
    'showTeamAttribution': showTeamAttribution,
    'showTargetDate': showTargetDate,
    'showUrgentPulse': showUrgentPulse,
    'showDeleteButton': showDeleteButton,
    'useMutedColors': useMutedColors,
  };

  factory CountdownDisplayOptions.fromJson(Map<String, dynamic> json) {
    return CountdownDisplayOptions(
      showTeamFilterTabs: _readBool(json, 'showTeamFilterTabs', true),
      showTeamAttribution: _readBool(json, 'showTeamAttribution', true),
      showTargetDate: _readBool(json, 'showTargetDate', true),
      showUrgentPulse: _readBool(json, 'showUrgentPulse', true),
      showDeleteButton: _readBool(json, 'showDeleteButton', true),
      useMutedColors: _readBool(json, 'useMutedColors', false),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CountdownDisplayOptions &&
          other.showTeamFilterTabs == showTeamFilterTabs &&
          other.showTeamAttribution == showTeamAttribution &&
          other.showTargetDate == showTargetDate &&
          other.showUrgentPulse == showUrgentPulse &&
          other.showDeleteButton == showDeleteButton &&
          other.useMutedColors == useMutedColors;

  @override
  int get hashCode => Object.hash(
    showTeamFilterTabs,
    showTeamAttribution,
    showTargetDate,
    showUrgentPulse,
    showDeleteButton,
    useMutedColors,
  );
}

@immutable
class AgendaDisplayOptions {
  final bool showOverviewBar;
  final bool showAttentionBanner;
  final bool showEndedSummary;
  final bool showSourceBadge;
  final bool showDetail;
  final bool showStatusLine;
  final bool showAccentBar;
  final bool showFooterActions;
  final bool useMutedColors;

  const AgendaDisplayOptions({
    this.showOverviewBar = true,
    this.showAttentionBanner = true,
    this.showEndedSummary = true,
    this.showSourceBadge = true,
    this.showDetail = true,
    this.showStatusLine = true,
    this.showAccentBar = true,
    this.showFooterActions = true,
    this.useMutedColors = false,
  });

  static const AgendaDisplayOptions standard = AgendaDisplayOptions();

  static const AgendaDisplayOptions minimal = AgendaDisplayOptions(
    showOverviewBar: false,
    showAttentionBanner: false,
    showEndedSummary: false,
    showSourceBadge: false,
    showDetail: false,
    showStatusLine: false,
    showAccentBar: false,
    showFooterActions: false,
    useMutedColors: true,
  );

  bool get isStandard => this == standard;
  bool get isMinimal => this == minimal;
  bool get isSimplified => !isStandard;

  int get simplifiedItemCount {
    var count = 0;
    if (!showOverviewBar) count++;
    if (!showAttentionBanner) count++;
    if (!showEndedSummary) count++;
    if (!showSourceBadge) count++;
    if (!showDetail) count++;
    if (!showStatusLine) count++;
    if (!showAccentBar) count++;
    if (!showFooterActions) count++;
    if (useMutedColors) count++;
    return count;
  }

  AgendaDisplayOptions copyWith({
    bool? showOverviewBar,
    bool? showAttentionBanner,
    bool? showEndedSummary,
    bool? showSourceBadge,
    bool? showDetail,
    bool? showStatusLine,
    bool? showAccentBar,
    bool? showFooterActions,
    bool? useMutedColors,
  }) {
    return AgendaDisplayOptions(
      showOverviewBar: showOverviewBar ?? this.showOverviewBar,
      showAttentionBanner: showAttentionBanner ?? this.showAttentionBanner,
      showEndedSummary: showEndedSummary ?? this.showEndedSummary,
      showSourceBadge: showSourceBadge ?? this.showSourceBadge,
      showDetail: showDetail ?? this.showDetail,
      showStatusLine: showStatusLine ?? this.showStatusLine,
      showAccentBar: showAccentBar ?? this.showAccentBar,
      showFooterActions: showFooterActions ?? this.showFooterActions,
      useMutedColors: useMutedColors ?? this.useMutedColors,
    );
  }

  Map<String, dynamic> toJson() => {
    'showOverviewBar': showOverviewBar,
    'showAttentionBanner': showAttentionBanner,
    'showEndedSummary': showEndedSummary,
    'showSourceBadge': showSourceBadge,
    'showDetail': showDetail,
    'showStatusLine': showStatusLine,
    'showAccentBar': showAccentBar,
    'showFooterActions': showFooterActions,
    'useMutedColors': useMutedColors,
  };

  factory AgendaDisplayOptions.fromJson(Map<String, dynamic> json) {
    return AgendaDisplayOptions(
      showOverviewBar: _readBool(json, 'showOverviewBar', true),
      showAttentionBanner: _readBool(json, 'showAttentionBanner', true),
      showEndedSummary: _readBool(json, 'showEndedSummary', true),
      showSourceBadge: _readBool(json, 'showSourceBadge', true),
      showDetail: _readBool(json, 'showDetail', true),
      showStatusLine: _readBool(json, 'showStatusLine', true),
      showAccentBar: _readBool(json, 'showAccentBar', true),
      showFooterActions: _readBool(json, 'showFooterActions', true),
      useMutedColors: _readBool(json, 'useMutedColors', false),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AgendaDisplayOptions &&
          other.showOverviewBar == showOverviewBar &&
          other.showAttentionBanner == showAttentionBanner &&
          other.showEndedSummary == showEndedSummary &&
          other.showSourceBadge == showSourceBadge &&
          other.showDetail == showDetail &&
          other.showStatusLine == showStatusLine &&
          other.showAccentBar == showAccentBar &&
          other.showFooterActions == showFooterActions &&
          other.useMutedColors == useMutedColors;

  @override
  int get hashCode => Object.hash(
    showOverviewBar,
    showAttentionBanner,
    showEndedSummary,
    showSourceBadge,
    showDetail,
    showStatusLine,
    showAccentBar,
    showFooterActions,
    useMutedColors,
  );
}

@immutable
class TimelineDisplayOptions {
  final bool showHeaderSpan;
  final bool showCategoryBadge;
  final bool showTimestamp;
  final bool showBottomAction;
  final bool useMutedColors;

  const TimelineDisplayOptions({
    this.showHeaderSpan = true,
    this.showCategoryBadge = true,
    this.showTimestamp = true,
    this.showBottomAction = true,
    this.useMutedColors = false,
  });

  static const TimelineDisplayOptions standard = TimelineDisplayOptions();

  static const TimelineDisplayOptions minimal = TimelineDisplayOptions(
    showHeaderSpan: false,
    showCategoryBadge: false,
    showTimestamp: false,
    showBottomAction: false,
    useMutedColors: true,
  );

  bool get isStandard => this == standard;
  bool get isMinimal => this == minimal;
  bool get isSimplified => !isStandard;

  int get simplifiedItemCount {
    var count = 0;
    if (!showHeaderSpan) count++;
    if (!showCategoryBadge) count++;
    if (!showTimestamp) count++;
    if (!showBottomAction) count++;
    if (useMutedColors) count++;
    return count;
  }

  TimelineDisplayOptions copyWith({
    bool? showHeaderSpan,
    bool? showCategoryBadge,
    bool? showTimestamp,
    bool? showBottomAction,
    bool? useMutedColors,
  }) {
    return TimelineDisplayOptions(
      showHeaderSpan: showHeaderSpan ?? this.showHeaderSpan,
      showCategoryBadge: showCategoryBadge ?? this.showCategoryBadge,
      showTimestamp: showTimestamp ?? this.showTimestamp,
      showBottomAction: showBottomAction ?? this.showBottomAction,
      useMutedColors: useMutedColors ?? this.useMutedColors,
    );
  }

  Map<String, dynamic> toJson() => {
    'showHeaderSpan': showHeaderSpan,
    'showCategoryBadge': showCategoryBadge,
    'showTimestamp': showTimestamp,
    'showBottomAction': showBottomAction,
    'useMutedColors': useMutedColors,
  };

  factory TimelineDisplayOptions.fromJson(Map<String, dynamic> json) {
    return TimelineDisplayOptions(
      showHeaderSpan: _readBool(json, 'showHeaderSpan', true),
      showCategoryBadge: _readBool(json, 'showCategoryBadge', true),
      showTimestamp: _readBool(json, 'showTimestamp', true),
      showBottomAction: _readBool(json, 'showBottomAction', true),
      useMutedColors: _readBool(json, 'useMutedColors', false),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TimelineDisplayOptions &&
          other.showHeaderSpan == showHeaderSpan &&
          other.showCategoryBadge == showCategoryBadge &&
          other.showTimestamp == showTimestamp &&
          other.showBottomAction == showBottomAction &&
          other.useMutedColors == useMutedColors;

  @override
  int get hashCode => Object.hash(
    showHeaderSpan,
    showCategoryBadge,
    showTimestamp,
    showBottomAction,
    useMutedColors,
  );
}

@immutable
class PomodoroDisplayOptions {
  final bool showFocusRing;
  final bool showTrendBadge;
  final bool showMetricChips;
  final bool showHourlyChart;
  final bool showRecordsList;
  final bool useMutedColors;

  const PomodoroDisplayOptions({
    this.showFocusRing = true,
    this.showTrendBadge = true,
    this.showMetricChips = true,
    this.showHourlyChart = true,
    this.showRecordsList = true,
    this.useMutedColors = false,
  });

  static const PomodoroDisplayOptions standard = PomodoroDisplayOptions();

  static const PomodoroDisplayOptions minimal = PomodoroDisplayOptions(
    showFocusRing: false,
    showTrendBadge: false,
    showMetricChips: false,
    showHourlyChart: false,
    showRecordsList: false,
    useMutedColors: true,
  );

  bool get isStandard => this == standard;
  bool get isMinimal => this == minimal;
  bool get isSimplified => !isStandard;

  int get simplifiedItemCount {
    var count = 0;
    if (!showFocusRing) count++;
    if (!showTrendBadge) count++;
    if (!showMetricChips) count++;
    if (!showHourlyChart) count++;
    if (!showRecordsList) count++;
    if (useMutedColors) count++;
    return count;
  }

  PomodoroDisplayOptions copyWith({
    bool? showFocusRing,
    bool? showTrendBadge,
    bool? showMetricChips,
    bool? showHourlyChart,
    bool? showRecordsList,
    bool? useMutedColors,
  }) {
    return PomodoroDisplayOptions(
      showFocusRing: showFocusRing ?? this.showFocusRing,
      showTrendBadge: showTrendBadge ?? this.showTrendBadge,
      showMetricChips: showMetricChips ?? this.showMetricChips,
      showHourlyChart: showHourlyChart ?? this.showHourlyChart,
      showRecordsList: showRecordsList ?? this.showRecordsList,
      useMutedColors: useMutedColors ?? this.useMutedColors,
    );
  }

  Map<String, dynamic> toJson() => {
    'showFocusRing': showFocusRing,
    'showTrendBadge': showTrendBadge,
    'showMetricChips': showMetricChips,
    'showHourlyChart': showHourlyChart,
    'showRecordsList': showRecordsList,
    'useMutedColors': useMutedColors,
  };

  factory PomodoroDisplayOptions.fromJson(Map<String, dynamic> json) {
    return PomodoroDisplayOptions(
      showFocusRing: _readBool(json, 'showFocusRing', true),
      showTrendBadge: _readBool(json, 'showTrendBadge', true),
      showMetricChips: _readBool(json, 'showMetricChips', true),
      showHourlyChart: _readBool(json, 'showHourlyChart', true),
      showRecordsList: _readBool(json, 'showRecordsList', true),
      useMutedColors: _readBool(json, 'useMutedColors', false),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PomodoroDisplayOptions &&
          other.showFocusRing == showFocusRing &&
          other.showTrendBadge == showTrendBadge &&
          other.showMetricChips == showMetricChips &&
          other.showHourlyChart == showHourlyChart &&
          other.showRecordsList == showRecordsList &&
          other.useMutedColors == useMutedColors;

  @override
  int get hashCode => Object.hash(
    showFocusRing,
    showTrendBadge,
    showMetricChips,
    showHourlyChart,
    showRecordsList,
    useMutedColors,
  );
}

@immutable
class FinanceDisplayOptions {
  final bool showExpense;
  final bool showIncome;
  final bool showBalance;
  final bool showLatestTransaction;
  final bool useMutedColors;

  const FinanceDisplayOptions({
    this.showExpense = true,
    this.showIncome = true,
    this.showBalance = true,
    this.showLatestTransaction = true,
    this.useMutedColors = false,
  });

  static const FinanceDisplayOptions standard = FinanceDisplayOptions();

  static const FinanceDisplayOptions minimal = FinanceDisplayOptions(
    showExpense: true,
    showIncome: false,
    showBalance: true,
    showLatestTransaction: false,
    useMutedColors: true,
  );

  bool get isStandard => this == standard;
  bool get isMinimal => this == minimal;
  bool get isSimplified => !isStandard;

  int get simplifiedItemCount {
    var count = 0;
    if (!showExpense) count++;
    if (!showIncome) count++;
    if (!showBalance) count++;
    if (!showLatestTransaction) count++;
    if (useMutedColors) count++;
    return count;
  }

  FinanceDisplayOptions copyWith({
    bool? showExpense,
    bool? showIncome,
    bool? showBalance,
    bool? showLatestTransaction,
    bool? useMutedColors,
  }) {
    return FinanceDisplayOptions(
      showExpense: showExpense ?? this.showExpense,
      showIncome: showIncome ?? this.showIncome,
      showBalance: showBalance ?? this.showBalance,
      showLatestTransaction:
          showLatestTransaction ?? this.showLatestTransaction,
      useMutedColors: useMutedColors ?? this.useMutedColors,
    );
  }

  Map<String, dynamic> toJson() => {
    'showExpense': showExpense,
    'showIncome': showIncome,
    'showBalance': showBalance,
    'showLatestTransaction': showLatestTransaction,
    'useMutedColors': useMutedColors,
  };

  factory FinanceDisplayOptions.fromJson(Map<String, dynamic> json) {
    return FinanceDisplayOptions(
      showExpense: _readBool(json, 'showExpense', true),
      showIncome: _readBool(json, 'showIncome', true),
      showBalance: _readBool(json, 'showBalance', true),
      showLatestTransaction: _readBool(json, 'showLatestTransaction', true),
      useMutedColors: _readBool(json, 'useMutedColors', false),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FinanceDisplayOptions &&
          other.showExpense == showExpense &&
          other.showIncome == showIncome &&
          other.showBalance == showBalance &&
          other.showLatestTransaction == showLatestTransaction &&
          other.useMutedColors == useMutedColors;

  @override
  int get hashCode => Object.hash(
    showExpense,
    showIncome,
    showBalance,
    showLatestTransaction,
    useMutedColors,
  );
}

@immutable
class HabitDisplayOptions {
  final bool showSummaryBadge;
  final bool showIconBadge;
  final bool showSubtitle;
  final bool showProgressBar;
  final bool showStatusBadge;
  final bool showStampWatermark;
  final bool showQuickActions;
  final bool useMutedColors;

  const HabitDisplayOptions({
    this.showSummaryBadge = true,
    this.showIconBadge = true,
    this.showSubtitle = true,
    this.showProgressBar = true,
    this.showStatusBadge = true,
    this.showStampWatermark = true,
    this.showQuickActions = true,
    this.useMutedColors = false,
  });

  static const HabitDisplayOptions standard = HabitDisplayOptions();

  static const HabitDisplayOptions minimal = HabitDisplayOptions(
    showSummaryBadge: false,
    showIconBadge: false,
    showSubtitle: false,
    showProgressBar: false,
    showStatusBadge: false,
    showStampWatermark: false,
    showQuickActions: false,
    useMutedColors: true,
  );

  bool get isStandard => this == standard;
  bool get isMinimal => this == minimal;
  bool get isSimplified => !isStandard;

  int get simplifiedItemCount {
    var count = 0;
    if (!showSummaryBadge) count++;
    if (!showIconBadge) count++;
    if (!showSubtitle) count++;
    if (!showProgressBar) count++;
    if (!showStatusBadge) count++;
    if (!showStampWatermark) count++;
    if (!showQuickActions) count++;
    if (useMutedColors) count++;
    return count;
  }

  HabitDisplayOptions copyWith({
    bool? showSummaryBadge,
    bool? showIconBadge,
    bool? showSubtitle,
    bool? showProgressBar,
    bool? showStatusBadge,
    bool? showStampWatermark,
    bool? showQuickActions,
    bool? useMutedColors,
  }) {
    return HabitDisplayOptions(
      showSummaryBadge: showSummaryBadge ?? this.showSummaryBadge,
      showIconBadge: showIconBadge ?? this.showIconBadge,
      showSubtitle: showSubtitle ?? this.showSubtitle,
      showProgressBar: showProgressBar ?? this.showProgressBar,
      showStatusBadge: showStatusBadge ?? this.showStatusBadge,
      showStampWatermark: showStampWatermark ?? this.showStampWatermark,
      showQuickActions: showQuickActions ?? this.showQuickActions,
      useMutedColors: useMutedColors ?? this.useMutedColors,
    );
  }

  Map<String, dynamic> toJson() => {
    'showSummaryBadge': showSummaryBadge,
    'showIconBadge': showIconBadge,
    'showSubtitle': showSubtitle,
    'showProgressBar': showProgressBar,
    'showStatusBadge': showStatusBadge,
    'showStampWatermark': showStampWatermark,
    'showQuickActions': showQuickActions,
    'useMutedColors': useMutedColors,
  };

  factory HabitDisplayOptions.fromJson(Map<String, dynamic> json) {
    return HabitDisplayOptions(
      showSummaryBadge: _readBool(json, 'showSummaryBadge', true),
      showIconBadge: _readBool(json, 'showIconBadge', true),
      showSubtitle: _readBool(json, 'showSubtitle', true),
      showProgressBar: _readBool(json, 'showProgressBar', true),
      showStatusBadge: _readBool(json, 'showStatusBadge', true),
      showStampWatermark: _readBool(json, 'showStampWatermark', true),
      showQuickActions: _readBool(json, 'showQuickActions', true),
      useMutedColors: _readBool(json, 'useMutedColors', false),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HabitDisplayOptions &&
          other.showSummaryBadge == showSummaryBadge &&
          other.showIconBadge == showIconBadge &&
          other.showSubtitle == showSubtitle &&
          other.showProgressBar == showProgressBar &&
          other.showStatusBadge == showStatusBadge &&
          other.showStampWatermark == showStampWatermark &&
          other.showQuickActions == showQuickActions &&
          other.useMutedColors == useMutedColors;

  @override
  int get hashCode => Object.hash(
    showSummaryBadge,
    showIconBadge,
    showSubtitle,
    showProgressBar,
    showStatusBadge,
    showStampWatermark,
    showQuickActions,
    useMutedColors,
  );
}

@immutable
class ScreenTimeDisplayOptions {
  final bool showSyncTime;
  final bool showDeviceChart;
  final bool showAppChart;

  const ScreenTimeDisplayOptions({
    this.showSyncTime = true,
    this.showDeviceChart = true,
    this.showAppChart = true,
  });

  static const ScreenTimeDisplayOptions standard = ScreenTimeDisplayOptions();

  static const ScreenTimeDisplayOptions minimal = ScreenTimeDisplayOptions(
    showSyncTime: false,
    showDeviceChart: false,
    showAppChart: false,
  );

  bool get isStandard => this == standard;
  bool get isMinimal => this == minimal;
  bool get isSimplified => !isStandard;

  int get simplifiedItemCount {
    var count = 0;
    if (!showSyncTime) count++;
    if (!showDeviceChart) count++;
    if (!showAppChart) count++;
    return count;
  }

  ScreenTimeDisplayOptions copyWith({
    bool? showSyncTime,
    bool? showDeviceChart,
    bool? showAppChart,
  }) {
    return ScreenTimeDisplayOptions(
      showSyncTime: showSyncTime ?? this.showSyncTime,
      showDeviceChart: showDeviceChart ?? this.showDeviceChart,
      showAppChart: showAppChart ?? this.showAppChart,
    );
  }

  Map<String, dynamic> toJson() => {
    'showSyncTime': showSyncTime,
    'showDeviceChart': showDeviceChart,
    'showAppChart': showAppChart,
  };

  factory ScreenTimeDisplayOptions.fromJson(Map<String, dynamic> json) {
    return ScreenTimeDisplayOptions(
      showSyncTime: _readBool(json, 'showSyncTime', true),
      showDeviceChart: _readBool(json, 'showDeviceChart', true),
      showAppChart: _readBool(json, 'showAppChart', true),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScreenTimeDisplayOptions &&
          other.showSyncTime == showSyncTime &&
          other.showDeviceChart == showDeviceChart &&
          other.showAppChart == showAppChart;

  @override
  int get hashCode => Object.hash(showSyncTime, showDeviceChart, showAppChart);
}

@immutable
class MathDisplayOptions {
  final bool showStatusIcon;
  final bool showBestTime;
  final bool showAccuracy;
  final bool useMutedColors;

  const MathDisplayOptions({
    this.showStatusIcon = true,
    this.showBestTime = true,
    this.showAccuracy = true,
    this.useMutedColors = false,
  });

  static const MathDisplayOptions standard = MathDisplayOptions();

  static const MathDisplayOptions minimal = MathDisplayOptions(
    showStatusIcon: false,
    showBestTime: false,
    showAccuracy: false,
    useMutedColors: true,
  );

  bool get isStandard => this == standard;
  bool get isMinimal => this == minimal;
  bool get isSimplified => !isStandard;

  int get simplifiedItemCount {
    var count = 0;
    if (!showStatusIcon) count++;
    if (!showBestTime) count++;
    if (!showAccuracy) count++;
    if (useMutedColors) count++;
    return count;
  }

  MathDisplayOptions copyWith({
    bool? showStatusIcon,
    bool? showBestTime,
    bool? showAccuracy,
    bool? useMutedColors,
  }) {
    return MathDisplayOptions(
      showStatusIcon: showStatusIcon ?? this.showStatusIcon,
      showBestTime: showBestTime ?? this.showBestTime,
      showAccuracy: showAccuracy ?? this.showAccuracy,
      useMutedColors: useMutedColors ?? this.useMutedColors,
    );
  }

  Map<String, dynamic> toJson() => {
    'showStatusIcon': showStatusIcon,
    'showBestTime': showBestTime,
    'showAccuracy': showAccuracy,
    'useMutedColors': useMutedColors,
  };

  factory MathDisplayOptions.fromJson(Map<String, dynamic> json) {
    return MathDisplayOptions(
      showStatusIcon: _readBool(json, 'showStatusIcon', true),
      showBestTime: _readBool(json, 'showBestTime', true),
      showAccuracy: _readBool(json, 'showAccuracy', true),
      useMutedColors: _readBool(json, 'useMutedColors', false),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MathDisplayOptions &&
          other.showStatusIcon == showStatusIcon &&
          other.showBestTime == showBestTime &&
          other.showAccuracy == showAccuracy &&
          other.useMutedColors == useMutedColors;

  @override
  int get hashCode =>
      Object.hash(showStatusIcon, showBestTime, showAccuracy, useMutedColors);
}

@immutable
class DailyAiSuggestionDisplayOptions {
  final bool showRippleBorder;
  final bool showCountBadge;
  final bool showSummary;
  final bool showPriorityBadge;
  final bool showReason;
  final bool showFooterActions;
  final bool useMutedColors;

  const DailyAiSuggestionDisplayOptions({
    this.showRippleBorder = true,
    this.showCountBadge = true,
    this.showSummary = true,
    this.showPriorityBadge = true,
    this.showReason = true,
    this.showFooterActions = true,
    this.useMutedColors = false,
  });

  static const DailyAiSuggestionDisplayOptions standard =
      DailyAiSuggestionDisplayOptions();

  static const DailyAiSuggestionDisplayOptions minimal =
      DailyAiSuggestionDisplayOptions(
        showRippleBorder: false,
        showCountBadge: false,
        showSummary: false,
        showPriorityBadge: false,
        showReason: false,
        showFooterActions: false,
        useMutedColors: true,
      );

  bool get isStandard => this == standard;
  bool get isMinimal => this == minimal;
  bool get isSimplified => !isStandard;

  int get simplifiedItemCount {
    var count = 0;
    if (!showRippleBorder) count++;
    if (!showCountBadge) count++;
    if (!showSummary) count++;
    if (!showPriorityBadge) count++;
    if (!showReason) count++;
    if (!showFooterActions) count++;
    if (useMutedColors) count++;
    return count;
  }

  DailyAiSuggestionDisplayOptions copyWith({
    bool? showRippleBorder,
    bool? showCountBadge,
    bool? showSummary,
    bool? showPriorityBadge,
    bool? showReason,
    bool? showFooterActions,
    bool? useMutedColors,
  }) {
    return DailyAiSuggestionDisplayOptions(
      showRippleBorder: showRippleBorder ?? this.showRippleBorder,
      showCountBadge: showCountBadge ?? this.showCountBadge,
      showSummary: showSummary ?? this.showSummary,
      showPriorityBadge: showPriorityBadge ?? this.showPriorityBadge,
      showReason: showReason ?? this.showReason,
      showFooterActions: showFooterActions ?? this.showFooterActions,
      useMutedColors: useMutedColors ?? this.useMutedColors,
    );
  }

  Map<String, dynamic> toJson() => {
    'showRippleBorder': showRippleBorder,
    'showCountBadge': showCountBadge,
    'showSummary': showSummary,
    'showPriorityBadge': showPriorityBadge,
    'showReason': showReason,
    'showFooterActions': showFooterActions,
    'useMutedColors': useMutedColors,
  };

  factory DailyAiSuggestionDisplayOptions.fromJson(Map<String, dynamic> json) {
    return DailyAiSuggestionDisplayOptions(
      showRippleBorder: _readBool(json, 'showRippleBorder', true),
      showCountBadge: _readBool(json, 'showCountBadge', true),
      showSummary: _readBool(json, 'showSummary', true),
      showPriorityBadge: _readBool(json, 'showPriorityBadge', true),
      showReason: _readBool(json, 'showReason', true),
      showFooterActions: _readBool(json, 'showFooterActions', true),
      useMutedColors: _readBool(json, 'useMutedColors', false),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyAiSuggestionDisplayOptions &&
          other.showRippleBorder == showRippleBorder &&
          other.showCountBadge == showCountBadge &&
          other.showSummary == showSummary &&
          other.showPriorityBadge == showPriorityBadge &&
          other.showReason == showReason &&
          other.showFooterActions == showFooterActions &&
          other.useMutedColors == useMutedColors;

  @override
  int get hashCode => Object.hash(
    showRippleBorder,
    showCountBadge,
    showSummary,
    showPriorityBadge,
    showReason,
    showFooterActions,
    useMutedColors,
  );
}

@immutable
class HomeSectionDisplayOptions {
  final CountdownDisplayOptions countdowns;
  final AgendaDisplayOptions agenda;
  final TimelineDisplayOptions timeline;
  final PomodoroDisplayOptions pomodoro;
  final FinanceDisplayOptions finance;
  final HabitDisplayOptions habits;
  final ScreenTimeDisplayOptions screenTime;
  final MathDisplayOptions math;
  final DailyAiSuggestionDisplayOptions aiSuggestion;

  const HomeSectionDisplayOptions({
    this.countdowns = CountdownDisplayOptions.standard,
    this.agenda = AgendaDisplayOptions.standard,
    this.timeline = TimelineDisplayOptions.standard,
    this.pomodoro = PomodoroDisplayOptions.standard,
    this.finance = FinanceDisplayOptions.standard,
    this.habits = HabitDisplayOptions.standard,
    this.screenTime = ScreenTimeDisplayOptions.standard,
    this.math = MathDisplayOptions.standard,
    this.aiSuggestion = DailyAiSuggestionDisplayOptions.standard,
  });

  static const HomeSectionDisplayOptions standard = HomeSectionDisplayOptions();

  static const HomeSectionDisplayOptions minimal = HomeSectionDisplayOptions(
    countdowns: CountdownDisplayOptions.minimal,
    agenda: AgendaDisplayOptions.minimal,
    timeline: TimelineDisplayOptions.minimal,
    pomodoro: PomodoroDisplayOptions.minimal,
    finance: FinanceDisplayOptions.minimal,
    habits: HabitDisplayOptions.minimal,
    screenTime: ScreenTimeDisplayOptions.minimal,
    math: MathDisplayOptions.minimal,
    aiSuggestion: DailyAiSuggestionDisplayOptions.minimal,
  );

  bool get isStandard => this == standard;
  bool get isMinimal => this == minimal;
  bool get isSimplified => !isStandard;

  int get simplifiedItemCount =>
      countdowns.simplifiedItemCount +
      agenda.simplifiedItemCount +
      timeline.simplifiedItemCount +
      pomodoro.simplifiedItemCount +
      finance.simplifiedItemCount +
      habits.simplifiedItemCount +
      screenTime.simplifiedItemCount +
      math.simplifiedItemCount +
      aiSuggestion.simplifiedItemCount;

  HomeSectionDisplayOptions copyWith({
    CountdownDisplayOptions? countdowns,
    AgendaDisplayOptions? agenda,
    TimelineDisplayOptions? timeline,
    PomodoroDisplayOptions? pomodoro,
    FinanceDisplayOptions? finance,
    HabitDisplayOptions? habits,
    ScreenTimeDisplayOptions? screenTime,
    MathDisplayOptions? math,
    DailyAiSuggestionDisplayOptions? aiSuggestion,
  }) {
    return HomeSectionDisplayOptions(
      countdowns: countdowns ?? this.countdowns,
      agenda: agenda ?? this.agenda,
      timeline: timeline ?? this.timeline,
      pomodoro: pomodoro ?? this.pomodoro,
      finance: finance ?? this.finance,
      habits: habits ?? this.habits,
      screenTime: screenTime ?? this.screenTime,
      math: math ?? this.math,
      aiSuggestion: aiSuggestion ?? this.aiSuggestion,
    );
  }

  Map<String, dynamic> toJson() => {
    'countdowns': countdowns.toJson(),
    'agenda': agenda.toJson(),
    'timeline': timeline.toJson(),
    'pomodoro': pomodoro.toJson(),
    'finance': finance.toJson(),
    'habits': habits.toJson(),
    'screenTime': screenTime.toJson(),
    'math': math.toJson(),
    'aiSuggestion': aiSuggestion.toJson(),
  };

  factory HomeSectionDisplayOptions.fromJson(Map<String, dynamic> json) {
    return HomeSectionDisplayOptions(
      countdowns: CountdownDisplayOptions.fromJson(
        _readMap(json, 'countdowns'),
      ),
      agenda: AgendaDisplayOptions.fromJson(_readMap(json, 'agenda')),
      timeline: TimelineDisplayOptions.fromJson(_readMap(json, 'timeline')),
      pomodoro: PomodoroDisplayOptions.fromJson(_readMap(json, 'pomodoro')),
      finance: FinanceDisplayOptions.fromJson(_readMap(json, 'finance')),
      habits: HabitDisplayOptions.fromJson(_readMap(json, 'habits')),
      screenTime: ScreenTimeDisplayOptions.fromJson(
        _readMap(json, 'screenTime'),
      ),
      math: MathDisplayOptions.fromJson(_readMap(json, 'math')),
      aiSuggestion: DailyAiSuggestionDisplayOptions.fromJson(
        _readMap(json, 'aiSuggestion'),
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HomeSectionDisplayOptions &&
          other.countdowns == countdowns &&
          other.agenda == agenda &&
          other.timeline == timeline &&
          other.pomodoro == pomodoro &&
          other.finance == finance &&
          other.habits == habits &&
          other.screenTime == screenTime &&
          other.math == math &&
          other.aiSuggestion == aiSuggestion;

  @override
  int get hashCode => Object.hash(
    countdowns,
    agenda,
    timeline,
    pomodoro,
    finance,
    habits,
    screenTime,
    math,
    aiSuggestion,
  );
}
