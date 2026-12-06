import 'package:flutter/foundation.dart';

/// Controls which visual elements are rendered on the home todo list and cards.
@immutable
class TodoDisplayOptions {
  final bool showProgressBar;
  final bool showTeamAttribution;
  final bool showDueDate;
  final bool showStatusBadge;
  final bool showRemark;
  final bool showRecurrenceProgress;
  final bool showAiHighlight;
  final bool showDragHandle;
  final bool showTeamFilterTabs;
  final bool showOverdueBanner;
  final bool useMutedColors;

  const TodoDisplayOptions({
    this.showProgressBar = true,
    this.showTeamAttribution = true,
    this.showDueDate = true,
    this.showStatusBadge = true,
    this.showRemark = true,
    this.showRecurrenceProgress = true,
    this.showAiHighlight = true,
    this.showDragHandle = true,
    this.showTeamFilterTabs = true,
    this.showOverdueBanner = true,
    this.useMutedColors = false,
  });

  static const TodoDisplayOptions standard = TodoDisplayOptions();

  static const TodoDisplayOptions minimal = TodoDisplayOptions(
    showProgressBar: false,
    showTeamAttribution: false,
    showDueDate: false,
    showStatusBadge: false,
    showRemark: false,
    showRecurrenceProgress: false,
    showAiHighlight: false,
    showDragHandle: false,
    showTeamFilterTabs: false,
    showOverdueBanner: false,
    useMutedColors: true,
  );

  bool get isStandard => this == standard;

  bool get isMinimal => this == minimal;

  bool get isSimplified => !isStandard;

  /// Number of individual options that differ from [standard].
  int get simplifiedItemCount {
    var count = 0;
    if (!showProgressBar) count++;
    if (!showTeamAttribution) count++;
    if (!showDueDate) count++;
    if (!showStatusBadge) count++;
    if (!showRemark) count++;
    if (!showRecurrenceProgress) count++;
    if (!showAiHighlight) count++;
    if (!showDragHandle) count++;
    if (!showTeamFilterTabs) count++;
    if (!showOverdueBanner) count++;
    if (useMutedColors) count++;
    return count;
  }

  TodoDisplayOptions copyWith({
    bool? showProgressBar,
    bool? showTeamAttribution,
    bool? showDueDate,
    bool? showStatusBadge,
    bool? showRemark,
    bool? showRecurrenceProgress,
    bool? showAiHighlight,
    bool? showDragHandle,
    bool? showTeamFilterTabs,
    bool? showOverdueBanner,
    bool? useMutedColors,
  }) {
    return TodoDisplayOptions(
      showProgressBar: showProgressBar ?? this.showProgressBar,
      showTeamAttribution: showTeamAttribution ?? this.showTeamAttribution,
      showDueDate: showDueDate ?? this.showDueDate,
      showStatusBadge: showStatusBadge ?? this.showStatusBadge,
      showRemark: showRemark ?? this.showRemark,
      showRecurrenceProgress:
          showRecurrenceProgress ?? this.showRecurrenceProgress,
      showAiHighlight: showAiHighlight ?? this.showAiHighlight,
      showDragHandle: showDragHandle ?? this.showDragHandle,
      showTeamFilterTabs: showTeamFilterTabs ?? this.showTeamFilterTabs,
      showOverdueBanner: showOverdueBanner ?? this.showOverdueBanner,
      useMutedColors: useMutedColors ?? this.useMutedColors,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'showProgressBar': showProgressBar,
      'showTeamAttribution': showTeamAttribution,
      'showDueDate': showDueDate,
      'showStatusBadge': showStatusBadge,
      'showRemark': showRemark,
      'showRecurrenceProgress': showRecurrenceProgress,
      'showAiHighlight': showAiHighlight,
      'showDragHandle': showDragHandle,
      'showTeamFilterTabs': showTeamFilterTabs,
      'showOverdueBanner': showOverdueBanner,
      'useMutedColors': useMutedColors,
    };
  }

  factory TodoDisplayOptions.fromJson(Map<String, dynamic> json) {
    bool readBool(String key, bool fallback) {
      final value = json[key];
      return value is bool ? value : fallback;
    }

    return TodoDisplayOptions(
      showProgressBar: readBool('showProgressBar', true),
      showTeamAttribution: readBool('showTeamAttribution', true),
      showDueDate: readBool('showDueDate', true),
      showStatusBadge: readBool('showStatusBadge', true),
      showRemark: readBool('showRemark', true),
      showRecurrenceProgress: readBool('showRecurrenceProgress', true),
      showAiHighlight: readBool('showAiHighlight', true),
      showDragHandle: readBool('showDragHandle', true),
      showTeamFilterTabs: readBool('showTeamFilterTabs', true),
      showOverdueBanner: readBool('showOverdueBanner', true),
      useMutedColors: readBool('useMutedColors', false),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TodoDisplayOptions &&
        other.showProgressBar == showProgressBar &&
        other.showTeamAttribution == showTeamAttribution &&
        other.showDueDate == showDueDate &&
        other.showStatusBadge == showStatusBadge &&
        other.showRemark == showRemark &&
        other.showRecurrenceProgress == showRecurrenceProgress &&
        other.showAiHighlight == showAiHighlight &&
        other.showDragHandle == showDragHandle &&
        other.showTeamFilterTabs == showTeamFilterTabs &&
        other.showOverdueBanner == showOverdueBanner &&
        other.useMutedColors == useMutedColors;
  }

  @override
  int get hashCode => Object.hash(
    showProgressBar,
    showTeamAttribution,
    showDueDate,
    showStatusBadge,
    showRemark,
    showRecurrenceProgress,
    showAiHighlight,
    showDragHandle,
    showTeamFilterTabs,
    showOverdueBanner,
    useMutedColors,
  );
}
