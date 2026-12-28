import 'package:docscan/data/models/scanned_page.dart';

class ScannerSession {
  ScannerSession({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.pages,
    this.isDraft = false,
  });

  final String id;
  final String name;
  final DateTime createdAt;
  final List<ScannedPage> pages;
  final bool isDraft;

  String? get firstThumbnailPath =>
      pages.isEmpty ? null : pages.first.croppedImagePath;

  ScannerSession copyWith({
    String? id,
    String? name,
    DateTime? createdAt,
    List<ScannedPage>? pages,
    bool? isDraft,
  }) {
    return ScannerSession(
      id: id ?? this.id,
      name: name ?? this.name,
      createdAt: createdAt ?? this.createdAt,
      pages: pages ?? this.pages,
      isDraft: isDraft ?? this.isDraft,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'createdAt': createdAt.toIso8601String(),
      'isDraft': isDraft,
      'pages': pages.map((page) => page.toJson()).toList(),
    };
  }

  factory ScannerSession.fromJson(Map<dynamic, dynamic> json) {
    return ScannerSession(
      id: json['id'] as String,
      name: json['name'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      isDraft: (json['isDraft'] as bool?) ?? false,
      pages: (json['pages'] as List<dynamic>)
          .map((item) => ScannedPage.fromJson(item as Map<dynamic, dynamic>))
          .toList(),
    );
  }
}
