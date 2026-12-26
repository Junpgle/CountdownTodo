import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../services/database_helper.dart';
import '../../../services/storage/user_session_storage.dart';
import '../models/finance_models.dart';
import 'finance_repository.dart';
import '../../../utils/calendar_date_math.dart';

int _readNonNegativeInt(Object? value) {
  final parsed = value is num
      ? value.toInt()
      : int.tryParse(value?.toString() ?? '') ?? 0;
  return parsed < 0 ? 0 : parsed;
}

int? _readNullableNonNegativeInt(Object? value) {
  if (value == null) return null;
  return _readNonNegativeInt(value);
}

/// One model's configured CNY prices.  Prices use micro-yuan so a low-cost
/// request is retained accurately even when its eventual ledger total is
/// still below one fen.
class AiUsagePriceTier {
  final int minPromptTokens;
  final int? maxPromptTokens;
  final int minCompletionTokens;
  final int? maxCompletionTokens;
  final int cachedInputMicrosPerMillion;
  final int inputMicrosPerMillion;
  final int outputMicrosPerMillion;

  const AiUsagePriceTier({
    this.minPromptTokens = 0,
    this.maxPromptTokens,
    this.minCompletionTokens = 0,
    this.maxCompletionTokens,
    this.cachedInputMicrosPerMillion = 0,
    this.inputMicrosPerMillion = 0,
    this.outputMicrosPerMillion = 0,
  });

  bool matches({required int promptTokens, required int completionTokens}) {
    return promptTokens >= minPromptTokens &&
        (maxPromptTokens == null || promptTokens < maxPromptTokens!) &&
        completionTokens >= minCompletionTokens &&
        (maxCompletionTokens == null ||
            completionTokens < maxCompletionTokens!);
  }

  Map<String, dynamic> toJson() => {
    'min_prompt_tokens': minPromptTokens,
    'max_prompt_tokens': maxPromptTokens,
    'min_completion_tokens': minCompletionTokens,
    'max_completion_tokens': maxCompletionTokens,
    'cached_input_micros_per_million': cachedInputMicrosPerMillion,
    'input_micros_per_million': inputMicrosPerMillion,
    'output_micros_per_million': outputMicrosPerMillion,
  };

  factory AiUsagePriceTier.fromJson(Map<String, dynamic> json) =>
      AiUsagePriceTier(
        minPromptTokens: _readNonNegativeInt(json['min_prompt_tokens']),
        maxPromptTokens: _readNullableNonNegativeInt(json['max_prompt_tokens']),
        minCompletionTokens: _readNonNegativeInt(json['min_completion_tokens']),
        maxCompletionTokens: _readNullableNonNegativeInt(
          json['max_completion_tokens'],
        ),
        cachedInputMicrosPerMillion: _readNonNegativeInt(
          json['cached_input_micros_per_million'],
        ),
        inputMicrosPerMillion: _readNonNegativeInt(
          json['input_micros_per_million'],
        ),
        outputMicrosPerMillion: _readNonNegativeInt(
          json['output_micros_per_million'],
        ),
      );
}

class AiUsagePricing {
  final String provider;
  final String model;
  final int cachedInputMicrosPerMillion;
  final int inputMicrosPerMillion;
  final int outputMicrosPerMillion;
  final int imageMicrosPerImage;
  final int audioMicrosPerHour;
  final int peakCachedInputMicrosPerMillion;
  final int peakInputMicrosPerMillion;
  final int peakOutputMicrosPerMillion;
  final bool imageTokensIncluded;
  final bool isFree;
  final List<AiUsagePriceTier> tiers;

  const AiUsagePricing({
    required this.provider,
    required this.model,
    this.cachedInputMicrosPerMillion = 0,
    this.inputMicrosPerMillion = 0,
    this.outputMicrosPerMillion = 0,
    this.imageMicrosPerImage = 0,
    this.audioMicrosPerHour = 0,
    this.peakCachedInputMicrosPerMillion = 0,
    this.peakInputMicrosPerMillion = 0,
    this.peakOutputMicrosPerMillion = 0,
    this.imageTokensIncluded = false,
    this.isFree = false,
    this.tiers = const [],
  });

  String get id => '$provider::$model';

  Map<String, dynamic> toJson() => {
    'provider': provider,
    'model': model,
    'cached_input_micros_per_million': cachedInputMicrosPerMillion,
    'input_micros_per_million': inputMicrosPerMillion,
    'output_micros_per_million': outputMicrosPerMillion,
    'image_micros_per_image': imageMicrosPerImage,
    'audio_micros_per_hour': audioMicrosPerHour,
    'peak_cached_input_micros_per_million': peakCachedInputMicrosPerMillion,
    'peak_input_micros_per_million': peakInputMicrosPerMillion,
    'peak_output_micros_per_million': peakOutputMicrosPerMillion,
    'image_tokens_included': imageTokensIncluded,
    'is_free': isFree,
    'tiers': tiers.map((item) => item.toJson()).toList(),
  };

  factory AiUsagePricing.fromJson(Map<String, dynamic> json) {
    final rawTiers = json['tiers'];
    final tiers = rawTiers is List
        ? rawTiers
              .whereType<Map>()
              .map(
                (item) =>
                    AiUsagePriceTier.fromJson(Map<String, dynamic>.from(item)),
              )
              .toList()
        : const <AiUsagePriceTier>[];
    return AiUsagePricing(
      provider: json['provider']?.toString() ?? '',
      model: json['model']?.toString() ?? '',
      cachedInputMicrosPerMillion: _readNonNegativeInt(
        json['cached_input_micros_per_million'],
      ),
      inputMicrosPerMillion: _readNonNegativeInt(
        json['input_micros_per_million'],
      ),
      outputMicrosPerMillion: _readNonNegativeInt(
        json['output_micros_per_million'],
      ),
      imageMicrosPerImage: _readNonNegativeInt(json['image_micros_per_image']),
      audioMicrosPerHour: _readNonNegativeInt(json['audio_micros_per_hour']),
      peakCachedInputMicrosPerMillion: _readNonNegativeInt(
        json['peak_cached_input_micros_per_million'],
      ),
      peakInputMicrosPerMillion: _readNonNegativeInt(
        json['peak_input_micros_per_million'],
      ),
      peakOutputMicrosPerMillion: _readNonNegativeInt(
        json['peak_output_micros_per_million'],
      ),
      imageTokensIncluded: json['image_tokens_included'] == true,
      isFree: json['is_free'] == true,
      tiers: tiers,
    );
  }
}

