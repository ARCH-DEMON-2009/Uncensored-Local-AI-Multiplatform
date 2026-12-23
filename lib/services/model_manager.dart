import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';

import '../models/ai_model_info.dart';
import '../models/download_state.dart';

/// Manages the model catalog and local file discovery.
/// 
/// This service now focuses on managing the model catalog only.
/// Model downloading and installation is handled remotely —
/// the app connects to a deployed server (e.g., on Render) that
/// hosts the models and provides an API.
class ModelManager extends GetxService {
  final catalog = <AiModelInfo>[].obs;
  
  // ── Download tracking removed — remote only ─────────────
  // Download-related state has been moved to remote server management.

  /// Force all Obx listeners to rebuild.
  void _notifyUI() {}

  /// Load the embedded model catalog from assets.
  /// Models marked with remote URLs point to the deployed server.
  Future<void> _loadCatalog() async {
    try {
      final jsonStr = await rootBundle.loadString('assets/models_catalog.json');
      final list = jsonDecode(jsonStr) as List;
      catalog.value =
          list.map((j) => AiModelInfo.fromJson(j as Map<String, dynamic>)).toList();
    } catch (e) {
      // Catalog couldn't load — will be empty
    }
  }

  /// Scan for downloaded models — no local files in remote-only mode.
  Future<void> scanDownloaded() async {
    // No local models in remote-only mode
    downloadedModels.value = [];
  }

  String getModelPath(AiModelInfo model) => '';
  String getModelPathByFilename(String filename) => '';
  bool isModelDownloaded(AiModelInfo model) => false;

  /// Is this model currently downloading?
  /// Always returns false in remote-only mode.
  bool isDownloading(String filename) => false;

  /// Get the download state for a model (or null).
  /// Always returns null in remote-only mode.
  DownloadState? getDownloadState(String filename) => null;

  /// Download a model — not available in remote-only mode.
  /// The model should be hosted on a remote server (e.g., Render).
  /// Call [loadModel] on [llmService] with the server URL instead.
  Future<void> downloadModel(AiModelInfo model) async {
    // Remote download — model is hosted on deployed server
    // App should connect to the remote server via LlmService.loadModel()
    throw UnsupportedError(
      'Model download is not available in remote mode. '
      'Host the model on a remote server and use LlmService.loadModel() '
      'to connect to it.',
    );
  }

  /// Cancel an active download. No-op in remote mode.
  void cancelDownload(String filename) {}

  /// Delete a downloaded model file — no-op in remote mode.
  Future<void> deleteModel(String filename) async {
    // No local model files in remote-only mode
    downloadedModels.remove(filename);
  }

  /// Move a model file from cache to the models directory — no-op in remote mode.
  Future<void> moveModel(String sourcePath, String filename) async {
    // No local model files in remote-only mode
    if (!downloadedModels.contains(filename)) {
      downloadedModels.add(filename);
    }
  }

  /// Import a model directly from a stream — not available in remote mode.
  Future<void> importModelFromStream({
    required String filename,
    required Stream<List<int>> stream,
    required int totalBytes,
    Function(double)? onProgress,
    bool Function()? checkCancelled,
  }) async {
    throw UnsupportedError(
      'Model import from stream is not available in remote mode. '
      'Use the remote server\'s API to load models.',
    );
  }

  /// Import a model file from external path — not available in remote mode.
  Future<void> importModel(String sourcePath, {Function(double)? onProgress, bool Function()? checkCancelled}) async {
    throw UnsupportedError(
      'Model import from local path is not available in remote mode. '
      'Use the remote server\'s API to load models.',
    );
  }

  /// Add custom model to catalog.
  void addCustomModel(AiModelInfo model) {
    catalog.add(model);
    _persistCustomModels();
  }

  /// Remove a custom model from catalog and persistence.
  void removeCustomModel(String id) {
    catalog.removeWhere((m) => m.id == id);
    _persistCustomModels();
  }

  /// Save all custom models to Hive.
  void _persistCustomModels() {
    final box = Hive.box('models_meta');
    final customList = catalog
        .where((m) => m.isCustom)
        .map((m) => m.toJson())
        .toList();
    box.put('custom_models', customList);
  }

  @override
  void onClose() {
    super.onClose();
  }
}