package com.example.docscan

import org.opencv.android.OpenCVLoader
import org.opencv.core.Core
import org.opencv.core.Mat
import org.opencv.core.MatOfByte
import org.opencv.core.MatOfInt
import org.opencv.core.MatOfPoint
import org.opencv.core.MatOfPoint2f
import org.opencv.core.Point
import org.opencv.core.RotatedRect
import org.opencv.core.Size
import org.opencv.imgcodecs.Imgcodecs
import org.opencv.imgproc.Imgproc
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min

class DocumentEdgeDetector {
    data class Candidate(
        val points: List<Point>,
        val score: Double,
        val area: Double,
    )

    companion object {
        init {
            OpenCVLoader.initDebug()
        }
    }

    fun detectDocumentCorners(imagePath: String): Map<String, Map<String, Double>> {
        val source = Imgcodecs.imread(imagePath)
        if (source.empty()) {
            return defaultFrame()
        }

        val working = resizeForDetection(source)
        val scaleX = source.width().toDouble() / working.width().toDouble()
        val scaleY = source.height().toDouble() / working.height().toDouble()

        val gray = Mat()
        val blurred = Mat()
        val edges = Mat()
        val edgesSoft = Mat()
        val adaptive = Mat()
        val adaptiveSoft = Mat()
        val morphKernel = Imgproc.getStructuringElement(
            Imgproc.MORPH_RECT,
            Size(5.0, 5.0),
        )

        Imgproc.cvtColor(working, gray, Imgproc.COLOR_BGR2GRAY)
        Imgproc.GaussianBlur(gray, blurred, Size(3.0, 3.0), 0.0)

        Imgproc.Canny(blurred, edges, 40.0, 140.0)
        Imgproc.dilate(edges, edges, morphKernel, Point(-1.0, -1.0), 1)
        Imgproc.morphologyEx(edges, edges, Imgproc.MORPH_CLOSE, morphKernel)

        Imgproc.Canny(blurred, edgesSoft, 20.0, 100.0)
        Imgproc.dilate(edgesSoft, edgesSoft, morphKernel, Point(-1.0, -1.0), 1)
        Imgproc.morphologyEx(edgesSoft, edgesSoft, Imgproc.MORPH_CLOSE, morphKernel)

        Imgproc.adaptiveThreshold(
            gray,
            adaptive,
            255.0,
            Imgproc.ADAPTIVE_THRESH_GAUSSIAN_C,
            Imgproc.THRESH_BINARY,
            31,
            15.0,
        )
        Core.bitwise_not(adaptive, adaptive)
        Imgproc.morphologyEx(adaptive, adaptive, Imgproc.MORPH_CLOSE, morphKernel)

        Imgproc.adaptiveThreshold(
            gray,
            adaptiveSoft,
            255.0,
            Imgproc.ADAPTIVE_THRESH_MEAN_C,
            Imgproc.THRESH_BINARY,
            41,
            11.0,
        )
        Core.bitwise_not(adaptiveSoft, adaptiveSoft)
        Imgproc.morphologyEx(adaptiveSoft, adaptiveSoft, Imgproc.MORPH_CLOSE, morphKernel)

        val candidates = mutableListOf<Candidate>()
        candidates += extractCandidates(edges, working, "edges")
        candidates += extractCandidates(edgesSoft, working, "edgesSoft")
        candidates += extractCandidates(adaptive, working, "adaptive")
        candidates += extractCandidates(adaptiveSoft, working, "adaptiveSoft")

        val candidate = candidates.maxByOrNull { it.score }

        val orderedPoints = if (candidate != null) {
            contractPerspectiveWidth(orderCorners(candidate.points), working).map { point ->
                Point(point.x * scaleX, point.y * scaleY)
            }
        } else {
            val fallbackContours = extractContours(edges) +
                extractContours(edgesSoft) +
                extractContours(adaptive) +
                extractContours(adaptiveSoft)
            val fallback = largestRotatedRect(fallbackContours, working)
            if (fallback != null) {
                contractPerspectiveWidth(orderCorners(fallback.toList()), working).map { point ->
                    Point(point.x * scaleX, point.y * scaleY)
                }
            } else {
                listOf(
                    Point(source.width() * 0.08, source.height() * 0.08),
                    Point(source.width() * 0.92, source.height() * 0.08),
                    Point(source.width() * 0.92, source.height() * 0.92),
                    Point(source.width() * 0.08, source.height() * 0.92),
                )
            }
        }

        return mapOf(
            "topLeft" to normalize(orderedPoints[0], source),
            "topRight" to normalize(orderedPoints[1], source),
            "bottomRight" to normalize(orderedPoints[2], source),
            "bottomLeft" to normalize(orderedPoints[3], source),
        )
    }

