import 'package:docscan/data/models/document_corners.dart';

enum ScanFilter { original, grayscale, blackWhite, autoEnhance }

class ScannedPage {
  ScannedPage({
    required this.id,
    required this.originalImagePath,
    required this.croppedImagePath,
    required this.createdAt,
    required this.pageIndex,
    required this.appliedFilter,
    this.rotationQuarterTurns = 0,
    this.corners,
    this.rotationBaseImagePath,
  });

  final String id;
  final String originalImagePath;
  final String croppedImagePath;
  final DateTime createdAt;
  final int pageIndex;
  final ScanFilter appliedFilter;
  final int rotationQuarterTurns;
  final DocumentCorners? corners;
  final String? rotationBaseImagePath;

  Iterable<String> get imagePaths => [
    originalImagePath,
    croppedImagePath,
    ?rotationBaseImagePath,
  ];

  ScannedPage copyWith({
    String? id,
    String? originalImagePath,
    String? croppedImagePath,
    DateTime? createdAt,
    int? pageIndex,
    ScanFilter? appliedFilter,
    int? rotationQuarterTurns,
    DocumentCorners? corners,
    String? rotationBaseImagePath,
  }) {
    return ScannedPage(
      id: id ?? this.id,
      originalImagePath: originalImagePath ?? this.originalImagePath,
      croppedImagePath: croppedImagePath ?? this.croppedImagePath,
      createdAt: createdAt ?? this.createdAt,
      pageIndex: pageIndex ?? this.pageIndex,
      appliedFilter: appliedFilter ?? this.appliedFilter,
      rotationQuarterTurns: rotationQuarterTurns ?? this.rotationQuarterTurns,
      corners: corners ?? this.corners,
      rotationBaseImagePath:
          rotationBaseImagePath ?? this.rotationBaseImagePath,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'originalImagePath': originalImagePath,
      'croppedImagePath': croppedImagePath,
      'createdAt': createdAt.toIso8601String(),
      'pageIndex': pageIndex,
      'appliedFilter': appliedFilter.name,
      'rotationQuarterTurns': rotationQuarterTurns,
      if (corners != null) 'corners': corners!.toJson(),
      if (rotationBaseImagePath != null)
        'rotationBaseImagePath': rotationBaseImagePath,
    };
  }

  factory ScannedPage.fromJson(Map<dynamic, dynamic> json) {
    return ScannedPage(
      id: json['id'] as String,
      originalImagePath: json['originalImagePath'] as String,
      croppedImagePath: json['croppedImagePath'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      pageIndex: json['pageIndex'] as int,
      appliedFilter: ScanFilter.values.byName(json['appliedFilter'] as String),
      rotationQuarterTurns: (json['rotationQuarterTurns'] as int?) ?? 0,
      corners: switch (json['corners']) {
        final Map<dynamic, dynamic> corners => DocumentCorners.fromJson(
          corners,
        ),
        _ => null,
      },
      rotationBaseImagePath: json['rotationBaseImagePath'] as String?,
    );
  }
}
