// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../bible/bible_text.dart';
import '../bible/reference.dart';
import 'share_card.dart';
import 'share_content.dart';

/// Hands a finished image to the phone's share sheet.
abstract interface class ImageSharer {
  /// Shares [png] as [fileName] with [text]. [origin] is where the share
  /// button is, which iPads need to place the share popover.
  Future<void> share(
    Uint8List png, {
    required String fileName,
    required String text,
    Rect? origin,
  });
}

/// Shares through the phone's own share sheet. Nothing is uploaded by the
/// app: the person picks where the image goes.
class DeviceImageSharer implements ImageSharer {
  const DeviceImageSharer();

  @override
  Future<void> share(
    Uint8List png, {
    required String fileName,
    required String text,
    Rect? origin,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(png, mimeType: 'image/png')],
        fileNameOverrides: [fileName],
        text: text,
        sharePositionOrigin: origin,
      ),
    );
  }
}

/// Draws the widget under [boundary] as a PNG at [scale] image pixels per
/// logical pixel.
Future<Uint8List> captureBoundary(
  RenderRepaintBoundary boundary, {
  double scale = shareImageScale,
}) async {
  final image = await boundary.toImage(pixelRatio: scale);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('The image could not be made');
    return data.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// Shows the image before it is shared, with a choice of colors and, for
/// verses, how many verses to include.
class SharePreviewPage extends StatefulWidget {
  /// Shares the day's reading or other fixed content.
  const SharePreviewPage({
    super.key,
    required ShareContent this.content,
    this.sharer = const DeviceImageSharer(),
  }) : bible = null,
       ref = null;

  /// Shares [ref] from [bible], and lets the person add following verses
  /// of the same chapter.
  const SharePreviewPage.verse({
    super.key,
    required BibleText this.bible,
    required VerseRef this.ref,
    this.sharer = const DeviceImageSharer(),
  }) : content = null;

  final ShareContent? content;
  final BibleText? bible;
  final VerseRef? ref;
  final ImageSharer sharer;

  @override
  State<SharePreviewPage> createState() => _SharePreviewPageState();
}

class _SharePreviewPageState extends State<SharePreviewPage> {
  final GlobalKey _boundary = GlobalKey();
  final GlobalKey _shareButton = GlobalKey();
  ShareCardStyle _style = ShareCardStyle.accent;
  late int _last = widget.ref?.verse ?? 0;
  bool _busy = false;

  ShareContent? get _content {
    if (widget.content case final c?) return c;
    final bible = widget.bible!;
    final ref = widget.ref!;
    return verseShareFor(
      bible,
      ref.book,
      ref.chapter,
      first: ref.verse,
      last: _last,
    );
  }

  /// Verse numbers of the chapter from the first shared verse on, as far
  /// as one image can go.
  List<int> get _reachable {
    final bible = widget.bible;
    final ref = widget.ref;
    if (bible == null || ref == null) return const [];
    final end = lastShareableVerse(bible, ref.book, ref.chapter, ref.verse);
    return [
      for (final v in bible.verses(ref.book, ref.chapter))
        if (v.first >= ref.verse && v.first <= end) v.first,
    ];
  }

  Future<void> _share(ShareContent content) async {
    final boundary = _boundary.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) return;
    final button = _shareButton.currentContext?.findRenderObject();
    final origin = button is RenderBox && button.hasSize
        ? button.localToGlobal(Offset.zero) & button.size
        : null;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final png = await captureBoundary(boundary);
      await widget.sharer.share(
        png,
        fileName: content.fileName,
        text: content.message,
        origin: origin,
      );
    } on Object {
      messenger.showSnackBar(
        const SnackBar(content: Text('The image could not be shared.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = _content;
    final reachable = _reachable;
    final at = reachable.indexOf(_last);
    return Scaffold(
      appBar: AppBar(title: const Text('Share as image')),
      body: content == null
          ? const Center(child: Text('This verse could not be found.'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: RepaintBoundary(
                      key: _boundary,
                      child: ShareCard(content: content, style: _style),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (reachable.length > 1)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        key: const ValueKey('share-fewer-verses'),
                        tooltip: 'One verse fewer',
                        onPressed: at > 0
                            ? () => setState(() => _last = reachable[at - 1])
                            : null,
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      Flexible(
                        child: Text(
                          at + 1 == 1 ? '1 verse' : '${at + 1} verses',
                          key: const ValueKey('share-verse-count'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('share-more-verses'),
                        tooltip: 'One verse more',
                        onPressed: at >= 0 && at + 1 < reachable.length
                            ? () => setState(() => _last = reachable[at + 1])
                            : null,
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                Center(
                  child: SegmentedButton<ShareCardStyle>(
                    segments: [
                      for (final style in ShareCardStyle.values)
                        ButtonSegment(value: style, label: Text(style.label)),
                    ],
                    selected: {_style},
                    onSelectionChanged: (s) => setState(() => _style = s.first),
                  ),
                ),
                const SizedBox(height: 24),
                Center(
                  child: FilledButton.icon(
                    key: _shareButton,
                    onPressed: _busy ? null : () => _share(content),
                    icon: const Icon(Icons.share),
                    label: const Text('Share'),
                  ),
                ),
              ],
            ),
    );
  }
}
