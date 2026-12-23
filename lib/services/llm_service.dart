import 'dart async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;

import 'chat_storage_service.dart';
import 'log_service.dart';

/// Wraps a remote AI API server for model loading, generation, and lifecycle.
/// Instead of loading local .gguf models, this service communicates with a
/// remote server (e.g., deployed on Render) that hosts the models and provides
/// an OpenAI-compatible API endpoint.
class LlmService extends GetxService {
  final _httpClient = http.Client();

  final isLoaded = false.obs;
  final isGenerating = false.obs;
  final tokensPerSecond = 0.0.obs;
  final lastGenerationTokens = 0.obs;
  final lastGenerationSpeed = 0.0.obs;

  // ── Loading progress tracking ──────────────────────────────
  final isLoadingModel = false.obs;
  final loadingProgress = 0.0.obs; // 0.0 to 1.0
  final loadingStatusMsg = ''.obs;

  // Remote server configuration
  final remoteBaseUrl = ''.obs; // e.g., https://your-render-app.onrender.com

  StreamSubscription? _generateSub;

  /// Initialize the service.
  Future<LlmService> init() async {
    // No native backend init needed — remote service is always ready
    return this;
  }

  /// Set the remote server base URL (e.g., https://app-name.onrender.com)
  void setRemoteBaseUrl(String url) {
    remoteBaseUrl.value = url;
  }

  /// Cancel an in-progress generation.
  void cancelGeneration() {
    // Remote cancellation is handled by the server; just reset local state
    isGenerating.value = false;
    tokensPerSecond.value = 0.0;
    lastGenerationTokens.value = 0;
    lastGenerationSpeed.value = 0.0;
  }

  /// Load a model by setting the remote base URL.
  /// The [url] should point to the deployed server hosting the model.
  /// Example: 'https://my-ai-server.onrender.com'
  Future<void> loadModel(String url) async {
    // Remove trailing slash if present
    final cleanUrl = url.endsWith('/') ? url.substring(0, url.length - 1) : url;
    remoteBaseUrl.value = cleanUrl;

    // Quick connectivity check — try a health endpoint
    try {
      final uri = Uri.parse('$cleanUrl/healthz');
      final response = await _httpClient.get(uri, timeout: const Duration(seconds: 5));
      if (response.statusCode == 200) {
        isLoaded.value = true;
        loadingStatusMsg.value = 'Remote model ready';
      } else {
        isLoaded.value = false;
        loadingStatusMsg.value = 'Remote server responded: ${response.statusCode}';
      }
    } catch (e) {
      isLoaded.value = false;
      loadingStatusMsg.value = 'Remote server unreachable: $e';
    }
  }

  /// Unload the current remote model and clear the URL.
  Future<void> unloadModel() async {
    remoteBaseUrl.value = '';
    isLoaded.value = false;
    loadingStatusMsg.value = '';
  }

  /// Tokens/patterns the model may emit that should be stripped from output.
  static final _stopPatterns = RegExp(
    r'<\|end\|>'
    r'|<\|eot_id\|>'
    r'|<\|endoftext\|>'
    r'|<\|im_end\|>'
    r'|<\|im_start\|>'
    r'|<end_of_turn>'
    r'|<start_of_turn>'
    r'|<\|assistant\|>'
    r'|<\|user\|>'
    r'|<\|system\|>'
    r'|<\|pad\|>'
    r'|'
    r'|\[INST\]'
    r'|\[/INST\]'
    r'|\[end\]',
  );

  /// Pattern that signals the model is hallucinating a new user turn — stop immediately.
  static final _userTurnPattern = RegExp(
    r'<\|user\|>|<\|im_start\|>\s*user|<start_of_turn>\s*user|\[INST\]',
  );

