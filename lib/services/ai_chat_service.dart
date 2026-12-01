import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../features/finance/services/ai_usage_cost_service.dart';
import '../models/chat_message.dart';
import 'minor_mode_policy.dart';
import 'minor_mode_service.dart';
import '../utils/json_value_parser.dart';

class AiTokenUsage {
  final int promptTokens;
  final int completionTokens;
  final int totalTokens;
  final int cachedPromptTokens;
  final int imageTokens;
  final int audioTokens;
  final int videoTokens;
  final int reasoningTokens;
  final int audioSeconds;

  const AiTokenUsage({
    this.promptTokens = 0,
    this.completionTokens = 0,
    this.totalTokens = 0,
    this.cachedPromptTokens = 0,
    this.imageTokens = 0,
    this.audioTokens = 0,
    this.videoTokens = 0,
    this.reasoningTokens = 0,
    this.audioSeconds = 0,
  });

  static AiTokenUsage? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final json = Map<String, dynamic>.from(raw);
    final promptTokens = _readInt(
      json['prompt_tokens'] ?? json['input_tokens'],
    );
    final completionTokens = _readInt(
      json['completion_tokens'] ?? json['output_tokens'],
    );
    final totalTokens = _readInt(json['total_tokens']);
    final promptDetails = _asMap(
      json['prompt_tokens_details'] ?? json['input_tokens_details'],
    );
    final completionDetails = _asMap(
      json['completion_tokens_details'] ?? json['output_tokens_details'],
    );
    final cachedPromptTokens = _readInt(
      promptDetails?['cached_tokens'] ?? json['prompt_cache_hit_tokens'],
    );
    final imageTokens = _readInt(promptDetails?['image_tokens']);
    final audioTokens = _readInt(promptDetails?['audio_tokens']);
    final videoTokens = _readInt(promptDetails?['video_tokens']);
    final reasoningTokens = _readInt(completionDetails?['reasoning_tokens']);
    final audioSeconds = _readInt(json['seconds'] ?? json['audio_seconds']);
    if (promptTokens == 0 &&
        completionTokens == 0 &&
        totalTokens == 0 &&
        cachedPromptTokens == 0 &&
        imageTokens == 0 &&
        audioTokens == 0 &&
        videoTokens == 0 &&
        reasoningTokens == 0 &&
        audioSeconds == 0) {
      return null;
    }
    return AiTokenUsage(
      promptTokens: promptTokens,
      completionTokens: completionTokens,
      totalTokens: totalTokens == 0
          ? promptTokens + completionTokens
          : totalTokens,
      cachedPromptTokens: cachedPromptTokens > promptTokens
          ? promptTokens
          : cachedPromptTokens,
      imageTokens: imageTokens,
      audioTokens: audioTokens,
      videoTokens: videoTokens,
      reasoningTokens: reasoningTokens,
      audioSeconds: audioSeconds,
    );
  }

  static Map<String, dynamic>? _asMap(Object? value) {
    if (value is! Map) return null;
    return Map<String, dynamic>.from(value);
  }

  static int _readInt(Object? value) {
    final parsed = JsonValueParser.toInt(value);
    return parsed < 0 ? 0 : parsed;
  }
}

class AiChatStreamChunk {
  const AiChatStreamChunk({
    this.content = '',
    this.rawModelReply,
    this.reasoningContent = '',
    this.toolCallDeltas = const [],
    this.toolCalls = const [],
    this.toolResults = const {},
    this.finishReason,
    this.usage,
    this.usageSummary,
  });

  final String content;
  final String? rawModelReply;
  final String reasoningContent;
  final List<AiChatFunctionCallDelta> toolCallDeltas;
  final List<AiChatFunctionCall> toolCalls;
  final Map<String, Map<String, dynamic>> toolResults;
  final String? finishReason;
  final AiTokenUsage? usage;
  final ChatUsageSummary? usageSummary;
}

class AiChatFunctionCallDelta {
  const AiChatFunctionCallDelta({
    required this.index,
    this.id,
    this.name = '',
    this.arguments = '',
  });

  final int index;
  final String? id;
  final String name;
  final String arguments;
}

class AiChatFunctionCall {
  const AiChatFunctionCall({
    required this.id,
    required this.name,
    required this.arguments,
  });

