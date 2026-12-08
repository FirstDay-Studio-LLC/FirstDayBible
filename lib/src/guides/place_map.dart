// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'chapter_guide.dart';

/// A rectangle of latitude and longitude, in degrees.
@immutable
class MapBounds {
  const MapBounds({
    required this.south,
    required this.north,
    required this.west,
    required this.east,
  }) : assert(south < north),
       assert(west < east);

  /// Bounds around [places] with a margin, widened so the map is neither
  /// very tall nor very wide. [places] must not be empty.
  factory MapBounds.around(List<GuidePlace> places) {
    if (places.isEmpty) throw ArgumentError.value(places, 'places');
    var south = places.first.latitude;
    var north = south;
    var west = places.first.longitude;
    var east = west;
    for (final p in places) {
      south = math.min(south, p.latitude);
      north = math.max(north, p.latitude);
      west = math.min(west, p.longitude);
      east = math.max(east, p.longitude);
    }
    var latSpan = math.max(north - south, minSpan) * 1.3;
    var lonSpan = math.max(east - west, minSpan) * 1.3;
    final midLat = (south + north) / 2;
    final midLon = (west + east) / 2;
    final scale = math.cos(midLat * math.pi / 180).abs().clamp(0.2, 1.0);
    // Ground width over height; keep it between 3:4 and 16:10.
    final aspect = lonSpan * scale / latSpan;
    if (aspect < 0.75) lonSpan = 0.75 * latSpan / scale;
    if (aspect > 1.6) latSpan = lonSpan * scale / 1.6;
    return MapBounds(
      south: math.max(-90, midLat - latSpan / 2),
      north: math.min(90, midLat + latSpan / 2),
      west: math.max(-180, midLon - lonSpan / 2),
      east: math.min(180, midLon + lonSpan / 2),
    );
  }

  /// Smallest span shown, in degrees, so one place is not zoomed in to a
  /// single street.
  static const double minSpan = 1.0;

  final double south;
  final double north;
  final double west;
  final double east;

  /// Width over height as it looks on the ground.
  double get aspectRatio {
    final midLat = (south + north) / 2;
    final scale = math.cos(midLat * math.pi / 180).abs().clamp(0.2, 1.0);
    return (east - west) * scale / (north - south);
  }

  bool contains(GuidePlace place) =>
      place.latitude >= south &&
      place.latitude <= north &&
      place.longitude >= west &&
      place.longitude <= east;

  /// Where [place] falls in a map of [size].
  Offset project(GuidePlace place, Size size) => Offset(
    (place.longitude - west) / (east - west) * size.width,
    (north - place.latitude) / (north - south) * size.height,
  );
}

/// A map picture bundled with the app, and the area it shows.
///
/// The picture must use the same simple projection as [MapBounds.project]
/// (longitude and latitude spaced evenly).
@immutable
class BaseMap {
  const BaseMap({required this.asset, required this.bounds});

  /// Asset path of the picture.
  final String asset;

  final MapBounds bounds;
}

/// Map pictures bundled with the app.
///
/// Empty for now: until one is added, maps show the places on a plain
/// grid of latitude and longitude. Pictures must be public domain or openly
/// licensed and credited in docs/ROADMAP.md.
const List<BaseMap> bundledBaseMaps = [];

/// The places of a reading on a map: on a bundled map picture that covers
/// them all, or else on a plain grid.
class PlaceMap extends StatelessWidget {
  const PlaceMap({
    super.key,
    required this.places,
    this.baseMaps = bundledBaseMaps,
  });

  final List<GuidePlace> places;
  final List<BaseMap> baseMaps;

  /// The first of [baseMaps] that shows every place, if any.
  BaseMap? get baseMap {
    for (final m in baseMaps) {
      if (places.every(m.bounds.contains)) return m;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (places.isEmpty) return const SizedBox.shrink();
    final base = baseMap;
    final bounds = base?.bounds ?? MapBounds.around(places);
    final scheme = Theme.of(context).colorScheme;
    final names = places.map((p) => p.name).toSet().join(', ');
    return Semantics(
      label: 'Map of $names',
      image: true,
      child: ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AspectRatio(
            aspectRatio: bounds.aspectRatio.clamp(0.75, 1.6),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (base != null)
                  Image.asset(base.asset, fit: BoxFit.fill)
                else
                  ColoredBox(color: scheme.surfaceContainerHighest),
                CustomPaint(
                  painter: _PlacePainter(
                    places: places,
                    bounds: bounds,
                    drawGrid: base == null,
                    dotColor: scheme.primary,
                    gridColor: scheme.outlineVariant,
                    textStyle: Theme.of(context).textTheme.labelMedium!
                        .copyWith(color: scheme.onSurface),
                    haloColor: scheme.surface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlacePainter extends CustomPainter {
  _PlacePainter({
    required this.places,
    required this.bounds,
    required this.drawGrid,
    required this.dotColor,
    required this.gridColor,
    required this.textStyle,
    required this.haloColor,
  });

  final List<GuidePlace> places;
  final MapBounds bounds;
  final bool drawGrid;
  final Color dotColor;
  final Color gridColor;
  final TextStyle textStyle;
  final Color haloColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (drawGrid) _paintGrid(canvas, size);
    final dot = Paint()..color = dotColor;
    final halo = Paint()..color = haloColor;
    final drawn = <String>{};
    for (final place in places) {
      // A place named twice in a reading is drawn once.
      if (!drawn.add('${place.name}|${place.latitude}|${place.longitude}')) {
        continue;
      }
      final at = bounds.project(place, size);
      canvas
        ..drawCircle(at, 6, halo)
        ..drawCircle(at, 4.5, dot);
      final label = TextPainter(
        text: TextSpan(text: place.name, style: textStyle),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: size.width / 2);
      // Put the name on the side with more room.
      final left = at.dx > size.width * 0.6;
      final offset = Offset(
        left ? at.dx - 9 - label.width : at.dx + 9,
        at.dy - label.height / 2,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (offset & label.size).inflate(2),
          const Radius.circular(3),
        ),
        Paint()..color = haloColor.withValues(alpha: 0.8),
      );
      label.paint(canvas, offset);
    }
  }

  void _paintGrid(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    final span = math.max(
      bounds.north - bounds.south,
      bounds.east - bounds.west,
    );
    final step = span <= 8 ? 1.0 : (span <= 40 ? 5.0 : 10.0);
    for (
      var lat = (bounds.south / step).ceil() * step;
      lat <= bounds.north;
      lat += step
    ) {
      final y =
          (bounds.north - lat) / (bounds.north - bounds.south) * size.height;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    for (
      var lon = (bounds.west / step).ceil() * step;
      lon <= bounds.east;
      lon += step
    ) {
      final x = (lon - bounds.west) / (bounds.east - bounds.west) * size.width;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_PlacePainter old) =>
      old.places != places ||
      old.bounds != bounds ||
      old.drawGrid != drawGrid ||
      old.dotColor != dotColor ||
      old.gridColor != gridColor ||
      old.textStyle != textStyle ||
      old.haloColor != haloColor;
}