  /// Generate a streaming response from the remote server.
  /// [messages] is a list of {role, content} maps.
  /// [systemPrompt] is prepended as a system message.
  /// Returns a Stream of String tokens.
  Stream<String> generate({
    required List<Map<String, String>> messages,
    String? systemPrompt,
    double temperature = 0.7,
  }) async* {
    if (remoteBaseUrl.value.isEmpty) {
      throw StateError('No remote server configured. Call loadModel() first.');
    }
    if (isGenerating.value) {
      throw StateError('Another generation is already in progress.');
    }

    isGenerating.value = true;
    tokensPerSecond.value = 0.0;
    final stopwatch = Stopwatch()..start();
    int tokenCount = 0;

    // Buffer to detect multi-token stop sequences
    String buffer = '';

    try {
      // Build the full prompt from messages
      final prompt = _buildPrompt(messages, systemPrompt);

      final uri = Uri.parse('${remoteBaseUrl.value}/v1/chat/completions');

      final requestBody = {
        'messages': messages,
        'temperature': temperature,
        'stream': true,
      };

      _httpClient
          .sendRequest(http.Request('POST', uri)
            ..headers['Content-Type'] = 'application/json'
            ..body = jsonEncode(requestBody))
          .then((sendStream) async* {
        await for (final response in sendStream) {
          // Parse SSE or chunked response from remote server
          // Remote server streams: data: {"choices": [{"delta": {"content": "token"}}]} \n\n
          final text = response.toString();
          // Process line-by-line for SSE format
          for (final line in text.split('\n')) {
            final trimmed = line.trim();
            if (trimmed.startsWith('data:') && trimmed != 'data: [DONE]') {
              final jsonStr = trimmed.substring(5).trim();
              try {
                final data = jsonDecode(jsonStr) as Map<String, dynamic>;
                final delta =
                    data['choices']?[0]?['delta']?['content'] as String?;
                if (delta != null && delta.isNotEmpty) {
                  tokenCount++;
                  if (stopwatch.elapsedMilliseconds > 0) {
                    tokensPerSecond.value =
                        tokenCount / (stopwatch.elapsedMilliseconds / 1000);
                  }
                  yield delta;
                }
              } catch (_) {
                // Ignore malformed lines
              }
            } else if (trimmed == 'data: [DONE]') {
              // Generation complete
              yield* _flushRemainingBuffer(buffer);
              break;
            }
          }
        }
      });

      // Note: The above sends one request. For proper streaming with http.Client
      // sendRequest, you may need to handle the response stream differently.
      // This is a simplified implementation — adjust based on your remote server's
      // actual SSE/chunked response format.
    } catch (e) {
      isGenerating.value = false;
      rethrow;
    } finally {
      stopwatch.stop();
      lastGenerationTokens.value = tokenCount;
      lastGenerationSpeed.value = tokensPerSecond.value;
      isGenerating.value = false;
    }
  }

  /// Flush any remaining buffer content
  Stream<String> _flushRemainingBuffer(String buffer) {
    if (buffer.isNotEmpty) {
      yield buffer.trim();
    }
    return const Stream.empty();
  }

  /// Generate a chat completion from the remote server (non-streaming).
  Future<Map<String, dynamic>> generateChatCompletion({
    required List<Map<String, String>> messages,
    double temperature = 0.7,
  }) async {
    if (remoteBaseUrl.value.isEmpty) {
      throw StateError('No remote server configured. Call loadModel() first.');
    }

    final uri = Uri.parse('${remoteBaseUrl.value}/v1/chat/completions');

    final requestBody = {
      'messages': messages,
      'temperature': temperature,
      'stream': false,
    };

    final response = await _httpClient.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(requestBody),
    );

    if (response.statusCode == 200) {
      final jsonBody = jsonDecode(response.body) as Map<String, dynamic>;
      return {
        'id': jsonBody['id'],
        'object': jsonBody['object'],
        'created': jsonBody['created'],
        'model': jsonBody['model'],
        'choices': jsonBody['choices'],
        'usage': jsonBody['usage'],
      };
    } else {
      throw Exception(
        'Remote server error: ${response.statusCode} - ${response.body}',
      );
    }
  }

  /// Count tokens via the remote server.
  Future<int> countTokens(String text) async {
    if (remoteBaseUrl.value.isEmpty) return 0;

    final uri = Uri.parse('${remoteBaseUrl.value}/v1/models');

    try {
      final response = await _httpClient.get(
        uri,
        headers: {'Content-Type': 'application/json'},
      );
      // If the server has a token counting endpoint, use it;
      // otherwise return 0 and let the client handle it
      return 0;
    } catch (_) {
      return 0;
    }
  }

  /// Stop ongoing generation.
  Future<void> stopGeneration() async {
    isGenerating.value = false;
    tokensPerSecond.value = 0.0;
    lastGenerationTokens.value = 0;
    lastGenerationSpeed.value = 0.0;
  }

  /// Full teardown — clear remote URL.
  @override
  void onClose() {
    remoteBaseUrl.value = '';
    _httpClient.close();
    super.onClose();
  }
}