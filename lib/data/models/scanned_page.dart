enum ScanFilter {
  original,
  grayscale,
  blackWhite,
}

class ScannedPage {
  ScannedPage({
    required this.id,
    required this.originalImagePath,
    required this.croppedImagePath,
    required this.createdAt,
    required this.pageIndex,
    required this.appliedFilter,
    this.rotationQuarterTurns = 0,
  });

  final String id;
  final String originalImagePath;
  final String croppedImagePath;
  final DateTime createdAt;
  final int pageIndex;
  final ScanFilter appliedFilter;
  final int rotationQuarterTurns;

  ScannedPage copyWith({
    String? id,
    String? originalImagePath,
    String? croppedImagePath,
    DateTime? createdAt,
    int? pageIndex,
    ScanFilter? appliedFilter,
    int? rotationQuarterTurns,
  }) {
    return ScannedPage(
      id: id ?? this.id,
      originalImagePath: originalImagePath ?? this.originalImagePath,
      croppedImagePath: croppedImagePath ?? this.croppedImagePath,
      createdAt: createdAt ?? this.createdAt,
      pageIndex: pageIndex ?? this.pageIndex,
      appliedFilter: appliedFilter ?? this.appliedFilter,
      rotationQuarterTurns: rotationQuarterTurns ?? this.rotationQuarterTurns,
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
    );
  }
}