  final String id;
  final String name;
  final String arguments;
}

class AiChatService {
  static const String defaultApiUrl =
      'https://open.bigmodel.cn/api/paas/v4/chat/completions';
  static const String mimoApiBaseUrl = 'https://api.xiaomimimo.com/v1';
  static const String mimoTokenPlanOpenAiBaseUrl =
      'https://token-plan-cn.xiaomimimo.com/v1';
  static const String mimoTokenPlanAnthropicBaseUrl =
      'https://token-plan-cn.xiaomimimo.com/anthropic';
  static const String mimoTokenPlanProvider = 'mimo_token_plan';

  static const Map<String, String> providerBaseUrls = {
    'zhipu': 'https://open.bigmodel.cn/api/paas/v4',
    'mimo': mimoApiBaseUrl,
    mimoTokenPlanProvider: mimoTokenPlanOpenAiBaseUrl,
    'deepseek': 'https://api.deepseek.com',
    'nvidia_nim': 'https://integrate.api.nvidia.com/v1',
  };

  static String trimSlash(String value) {
    return value.endsWith('/') ? value.substring(0, value.length - 1) : value;
  }

  static String inferProviderFromApiUrl(String apiUrl) {
    final normalized = apiUrl.toLowerCase();
    if (normalized.contains('token-plan-cn.xiaomimimo.com')) {
      return mimoTokenPlanProvider;
    }
    if (normalized.contains('api.xiaomimimo.com')) return 'mimo';
    if (normalized.contains('integrate.api.nvidia.com')) return 'nvidia_nim';
    if (normalized.contains('api.deepseek.com')) return 'deepseek';
    if (normalized.contains('open.bigmodel.cn')) return 'zhipu';
    return '';
  }

  static String effectiveProvider(String provider, String apiUrl) {
    if (provider.isNotEmpty && provider != 'custom') return provider;
    final inferred = inferProviderFromApiUrl(apiUrl);
    return inferred.isNotEmpty ? inferred : provider;
  }

  static bool usesMimoChatProtocol(String provider, String apiUrl) {
    final effective = effectiveProvider(provider, apiUrl);
    return effective == 'mimo' || effective == mimoTokenPlanProvider;
  }

  /// Function calling is enabled only for supported first-party endpoints.
  /// Custom and model-aggregator endpoints keep the existing text protocol.
  static bool supportsFunctionTools({
    required String provider,
    required String apiUrl,
    required String model,
  }) {
    final effective = effectiveProvider(provider, apiUrl);
    final normalizedModel = model.trim().toLowerCase();
    final host = Uri.tryParse(apiUrl)?.host.toLowerCase() ?? '';
    return switch (effective) {
      'zhipu' =>
        host == 'open.bigmodel.cn' &&
            const {
              'glm-4.7',
              'glm-4.7-flash',
              'glm-4.7-flashx',
              'glm-4.6',
              'glm-5',
              'glm-5.1',
              'glm-5.2',
              'glm-5.3',
              'glm-5.3-flash',
              'glm-5.3-flashx',
              'glm-5-turbo',
              'glm-4.6v',
              'glm-4.6v-flash',
            }.contains(normalizedModel),
      'deepseek' =>
        host == 'api.deepseek.com' &&
            const {
              'deepseek-flash',
              'deepseek-v4-flash',
              'deepseek-v4-pro',
            }.contains(normalizedModel),
      'mimo' =>
        host == 'api.xiaomimimo.com' &&
            const {
              // Keep native tools limited to model IDs currently documented
              // by MiMo's Chat Completions API. Legacy IDs use the text
              // compatibility protocol instead of an unverified tool shape.
              'mimo-v2.6-flash',
              'mimo-v2.6-pro',
              'mimo-v2.6-pro-ultraspeed',
              'mimo-v2.5',
              'mimo-v2.5-pro',
            }.contains(normalizedModel),
      mimoTokenPlanProvider =>
        host == 'token-plan-cn.xiaomimimo.com' &&
            const {'mimo-v2.5', 'mimo-v2.5-pro'}.contains(normalizedModel),
      'nvidia_nim' =>
        host == 'integrate.api.nvidia.com' &&
            const {
              'deepseek-ai/deepseek-v4-flash',
              'deepseek-ai/deepseek-v4-pro',
            }.contains(normalizedModel),
      _ => false,
    };
  }

