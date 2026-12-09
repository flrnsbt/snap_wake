import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ai_alarm/core/ml/image_tensor.dart';
import 'package:ai_alarm/core/ml/object_embedding_service.dart';

enum ScanAngleStep { front, freeAngle }

enum AngleGuidance {
  darkFrame,
  holdSteady,
  moveLeft,
  moveRight,
  tiltUp,
  moveHorizontally,
  moveVertically,
  moveToNewAngle,
  angleTooSimilar,
  captured,
}

class AngleEvaluation {
  const AngleEvaluation({
    required this.shouldCapture,
    required this.moveProgress,
    required this.guidance,
  });

  final bool shouldCapture;
  final double moveProgress;
  final AngleGuidance guidance;
}

/// Tracks multi-angle object registration in a deadlock-free 360° manner:
///
/// 1. Captures a steady, well-lit initial anchor shot.
/// 2. Accepts **any** genuinely new angle (left, right, back, top, bottom,
///    or in-place rotation) as soon as it is visually distinct from ALL
///    previously captured shots and the camera settles briefly for a sharp frame.
/// 3. Refuses duplicate/static angles and pitch-dark frames.
class MultiAngleTracker {
  MultiAngleTracker({
    this.gridSize = 24,
    this.minShotInterval = const Duration(milliseconds: 550),
    this.minTranslationShift = 2.0,
    this.minVisualDiff = 7.0,
    this.maxNoveltySimilarity = 0.89,
    this.minSameSceneSimilarity = 0.12,
  });

  final int gridSize;
  final Duration minShotInterval;
  final double minTranslationShift;
  final double minVisualDiff;
  final double maxNoveltySimilarity;
  final double minSameSceneSimilarity;

  final List<Uint8List> _capturedGrids = [];
  Uint8List? _prevGrid;
  Uint8List? _lastShotGrid;
  DateTime _lastShotAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _steadyFrames = 0;

  void reset() {
    _capturedGrids.clear();
    _prevGrid = null;
    _lastShotGrid = null;
    _lastShotAt = DateTime.fromMillisecondsSinceEpoch(0);
    _steadyFrames = 0;
  }

  /// Replaces the tracked shot grids (e.g. after deleting a shot in review)
  /// so subsequent captures still reject already-registered angles.
  void syncCapturedGrids(List<Uint8List> grids) {
    _capturedGrids
      ..clear()
      ..addAll(grids);
    _lastShotGrid = grids.isEmpty ? null : grids.last;
    _prevGrid = _lastShotGrid;
    _steadyFrames = 0;
  }

  /// Evaluates the latest [lumaGrid] (`gridSize * gridSize` grayscale values)
  /// for [shotIndex].
  AngleEvaluation evaluate({
    required int shotIndex,
    required Uint8List lumaGrid,
    required DateTime now,
    List<double>? embedding,
    List<List<double>> existingEmbeddings = const [],
  }) {
    final quality = analyzeLumaGrid(lumaGrid, gridSize: gridSize);
    if (quality.isTooDark) {
      _steadyFrames = 0;
      return const AngleEvaluation(
        shouldCapture: false,
        moveProgress: 0.0,
        guidance: AngleGuidance.darkFrame,
      );
    }

    if (shotIndex <= 0 && _capturedGrids.isEmpty) {
      return _evaluateFrontStep(lumaGrid, now);
    }

    if (now.difference(_lastShotAt) < minShotInterval) {
      _prevGrid = lumaGrid;
      _steadyFrames = 0;
      return AngleEvaluation(
        shouldCapture: false,
        moveProgress: 0.0,
        guidance: _coachingGuidanceForShot(shotIndex),
      );
    }

    final prevFrameGrid = _prevGrid;
    _prevGrid = lumaGrid;

    // Compare against ALL captured shots so returning to a previously scanned
    // angle never produces duplicate captures.
    var minGridDiff = 255.0;
    for (final shotGrid in _capturedGrids) {
      final diff = _meanAbsDiff(shotGrid, lumaGrid);
      if (diff < minGridDiff) minGridDiff = diff;
    }
    if (_capturedGrids.isEmpty && _lastShotGrid != null) {
      minGridDiff = _meanAbsDiff(_lastShotGrid!, lumaGrid);
    }

    var shiftDist = 0.0;
    if (_lastShotGrid != null) {
      final (dx, dy) = _estimateShift(_lastShotGrid!, lumaGrid);
      shiftDist = math.sqrt((dx * dx + dy * dy).toDouble());
    }

    final hasEmbeddings = embedding != null && existingEmbeddings.isNotEmpty;
    var maxSim = 0.0;
    var isEmbeddingNovel = true;
    if (hasEmbeddings) {
      maxSim = ObjectEmbeddingService.maxSimilarityForEmbedding(
        embedding,
        existingEmbeddings,
      );
      isEmbeddingNovel =
          maxSim < maxNoveltySimilarity && maxSim >= minSameSceneSimilarity;
    }

    final hasMinimalVisualChange =
        minGridDiff >= minVisualDiff * 0.55 || shiftDist >= 1.5;
    final isGridDistinct =
        minGridDiff >= minVisualDiff || shiftDist >= minTranslationShift;
    final isDistinctAngle = hasEmbeddings
        ? (isEmbeddingNovel && hasMinimalVisualChange)
        : isGridDistinct;

    if (!isDistinctAngle) {
      _steadyFrames = 0;
      final gridRatio = (minGridDiff / minVisualDiff).clamp(0.0, 1.0);
      final embRatio = hasEmbeddings
          ? ((1.0 - maxSim) / (1.0 - maxNoveltySimilarity)).clamp(0.0, 1.0)
          : gridRatio;
      final progress = (math.min(gridRatio, embRatio) * 0.82).clamp(0.0, 0.82);

      return AngleEvaluation(
        shouldCapture: false,
        moveProgress: progress,
        guidance:
            (hasEmbeddings && maxSim >= maxNoveltySimilarity) ||
                minGridDiff < minVisualDiff * 0.7
            ? AngleGuidance.angleTooSimilar
            : _coachingGuidanceForShot(shotIndex),
      );
    }

    return _commitWhenSteady(lumaGrid, now, prevFrameGrid);
  }

