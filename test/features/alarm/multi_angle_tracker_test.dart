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
    'MultiAngleTracker refuses to advance without expected directional moves',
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

      // Step 1 (sideFirst): holding still for 10 seconds MUST NOT advance!
      now = now.add(const Duration(seconds: 10));
      final staticEval = tracker.evaluate(
        shotIndex: 1,
        lumaGrid: front,
        now: now,
        embedding: emb2,
        existingEmbeddings: [emb1],
      );
      expect(staticEval.shouldCapture, isFalse);

      // Step 1 (sideFirst): moving vertically MUST NOT advance!
      final verticalWrong = _gridWithBox(cx: 12, cy: 16);
      final verticalWrongEval = tracker.evaluate(
        shotIndex: 1,
        lumaGrid: verticalWrong,
        now: now.add(const Duration(milliseconds: 300)),
        embedding: emb2,
        existingEmbeddings: [emb1],
      );
      expect(verticalWrongEval.shouldCapture, isFalse);
      expect(verticalWrongEval.guidance, AngleGuidance.moveHorizontally);

      // Step 1 (sideFirst): moving horizontally WITH too-similar embedding MUST NOT advance!
      final leftMoved = _gridWithBox(cx: 16, cy: 12);
      final tooSimilarEval = tracker.evaluate(
        shotIndex: 1,
        lumaGrid: leftMoved,
        now: now.add(const Duration(milliseconds: 600)),
        embedding: emb1,
        existingEmbeddings: [emb1],
      );
      expect(tooSimilarEval.shouldCapture, isFalse);
      expect(tooSimilarEval.guidance, AngleGuidance.angleTooSimilar);

      // Step 1 (sideFirst): moving horizontally WITH novel embedding PASSES!
      final side1Eval = tracker.evaluate(
        shotIndex: 1,
        lumaGrid: leftMoved,
        now: now.add(const Duration(milliseconds: 900)),
        embedding: emb2,
        existingEmbeddings: [emb1],
      );
      expect(side1Eval.shouldCapture, isTrue);

      // Step 2 (sideSecond): moving further in SAME direction MUST NOT advance!
      now = now.add(const Duration(seconds: 1));
      final sameDir = _gridWithBox(cx: 19, cy: 12);
      final sameDirEval = tracker.evaluate(
        shotIndex: 2,
        lumaGrid: sameDir,
        now: now,
        embedding: emb3,
        existingEmbeddings: [emb1, emb2],
      );
      expect(sameDirEval.shouldCapture, isFalse);

      // Step 2 (sideSecond): moving smoothly in OPPOSITE direction PASSES!
      final midMoved = _gridWithBox(cx: 15, cy: 12);
      tracker.evaluate(
        shotIndex: 2,
        lumaGrid: midMoved,
        now: now.add(const Duration(milliseconds: 300)),
        embedding: emb3,
        existingEmbeddings: [emb1, emb2],
      );
      final rightMoved = _gridWithBox(cx: 11, cy: 12);
      final side2Pending = tracker.evaluate(
        shotIndex: 2,
        lumaGrid: rightMoved,
        now: now.add(const Duration(milliseconds: 600)),
        embedding: emb3,
        existingEmbeddings: [emb1, emb2],
      );
      expect(side2Pending.shouldCapture, isFalse);

      // Capture only commits once the camera holds steady.
      final side2Eval = tracker.evaluate(
        shotIndex: 2,
        lumaGrid: rightMoved,
        now: now.add(const Duration(milliseconds: 900)),
        embedding: emb3,
        existingEmbeddings: [emb1, emb2],
      );
      expect(side2Eval.shouldCapture, isTrue);

      // Step 3 (topTilt): moving vertically PASSES once steady!
      now = now.add(const Duration(seconds: 2));
      final topMoved = _gridWithBox(cx: 11, cy: 8);
      tracker.evaluate(
        shotIndex: 3,
        lumaGrid: topMoved,
        now: now,
        embedding: emb4,
        existingEmbeddings: [emb1, emb2, emb3],
      );
      final topEval = tracker.evaluate(
        shotIndex: 3,
        lumaGrid: topMoved,
        now: now.add(const Duration(milliseconds: 300)),
        embedding: emb4,
        existingEmbeddings: [emb1, emb2, emb3],
      );
      expect(topEval.shouldCapture, isTrue);
    },
  );
}