  static String resolveChatUrl(String provider, String apiUrl) {
    final effective = effectiveProvider(provider, apiUrl);
    if (effective == 'mimo' ||
        effective == 'nvidia_nim' ||
        effective == mimoTokenPlanProvider) {
      final fallbackBaseUrl = providerBaseUrls[effective];
      final base = trimSlash(
        apiUrl.trim().isNotEmpty
            ? apiUrl.trim()
            : fallbackBaseUrl ?? defaultApiUrl,
      );
      if (base.endsWith('/chat/completions')) return base;
      return '$base/chat/completions';
    }
    return apiUrl.isEmpty ? defaultApiUrl : apiUrl;
  }

  static String maskKey(String key) {
    if (key.length <= 12) return '***';
    return '${key.substring(0, 8)}...${key.substring(key.length - 4)}';
  }

  static ChatUsageSummary usageSummaryFromRecord(AiUsageRecord record) {
    return ChatUsageSummary(
      provider: record.provider,
      model: record.model,
      promptTokens: record.promptTokens,
      completionTokens: record.completionTokens,
      totalTokens: record.totalTokens,
      cachedPromptTokens: record.cachedPromptTokens,
      imageTokens: record.imageTokens,
      audioTokens: record.audioTokens,
      videoTokens: record.videoTokens,
      reasoningTokens: record.reasoningTokens,
      audioSeconds: record.audioSeconds,
      imageCount: record.imageCount,
      costMicros: record.costMicros,
      unpricedCalls: record.isPriced ? 0 : 1,
    );
  }

  static List<Map<String, dynamic>> normalizeMessagesForNim(
    List<Map<String, dynamic>> messages,
  ) {
    final systemParts = <String>[];
    final others = <Map<String, dynamic>>[];

    for (final msg in messages) {
      if (msg['role'] == 'system') {
        final content = _contentAsText(msg['content']);
        if (content.trim().isNotEmpty) {
          systemParts.add(content.trim());
        }
      } else {
        others.add(msg);
      }
    }

    // 确保角色严格交替 user/assistant/user/assistant
    final alternated = <Map<String, dynamic>>[];
    String? lastRole;
    for (final msg in others) {
      final role = msg['role'] ?? 'user';
      if (role == lastRole) {
        final last = alternated.removeLast();
        alternated.add({
          'role': role,
          'content': _mergeContent(last['content'], msg['content']),
        });
      } else {
        alternated.add({...msg});
        lastRole = role;
      }
    }

    if (systemParts.isEmpty) return alternated;

    return [
      {'role': 'system', 'content': systemParts.join('\n\n---\n\n')},
      ...alternated,
    ];
  }

  static String _contentAsText(Object? content) {
    if (content is String) return content;
    if (content is List) {
      return content
          .whereType<Map>()
          .map((part) => part['text']?.toString() ?? '')
          .where((text) => text.isNotEmpty)
          .join('\n');
    }
    return content?.toString() ?? '';
  }

  static Object _mergeContent(Object? first, Object? second) {
    if (first is String && second is String) {
      return '$first\n\n$second';
    }
    final firstParts = first is List
        ? List<dynamic>.from(first)
        : [
            {'type': 'text', 'text': _contentAsText(first)},
          ];
    final secondParts = second is List
        ? List<dynamic>.from(second)
        : [
            {'type': 'text', 'text': _contentAsText(second)},
          ];
    return [
      ...firstParts,
      {'type': 'text', 'text': '\n\n'},
      ...secondParts,
    ];
  }