    fun warpDocument(
        imagePath: String,
        corners: Map<String, Map<String, Double>>,
    ): ByteArray {
        val source = Imgcodecs.imread(imagePath)
        if (source.empty()) {
            throw IllegalArgumentException("Unable to read image for warping")
        }

        val ordered = orderCorners(
            listOf(
                denormalize(corners["topLeft"], source),
                denormalize(corners["topRight"], source),
                denormalize(corners["bottomRight"], source),
                denormalize(corners["bottomLeft"], source),
            ),
        )

        val topWidth = distance(ordered[0], ordered[1])
        val bottomWidth = distance(ordered[3], ordered[2])
        val leftHeight = distance(ordered[0], ordered[3])
        val rightHeight = distance(ordered[1], ordered[2])

        val targetWidth = maxOf(topWidth, bottomWidth).toInt().coerceAtLeast(1)
        val targetHeight = maxOf(leftHeight, rightHeight).toInt().coerceAtLeast(1)

        val sourcePoints = MatOfPoint2f(
            ordered[0],
            ordered[1],
            ordered[2],
            ordered[3],
        )
        val destinationPoints = MatOfPoint2f(
            Point(0.0, 0.0),
            Point(targetWidth - 1.0, 0.0),
            Point(targetWidth - 1.0, targetHeight - 1.0),
            Point(0.0, targetHeight - 1.0),
        )

        val perspectiveTransform = Imgproc.getPerspectiveTransform(
            sourcePoints,
            destinationPoints,
        )
        val warped = Mat()
        Imgproc.warpPerspective(
            source,
            warped,
            perspectiveTransform,
            Size(targetWidth.toDouble(), targetHeight.toDouble()),
            Imgproc.INTER_CUBIC,
        )

        val encoded = MatOfByte()
        Imgcodecs.imencode(".jpg", warped, encoded)
        return encoded.toArray()
    }

    private fun resizeForDetection(source: Mat): Mat {
        val maxSide = max(source.width(), source.height()).toDouble()
        if (maxSide <= 1800.0) {
            return source
        }

        val scale = 1800.0 / maxSide
        val target = Mat()
        Imgproc.resize(
            source,
            target,
            Size(source.width() * scale, source.height() * scale),
        )
        return target
    }

    private fun extractContours(input: Mat): List<MatOfPoint> {
        val contours = mutableListOf<MatOfPoint>()
        Imgproc.findContours(
            input.clone(),
            contours,
            Mat(),
            Imgproc.RETR_LIST,
            Imgproc.CHAIN_APPROX_SIMPLE,
        )
        return contours
    }

