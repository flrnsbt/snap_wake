import 'package:equatable/equatable.dart';

class ClassificationResult extends Equatable {
  const ClassificationResult({
    required this.index,
    required this.label,
    required this.confidence,
  });

  final int index;
  final String label;
  final double confidence;

  @override
  List<Object?> get props => [index, label, confidence];
}