  /// Builds the one streaming request shape used by text chat and image
  /// recognition. Keeping provider branching here prevents secondary callers
  /// from silently falling back to the old non-streaming payload.
  static Map<String, dynamic> buildStreamingRequestBody({
    required String apiUrl,
    required String model,
    required List<Map<String, dynamic>> messages,
    required bool deepThinking,
    String provider = 'zhipu',
    double temperature = 0.7,
    int maxTokens = 2000,
    List<Map<String, dynamic>>? tools,
    String? toolChoiceName,
  }) {
    final effective = effectiveProvider(provider, apiUrl);
    final bool isNvidiaNim = effective == 'nvidia_nim';
    final bool isMimo = usesMimoChatProtocol(provider, apiUrl);
    final body = <String, dynamic>{
      'model': model,
      'messages': isNvidiaNim ? normalizeMessagesForNim(messages) : messages,
      'temperature': temperature,
      'stream': true,
    };
    if (tools != null && tools.isNotEmpty) {
      body['tools'] = tools;
      body['tool_choice'] = 'auto';
      if (toolChoiceName != null) {
        if (!tools.any(
          (tool) => (tool['function'] as Map)['name'] == toolChoiceName,
        )) {
          throw ArgumentError('指定的工具未在本轮开放');
        }
        body['tool_choice'] = {
          'type': 'function',
          'function': {'name': toolChoiceName},
        };
      }
      if (effective == 'zhipu') {
        body['tool_stream'] = true;
      }
    }

    if (isNvidiaNim) {
      body['max_tokens'] = maxTokens;
      if (model.startsWith('deepseek-ai/deepseek-v4')) {
        body['reasoning_effort'] = deepThinking ? 'high' : 'none';
      }
    } else {
      body[isMimo ? 'max_completion_tokens' : 'max_tokens'] = maxTokens;
      // MiMo documents usage as part of streaming chunks but does not list
      // OpenAI's stream_options request field. Avoid sending that undocumented
      // field to its first-party endpoint; other OpenAI-compatible providers
      // still use it to request a trailing usage chunk.
      if (effective != 'mimo') {
        body['stream_options'] = {'include_usage': true};
      }
      // First-party MiMo supports native tools, but tool-use rounds should not
      // ask it to spend the same request in deep-thinking mode.
      final enableThinking =
          deepThinking && !(isMimo && (tools?.isNotEmpty ?? false));
      body['thinking'] = {'type': enableThinking ? 'enabled' : 'disabled'};
    }
    return body;
  }