class _AiUsageRates {
  final int cachedInputMicrosPerMillion;
  final int inputMicrosPerMillion;
  final int outputMicrosPerMillion;
  final int imageMicrosPerImage;
  final int audioMicrosPerHour;

  const _AiUsageRates({
    required this.cachedInputMicrosPerMillion,
    required this.inputMicrosPerMillion,
    required this.outputMicrosPerMillion,
    required this.imageMicrosPerImage,
    required this.audioMicrosPerHour,
  });
}

class AiUsageRecord {
  final String uuid;
  final String provider;
  final String model;
  final String operation;
  final int promptTokens;
  final int completionTokens;
  final int totalTokens;
  final int cachedPromptTokens;
  final int imageTokens;
  final int audioTokens;
  final int videoTokens;
  final int reasoningTokens;
  final int audioSeconds;
  final int imageCount;
  final int? costMicros;
  final bool isPriced;
  final DateTime createdAt;

  const AiUsageRecord({
    required this.uuid,
    required this.provider,
    required this.model,
    required this.operation,
    required this.promptTokens,
    required this.completionTokens,
    required this.totalTokens,
    required this.cachedPromptTokens,
    required this.imageTokens,
    required this.audioTokens,
    required this.videoTokens,
    required this.reasoningTokens,
    required this.audioSeconds,
    required this.imageCount,
    required this.costMicros,
    required this.isPriced,
    required this.createdAt,
  });

  int get uncachedPromptTokens =>
      (promptTokens - cachedPromptTokens).clamp(0, promptTokens).toInt();

  factory AiUsageRecord.fromMap(Map<String, dynamic> map) {
    final promptTokens = _readNonNegativeInt(map['prompt_tokens']);
    final cachedPromptTokens = _readNonNegativeInt(map['cached_prompt_tokens']);
    return AiUsageRecord(
      uuid: map['uuid']?.toString() ?? '',
      provider: map['provider']?.toString() ?? '',
      model: map['model']?.toString() ?? '',
      operation: map['operation']?.toString() ?? '',
      promptTokens: promptTokens,
      completionTokens: _readNonNegativeInt(map['completion_tokens']),
      totalTokens: _readNonNegativeInt(map['total_tokens']),
      cachedPromptTokens: cachedPromptTokens > promptTokens
          ? promptTokens
          : cachedPromptTokens,
      imageTokens: _readNonNegativeInt(map['image_tokens']),
      audioTokens: _readNonNegativeInt(map['audio_tokens']),
      videoTokens: _readNonNegativeInt(map['video_tokens']),
      reasoningTokens: _readNonNegativeInt(map['reasoning_tokens']),
      audioSeconds: _readNonNegativeInt(map['audio_seconds']),
      imageCount: _readNonNegativeInt(map['image_count']),
      costMicros: (map['cost_micros'] as num?)?.toInt(),
      isPriced: (map['is_priced'] as num?)?.toInt() == 1,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        _readNonNegativeInt(map['created_at']),
      ),
    );
  }
}

/// Shared mutable counters for aggregated AI usage breakdowns.
abstract class AiUsageMetrics {
  int calls;
  int totalTokens;
  int cachedPromptTokens;
  int imageTokens;
  int audioTokens;
  int videoTokens;
  int audioSeconds;
  int costMicros;
  int unpricedCalls;

  AiUsageMetrics({
    this.calls = 0,
    this.totalTokens = 0,
    this.cachedPromptTokens = 0,
    this.imageTokens = 0,
    this.audioTokens = 0,
    this.videoTokens = 0,
    this.audioSeconds = 0,
    this.costMicros = 0,
    this.unpricedCalls = 0,
  });

  /// Accumulates one [AiUsageRecord] into these counters.
  void addRecord(AiUsageRecord record) {
    calls++;
    totalTokens += record.totalTokens;
    cachedPromptTokens += record.cachedPromptTokens;
    imageTokens += record.imageTokens;
    audioTokens += record.audioTokens;
    videoTokens += record.videoTokens;
    audioSeconds += record.audioSeconds;
    costMicros += record.costMicros ?? 0;
    if (!record.isPriced) unpricedCalls++;
  }
}

class AiUsageBreakdown extends AiUsageMetrics {
  final String provider;
  final String model;

  AiUsageBreakdown({
    required this.provider,
    required this.model,
    super.calls,
    super.totalTokens,
    super.cachedPromptTokens,
    super.imageTokens,
    super.audioTokens,
    super.videoTokens,
    super.audioSeconds,
    super.costMicros,
    super.unpricedCalls,
  });
}

/// Aggregated AI usage grouped by normalized call category (e.g. vision, chat).
class AiUsageCategoryBreakdown extends AiUsageMetrics {
  final String category;
  final String label;

  AiUsageCategoryBreakdown({
    required this.category,
    required this.label,
    super.calls,
    super.totalTokens,
    super.cachedPromptTokens,
    super.imageTokens,
    super.audioTokens,
    super.videoTokens,
    super.audioSeconds,
    super.costMicros,
    super.unpricedCalls,
  });
}

/// Aggregated AI usage grouped by local calendar date.
class AiUsageDateBreakdown extends AiUsageMetrics {
  final DateTime date;

  AiUsageDateBreakdown({
    required this.date,
    super.calls,
    super.totalTokens,
    super.cachedPromptTokens,
    super.imageTokens,
    super.audioTokens,
    super.videoTokens,
    super.audioSeconds,
    super.costMicros,
    super.unpricedCalls,
  });
}

class AiUsageSummary {
  final int calls;
  final int totalTokens;
  final int costMicros;
  final int unpricedCalls;
  final List<AiUsageBreakdown> breakdowns;
  final List<AiUsageCategoryBreakdown> categoryBreakdowns;
  final List<AiUsageDateBreakdown> dateBreakdowns;

  const AiUsageSummary({
    this.calls = 0,
    this.totalTokens = 0,
    this.costMicros = 0,
    this.unpricedCalls = 0,
    this.breakdowns = const [],
    this.categoryBreakdowns = const [],
    this.dateBreakdowns = const [],
  });
}

/// Tracks usage returned by providers and mirrors priced calls into the
/// personal ledger. The raw usage table stays on-device, while the resulting
/// finance transaction uses the existing personal finance sync path.
abstract final class AiUsageCostService {
  static const _settingsPrefix = 'ai_usage_cost_settings';
  static const _aiCategoryUuid = 'finance-system-category-ai-service';
  static const _otherPaymentMethodUuid = 'finance-system-payment-other';
  static const _deviceMonthlyLedgerKeyPrefix = 'finance-ai-device-month-v1';
  static const _ledgerUuidNamespace = '6ba7b810-9dad-11d1-80b4-00c04fd430c8';
  static const _microsPerYuan = 1000000;
  static const _microsPerFen = 10000;
  static const _tokensPerMillion = 1000000;

