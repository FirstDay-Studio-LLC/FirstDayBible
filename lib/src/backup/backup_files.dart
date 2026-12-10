// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException, PlatformException;
import 'package:material_ui/material_ui.dart' show Rect;
import 'package:share_plus/share_plus.dart';

import 'backup.dart';

/// Saves, shares and reads backup files through the phone's own file picker
/// and share sheet.
abstract interface class BackupFileIO {
  /// Lets the reader choose where to save [content] as [fileName] (local
  /// storage, iCloud Drive, Google Drive, etc.). Returns false if cancelled.
  Future<bool> saveTextFile(
    String content, {
    required String fileName,
    Rect? origin,
  });

  /// Hands [content] as [fileName] to the phone's share sheet.
  Future<void> shareTextFile(
    String content, {
    required String fileName,
    Rect? origin,
  });

  /// Lets the reader pick a backup file and reads its text, or returns null
  /// if cancelled. Throws [FormatException] if the file is larger than
  /// [maxBytes].
  Future<String?> openTextFile({int maxBytes = maxBackupFileLength});

  /// Lets the reader pick a binary backup archive (such as an AndBible `.abdb`
  /// file) and reads its bytes, or returns null if cancelled. Throws
  /// [FormatException] if the file is larger than [maxBytes].
  Future<Uint8List?> openBinaryFile({int maxBytes = maxBackupFileLength});
}

/// Uses Android's Storage Access Framework / iOS's document picker to save
/// and open backup files, and the phone's share sheet to share them.
class DeviceBackupFileIO implements BackupFileIO {
  const DeviceBackupFileIO();

  static const MethodChannel _channel = MethodChannel(
    'app.firstdaystudio.bible/files',
  );

  @override
  Future<bool> saveTextFile(
    String content, {
    required String fileName,
    Rect? origin,
  }) async {
    try {
      final saved = await _channel.invokeMethod<bool>('saveTextFile', {
        'fileName': fileName,
        'content': content,
      });
      return saved ?? false;
    } on MissingPluginException {
      await shareTextFile(content, fileName: fileName, origin: origin);
      return true;
    }
  }

  @override
  Future<void> shareTextFile(
    String content, {
    required String fileName,
    Rect? origin,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            Uint8List.fromList(utf8.encode(content)),
            mimeType: 'application/json',
          ),
        ],
        fileNameOverrides: [fileName],
        sharePositionOrigin: origin,
      ),
    );
  }

  @override
  Future<String?> openTextFile({int maxBytes = maxBackupFileLength}) async {
    try {
      return await _channel.invokeMethod<String>('openTextFile', {
        'maxBytes': maxBytes,
      });
    } on PlatformException catch (e) {
      if (e.code == 'TOO_LARGE') {
        throw const FormatException('Backup file is too large');
      }
      rethrow;
    }
  }

  @override
  Future<Uint8List?> openBinaryFile({
    int maxBytes = maxBackupFileLength,
  }) async {
    try {
      return await _channel.invokeMethod<Uint8List>('openBinaryFile', {
        'maxBytes': maxBytes,
      });
    } on PlatformException catch (e) {
      if (e.code == 'TOO_LARGE') {
        throw const FormatException('Backup file is too large');
      }
      rethrow;
    }
  }
}