  static Stream<AiChatStreamChunk> streamChat({
    required String apiUrl,
    required String apiKey,
    required String model,
    required List<Map<String, dynamic>> messages,
    required bool deepThinking,
    String provider = 'zhipu',
    double temperature = 0.7,
    int maxTokens = 2000,
    Duration timeout = const Duration(seconds: 60),
    Completer<void>? cancelToken,
    String usageOperation = 'chat',
    int imageCount = 0,
    List<Map<String, dynamic>>? tools,
    String? toolChoiceName,
    http.Client Function()? clientFactory,
  }) async* {
    await _ensureAiInteractionAllowed();
    final client = clientFactory?.call() ?? http.Client();
    var chunkCount = 0;
    var emittedCount = 0;
    var lastError = '';
    var cancelled = false;
    var sawToolCallDelta = false;
    var malformedToolCallStream = false;
    AiTokenUsage? streamUsage;
    final toolCallBuffers = <int, _AiChatFunctionCallBuffer>{};

    try {
      if (cancelToken?.isCompleted == true) return;
      if (cancelToken != null) {
        unawaited(
          cancelToken.future.then((_) {
            cancelled = true;
            // Closing the client also aborts a request that is still waiting for
            // response headers, which a stream-level cancellation check cannot
            // reach.
            client.close();
          }),
        );
      }
      final resolvedUrl = resolveChatUrl(provider, apiUrl);
      final request = http.Request('POST', Uri.parse(resolvedUrl));
      request.headers.addAll(_headers(apiKey));

      final effective = effectiveProvider(provider, apiUrl);
      final body = buildStreamingRequestBody(
        apiUrl: apiUrl,
        model: model,
        messages: messages,
        deepThinking: deepThinking,
        provider: provider,
        temperature: temperature,
        maxTokens: maxTokens,
        tools: tools,
        toolChoiceName: toolChoiceName,
      );

      request.body = jsonEncode(body);

      http.StreamedResponse response;
      try {
        response = await client.send(request).timeout(timeout);
      } catch (_) {
        if (cancelled || cancelToken?.isCompleted == true) return;
        rethrow;
      }
      if (cancelled || cancelToken?.isCompleted == true) return;
      if (response.statusCode != 200) {
        final errorBody = await response.stream.bytesToString();
        throw Exception(
          '请求失败: ${response.statusCode}\n'
          'URL: $resolvedUrl\n'
          'Model: $model\n'
          'Body: $errorBody',
        );
      }

      var buffer = '';
      var streamDone = false;

      Stream<AiChatStreamChunk> processSseLine(String line) async* {
        final trimmed = line.trim();
        if (trimmed.isEmpty) return;
        if (!trimmed.startsWith('data:')) {
          lastError = '非SSE行: $trimmed';
          return;
        }

        final data = trimmed.substring(5).trim();
        if (data == '[DONE]') {
          streamDone = true;
          return;
        }

        chunkCount++;
        try {
          final json = jsonDecode(data) as Map<String, dynamic>;
          final error = json['error'] as Map<String, dynamic>?;
          if (error != null) {
            throw Exception('API错误: ${error['message']}');
          }

          final usage = AiTokenUsage.fromJson(json['usage']);
          if (usage != null) streamUsage = usage;

          // `finish_reason` ends a choice, not the SSE response. Continue
          // consuming the stream through [DONE], retaining trailing usage.
          final choices = json['choices'] as List?;
          if (choices == null || choices.isEmpty) {
            if (usage != null) yield AiChatStreamChunk(usage: usage);
            return;
          }

          final choice = choices[0] as Map<String, dynamic>;
          final finishReason = choice['finish_reason']?.toString();
          final delta = choice['delta'] as Map<String, dynamic>?;
          if (delta == null) {
            if (finishReason != null && finishReason.isNotEmpty) {
              yield AiChatStreamChunk(finishReason: finishReason);
            }
            return;
          }

          final content = delta['content'] as String? ?? '';
          final reasoningContent = delta['reasoning_content'] as String? ?? '';
          final toolCallDeltas = <AiChatFunctionCallDelta>[];
          final rawToolCallDeltas = delta['tool_calls'];
          if (delta.containsKey('tool_calls') &&
              rawToolCallDeltas != null &&
              rawToolCallDeltas is! List) {
            sawToolCallDelta = true;
            malformedToolCallStream = true;
          }
          if (rawToolCallDeltas is List) {
            sawToolCallDelta = sawToolCallDelta || rawToolCallDeltas.isNotEmpty;
            for (final rawToolCall in rawToolCallDeltas) {
              if (rawToolCall is! Map) {
                malformedToolCallStream = true;
                continue;
              }
              final toolCall = Map<String, dynamic>.from(rawToolCall);
              final rawIndex = toolCall['index'];
              final index = rawIndex is int
                  ? rawIndex
                  : int.tryParse(rawIndex?.toString() ?? '');
              if (index == null || index < 0) {
                // Never merge an unindexed delta into the previous call: that
                // could turn two writes into one malformed draft.
                malformedToolCallStream = true;
                continue;
              }
              final id = toolCall['id']?.toString();
              final existingBuffer = toolCallBuffers[index];
              final idConflictsWithIndex =
                  id != null &&
                  id.isNotEmpty &&
                  existingBuffer?.id.isNotEmpty == true &&
                  existingBuffer!.id != id;
              final idAlreadyBelongsToAnotherIndex =
                  id != null &&
                  id.isNotEmpty &&
                  toolCallBuffers.entries.any(
                    (entry) => entry.key != index && entry.value.id == id,
                  );
              if (idConflictsWithIndex || idAlreadyBelongsToAnotherIndex) {
                malformedToolCallStream = true;
                continue;
              }
              final callBuffer = toolCallBuffers.putIfAbsent(
                index,
                _AiChatFunctionCallBuffer.new,
              );
              if (id != null && id.isNotEmpty) callBuffer.id = id;
              var nameDelta = '';
              var argumentsDelta = '';
              final function = toolCall['function'];
              if (function is Map) {
                final functionMap = Map<String, dynamic>.from(function);
                nameDelta = functionMap['name']?.toString() ?? '';
                argumentsDelta = functionMap['arguments']?.toString() ?? '';
                callBuffer.name += nameDelta;
                callBuffer.arguments += argumentsDelta;
              }
              toolCallDeltas.add(
                AiChatFunctionCallDelta(
                  index: index,
                  id: id,
                  name: nameDelta,
                  arguments: argumentsDelta,
                ),
              );
            }
          }

          final hasOutput =
              content.isNotEmpty ||
              reasoningContent.isNotEmpty ||
              toolCallDeltas.isNotEmpty;
          if (hasOutput) {
            emittedCount++;
          }
          if (hasOutput || (finishReason != null && finishReason.isNotEmpty)) {
            yield AiChatStreamChunk(
              reasoningContent: reasoningContent,
              content: content,
              toolCallDeltas: toolCallDeltas,
              finishReason: finishReason,
              usage: usage,
            );
          }
        } catch (e) {
          lastError = '$e';
        }
      }

      await for (final chunk
          in response.stream.transform(utf8.decoder).timeout(timeout)) {
        if (cancelToken?.isCompleted == true) {
          cancelled = true;
          break;
        }
        if (streamDone) break;
        buffer += chunk;
        while (true) {
          final newlineIdx = buffer.indexOf('\n');
          if (newlineIdx == -1) break;

          final line = buffer.substring(0, newlineIdx).replaceAll('\r', '');
          buffer = buffer.substring(newlineIdx + 1);
          await for (final parsed in processSseLine(line)) {
            yield parsed;
          }
          if (streamDone) break;
        }
      }

      // Some compatible providers close after the final SSE data line without
      // a newline. Process that line too so a final tool delta is not dropped.
      if (!cancelled && !streamDone && buffer.trim().isNotEmpty) {
        await for (final parsed in processSseLine(buffer)) {
          yield parsed;
        }
      }

      if (!cancelled && sawToolCallDelta) {
        final completedCalls = toolCallBuffers.entries.toList()
          ..sort((a, b) => a.key.compareTo(b.key));
        if (malformedToolCallStream ||
            completedCalls.any((entry) => !entry.value.isComplete)) {
          emittedCount++;
          yield AiChatStreamChunk(content: '模型函数调用响应不完整，未生成待确认操作卡，请重试。');
        } else {
          final toolCalls = completedCalls
              .map((entry) => entry.value.toFunctionCall())
              .whereType<AiChatFunctionCall>()
              .toList(growable: false);
          if (toolCalls.isNotEmpty) {
            emittedCount++;
            yield AiChatStreamChunk(toolCalls: toolCalls);
          }
        }
      }

      final completedUsage = streamUsage;
      if (completedUsage != null) {
        final usageSummary = await _recordUsage(
          provider: effective,
          model: model,
          operation: usageOperation,
          usage: completedUsage,
          imageCount: imageCount,
        );
        if (usageSummary != null) {
          yield AiChatStreamChunk(
            usage: completedUsage,
            usageSummary: usageSummary,
          );
        }
      } else if (!cancelled && chunkCount > 0 && emittedCount > 0) {
        final usageSummary = await _recordUsage(
          provider: effective,
          model: model,
          operation: usageOperation,
          imageCount: imageCount,
        );
        if (usageSummary != null) {
          yield AiChatStreamChunk(usageSummary: usageSummary);
        }
      }
      if (!cancelled && (chunkCount == 0 || emittedCount == 0)) {
        throw Exception('未收到有效回复${lastError.isNotEmpty ? ': $lastError' : ''}');
      }
    } finally {
      client.close();
    }
  }