    private fun extractCandidates(
        input: Mat,
        working: Mat,
        sourceTag: String,
    ): List<Candidate> {
        val contours = extractContours(input)
        val imageArea = working.width().toDouble() * working.height().toDouble()
        val candidates = mutableListOf<Candidate>()

        contours.forEach { contour ->
            val contourArea = Imgproc.contourArea(contour)
            if (contourArea < imageArea * 0.0075) {
                return@forEach
            }

            val contour2f = MatOfPoint2f(*contour.toArray())
            val perimeter = Imgproc.arcLength(contour2f, true)

            listOf(0.012, 0.018, 0.028).forEach { epsilon ->
                val approx = MatOfPoint2f()
                Imgproc.approxPolyDP(contour2f, approx, epsilon * perimeter, true)
                val approxPoints = approx.toArray()
                if (
                    approx.total() == 4L &&
                    Imgproc.isContourConvex(MatOfPoint(*approxPoints))
                ) {
                    buildCandidate(
                        points = approxPoints.toList(),
                        working = working,
                        areaHint = contourArea,
                        sourceTag = sourceTag,
                    )?.let(candidates::add)
                }
            }

            val hull = MatOfInt()
            Imgproc.convexHull(contour, hull)
            val hullIndices = hull.toArray()
            if (hullIndices.size >= 4) {
                val contourPoints = contour.toArray()
                val hullPoints = hullIndices.map { contourPoints[it] }.toTypedArray()
                val hull2f = MatOfPoint2f(*hullPoints)
                val hullPerimeter = Imgproc.arcLength(hull2f, true)
                val approxHull = MatOfPoint2f()
                Imgproc.approxPolyDP(hull2f, approxHull, 0.02 * hullPerimeter, true)
                val approxHullPoints = approxHull.toArray()
                if (
                    approxHull.total() == 4L &&
                    Imgproc.isContourConvex(MatOfPoint(*approxHullPoints))
                ) {
                    buildCandidate(
                        points = approxHullPoints.toList(),
                        working = working,
                        areaHint = contourArea,
                        sourceTag = "${sourceTag}_hull",
                    )?.let(candidates::add)
                }
            }

        }

        return candidates
    }

    private fun largestRotatedRect(contours: List<MatOfPoint>, working: Mat): Array<Point>? {
        val imageArea = working.width().toDouble() * working.height().toDouble()
        val contour = contours
            .filter { Imgproc.contourArea(it) > imageArea * 0.01 }
            .maxByOrNull { Imgproc.contourArea(it) } ?: return null
        if (Imgproc.contourArea(contour) <= 0) {
            return null
        }
        val rect: RotatedRect = Imgproc.minAreaRect(MatOfPoint2f(*contour.toArray()))
        val points = Array(4) { Point() }
        rect.points(points)
        return points
    }

    private fun isLikelyRectangle(points: Array<Point>): Boolean {
        if (points.size != 4) {
            return false
        }

        val ordered = orderCorners(points.toList())
        val edges = listOf(
            distance(ordered[0], ordered[1]),
            distance(ordered[1], ordered[2]),
            distance(ordered[2], ordered[3]),
            distance(ordered[3], ordered[0]),
        )
        val minEdge = edges.minOrNull() ?: return false
        val maxEdge = edges.maxOrNull() ?: return false
        if (minEdge <= 14.0 || minEdge / maxEdge < 0.06) {
            return false
        }

        val angles = listOf(
            angle(ordered[3], ordered[0], ordered[1]),
            angle(ordered[0], ordered[1], ordered[2]),
            angle(ordered[1], ordered[2], ordered[3]),
            angle(ordered[2], ordered[3], ordered[0]),
        )
        return angles.all { abs(it - 90.0) < 45.0 }
    }

    private fun buildCandidate(
        points: List<Point>,
        working: Mat,
        areaHint: Double,
        sourceTag: String,
    ): Candidate? {
        val ordered = orderCorners(points)
        if (!isLikelyRectangle(ordered.toTypedArray())) {
            return null
        }

        val area = polygonArea(ordered)
        if (area <= 0.0) {
            return null
        }

        val score = scoreCandidate(
            points = ordered,
            working = working,
            areaHint = areaHint,
            sourceTag = sourceTag,
        )
        if (score < 0.18) {
            return null
        }

        return Candidate(
            points = ordered,
            score = score,
            area = area,
        )
    }

