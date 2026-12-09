import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ai_alarm/core/ml/object_embedding_service.dart';

enum ScanAngleStep { front, sideFirst, sideSecond, topTilt }

enum AngleGuidance {
  darkFrame,
  holdSteady,
  moveLeft,
  moveRight,
  tiltUp,
  moveHorizontally,
  moveVertically,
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

/// Verifies that the user performs the expected physical camera/object movement
/// and reaches a visually distinct angle before advancing multi-angle scan
/// registration.
class MultiAngleTracker {
  MultiAngleTracker({
    this.gridSize = 24,
    this.minShotInterval = const Duration(milliseconds: 700),
    this.minHorizontalShift = 2.5,
    this.minOppositeShift = 3.0,
    this.minVerticalShift = 2.5,
    this.minVisualDiff = 8.0,
    this.maxNoveltySimilarity = 0.88,
    this.minSameSceneSimilarity = 0.05,
    this.rotationVisualDiff = 14.0,
  });

  final int gridSize;
  final Duration minShotInterval;
  final double minHorizontalShift;
  final double minOppositeShift;
  final double minVerticalShift;
  final double minVisualDiff;
  final double maxNoveltySimilarity;
  final double minSameSceneSimilarity;

  /// Mean absolute luma difference (vs the previous shot) that counts as a
  /// genuinely different view even when the camera barely translated —
  /// rotating or tilting the object changes its appearance without moving
  /// the frame, which pure shift tracking cannot detect.
  final double rotationVisualDiff;

  Uint8List? _prevGrid;
  Uint8List? _anchorGrid;
  Uint8List? _lastShotGrid;
  DateTime _lastShotAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _steadyFrames = 0;
  int _cumDx = 0;
  int _cumDy = 0;
  int _firstSideSign = 1;

  void reset() {
    _prevGrid = null;
    _anchorGrid = null;
    _lastShotGrid = null;
    _lastShotAt = DateTime.fromMillisecondsSinceEpoch(0);
    _steadyFrames = 0;
    _cumDx = 0;
    _cumDy = 0;
    _firstSideSign = 1;
  }

  /// Evaluates the latest [lumaGrid] (`gridSize * gridSize` grayscale values)
  /// for [shotIndex] (`0..targetShots-1`).
  AngleEvaluation evaluate({
    required int shotIndex,
    required Uint8List lumaGrid,
    required DateTime now,
    List<double>? embedding,
    List<List<double>> existingEmbeddings = const [],
  }) {
    if (_isDarkFrame(lumaGrid)) {
      return const AngleEvaluation(
        shouldCapture: false,
        moveProgress: 0.0,
        guidance: AngleGuidance.darkFrame,
      );
    }

    final step = _stepForShot(shotIndex);
    if (step == ScanAngleStep.front) {
      return _evaluateFrontStep(lumaGrid, now);
    }

    if (now.difference(_lastShotAt) < minShotInterval) {
      _prevGrid = lumaGrid;
      return AngleEvaluation(
        shouldCapture: false,
        moveProgress: 0.0,
        guidance: _defaultGuidanceForStep(step),
      );
    }

    final anchor = _anchorGrid ?? _lastShotGrid ?? lumaGrid;
    final (anchorDx, anchorDy) = _estimateShift(anchor, lumaGrid);
    final totalDx = _cumDx + anchorDx;
    final totalDy = _cumDy + anchorDy;

    if (anchorDx.abs() >= 2 || anchorDy.abs() >= 2) {
      _cumDx = totalDx;
      _cumDy = totalDy;
      _anchorGrid = lumaGrid;
    }
    final prevFrameGrid = _prevGrid;
    _prevGrid = lumaGrid;

    final visualDiff = _lastShotGrid == null
        ? 255.0
        : _meanAbsDiff(_lastShotGrid!, lumaGrid);
    final isVisuallyDifferent = visualDiff >= minVisualDiff;

    var isEmbeddingNovel = true;
    if (embedding != null && existingEmbeddings.isNotEmpty) {
      final maxSim = ObjectEmbeddingService.maxSimilarityForEmbedding(
        embedding,
        existingEmbeddings,
      );
      isEmbeddingNovel =
          maxSim < maxNoveltySimilarity && maxSim >= minSameSceneSimilarity;
    }

    // Rotating or tilting the object produces a visually distinct frame
    // without meaningful translation — accept it as a new angle.
    bool isRotatedView() =>
        isEmbeddingNovel && visualDiff >= rotationVisualDiff;

    switch (step) {
      case ScanAngleStep.front:
        return _evaluateFrontStep(lumaGrid, now);

      case ScanAngleStep.sideFirst:
        final progress = (totalDx.abs() / minHorizontalShift).clamp(0.0, 1.0);
        if (totalDy.abs() > totalDx.abs() * 1.2 && totalDy.abs() >= 2) {
          return AngleEvaluation(
            shouldCapture: false,
            moveProgress: (progress * 0.4).clamp(0.0, 0.4),
            guidance: AngleGuidance.moveHorizontally,
          );
        }
        if (totalDx.abs() >= minHorizontalShift &&
            totalDx.abs() >= totalDy.abs() * 1.1) {
          if (!isVisuallyDifferent || !isEmbeddingNovel) {
            return const AngleEvaluation(
              shouldCapture: false,
              moveProgress: 0.85,
              guidance: AngleGuidance.angleTooSimilar,
            );
          }
          _firstSideSign = totalDx >= 0 ? 1 : -1;
          return _commitWhenSteady(lumaGrid, now, prevFrameGrid);
        }
        if (isRotatedView()) {
          return _commitWhenSteady(lumaGrid, now, prevFrameGrid);
        }
        return AngleEvaluation(
          shouldCapture: false,
          moveProgress: progress,
          guidance: AngleGuidance.moveLeft,
        );

      case ScanAngleStep.sideSecond:
        final oppositeDx = -totalDx * _firstSideSign;
        final progress = (oppositeDx / minOppositeShift).clamp(0.0, 1.0);
        if (totalDy.abs() > oppositeDx.abs() * 1.2 && totalDy.abs() >= 2) {
          return AngleEvaluation(
            shouldCapture: false,
            moveProgress: (progress * 0.4).clamp(0.0, 0.4),
            guidance: AngleGuidance.moveHorizontally,
          );
        }
        if (oppositeDx >= minOppositeShift &&
            oppositeDx >= totalDy.abs() * 1.0) {
          if (!isVisuallyDifferent || !isEmbeddingNovel) {
            return const AngleEvaluation(
              shouldCapture: false,
              moveProgress: 0.85,
              guidance: AngleGuidance.angleTooSimilar,
            );
          }
          return _commitWhenSteady(lumaGrid, now, prevFrameGrid);
        }
        if (isRotatedView()) {
          return _commitWhenSteady(lumaGrid, now, prevFrameGrid);
        }
        return AngleEvaluation(
          shouldCapture: false,
          moveProgress: progress,
          guidance: AngleGuidance.moveRight,
        );

      case ScanAngleStep.topTilt:
        final progress = (totalDy.abs() / minVerticalShift).clamp(0.0, 1.0);
        if (totalDx.abs() > totalDy.abs() * 1.2 && totalDx.abs() >= 2) {
          return AngleEvaluation(
            shouldCapture: false,
            moveProgress: (progress * 0.4).clamp(0.0, 0.4),
            guidance: AngleGuidance.moveVertically,
          );
        }
        if (totalDy.abs() >= minVerticalShift &&
            totalDy.abs() >= totalDx.abs() * 1.0) {
          if (!isVisuallyDifferent || !isEmbeddingNovel) {
            return const AngleEvaluation(
              shouldCapture: false,
              moveProgress: 0.85,
              guidance: AngleGuidance.angleTooSimilar,
            );
          }
          return _commitWhenSteady(lumaGrid, now, prevFrameGrid);
        }
        if (isRotatedView()) {
          return _commitWhenSteady(lumaGrid, now, prevFrameGrid);
        }
        return AngleEvaluation(
          shouldCapture: false,
          moveProgress: progress,
          guidance: AngleGuidance.tiltUp,
        );
    }
  }