  // Prices are stored as micro-yuan per million tokens. The Zhipu entries
  // below were checked against their official domestic pricing pages on
  // 2026-08-31; DeepSeek V4.1 Flash prices use the official rates effective
  // 2026-09-10. NIM is deliberately not included: NVIDIA's hosted models do
  // not have one universal public per-token price.
  // MiMo V2.6 rates are sourced from the official model pages:
  // https://mimo.mi.com/models/zh-CN/mimo-v2.6-flash and
  // https://mimo.mi.com/models/zh-CN/mimo-v2.6-pro.
  // Other sources: https://bigmodel.cn/pricing and
  // https://api-docs.deepseek.com/zh-cn/quick_start/pricing/
  //
  // Domestic MiMo pay-as-you-go prices are included, while Token Plan is
  // deliberately excluded: its quota is not the same billing system as the
  // ordinary MiMo API balance.
  static const List<AiUsagePricing> _builtInPricing = [
    AiUsagePricing(
      provider: 'mimo',
      model: 'mimo-v2.5',
      cachedInputMicrosPerMillion: 20000,
      inputMicrosPerMillion: 1000000,
      outputMicrosPerMillion: 2000000,
      imageTokensIncluded: true,
    ),
    AiUsagePricing(
      provider: 'mimo',
      model: 'mimo-v2.6-flash',
      cachedInputMicrosPerMillion: 20000,
      inputMicrosPerMillion: 1000000,
      outputMicrosPerMillion: 2000000,
      imageTokensIncluded: true,
    ),
    AiUsagePricing(
      provider: 'mimo',
      model: 'mimo-v2.6-pro',
      cachedInputMicrosPerMillion: 25000,
      inputMicrosPerMillion: 3000000,
      outputMicrosPerMillion: 6000000,
      imageTokensIncluded: true,
    ),
    AiUsagePricing(
      provider: 'mimo',
      model: 'mimo-v2.6-pro-ultraspeed',
      cachedInputMicrosPerMillion: 250000,
      inputMicrosPerMillion: 30000000,
      outputMicrosPerMillion: 60000000,
      imageTokensIncluded: true,
    ),
    AiUsagePricing(
      provider: 'mimo',
      model: 'mimo-v2.5-pro',
      cachedInputMicrosPerMillion: 25000,
      inputMicrosPerMillion: 3000000,
      outputMicrosPerMillion: 6000000,
      imageTokensIncluded: true,
    ),
    AiUsagePricing(
      provider: 'mimo',
      model: 'mimo-v2.5-asr',
      audioMicrosPerHour: 500000,
    ),
    AiUsagePricing(
      provider: 'zhipu',
      model: 'glm-5',
      cachedInputMicrosPerMillion: 1000000,
      inputMicrosPerMillion: 4000000,
      outputMicrosPerMillion: 18000000,
      tiers: [
        AiUsagePriceTier(
          maxPromptTokens: 32000,
          cachedInputMicrosPerMillion: 1000000,
          inputMicrosPerMillion: 4000000,
          outputMicrosPerMillion: 18000000,
        ),
        AiUsagePriceTier(
          minPromptTokens: 32000,
          cachedInputMicrosPerMillion: 1500000,
          inputMicrosPerMillion: 6000000,
          outputMicrosPerMillion: 22000000,
        ),
      ],
    ),
    AiUsagePricing(
      provider: 'zhipu',
      model: 'glm-5-turbo',
      cachedInputMicrosPerMillion: 1200000,
      inputMicrosPerMillion: 5000000,
      outputMicrosPerMillion: 22000000,
      tiers: [
        AiUsagePriceTier(
          maxPromptTokens: 32000,
          cachedInputMicrosPerMillion: 1200000,
          inputMicrosPerMillion: 5000000,
          outputMicrosPerMillion: 22000000,
        ),
        AiUsagePriceTier(
          minPromptTokens: 32000,
          cachedInputMicrosPerMillion: 1800000,
          inputMicrosPerMillion: 7000000,
          outputMicrosPerMillion: 26000000,
        ),
      ],
    ),
    AiUsagePricing(
      provider: 'zhipu',
      model: 'glm-4.7',
      cachedInputMicrosPerMillion: 400000,
      inputMicrosPerMillion: 2000000,
      outputMicrosPerMillion: 8000000,
      tiers: [
        AiUsagePriceTier(
          maxPromptTokens: 32000,
          maxCompletionTokens: 200000,
          cachedInputMicrosPerMillion: 400000,
          inputMicrosPerMillion: 2000000,
          outputMicrosPerMillion: 8000000,
        ),
        AiUsagePriceTier(
          maxPromptTokens: 32000,
          minCompletionTokens: 200000,
          cachedInputMicrosPerMillion: 600000,
          inputMicrosPerMillion: 3000000,
          outputMicrosPerMillion: 14000000,
        ),
        AiUsagePriceTier(
          minPromptTokens: 32000,
          cachedInputMicrosPerMillion: 800000,
          inputMicrosPerMillion: 4000000,
          outputMicrosPerMillion: 16000000,
        ),
      ],
    ),
    AiUsagePricing(
      provider: 'zhipu',
      model: 'glm-4.7-flashx',
      cachedInputMicrosPerMillion: 100000,
      inputMicrosPerMillion: 500000,
      outputMicrosPerMillion: 3000000,
    ),
    AiUsagePricing(
      provider: 'zhipu',
      model: 'glm-4.5-air',
      cachedInputMicrosPerMillion: 160000,
      inputMicrosPerMillion: 800000,
      outputMicrosPerMillion: 2000000,
      tiers: [
        AiUsagePriceTier(
          maxPromptTokens: 32000,
          maxCompletionTokens: 200000,
          cachedInputMicrosPerMillion: 160000,
          inputMicrosPerMillion: 800000,
          outputMicrosPerMillion: 2000000,
        ),
        AiUsagePriceTier(
          maxPromptTokens: 32000,
          minCompletionTokens: 200000,
          cachedInputMicrosPerMillion: 160000,
          inputMicrosPerMillion: 800000,
          outputMicrosPerMillion: 6000000,
        ),
        AiUsagePriceTier(
          minPromptTokens: 32000,
          cachedInputMicrosPerMillion: 240000,
          inputMicrosPerMillion: 1200000,
          outputMicrosPerMillion: 8000000,
        ),
      ],
    ),
    AiUsagePricing(
      provider: 'zhipu',
      model: 'glm-4.6v',
      cachedInputMicrosPerMillion: 200000,
      inputMicrosPerMillion: 1000000,
      outputMicrosPerMillion: 3000000,
      imageTokensIncluded: true,
      tiers: [
        AiUsagePriceTier(
          maxPromptTokens: 32000,
          cachedInputMicrosPerMillion: 200000,
          inputMicrosPerMillion: 1000000,
          outputMicrosPerMillion: 3000000,
        ),
        AiUsagePriceTier(
          minPromptTokens: 32000,
          cachedInputMicrosPerMillion: 400000,
          inputMicrosPerMillion: 2000000,
          outputMicrosPerMillion: 6000000,
        ),
      ],
    ),
    AiUsagePricing(provider: 'zhipu', model: 'glm-4.7-flash', isFree: true),
    AiUsagePricing(
      provider: 'zhipu',
      model: 'glm-4-flash-250414',
      isFree: true,
    ),
    AiUsagePricing(provider: 'zhipu', model: 'glm-4.5-flash', isFree: true),
    AiUsagePricing(
      provider: 'zhipu',
      model: 'glm-4.6v-flash',
      isFree: true,
      imageTokensIncluded: true,
    ),
    AiUsagePricing(
      provider: 'zhipu',
      model: 'glm-4.1v-thinking-flash',
      isFree: true,
      imageTokensIncluded: true,
    ),
    AiUsagePricing(
      provider: 'zhipu',
      model: 'glm-4v-flash',
      isFree: true,
      imageTokensIncluded: true,
    ),
    // The official model guide currently describes AutoGLM-Phone as
    // temporarily free. Keep the entry free until the provider publishes a
    // paid input/output split that can be represented here.
    AiUsagePricing(
      provider: 'zhipu',
      model: 'autoglm-phone',
      isFree: true,
      imageTokensIncluded: true,
    ),
    AiUsagePricing(
      provider: 'deepseek',
      model: 'deepseek-v4-flash',
      cachedInputMicrosPerMillion: 20000,
      inputMicrosPerMillion: 1000000,
      outputMicrosPerMillion: 4000000,
      peakCachedInputMicrosPerMillion: 40000,
      peakInputMicrosPerMillion: 2000000,
      peakOutputMicrosPerMillion: 8000000,
      imageTokensIncluded: true,
    ),
    AiUsagePricing(
      provider: 'deepseek',
      model: 'deepseek-flash',
      cachedInputMicrosPerMillion: 20000,
      inputMicrosPerMillion: 1000000,
      outputMicrosPerMillion: 4000000,
      peakCachedInputMicrosPerMillion: 40000,
      peakInputMicrosPerMillion: 2000000,
      peakOutputMicrosPerMillion: 8000000,
      imageTokensIncluded: true,
    ),
    AiUsagePricing(
      provider: 'deepseek',
      model: 'deepseek-v4-pro',
      cachedInputMicrosPerMillion: 150000,
      inputMicrosPerMillion: 4500000,
      outputMicrosPerMillion: 13500000,
      peakCachedInputMicrosPerMillion: 300000,
      peakInputMicrosPerMillion: 9000000,
      peakOutputMicrosPerMillion: 27000000,
    ),
    AiUsagePricing(
      provider: 'deepseek',
      model: 'deepseek-v4-flash-vision-exp',
      cachedInputMicrosPerMillion: 20000,
      inputMicrosPerMillion: 1000000,
      outputMicrosPerMillion: 4000000,
      peakCachedInputMicrosPerMillion: 40000,
      peakInputMicrosPerMillion: 2000000,
      peakOutputMicrosPerMillion: 8000000,
      imageTokensIncluded: true,
    ),
  ];