    private fun contractPerspectiveWidth(points: List<Point>, working: Mat): List<Point> {
        val ordered = orderCorners(points)
        val ratio = aspectRatio(ordered)
//        val topWidth = distance(ordered[0], ordered[1])
//        val bottomWidth = distance(ordered[3], ordered[2])
//        val skewRatio = max(topWidth, bottomWidth) / max(1.0, min(topWidth, bottomWidth))

        var widthScale = when {
            ratio in 1.2..1.9 -> 0.91
            ratio in 0.9..2.5 -> 0.89
            else -> 0.92
        }
//        widthScale -= when {
//            skewRatio > 1.30 -> 0.08
//            skewRatio > 1.16 -> 0.05
//            skewRatio > 1.08 -> 0.03
//            else -> 0.0
//        }
        widthScale = widthScale.coerceIn(0.78, 0.93)

        val topMid = midpoint(ordered[0], ordered[1])
        val bottomMid = midpoint(ordered[3], ordered[2])

        val adjustedTopLeft = scaleTowards(ordered[0], topMid, widthScale, working)
        val adjustedTopRight = scaleTowards(ordered[1], topMid, widthScale, working)
        val adjustedBottomRight = scaleTowards(ordered[2], bottomMid, widthScale, working)
        val adjustedBottomLeft = scaleTowards(ordered[3], bottomMid, widthScale, working)

        return orderCorners(
            listOf(
                adjustedTopLeft,
                adjustedTopRight,
                adjustedBottomRight,
                adjustedBottomLeft,
            ),
        )
    }

    private fun scoreCandidate(
        points: List<Point>,
        working: Mat,
        areaHint: Double,
        sourceTag: String,
    ): Double {
        val imageArea = working.width().toDouble() * working.height().toDouble()
        val area = polygonArea(points)
        val areaRatio = (area / imageArea).coerceIn(0.0, 1.0)
        val areaScore = when {
            areaRatio in 0.04..0.85 -> 1.0
            areaRatio in 0.02..0.92 -> 0.82
            else -> 0.58
        }

        val rect = Imgproc.boundingRect(MatOfPoint(*points.toTypedArray()))
        val extent = if (rect.area() > 0) area / rect.area().toDouble() else 0.0

        val center = Point(
            points.sumOf { it.x } / points.size,
            points.sumOf { it.y } / points.size,
        )
        val normalizedCenterDistance = distance(
            center,
            Point(working.width() / 2.0, working.height() / 2.0),
        ) / hypot(working.width().toDouble(), working.height().toDouble())
        val centerScore = 1.0 - normalizedCenterDistance.coerceIn(0.0, 1.0)

        val edges = listOf(
            distance(points[0], points[1]),
            distance(points[1], points[2]),
            distance(points[2], points[3]),
            distance(points[3], points[0]),
        )
        val width = (edges[0] + edges[2]) / 2.0
        val height = (edges[1] + edges[3]) / 2.0
        val ratio = max(width, height) / max(1.0, min(width, height))
        val ratioScore = when {
            ratio in 1.2..1.75 -> 1.0
            ratio in 1.0..2.4 -> 0.84
            ratio in 0.75..3.0 -> 0.6
            else -> 0.35
        }

        val angles = listOf(
            angle(points[3], points[0], points[1]),
            angle(points[0], points[1], points[2]),
            angle(points[1], points[2], points[3]),
            angle(points[2], points[3], points[0]),
        )
        val anglePenalty = angles
            .map { abs(it - 90.0) / 45.0 }
            .average()
            .coerceIn(0.0, 1.0)
        val angleScore = 1.0 - anglePenalty

        val borderTouchPenalty = borderPenalty(points, working)
        val contourConsistency = (min(1.0, area / max(1.0, areaHint)) * 0.5) + 0.5
        val sourceBonus = when {
            sourceTag.contains("hull") -> 0.02
            else -> 0.0
        }

        return (
            (areaScore * 0.22) +
                (extent * 0.18) +
                (centerScore * 0.14) +
                (ratioScore * 0.16) +
                (angleScore * 0.18) +
                (contourConsistency * 0.12) -
                (borderTouchPenalty * 0.12) +
                sourceBonus
            ).coerceIn(0.0, 1.2)
    }

