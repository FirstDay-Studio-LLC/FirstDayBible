// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException, PlatformException;
import 'package:material_ui/material_ui.dart' show Rect;
import 'package:share_plus/share_plus.dart';

import 'backup.dart';
import 'zip_file_reader.dart' show maxZipFileBytes;

/// Largest AndBible modules backup the reader can pick (well over 250 MB).
const int maxModuleArchiveBytes = maxZipFileBytes;

/// A file the reader picked, copied into the app's cache folder. Delete it
/// once it has been read.
class PickedFile {
  const PickedFile({required this.path, required this.size});

  final String path;
  final int size;
}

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

  /// Lets the reader pick a large archive (such as an AndBible `.abmd`
  /// modules backup) and copies it into the app's cache folder without
  /// reading it into memory, or returns null if cancelled. Throws
  /// [FormatException] if it is larger than [maxBytes] or the phone is out
  /// of space.
  Future<PickedFile?> openBinaryFileToDisk({
    int maxBytes = maxModuleArchiveBytes,
  });

  /// Free bytes where the app keeps its files, or null if unknown.
  Future<int?> freeSpaceBytes();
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
  Future<PickedFile?> openBinaryFileToDisk({
    int maxBytes = maxModuleArchiveBytes,
  }) async {
    try {
      final picked = await _channel.invokeMapMethod<String, Object?>(
        'openBinaryFileToCache',
        {'maxBytes': maxBytes},
      );
      if (picked == null) return null;
      final path = picked['path'];
      final size = picked['size'];
      if (path is! String || size is! int) {
        throw const FormatException('The file could not be read.');
      }
      return PickedFile(path: path, size: size);
    } on PlatformException catch (e) {
      switch (e.code) {
        case 'TOO_LARGE':
          throw const FormatException(
            'That file is too large (the limit is 512 MB).',
          );
        case 'NO_SPACE':
          throw const FormatException(
            'There is not enough free space on this phone to import it.',
          );
      }
      rethrow;
    }
  }

  @override
  Future<int?> freeSpaceBytes() async {
    try {
      return await _channel.invokeMethod<int>('freeSpaceBytes');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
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