  @visibleForTesting
  static Database? databaseOverride;

  static Future<Database> get _database async =>
      databaseOverride ?? await DatabaseHelper.instance.database;

  static Future<String> _settingsKey() async {
    final username = await UserSessionStorage.getCurrentUsername();
    return username == null || username.isEmpty
        ? _settingsPrefix
        : '${_settingsPrefix}_$username';
  }

  static Future<({bool autoLedger, List<AiUsagePricing> prices})>
  _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(await _settingsKey());
    if (raw == null || raw.isEmpty) {
      return (autoLedger: true, prices: _withBuiltInPricing(const []));
    }
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final values = (json['prices'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) => AiUsagePricing.fromJson(Map<String, dynamic>.from(item)),
          )
          .where((item) => item.provider.isNotEmpty && item.model.isNotEmpty)
          .toList();
      return (
        autoLedger: json['auto_ledger'] != false,
        prices: _withBuiltInPricing(_settingsOverrides(values)),
      );
    } catch (_) {
      return (autoLedger: true, prices: _withBuiltInPricing(const []));
    }
  }

  static List<AiUsagePricing> _withBuiltInPricing(
    List<AiUsagePricing> configured,
  ) {
    final values = [...configured];
    for (final pricing in _builtInPricing) {
      if (!values.any((item) => item.id == pricing.id)) {
        values.add(pricing);
      }
    }
    values.sort((a, b) => a.id.compareTo(b.id));
    return values;
  }

  static List<AiUsagePricing> _settingsOverrides(List<AiUsagePricing> prices) {
    return prices.where((pricing) {
      final builtIn = _builtInPricing
          .where((item) => item.id == pricing.id)
          .firstOrNull;
      if (builtIn == null) return true;
      if (jsonEncode(pricing.toJson()) == jsonEncode(builtIn.toJson())) {
        return false;
      }
      return !_isLegacyDeepSeekFlashDefault(pricing);
    }).toList();
  }

  static bool _isLegacyDeepSeekFlashDefault(AiUsagePricing pricing) {
    final isVisionAlias = pricing.model == 'deepseek-v4-flash-vision-exp';
    if (pricing.provider != 'deepseek' ||
        (!isVisionAlias && pricing.model != 'deepseek-v4-flash')) {
      return false;
    }
    return pricing.cachedInputMicrosPerMillion == 50000 &&
        pricing.inputMicrosPerMillion == 1500000 &&
        pricing.outputMicrosPerMillion == 4500000 &&
        pricing.peakCachedInputMicrosPerMillion == 100000 &&
        pricing.peakInputMicrosPerMillion == 3000000 &&
        pricing.peakOutputMicrosPerMillion == 9000000 &&
        pricing.imageMicrosPerImage == 0 &&
        pricing.audioMicrosPerHour == 0 &&
        pricing.imageTokensIncluded == isVisionAlias &&
        !pricing.isFree &&
        pricing.tiers.isEmpty;
  }

  static bool isBuiltInPricing(AiUsagePricing pricing) =>
      _builtInPricing.any((item) => item.id == pricing.id);

  static Future<void> _saveSettings({
    required bool autoLedger,
    required List<AiUsagePricing> prices,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final overrides = _settingsOverrides(prices);
    await prefs.setString(
      await _settingsKey(),
      jsonEncode({
        'auto_ledger': autoLedger,
        'prices': overrides.map((item) => item.toJson()).toList(),
      }),
    );
  }

  static Future<bool> isAutoLedgerEnabled() async =>
      (await _loadSettings()).autoLedger;

  static Future<void> setAutoLedgerEnabled(bool enabled) async {
    final settings = await _loadSettings();
    await _saveSettings(autoLedger: enabled, prices: settings.prices);
    if (enabled) {
      // 费用明细可能是在关闭自动记账期间产生的，开启后立即补齐本月账本。
      try {
        await reconcileCurrentMonth();
      } catch (_) {
        // 记账补偿失败不应阻止开关状态保存，后续打开记账页会再次重试。
      }
    }
  }

  static Future<List<AiUsagePricing>> getPricing() async =>
      (await _loadSettings()).prices;

  static Future<void> savePricing(AiUsagePricing pricing) async {
    final settings = await _loadSettings();
    final values = [...settings.prices];
    final index = values.indexWhere((item) => item.id == pricing.id);
    if (index == -1) {
      values.add(pricing);
    } else {
      values[index] = pricing;
    }
    values.sort((a, b) => a.id.compareTo(b.id));
    await _saveSettings(autoLedger: settings.autoLedger, prices: values);
  }

  static Future<void> deletePricing(String id) async {
    final settings = await _loadSettings();
    await _saveSettings(
      autoLedger: settings.autoLedger,
      prices: settings.prices.where((item) => item.id != id).toList(),
    );
  }

  static Future<AiUsageRecord?> recordUsage({
    required String provider,
    required String model,
    required String operation,
    required int promptTokens,
    required int completionTokens,
    required int totalTokens,
    int cachedPromptTokens = 0,
    int imageTokens = 0,
    int audioTokens = 0,
    int videoTokens = 0,
    int reasoningTokens = 0,
    int audioSeconds = 0,
    int imageCount = 0,
    bool usageAvailable = true,
    DateTime? now,
  }) async {
    if (provider.trim().isEmpty || model.trim().isEmpty) return null;
    final normalizedPromptTokens = _readNonNegativeInt(promptTokens);
    final normalizedCompletionTokens = _readNonNegativeInt(completionTokens);
    final suppliedTotalTokens = _readNonNegativeInt(totalTokens);
    final normalizedTotalTokens = suppliedTotalTokens == 0
        ? normalizedPromptTokens + normalizedCompletionTokens
        : suppliedTotalTokens;
    final normalizedCachedPromptTokens = _readNonNegativeInt(
      cachedPromptTokens,
    );
    final normalizedImageTokens = _readNonNegativeInt(imageTokens);
    final normalizedAudioTokens = _readNonNegativeInt(audioTokens);
    final normalizedVideoTokens = _readNonNegativeInt(videoTokens);
    final normalizedReasoningTokens = _readNonNegativeInt(reasoningTokens);
    final normalizedAudioSeconds = _readNonNegativeInt(audioSeconds);
    final normalizedImageCount = _readNonNegativeInt(imageCount);
    final clampedCachedPromptTokens =
        normalizedCachedPromptTokens > normalizedPromptTokens
        ? normalizedPromptTokens
        : normalizedCachedPromptTokens;
    final timestamp = now ?? DateTime.now();
    final settings = await _loadSettings();
    final pricing = settings.prices
        .where((item) => item.provider == provider && item.model == model)
        .firstOrNull;
    final costMicros = usageAvailable
        ? _calculateCostMicros(
            pricing,
            provider: provider,
            model: model,
            promptTokens: normalizedPromptTokens,
            completionTokens: normalizedCompletionTokens,
            cachedPromptTokens: clampedCachedPromptTokens,
            imageTokens: normalizedImageTokens,
            audioSeconds: normalizedAudioSeconds,
            imageCount: normalizedImageCount,
            at: timestamp,
          )
        : null;
    final deviceId = costMicros == null
        ? null
        : await UserSessionStorage.getDeviceId();
    final ledgerKey = costMicros == null || deviceId == null
        ? null
        : _deviceMonthlyLedgerKey(
            financeMonthKey(timestamp),
            provider,
            model,
            deviceId,
          );
    final uuid = const Uuid().v4();
    final record = AiUsageRecord(
      uuid: uuid,
      provider: provider,
      model: model,
      operation: operation,
      promptTokens: normalizedPromptTokens,
      completionTokens: normalizedCompletionTokens,
      totalTokens: normalizedTotalTokens,
      cachedPromptTokens: clampedCachedPromptTokens,
      imageTokens: normalizedImageTokens,
      audioTokens: normalizedAudioTokens,
      videoTokens: normalizedVideoTokens,
      reasoningTokens: normalizedReasoningTokens,
      audioSeconds: normalizedAudioSeconds,
      imageCount: normalizedImageCount,
      costMicros: costMicros,
      isPriced: costMicros != null,
      createdAt: timestamp,
    );
    final db = await _database;
    await DatabaseHelper.ensureAiUsageSchema(db);
    await db.insert('ai_usage_records', {
      'uuid': uuid,
      'provider': provider,
      'model': model,
      'operation': operation,
      'prompt_tokens': normalizedPromptTokens,
      'completion_tokens': normalizedCompletionTokens,
      'total_tokens': normalizedTotalTokens,
      'cached_prompt_tokens': clampedCachedPromptTokens,
      'image_tokens': normalizedImageTokens,
      'audio_tokens': normalizedAudioTokens,
      'video_tokens': normalizedVideoTokens,
      'reasoning_tokens': normalizedReasoningTokens,
      'audio_seconds': normalizedAudioSeconds,
      'image_count': normalizedImageCount,
      'cost_micros': costMicros,
      'is_priced': costMicros == null ? 0 : 1,
      'ledger_key': ledgerKey,
      'created_at': timestamp.millisecondsSinceEpoch,
    });
    if (settings.autoLedger && ledgerKey != null) {
      await _syncLedgerAggregate(
        db: db,
        monthStart: DateTime(timestamp.year, timestamp.month),
        monthEnd: DateTime(timestamp.year, timestamp.month + 1),
        provider: provider,
        model: model,
        deviceId: deviceId!,
      );
    }
    return record;
  }

  /// Reprice newly supported calls, then sync priced calls to the ledger.
  ///
  /// This also upgrades older records that were retained as unpriced when
  /// their model did not yet have a built-in or configured rate. Records
  /// without token or audio usage are left unpriced rather than guessed.
  static Future<bool> reconcileCurrentMonth({DateTime? now}) async {
    final settings = await _loadSettings();
    final current = now ?? DateTime.now();
    final monthStart = DateTime(current.year, current.month);
    final monthEnd = DateTime(current.year, current.month + 1);
    final deviceId = await UserSessionStorage.getDeviceId();
    final db = await _database;
    await DatabaseHelper.ensureFinanceSchema(db);
    await DatabaseHelper.ensureAiUsageSchema(db);
    var changed = false;
    final unpricedRows = await db.query(
      'ai_usage_records',
      where: 'is_priced = 0 AND created_at >= ? AND created_at < ?',
      whereArgs: [
        monthStart.millisecondsSinceEpoch,
        monthEnd.millisecondsSinceEpoch,
      ],
    );
    final pricingByKey = <(String, String), AiUsagePricing>{};
    for (final item in settings.prices) {
      pricingByKey.putIfAbsent((item.provider, item.model), () => item);
    }
    final batch = db.batch();
    for (final row in unpricedRows) {
      final record = AiUsageRecord.fromMap(row);
      if (record.promptTokens + record.completionTokens <= 0 &&
          record.audioSeconds <= 0) {
        continue;
      }
      final pricing = pricingByKey[(record.provider, record.model)];
      final costMicros = _calculateCostMicros(
        pricing,
        provider: record.provider,
        model: record.model,
        promptTokens: record.promptTokens,
        completionTokens: record.completionTokens,
        cachedPromptTokens: record.cachedPromptTokens,
        imageTokens: record.imageTokens,
        audioSeconds: record.audioSeconds,
        imageCount: record.imageCount,
        at: record.createdAt,
      );
      if (costMicros == null) continue;
      batch.update(
        'ai_usage_records',
        {
          'cost_micros': costMicros,
          'is_priced': 1,
          'ledger_key': _deviceMonthlyLedgerKey(
            financeMonthKey(record.createdAt),
            record.provider,
            record.model,
            deviceId,
          ),
        },
        where: 'uuid = ? AND is_priced = 0',
        whereArgs: [record.uuid],
      );
      changed = true;
    }
    if (changed) {
      await batch.commit(noResult: true);
    }
    if (!settings.autoLedger) return changed;

    final providersAndModels = await db.rawQuery(
      'SELECT DISTINCT provider, model, ledger_key FROM ai_usage_records '
      'WHERE is_priced = 1 AND created_at >= ? AND created_at < ? '
      'AND ledger_key LIKE ?',
      [
        monthStart.millisecondsSinceEpoch,
        monthEnd.millisecondsSinceEpoch,
        '$_deviceMonthlyLedgerKeyPrefix|%',
      ],
    );
    for (final row in providersAndModels) {
      final provider = row['provider']?.toString() ?? '';
      final model = row['model']?.toString() ?? '';
      if (provider.isEmpty || model.isEmpty) continue;
      final ledgerKey = _deviceMonthlyLedgerKey(
        financeMonthKey(monthStart),
        provider,
        model,
        deviceId,
      );
      if (row['ledger_key'] != ledgerKey) continue;
      changed =
          await _syncLedgerAggregate(
            db: db,
            monthStart: monthStart,
            monthEnd: monthEnd,
            provider: provider,
            model: model,
            deviceId: deviceId,
          ) ||
          changed;
    }
    return changed;
  }

  static int? _calculateCostMicros(
    AiUsagePricing? pricing, {
    required String provider,
    required String model,
    required int promptTokens,
    required int completionTokens,
    required int cachedPromptTokens,
    required int imageTokens,
    required int audioSeconds,
    required int imageCount,
    required DateTime at,
  }) {
    if (pricing == null) return null;
    if (pricing.isFree) return 0;
    final normalizedPromptTokens = _readNonNegativeInt(promptTokens);
    final normalizedCompletionTokens = _readNonNegativeInt(completionTokens);
    final normalizedCachedPromptTokens = _readNonNegativeInt(
      cachedPromptTokens,
    );
    final cachedTokens = normalizedCachedPromptTokens > normalizedPromptTokens
        ? normalizedPromptTokens
        : normalizedCachedPromptTokens;
    final uncachedTokens = normalizedPromptTokens - cachedTokens;
    final normalizedProvider = provider.toLowerCase();
    final isMimo =
        normalizedProvider == 'mimo' || normalizedProvider == 'mimo_token_plan';
    final rates = _ratesFor(
      pricing,
      promptTokens: normalizedPromptTokens,
      completionTokens: normalizedCompletionTokens,
      at: at,
    );
    if (rates == null) return null;

    // MiMo ASR is billed by audio duration, not by the token fields in the
    // response. Other models use duration pricing only when an hourly rate is
    // configured; a duration metadata field alone must not discard token cost.
    if ((isMimo && model == 'mimo-v2.5-asr') ||
        (audioSeconds > 0 && rates.audioMicrosPerHour > 0)) {
      if (audioSeconds <= 0 || rates.audioMicrosPerHour <= 0) return null;
      return _roundProduct(audioSeconds, rates.audioMicrosPerHour, 3600);
    }

    if (uncachedTokens > 0 && rates.inputMicrosPerMillion <= 0) {
      return null;
    }
    if (normalizedCompletionTokens > 0 && rates.outputMicrosPerMillion <= 0) {
      return null;
    }
    final cachedInputRate = rates.cachedInputMicrosPerMillion > 0
        ? rates.cachedInputMicrosPerMillion
        : rates.inputMicrosPerMillion;
    if (cachedTokens > 0 && cachedInputRate <= 0) {
      return null;
    }
    final imageTokensIncluded = pricing.imageTokensIncluded || isMimo;
    if (imageTokensIncluded && imageTokens > 0 && normalizedPromptTokens <= 0) {
      return null;
    }
    if (!imageTokensIncluded &&
        !isMimo &&
        imageCount > 0 &&
        rates.imageMicrosPerImage <= 0) {
      return null;
    }

    // MiMo, Zhipu vision, and DeepSeek vision report media as parts of the
    // prompt token total. Do not add a per-image fee on top of those tokens.
    // For other providers, retain the existing optional fixed image fee.
    final tokenNumerator =
        BigInt.from(uncachedTokens) * BigInt.from(rates.inputMicrosPerMillion) +
        BigInt.from(cachedTokens) * BigInt.from(cachedInputRate) +
        BigInt.from(normalizedCompletionTokens) *
            BigInt.from(rates.outputMicrosPerMillion);
    final tokenCostMicros =
        (tokenNumerator + BigInt.from(_tokensPerMillion ~/ 2)) ~/
        BigInt.from(_tokensPerMillion);
    final imageCostMicros = imageTokensIncluded || isMimo
        ? BigInt.zero
        : BigInt.from(imageCount) * BigInt.from(rates.imageMicrosPerImage);
    final totalCostMicros = tokenCostMicros + imageCostMicros;
    if (totalCostMicros > BigInt.from(maxFinanceAmountMinor)) return null;
    return totalCostMicros.toInt();
  }

  static _AiUsageRates? _ratesFor(
    AiUsagePricing pricing, {
    required int promptTokens,
    required int completionTokens,
    required DateTime at,
  }) {
    AiUsagePriceTier? tier;
    if (pricing.tiers.isNotEmpty) {
      for (final candidate in pricing.tiers) {
        if (candidate.matches(
          promptTokens: promptTokens,
          completionTokens: completionTokens,
        )) {
          tier = candidate;
          break;
        }
      }
      if (tier == null) return null;
    }

    var cachedInputMicrosPerMillion =
        tier?.cachedInputMicrosPerMillion ??
        pricing.cachedInputMicrosPerMillion;
    var inputMicrosPerMillion =
        tier?.inputMicrosPerMillion ?? pricing.inputMicrosPerMillion;
    var outputMicrosPerMillion =
        tier?.outputMicrosPerMillion ?? pricing.outputMicrosPerMillion;
    if (_isDeepSeekPeakPeriod(pricing.provider, at)) {
      if (pricing.peakCachedInputMicrosPerMillion > 0) {
        cachedInputMicrosPerMillion = pricing.peakCachedInputMicrosPerMillion;
      }
      if (pricing.peakInputMicrosPerMillion > 0) {
        inputMicrosPerMillion = pricing.peakInputMicrosPerMillion;
      }
      if (pricing.peakOutputMicrosPerMillion > 0) {
        outputMicrosPerMillion = pricing.peakOutputMicrosPerMillion;
      }
    }
    return _AiUsageRates(
      cachedInputMicrosPerMillion: cachedInputMicrosPerMillion,
      inputMicrosPerMillion: inputMicrosPerMillion,
      outputMicrosPerMillion: outputMicrosPerMillion,
      imageMicrosPerImage: pricing.imageMicrosPerImage,
      audioMicrosPerHour: pricing.audioMicrosPerHour,
    );
  }

  static bool _isDeepSeekPeakPeriod(String provider, DateTime at) {
    if (provider.toLowerCase() != 'deepseek') return false;
    final beijing = at.toUtc().add(const Duration(hours: 8));
    if (beijing.weekday > DateTime.friday) return false;
    final minute = beijing.hour * 60 + beijing.minute;
    return (minute >= 9 * 60 && minute < 12 * 60) ||
        (minute >= 14 * 60 && minute < 18 * 60);
  }

  static int? _roundProduct(int value, int microsPerUnit, int divisor) {
    final numerator = BigInt.from(value) * BigInt.from(microsPerUnit);
    final rounded =
        (numerator + BigInt.from(divisor ~/ 2)) ~/ BigInt.from(divisor);
    if (rounded > BigInt.from(maxFinanceAmountMinor)) return null;
    return rounded.toInt();
  }

  static Future<bool> _syncLedgerAggregate({
    required Database db,
    required DateTime monthStart,
    required DateTime monthEnd,
    required String provider,
    required String model,
    required String deviceId,
  }) async {
    final monthKey = financeMonthKey(monthStart);
    final ledgerKey = _deviceMonthlyLedgerKey(
      monthKey,
      provider,
      model,
      deviceId,
    );
    final totalMicros =
        Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COALESCE(SUM(cost_micros), 0) FROM ai_usage_records '
            'WHERE provider = ? AND model = ? AND is_priced = 1 '
            'AND created_at >= ? AND created_at < ? AND ledger_key = ?',
            [
              provider,
              model,
              monthStart.millisecondsSinceEpoch,
              monthEnd.millisecondsSinceEpoch,
              ledgerKey,
            ],
          ),
        ) ??
        0;
    final amountMinor = (totalMicros + (_microsPerFen ~/ 2)) ~/ _microsPerFen;
    if (amountMinor <= 0) return false;
    var deviceName = 'Unknown Device';
    try {
      deviceName = await UserSessionStorage.getDeviceFriendlyName();
    } catch (_) {
      // Device labeling must not prevent a valid AI expense from being saved.
    }
    final transactionNote = 'AI 调用费用自动汇总（$monthKey；设备：$deviceName）';

    final links = await db.query(
      'ai_usage_ledger_links',
      where: 'ledger_key = ?',
      whereArgs: [ledgerKey],
    );
    final stableTransactionUuid = _deviceMonthlyLedgerTransactionUuid(
      monthKey,
      provider,
      model,
      deviceId,
    );
    final linkedUuids = {
      ...links
          .map((row) => row['finance_transaction_uuid']?.toString() ?? '')
          .where((uuid) => uuid.isNotEmpty),
      stableTransactionUuid,
    };
    final linkedTransactions = <String, FinanceTransaction>{};
    if (linkedUuids.isNotEmpty) {
      final placeholders = List.filled(linkedUuids.length, '?').join(',');
      final rows = await db.query(
        'finance_transactions',
        where: 'uuid IN ($placeholders)',
        whereArgs: linkedUuids.toList(),
      );
      for (final row in rows) {
        final transaction = FinanceTransaction.fromMap(row);
        linkedTransactions[transaction.uuid] = transaction;
      }
    }

    final existing = linkedTransactions.values
        .where((item) => !item.isDeleted)
        .firstOrNull;
    final transaction =
        existing ??
        FinanceTransaction(
          uuid: linkedTransactions[stableTransactionUuid]?.isDeleted == true
              ? const Uuid().v4()
              : stableTransactionUuid,
          type: FinanceTransactionType.expense,
          amountMinor: amountMinor,
          categoryUuid: _aiCategoryUuid,
          paymentMethodUuid: _otherPaymentMethodUuid,
          transactionDate: dateKey(monthStart),
          merchant: '$provider · $model',
          note: transactionNote,
          source: FinanceEntrySource.ai,
          deviceId: deviceId,
        );
    final amountChanged =
        existing != null && existing.amountMinor != amountMinor;
    final noteChanged = existing != null && existing.note != transactionNote;
    final shouldSaveTransaction =
        existing == null || amountChanged || noteChanged;
    var changed = shouldSaveTransaction;
    if (existing != null && (amountChanged || noteChanged)) {
      if (amountChanged) transaction.amountMinor = amountMinor;
      if (noteChanged) transaction.note = transactionNote;
      transaction.markAsChanged();
    }
    if (shouldSaveTransaction) {
      await FinanceRepository.saveTransaction(transaction);
    }

    // Device-scoped aggregates remain independent on finance sync, allowing
    // usage from separate local databases to add up without overwriting.
    for (final duplicate in linkedTransactions.values) {
      if (duplicate.uuid == transaction.uuid || duplicate.isDeleted) continue;
      await FinanceRepository.deleteTransaction(duplicate.uuid);
      changed = true;
    }
    await db.insert('ai_usage_ledger_links', {
      'ledger_key': ledgerKey,
      'finance_transaction_uuid': transaction.uuid,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return changed;
  }

  static String _deviceMonthlyLedgerKey(
    String monthKey,
    String provider,
    String model,
    String deviceId,
  ) => '$_deviceMonthlyLedgerKeyPrefix|$monthKey|$provider|$model|$deviceId';

  static String _deviceMonthlyLedgerTransactionUuid(
    String monthKey,
    String provider,
    String model,
    String deviceId,
  ) {
    return const Uuid().v5(
      _ledgerUuidNamespace,
      'countdown-todo/finance-ai-ledger/device-v1/$deviceId/$monthKey/$provider/$model',
    );
  }

  static Future<List<AiUsageRecord>> getRecords({
    DateTime? from,
    DateTime? to,
    int? limit,
  }) async {
    final db = await _database;
    await DatabaseHelper.ensureAiUsageSchema(db);
    final where = <String>[];
    final args = <Object?>[];
    if (from != null) {
      where.add('created_at >= ?');
      args.add(from.millisecondsSinceEpoch);
    }
    if (to != null) {
      where.add('created_at < ?');
      args.add(to.millisecondsSinceEpoch);
    }
    final rows = await db.query(
      'ai_usage_records',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return rows.map(AiUsageRecord.fromMap).toList();
  }

  /// Maps a raw [operation] string to a normalized grouping key.
  static String operationCategoryKey(String operation) {
    final trimmed = operation.trim();
    if (trimmed.isEmpty) return 'uncategorized';
    final normalized = trimmed.toLowerCase();
    if (normalized == 'vision' || normalized.startsWith('vision_')) {
      return 'vision';
    }
    if (normalized == 'asr' || normalized == 'voice_asr') {
      return 'voice_asr';
    }
    return switch (normalized) {
      'daily_suggestion' ||
      'chat' ||
      'title' ||
      'todo_text' ||
      'connection_test' => normalized,
      _ => trimmed,
    };
  }

  /// Returns a user-facing label for a normalized call category or raw [operation].
  static String operationCategoryLabel(String categoryOrOperation) {
    final key = operationCategoryKey(categoryOrOperation);
    return switch (key) {
      'vision' => '视觉',
      'daily_suggestion' => '每日建议',
      'chat' => '聊天',
      'title' => '对话标题',
      'todo_text' => '待办解析',
      'voice_asr' => '语音识别',
      'connection_test' => '连接测试',
      'uncategorized' => '未分类',
      _ => key,
    };
  }

  /// Returns a user-facing label for a single call's [operation].
  static String operationDisplayLabel(String operation) {
    final trimmed = operation.trim();
    if (trimmed.isEmpty) return '未分类';
    return switch (trimmed.toLowerCase()) {
      'vision_todo' => '视觉 · 待办',
      'vision_finance' => '视觉 · 记账',
      'vision' => '视觉',
      'daily_suggestion' => '每日建议',
      'chat' => '聊天',
      'title' => '对话标题',
      'todo_text' => '待办解析',
      'voice_asr' || 'asr' => '语音识别',
      'connection_test' => '连接测试',
      _ => trimmed,
    };
  }

  static Future<AiUsageSummary> getSummary({
    required DateTime from,
    required DateTime to,
  }) async {
    final records = await getRecords(from: from, to: to);
    final breakdowns = <String, AiUsageBreakdown>{};
    final categoryBreakdowns = <String, AiUsageCategoryBreakdown>{};
    final dateBreakdowns = <DateTime, AiUsageDateBreakdown>{};
    var totalTokens = 0;
    var totalCostMicros = 0;
    var unpricedCalls = 0;
    for (final record in records) {
      totalTokens += record.totalTokens;
      totalCostMicros += record.costMicros ?? 0;
      if (!record.isPriced) unpricedCalls++;

      final modelKey = '${record.provider}::${record.model}';
      breakdowns
          .putIfAbsent(
            modelKey,
            () => AiUsageBreakdown(
              provider: record.provider,
              model: record.model,
            ),
          )
          .addRecord(record);

      final categoryKey = operationCategoryKey(record.operation);
      categoryBreakdowns
          .putIfAbsent(
            categoryKey,
            () => AiUsageCategoryBreakdown(
              category: categoryKey,
              label: operationCategoryLabel(categoryKey),
            ),
          )
          .addRecord(record);

      final localCreated = record.createdAt.toLocal();
      final dateKey = CalendarDateMath.dateOnly(localCreated);
      dateBreakdowns
          .putIfAbsent(dateKey, () => AiUsageDateBreakdown(date: dateKey))
          .addRecord(record);
    }

    int compareByCostThenCalls(AiUsageMetrics a, AiUsageMetrics b) {
      final costDiff = b.costMicros.compareTo(a.costMicros);
      if (costDiff != 0) return costDiff;
      return b.calls.compareTo(a.calls);
    }

    final modelValues = breakdowns.values.toList()
      ..sort(compareByCostThenCalls);
    final categoryValues = categoryBreakdowns.values.toList()
      ..sort(compareByCostThenCalls);
    final dateValues = dateBreakdowns.values.toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    return AiUsageSummary(
      calls: records.length,
      totalTokens: totalTokens,
      costMicros: totalCostMicros,
      unpricedCalls: unpricedCalls,
      breakdowns: modelValues,
      categoryBreakdowns: categoryValues,
      dateBreakdowns: dateValues,
    );
  }

  static String formatMicros(int micros) {
    return '¥${(micros / _microsPerYuan).toStringAsFixed(4)}';
  }

  static int yuanToMicros(String value) {
    final parsed = double.tryParse(value.trim());
    if (parsed == null || !parsed.isFinite || parsed < 0) return 0;
    final micros = parsed * _microsPerYuan;
    if (!micros.isFinite || micros > maxFinanceAmountMinor) return 0;
    return micros.round();
  }

  static String microsToYuan(int micros) =>
      (micros / _microsPerYuan).toStringAsFixed(6);
}