    private fun borderPenalty(points: List<Point>, working: Mat): Double {
        val marginX = working.width() * 0.018
        val marginY = working.height() * 0.018
        val touches = points.count { point ->
            point.x <= marginX ||
                point.x >= working.width() - marginX ||
                point.y <= marginY ||
                point.y >= working.height() - marginY
        }
        return (touches / 4.0).coerceIn(0.0, 1.0)
    }

    private fun aspectRatio(points: List<Point>): Double {
        val topWidth = distance(points[0], points[1])
        val bottomWidth = distance(points[3], points[2])
        val leftHeight = distance(points[0], points[3])
        val rightHeight = distance(points[1], points[2])
        val width = (topWidth + bottomWidth) / 2.0
        val height = (leftHeight + rightHeight) / 2.0
        return max(width, height) / max(1.0, min(width, height))
    }

    private fun midpoint(a: Point, b: Point): Point {
        return Point((a.x + b.x) / 2.0, (a.y + b.y) / 2.0)
    }

    private fun scaleTowards(
        point: Point,
        center: Point,
        scale: Double,
        working: Mat,
    ): Point {
        val nextX = center.x + ((point.x - center.x) * scale)
        val nextY = center.y + ((point.y - center.y) * scale)
        return Point(
            nextX.coerceIn(0.0, working.width().toDouble()),
            nextY.coerceIn(0.0, working.height().toDouble()),
        )
    }

    private fun polygonArea(points: List<Point>): Double {
        var area = 0.0
        for (index in points.indices) {
            val current = points[index]
            val next = points[(index + 1) % points.size]
            area += (current.x * next.y) - (next.x * current.y)
        }
        return abs(area) / 2.0
    }

    private fun angle(a: Point, b: Point, c: Point): Double {
        val abX = a.x - b.x
        val abY = a.y - b.y
        val cbX = c.x - b.x
        val cbY = c.y - b.y
        val dot = (abX * cbX) + (abY * cbY)
        val magnitude = hypot(abX, abY) * hypot(cbX, cbY)
        if (magnitude == 0.0) {
            return 0.0
        }
        val cosine = (dot / magnitude).coerceIn(-1.0, 1.0)
        return Math.toDegrees(kotlin.math.acos(cosine))
    }

    private fun distance(a: Point, b: Point): Double = hypot(a.x - b.x, a.y - b.y)

    private fun orderCorners(points: List<Point>): List<Point> {
        val sums = points.associateWith { it.x + it.y }
        val diffs = points.associateWith { it.y - it.x }
        val topLeft = sums.minByOrNull { it.value }!!.key
        val bottomRight = sums.maxByOrNull { it.value }!!.key
        val topRight = diffs.minByOrNull { it.value }!!.key
        val bottomLeft = diffs.maxByOrNull { it.value }!!.key
        return listOf(topLeft, topRight, bottomRight, bottomLeft)
    }

    private fun normalize(point: Point, source: Mat): Map<String, Double> {
        val x = (point.x / source.width()).coerceIn(0.0, 1.0)
        val y = (point.y / source.height()).coerceIn(0.0, 1.0)
        return mapOf("x" to x, "y" to y)
    }

    private fun denormalize(point: Map<String, Double>?, source: Mat): Point {
        val x = ((point?.get("x") ?: 0.0) * source.width()).coerceIn(
            0.0,
            source.width().toDouble(),
        )
        val y = ((point?.get("y") ?: 0.0) * source.height()).coerceIn(
            0.0,
            source.height().toDouble(),
        )
        return Point(x, y)
    }

    private fun defaultFrame(): Map<String, Map<String, Double>> {
        return mapOf(
            "topLeft" to mapOf("x" to 0.08, "y" to 0.08),
            "topRight" to mapOf("x" to 0.92, "y" to 0.08),
            "bottomRight" to mapOf("x" to 0.92, "y" to 0.92),
            "bottomLeft" to mapOf("x" to 0.08, "y" to 0.92),
        )
    }
}
