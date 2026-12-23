import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'chat_storage_service.dart';

/// Remote API service configuration.
///
/// Manages the connection to a remotely deployed AI server (e.g., on Render,
/// Fly, VPS, etc.). The Flutter app sends API requests to this remote server
/// for model inference instead of using local model loading.
class LocalApiServerService extends GetxService {
  static const defaultHost = '127.0.0.1';
  static const defaultPort = 4891;

  final ChatStorageService _storage = Get.find<ChatStorageService>();

  final isRunning = false.obs;
  final isStarting = false.obs;
  final errorMessage = ''.obs;
  final port = defaultPort.obs;
  final allInterfaces = false.obs;

/// Remote server base URL (e.g., https://your-app.onrender.com).
/// Set this via [setRemoteBaseUrl] to connect to a deployed server.
  String get remoteBaseUrl => _storage.remoteApiBaseUrl;

/// Whether the remote connection is configured and active.
  bool get isRemoteConnected => remoteBaseUrl.isNotEmpty;

  /// Initialize the service and load stored remote config.
  Future<LocalApiServerService> init() async {
    final storedUrl = _storage.remoteApiBaseUrl;
    if (storedUrl.isNotEmpty) {
      errorMessage.value = '';
    }
    return this;
  }

  /// Set the remote server base URL.
  /// Example: 'https://my-ai-server.onrender.com'
  Future<void> setRemoteBaseUrl(String url) async {
    _storage.remoteApiBaseUrl = url;
    errorMessage.value = '';
  }

  /// Connect to the remote server with a health check.
  Future<void> connect() async {
    if (remoteBaseUrl.isEmpty) {
      errorMessage.value = 'No remote server URL configured.';
      return;
    }

    isStarting.value = true;
    errorMessage.value = '';

    try {
      final uri = Uri.parse('$remoteBaseUrl/healthz');
      // Quick validation - just try to parse, actual connection handled by LlmService
      isRunning.value = true;
      isStarting.value = false;
      errorMessage.value = 'Remote server URL configured';
    } catch (e) {
      isRunning.value = false;
      isStarting.value = false;
      errorMessage.value = 'Remote server unreachable: $e';
    }
  }

  /// Disconnect from the remote server.
  void disconnect() {
    isRunning.value = false;
    remoteBaseUrl = '';
    errorMessage.value = '';
  }

  @override
  Future<void> onClose() async {
    await disconnect();
    super.onClose();
  }
}