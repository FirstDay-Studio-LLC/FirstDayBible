// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'andbible_import.dart';
import 'backup.dart';

/// What kind of file the reader picked with Import backup.
enum ImportFileKind {
  /// A FirstDay Bible backup (`.fdbak.json`).
  firstDayBackup,

  /// A ZIP backup of bookmarks, notes, study pads and reading plans.
  notesArchive,

  /// A ZIP backup of SWORD modules (Bibles, commentaries, dictionaries).
  modulesArchive,
}

/// Bytes read from the start of a file to tell its kind.
const int _headBytes = 64;

/// Tells what kind of backup [bytes] holds. Throws [FormatException] with a
/// message the reader can be shown if it is none of them.
ImportFileKind detectImportFileKind(Uint8List bytes) {
  final head = bytes.length > _headBytes
      ? Uint8List.sublistView(bytes, 0, _headBytes)
      : bytes;
  if (_isZip(head)) return _archiveKind(detectAndBibleBackupKind(bytes));
  if (_isJsonObject(head)) return ImportFileKind.firstDayBackup;
  throw const FormatException(unknownBackupArchiveMessage);
}

/// Like [detectImportFileKind] for a file on disk at [path], reading only its
/// first bytes and, for a ZIP archive, its manifest. Synchronous: run it on a
/// background isolate.
ImportFileKind detectImportFileKindInFile(String path) {
  final Uint8List head;
  try {
    final file = File(path).openSync();
    try {
      head = file.readSync(_headBytes);
    } finally {
      file.closeSync();
    }
  } on FileSystemException {
    throw const FormatException('The file could not be read.');
  }
  if (_isZip(head)) return _archiveKind(detectAndBibleBackupKindInFile(path));
  if (_isJsonObject(head)) return ImportFileKind.firstDayBackup;
  throw const FormatException(unknownBackupArchiveMessage);
}

/// Runs [detectImportFileKindInFile] on a background isolate.
Future<ImportFileKind> detectImportFileKindInFileInBackground(String path) =>
    Isolate.run(() => detectImportFileKindInFile(path));

ImportFileKind _archiveKind(AndBibleBackupKind kind) => switch (kind) {
  AndBibleBackupKind.database => ImportFileKind.notesArchive,
  AndBibleBackupKind.modules => ImportFileKind.modulesArchive,
};

/// A ZIP archive starts with a local file header (`PK\x03\x04`), or with the
/// end-of-central-directory record (`PK\x05\x06`) when it is empty.
bool _isZip(List<int> head) =>
    head.length >= 4 &&
    head[0] == 0x50 &&
    head[1] == 0x4B &&
    ((head[2] == 0x03 && head[3] == 0x04) ||
        (head[2] == 0x05 && head[3] == 0x06));

/// A FirstDay backup is a JSON object: `{` after an optional UTF-8 byte order
/// mark and white space.
bool _isJsonObject(List<int> head) {
  var i = 0;
  if (head.length >= 3 &&
      head[0] == 0xEF &&
      head[1] == 0xBB &&
      head[2] == 0xBF) {
    i = 3;
  }
  while (i < head.length &&
      (head[i] == 0x20 ||
          head[i] == 0x09 ||
          head[i] == 0x0A ||
          head[i] == 0x0D)) {
    i++;
  }
  return i < head.length && head[i] == 0x7B;
}

/// Reads a FirstDay Bible backup from the raw bytes of a picked file. Throws
/// [FormatException] with a message the reader can be shown.
Backup readBackupBytes(Uint8List bytes) {
  if (bytes.length > maxBackupFileLength) {
    throw const FormatException('Backup file is too large');
  }
  final String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    throw const FormatException('Not a FirstDay Bible backup file');
  }
  return readBackup(text.startsWith('\uFEFF') ? text.substring(1) : text);
}
