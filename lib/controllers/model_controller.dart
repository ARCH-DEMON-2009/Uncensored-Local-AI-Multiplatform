import 'dart async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../models/ai_model_info.dart';
import '../services/llm_service.dart';
import '../services/chat_storage_service.dart';
import '../services/model_manager.dart';

class ModelController extends GetxController {
  final ModelManager _manager = Get.find<ModelManager>();
  final LlmService _llm = Get.find<LlmService>();
  final ChatStorageService _storage = Get.find<ChatStorageService>();

  final selectedModelFilename = RxnString();
  final loadingModelFilename = RxnString();
  final isLoadingModel = false.obs;
  final loadingStatusMsg = ''.obs;
  final loadingProgress = 0.0.obs;
  final loadError = ''.obs;

  List<AiModelInfo> get catalog => _manager.catalog;
  bool get isModelLoaded => _llm.isLoaded.value;
  String get remoteBaseUrl => _llm.remoteBaseUrl.value;

  @override
  void onInit() {
    super.onInit();
    final lastId = _storage.lastModelId;
    if (lastId.isNotEmpty) {
      selectedModelFilename.value = lastId;
    }

    ever(_llm.loadingProgress, (double progress) {
      loadingProgress.value = progress;
    });
    ever(_llm.loadingStatusMsg, (String msg) {
      if (msg.isNotEmpty) {
        loadingStatusMsg.value = msg;
      }
    });
  }

  Future<void> connectToRemote(String url) async {
    await _llm.loadModel(url);
    isLoaded.value = _llm.isLoaded.value;
    loadingStatusMsg.value = _llm.loadingStatusMsg.value;
    if (_llm.isLoaded.value) {
      selectedModelFilename.value = url;
      _storage.lastModelId = url;
    }
  }

  Future<void> unloadCurrentModel() async {
    await _llm.unloadModel();
    isLoaded.value = false;
    selectedModelFilename.value = null;
    loadingStatusMsg.value = '';
    loadingProgress.value = 0.0;
  }

  AiModelInfo? getModelInfo(String filename) {
    try {
      return catalog.firstWhere((m) => m.filename == filename);
    } catch (_) {
      return null;
    }
  }

  Future<void> clearCache() async {
    try {
      Get.snackbar(
        'Cache Cleared',
        'No local cache in remote mode.',
        snackPosition: SnackPosition.BOTTOM,
      );
    } catch (e) {
      Get.snackbar(
        'Clear Failed',
        e.toString(),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }
}