  /// Marks a manually triggered shot so subsequent automatic steps measure
  /// novelty relative to this shot too.
  void recordManualShot(Uint8List lumaGrid, DateTime now) {
    _commitShot(lumaGrid, now);
  }

  AngleEvaluation _evaluateFrontStep(Uint8List lumaGrid, DateTime now) {
    final prev = _prevGrid;
    _prevGrid = lumaGrid;
    if (prev == null) {
      _steadyFrames = 0;
      return const AngleEvaluation(
        shouldCapture: false,
        moveProgress: 0.25,
        guidance: AngleGuidance.holdSteady,
      );
    }

    final (dx, dy) = _estimateShift(prev, lumaGrid);
    final diff = _meanAbsDiff(prev, lumaGrid);
    if (dx.abs() <= 1 && dy.abs() <= 1 && diff <= 14.0) {
      _steadyFrames++;
    } else {
      _steadyFrames = 0;
    }

    if (_steadyFrames >= 2) {
      _commitShot(lumaGrid, now);
      return const AngleEvaluation(
        shouldCapture: true,
        moveProgress: 1.0,
        guidance: AngleGuidance.captured,
      );
    }

    return AngleEvaluation(
      shouldCapture: false,
      moveProgress: (_steadyFrames / 2.0).clamp(0.2, 0.9),
      guidance: AngleGuidance.holdSteady,
    );
  }

  /// Commits once the camera/object settles briefly so the stored photo and
  /// embeddings are crisp rather than motion-blurred.
  AngleEvaluation _commitWhenSteady(
    Uint8List lumaGrid,
    DateTime now,
    Uint8List? prevFrameGrid,
  ) {
    if (prevFrameGrid != null) {
      final (dx, dy) = _estimateShift(prevFrameGrid, lumaGrid);
      final diff = _meanAbsDiff(prevFrameGrid, lumaGrid);
      if (dx.abs() <= 1 && dy.abs() <= 1 && diff <= 12.0) {
        _steadyFrames++;
        final isDeadStill = dx == 0 && dy == 0 && diff <= 8.0;
        if (isDeadStill || _steadyFrames >= 2) {
          _commitShot(lumaGrid, now);
          return const AngleEvaluation(
            shouldCapture: true,
            moveProgress: 1.0,
            guidance: AngleGuidance.captured,
          );
        }
      } else {
        _steadyFrames = 0;
      }
    }
    return const AngleEvaluation(
      shouldCapture: false,
      moveProgress: 0.92,
      guidance: AngleGuidance.holdSteady,
    );
  }

  void _commitShot(Uint8List lumaGrid, DateTime now) {
    _capturedGrids.add(lumaGrid);
    _lastShotGrid = lumaGrid;
    _prevGrid = lumaGrid;
    _lastShotAt = now;
    _steadyFrames = 0;
  }

  AngleGuidance _coachingGuidanceForShot(int shotIndex) {
    return switch (shotIndex % 4) {
      1 => AngleGuidance.moveLeft,
      2 => AngleGuidance.moveRight,
      3 => AngleGuidance.tiltUp,
      _ => AngleGuidance.moveToNewAngle,
    };
  }

  double _meanAbsDiff(Uint8List a, Uint8List b) {
    final len = math.min(a.length, b.length);
    if (len == 0) return 0;
    var sum = 0;
    for (var i = 0; i < len; i++) {
      sum += (a[i] - b[i]).abs();
    }
    return sum / len;
  }

  /// Estimates `(dx, dy)` shift from [from] to [to] on the `gridSize x gridSize`
  /// grid by matching the inner core block across `[-6, +6]` offsets.
  (int, int) _estimateShift(Uint8List from, Uint8List to) {
    const margin = 6;
    const radius = 6;
    if (gridSize <= margin * 2) return (0, 0);

    var bestDx = 0;
    var bestDy = 0;
    var bestSad = 1 << 30;

    for (var dy = -radius; dy <= radius; dy++) {
      for (var dx = -radius; dx <= radius; dx++) {
        var sad = 0;
        for (var y = margin; y < gridSize - margin; y++) {
          final sy = y - dy;
          for (var x = margin; x < gridSize - margin; x++) {
            final sx = x - dx;
            final a = from[sy * gridSize + sx];
            final b = to[y * gridSize + x];
            sad += (a - b).abs();
          }
        }
        if (sad < bestSad ||
            (sad == bestSad &&
                dx.abs() + dy.abs() < bestDx.abs() + bestDy.abs())) {
          bestSad = sad;
          bestDx = dx;
          bestDy = dy;
        }
      }
    }
    return (bestDx, bestDy);
  }
}