  static Future<String> completeChat({
    required String apiUrl,
    required String apiKey,
    required String model,
    required List<Map<String, dynamic>> messages,
    String provider = 'zhipu',
    double temperature = 0.5,
    int maxTokens = 30,
    Duration timeout = const Duration(seconds: 10),
    String usageOperation = 'title',
  }) async {
    await _ensureAiInteractionAllowed();
    final resolvedUrl = resolveChatUrl(provider, apiUrl);

    final effective = effectiveProvider(provider, apiUrl);
    final bool isNvidiaNim = effective == 'nvidia_nim';
    final bool isMimo = usesMimoChatProtocol(provider, apiUrl);

    final body = <String, dynamic>{
      'model': model,
      'messages': isNvidiaNim ? normalizeMessagesForNim(messages) : messages,
      'temperature': temperature,
    };

    if (isNvidiaNim) {
      body['max_tokens'] = maxTokens;
      if (model.startsWith('deepseek-ai/deepseek-v4')) {
        body['reasoning_effort'] = 'none';
      }
    } else {
      body[isMimo ? 'max_completion_tokens' : 'max_tokens'] = maxTokens;
      body['thinking'] = {'type': 'disabled'};
    }

    final response = await http
        .post(
          Uri.parse(resolvedUrl),
          headers: _headers(apiKey),
          body: jsonEncode(body),
        )
        .timeout(timeout);

    if (response.statusCode != 200) {
      throw Exception(
        '请求失败: ${response.statusCode}\n'
        'URL: $resolvedUrl\n'
        'Model: $model\n'
        'Body: ${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    await _recordUsage(
      provider: effectiveProvider(provider, apiUrl),
      model: model,
      operation: usageOperation,
      usage: AiTokenUsage.fromJson(data['usage']),
    );
    final choices = data['choices'] as List?;
    if (choices == null || choices.isEmpty) {
      throw Exception('API返回数据格式异常');
    }

    final message = choices[0]['message'] as Map<String, dynamic>?;
    return (message?['content'] as String?) ?? '';
  }

  static Future<ChatUsageSummary?> _recordUsage({
    required String provider,
    required String model,
    required String operation,
    AiTokenUsage? usage,
    int imageCount = 0,
  }) async {
    try {
      final record = await AiUsageCostService.recordUsage(
        provider: provider.isEmpty ? 'custom' : provider,
        model: model,
        operation: operation,
        promptTokens: usage?.promptTokens ?? 0,
        completionTokens: usage?.completionTokens ?? 0,
        totalTokens: usage?.totalTokens ?? 0,
        cachedPromptTokens: usage?.cachedPromptTokens ?? 0,
        imageTokens: usage?.imageTokens ?? 0,
        audioTokens: usage?.audioTokens ?? 0,
        videoTokens: usage?.videoTokens ?? 0,
        reasoningTokens: usage?.reasoningTokens ?? 0,
        audioSeconds: usage?.audioSeconds ?? 0,
        imageCount: imageCount,
        usageAvailable: usage != null,
      );
      if (record == null) return null;
      return usageSummaryFromRecord(record);
    } catch (_) {
      // Observability must never turn a successful AI reply into an error.
      return null;
    }
  }

  static Future<List<String>> fetchNvidiaNimModels(String apiKey) async {
    return fetchProviderModels(provider: 'nvidia_nim', apiKey: apiKey);
  }

  static Future<List<String>> fetchProviderModels({
    required String provider,
    required String apiKey,
  }) async {
    final authorized = await MinorModeService.instance.authorizeAction(
      MinorModeAction.llmConfiguration,
    );
    if (!authorized) {
      throw const MinorModeAccessException('未成年人模式下，模型列表获取需要家长身份认证');
    }

    final baseUrl = providerBaseUrls[provider];
    if (baseUrl == null) {
      throw Exception('该服务商暂不支持拉取模型列表');
    }

    final response = await http
        .get(
          Uri.parse('${trimSlash(baseUrl)}/models'),
          headers: _headers(apiKey),
        )
        .timeout(const Duration(seconds: 20));

    if (response.statusCode != 200) {
      throw Exception('拉取模型失败: ${response.statusCode} ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final list = data['data'] as List;

    return list
        .map((e) => e['id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
  }

  static Map<String, String> _headers(String apiKey) => {
    'Content-Type': 'application/json',
    'Authorization': 'Bearer $apiKey',
  };

  static Future<void> _ensureAiInteractionAllowed() async {
    final allowed = await MinorModeService.instance.authorizeAiInteraction();
    if (!allowed) {
      throw const MinorModeAccessException('当前未成年人模式年龄段暂不允许使用高级 AI 功能');
    }
  }
}

class _AiChatFunctionCallBuffer {
  String id = '';
  String name = '';
  String arguments = '';

  bool get isComplete =>
      id.trim().isNotEmpty &&
      name.trim().isNotEmpty &&
      arguments.trim().isNotEmpty;

  AiChatFunctionCall? toFunctionCall() {
    if (!isComplete) return null;
    return AiChatFunctionCall(id: id, name: name, arguments: arguments);
  }
}
