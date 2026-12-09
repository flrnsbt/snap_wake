import 'dart:typed_data';

import 'package:ai_alarm/core/ml/object_embedding_service.dart';
import 'package:ai_alarm/features/alarm/data/services/multi_angle_tracker.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _gridWithBox({required int cx, required int cy, int size = 24}) {
  final grid = Uint8List(size * size)..fillRange(0, size * size, 24);
  for (var y = cy - 3; y <= cy + 3; y++) {
    for (var x = cx - 3; x <= cx + 3; x++) {
      if (x >= 0 && x < size && y >= 0 && y < size) {
        grid[y * size + x] = 220;
      }
    }
  }
  return grid;
}

List<double> _unitEmb(int a, int b, double wa, double wb) {
  final vec = List<double>.filled(ObjectEmbeddingService.embeddingSize, 0.0);
  vec[a] = wa;
  vec[b] = wb;
  return vec;
}

void main() {
  test(
    'MultiAngleTracker rejects dark frames and requires steady front view',
    () {
      final tracker = MultiAngleTracker();
      final t0 = DateTime(2026, 12, 9, 10);

      final dark = Uint8List(24 * 24)..fillRange(0, 24 * 24, 2);
      final darkEval = tracker.evaluate(shotIndex: 0, lumaGrid: dark, now: t0);
      expect(darkEval.shouldCapture, isFalse);
      expect(darkEval.guidance, AngleGuidance.darkFrame);

      final front = _gridWithBox(cx: 12, cy: 12);
      final first = tracker.evaluate(shotIndex: 0, lumaGrid: front, now: t0);
      expect(first.shouldCapture, isFalse);

      final second = tracker.evaluate(
        shotIndex: 0,
        lumaGrid: front,
        now: t0.add(const Duration(milliseconds: 300)),
      );
      expect(second.shouldCapture, isFalse);

      final third = tracker.evaluate(
        shotIndex: 0,
        lumaGrid: front,
        now: t0.add(const Duration(milliseconds: 600)),
      );
      expect(third.shouldCapture, isTrue);
    },
  );

  test(
    'MultiAngleTracker accepts any distinct angle once steady and rejects duplicates',
    () {
      final tracker = MultiAngleTracker();
      var now = DateTime(2026, 12, 9, 10);

      final front = _gridWithBox(cx: 12, cy: 12);
      final emb1 = _unitEmb(0, 1, 1.0, 0.0);
      final emb2 = _unitEmb(0, 2, 0.6, 0.8);
      final emb3 = _unitEmb(0, 3, 0.5, 0.866);
      final emb4 = _unitEmb(0, 4, 0.4, 0.916);

      // Complete step 0 (front).
      for (var i = 0; i < 3; i++) {
        tracker.evaluate(
          shotIndex: 0,
          lumaGrid: front,
          now: now,
          embedding: emb1,
        );
        now = now.add(const Duration(milliseconds: 300));
      }

      // Holding still for 10 seconds MUST NOT advance.
      now = now.add(const Duration(seconds: 10));
      final staticEval = tracker.evaluate(
        shotIndex: 1,
        lumaGrid: front,
        now: now,
        embedding: emb2,
        existingEmbeddings: [emb1],
      );
      expect(staticEval.shouldCapture, isFalse);

      // Moving to a distinct view WITH too-similar embedding MUST NOT advance.
      final sideA = _gridWithBox(cx: 16, cy: 12);
      final tooSimilarEval = tracker.evaluate(
        shotIndex: 1,
        lumaGrid: sideA,
        now: now.add(const Duration(milliseconds: 300)),
        embedding: emb1,
        existingEmbeddings: [emb1],
      );
      expect(tooSimilarEval.shouldCapture, isFalse);
      expect(tooSimilarEval.guidance, AngleGuidance.angleTooSimilar);

      // Moving to a fresh distinct angle WITH novel embedding waits for steady frame then captures!
      final sideB = _gridWithBox(cx: 17, cy: 12);
      final sideBPending = tracker.evaluate(
        shotIndex: 1,
        lumaGrid: sideB,
        now: now.add(const Duration(milliseconds: 600)),
        embedding: emb2,
        existingEmbeddings: [emb1],
      );
      expect(sideBPending.shouldCapture, isFalse);
      expect(sideBPending.guidance, AngleGuidance.holdSteady);

      final sideBEval = tracker.evaluate(
        shotIndex: 1,
        lumaGrid: sideB,
        now: now.add(const Duration(milliseconds: 900)),
        embedding: emb2,
        existingEmbeddings: [emb1],
      );
      expect(sideBEval.shouldCapture, isTrue);

      // Returning to front (already captured!) MUST NOT re-capture even if
      // embeddings are distinct from last shot!
      now = now.add(const Duration(seconds: 1));
      final backToFrontEval = tracker.evaluate(
        shotIndex: 2,
        lumaGrid: front,
        now: now,
        embedding: emb3,
        existingEmbeddings: [emb1, emb2],
      );
      expect(backToFrontEval.shouldCapture, isFalse);

      // Moving vertically/diagonally in any direction works immediately without
      // rigid directional lock!
      final topTilt = _gridWithBox(cx: 10, cy: 7);
      tracker.evaluate(
        shotIndex: 2,
        lumaGrid: topTilt,
        now: now.add(const Duration(milliseconds: 300)),
        embedding: emb3,
        existingEmbeddings: [emb1, emb2],
      );
      final topEval = tracker.evaluate(
        shotIndex: 2,
        lumaGrid: topTilt,
        now: now.add(const Duration(milliseconds: 600)),
        embedding: emb3,
        existingEmbeddings: [emb1, emb2],
      );
      expect(topEval.shouldCapture, isTrue);

      // Syncing grids after removing shot 2 allows re-capturing topTilt later.
      tracker.syncCapturedGrids([front, sideB]);
      now = now.add(const Duration(seconds: 1));
      tracker.evaluate(
        shotIndex: 2,
        lumaGrid: topTilt,
        now: now,
        embedding: emb4,
        existingEmbeddings: [emb1, emb2],
      );
      final recaptured = tracker.evaluate(
        shotIndex: 2,
        lumaGrid: topTilt,
        now: now.add(const Duration(milliseconds: 300)),
        embedding: emb4,
        existingEmbeddings: [emb1, emb2],
      );
      expect(recaptured.shouldCapture, isTrue);
    },
  );
}
