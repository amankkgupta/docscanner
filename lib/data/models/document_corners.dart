class DocumentCorners {
  const DocumentCorners({
    required this.topLeft,
    required this.topRight,
    required this.bottomRight,
    required this.bottomLeft,
  });

  final PointRatio topLeft;
  final PointRatio topRight;
  final PointRatio bottomRight;
  final PointRatio bottomLeft;

  List<PointRatio> get values => [topLeft, topRight, bottomRight, bottomLeft];

  bool get isValid {
    final points = values;
    if (points.any(
      (point) =>
          !(point.dx >= 0 && point.dx <= 1 && point.dy >= 0 && point.dy <= 1),
    )) {
      return false;
    }
    for (var index = 0; index < points.length; index++) {
      final a = points[index];
      final b = points[(index + 1) % points.length];
      final c = points[(index + 2) % points.length];
      final cross =
          (b.dx - a.dx) * (c.dy - b.dy) - (b.dy - a.dy) * (c.dx - b.dx);
      if (cross < 0.0001) return false;
    }
    return true;
  }

  PointRatio midpointTop() => PointRatio(
    (topLeft.dx + topRight.dx) / 2,
    (topLeft.dy + topRight.dy) / 2,
  );

  PointRatio midpointRight() => PointRatio(
    (topRight.dx + bottomRight.dx) / 2,
    (topRight.dy + bottomRight.dy) / 2,
  );

  PointRatio midpointBottom() => PointRatio(
    (bottomLeft.dx + bottomRight.dx) / 2,
    (bottomLeft.dy + bottomRight.dy) / 2,
  );

  PointRatio midpointLeft() => PointRatio(
    (topLeft.dx + bottomLeft.dx) / 2,
    (topLeft.dy + bottomLeft.dy) / 2,
  );

  DocumentCorners copyWith({
    PointRatio? topLeft,
    PointRatio? topRight,
    PointRatio? bottomRight,
    PointRatio? bottomLeft,
  }) {
    return DocumentCorners(
      topLeft: topLeft ?? this.topLeft,
      topRight: topRight ?? this.topRight,
      bottomRight: bottomRight ?? this.bottomRight,
      bottomLeft: bottomLeft ?? this.bottomLeft,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'topLeft': topLeft.toJson(),
      'topRight': topRight.toJson(),
      'bottomRight': bottomRight.toJson(),
      'bottomLeft': bottomLeft.toJson(),
    };
  }

  factory DocumentCorners.fromJson(Map<dynamic, dynamic> json) {
    return DocumentCorners(
      topLeft: PointRatio.fromJson(json['topLeft'] as Map<dynamic, dynamic>),
      topRight: PointRatio.fromJson(json['topRight'] as Map<dynamic, dynamic>),
      bottomRight: PointRatio.fromJson(
        json['bottomRight'] as Map<dynamic, dynamic>,
      ),
      bottomLeft: PointRatio.fromJson(
        json['bottomLeft'] as Map<dynamic, dynamic>,
      ),
    );
  }

  factory DocumentCorners.fullFrame() {
    return const DocumentCorners(
      topLeft: PointRatio(0, 0),
      topRight: PointRatio(1, 0),
      bottomRight: PointRatio(1, 1),
      bottomLeft: PointRatio(0, 1),
    );
  }
}

class PointRatio {
  const PointRatio(this.dx, this.dy);

  final double dx;
  final double dy;

  Map<String, dynamic> toJson() => {'x': dx, 'y': dy};

  factory PointRatio.fromJson(Map<dynamic, dynamic> json) {
    return PointRatio(
      (json['x'] as num).toDouble(),
      (json['y'] as num).toDouble(),
    );
  }
}