  /// Marks a manually triggered shot so subsequent automatic steps measure
  /// movement relative to this shot.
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

  /// Commits only once the camera has settled: the frame that first crosses
  /// a movement threshold is still in motion and stores a blurred reference,
  /// so capture waits for a steady frame while reporting `holdSteady`.
  AngleEvaluation _commitWhenSteady(
    Uint8List lumaGrid,
    DateTime now,
    Uint8List? prevFrameGrid,
  ) {
    if (prevFrameGrid != null) {
      final (dx, dy) = _estimateShift(prevFrameGrid, lumaGrid);
      final diff = _meanAbsDiff(prevFrameGrid, lumaGrid);
      if (dx.abs() <= 1 && dy.abs() <= 1 && diff <= 14.0) {
        _commitShot(lumaGrid, now);
        return const AngleEvaluation(
          shouldCapture: true,
          moveProgress: 1.0,
          guidance: AngleGuidance.captured,
        );
      }
    }
    return const AngleEvaluation(
      shouldCapture: false,
      moveProgress: 0.95,
      guidance: AngleGuidance.holdSteady,
    );
  }

  void _commitShot(Uint8List lumaGrid, DateTime now) {
    _lastShotGrid = lumaGrid;
    _anchorGrid = lumaGrid;
    _prevGrid = lumaGrid;
    _lastShotAt = now;
    _cumDx = 0;
    _cumDy = 0;
    _steadyFrames = 0;
  }

  ScanAngleStep _stepForShot(int shotIndex) {
    if (shotIndex <= 0) return ScanAngleStep.front;
    if (shotIndex == 1) return ScanAngleStep.sideFirst;
    if (shotIndex == 2) return ScanAngleStep.sideSecond;
    return ScanAngleStep.topTilt;
  }

  AngleGuidance _defaultGuidanceForStep(ScanAngleStep step) {
    return switch (step) {
      ScanAngleStep.front => AngleGuidance.holdSteady,
      ScanAngleStep.sideFirst => AngleGuidance.moveLeft,
      ScanAngleStep.sideSecond => AngleGuidance.moveRight,
      ScanAngleStep.topTilt => AngleGuidance.tiltUp,
    };
  }

  bool _isDarkFrame(Uint8List grid) {
    var maxVal = 0;
    for (final v in grid) {
      if (v > maxVal) maxVal = v;
    }
    return maxVal < 12;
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
