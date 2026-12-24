// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../settings/settings_store.dart';
import 'ai_client.dart';
import 'ai_provider.dart';

/// Keeps the reader's AI keys.
abstract interface class AiKeyStore {
  Future<String?> read(AiProvider provider);
  Future<void> write(AiProvider provider, String key);
  Future<void> delete(AiProvider provider);
}

/// Keeps the keys in the device's own safe place for passwords (Keychain on
/// iPhone, Keystore on Android), on this device only.
class DeviceAiKeyStore implements AiKeyStore {
  const DeviceAiKeyStore();

  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );

  static String _name(AiProvider provider) => 'ai_key_${provider.name}';

  @override
  Future<String?> read(AiProvider provider) =>
      _storage.read(key: _name(provider));

  @override
  Future<void> write(AiProvider provider, String key) =>
      _storage.write(key: _name(provider), value: key);

  @override
  Future<void> delete(AiProvider provider) =>
      _storage.delete(key: _name(provider));
}

/// Keeps the keys only while the app runs; for tests.
class MemoryAiKeyStore implements AiKeyStore {
  final Map<AiProvider, String> keys = {};

  @override
  Future<String?> read(AiProvider provider) async => keys[provider];

  @override
  Future<void> write(AiProvider provider, String key) async =>
      keys[provider] = key;

  @override
  Future<void> delete(AiProvider provider) async => keys.remove(provider);
}

/// Which AI the reader brought, with its key and model.
class AiAccount extends ChangeNotifier {
  AiAccount(this._settings, this._keys, {this.client = const AiClient()});

  final SettingsStore _settings;
  final AiKeyStore _keys;
  final AiClient client;

  final Map<AiProvider, String> _loaded = {};
  Future<void>? _loading;
  bool _disposed = false;

  /// Reads the saved keys, once.
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    for (final p in AiProvider.values) {
      try {
        final key = await _keys.read(p);
        if (key != null && key.isNotEmpty) _loaded[p] = key;
      } on Object {
        // A key that can't be read any more has to be entered again.
      }
    }
    _tell();
  }

  void _tell() {
    if (!_disposed) notifyListeners();
  }

  bool hasKey(AiProvider provider) => _loaded.containsKey(provider);

  /// The AI that answers; null until the reader brings one.
  AiProvider? get provider {
    final saved = _settings.values[SettingKeys.aiProvider];
    final chosen = AiProvider.values.where((p) => p.name == saved).firstOrNull;
    return chosen != null && hasKey(chosen)
        ? chosen
        : AiProvider.values.where(hasKey).firstOrNull;
  }

  /// Whether AI is left out of the menus.
  bool get hidden => _settings.values[SettingKeys.aiHidden] == 1;

  set hidden(bool value) {
    unawaited(_settings.setInt(SettingKeys.aiHidden, value ? 1 : 0));
    _tell();
  }

  void choose(AiProvider provider) {
    unawaited(_settings.setString(SettingKeys.aiProvider, provider.name));
    _tell();
  }

  Map<String, Object?> get _models {
    final saved = _settings.values[SettingKeys.aiModels];
    if (saved is! String) return {};
    try {
      final json = jsonDecode(saved);
      return json is Map<String, Object?> ? json : {};
    } on FormatException {
      return {};
    }
  }

  String modelOf(AiProvider provider) => switch (_models[provider.name]) {
    final String model when model.isNotEmpty => model,
    _ => provider.defaultModel,
  };

  void setModel(AiProvider provider, String model) {
    unawaited(
      _settings.setString(
        SettingKeys.aiModels,
        jsonEncode({..._models, provider.name: model}),
      ),
    );
    _tell();
  }

  /// The models the reader's key can use.
  Future<List<String>> modelsFor(AiProvider provider) =>
      client.models(provider, _loaded[provider]!);

  /// Checks [key] with the company, then keeps it and uses it. Throws an
  /// [AiException] when it doesn't work.
  Future<void> connect(AiProvider provider, String key) async {
    final models = await client.models(provider, key);
    try {
      await _keys.write(provider, key);
    } on Object {
      throw const AiException("This device couldn't store the key safely.");
    }
    _loaded[provider] = key;
    // A company retires models: use one the key has.
    if (models.isNotEmpty &&
        !models.contains(modelOf(provider)) &&
        !modelOf(provider).endsWith('-latest')) {
      setModel(
        provider,
        models.contains(provider.defaultModel)
            ? provider.defaultModel
            : models.first,
      );
    }
    choose(provider);
  }

  /// Forgets the key.
  Future<void> disconnect(AiProvider provider) async {
    await _keys.delete(provider);
    _loaded.remove(provider);
    _tell();
  }

  Stream<String> ask({
    required String instructions,
    required List<AiMessage> conversation,
  }) {
    final p = provider!;
    return client.ask(
      p,
      key: _loaded[p]!,
      model: modelOf(p),
      instructions: instructions,
      conversation: conversation,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
