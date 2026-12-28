package com.devhoppers.docscanner

import org.opencv.core.Core
import org.opencv.core.CvType
import org.opencv.core.Mat
import org.opencv.core.MatOfDouble
import org.opencv.core.MatOfPoint
import org.opencv.core.MatOfPoint2f
import org.opencv.core.Point
import org.opencv.core.Rect
import org.opencv.core.Size
import org.opencv.imgcodecs.Imgcodecs
import org.opencv.imgproc.Imgproc
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

internal class DocumentEdgeDetector {
    private data class Candidate(
        val corners: List<Point>,
        val score: Double,
        val sideSupport: List<Double>,
    )

    private class Pixels(image: Mat) {
        val width = image.cols()
        val height = image.rows()
        private val data = ByteArray(width * height).also { image.get(0, 0, it) }

        fun at(x: Double, y: Double): Int {
            val ix = x.roundToInt()
            val iy = y.roundToInt()
            return if (ix in 0 until width && iy in 0 until height) {
                data[iy * width + ix].toInt() and 255
            } else {
                -1
            }
        }
    }

    fun analyzePhoto(path: String): Map<String, Any?> = withScanMats {
        check(openCvAvailable)
        val gray = own(Imgcodecs.imread(path, Imgcodecs.IMREAD_GRAYSCALE))
        require(!gray.empty()) { "Unable to read the captured image." }
        val small = resized(gray, 1800)
        val (candidate, strong) = detect(small)
        if (candidate == null) return@withScanMats result(gray, null, false, quality(resized(gray, 640)))
        val corners = candidate.corners.map { point ->
            Point(
                point.x * (gray.cols() - 1) / (small.cols() - 1),
                point.y * (gray.rows() - 1) / (small.rows() - 1),
            )
        }
        val refined = refine(gray, corners)
        result(gray, refined, strong, quality(small, candidate.corners))
    }

    fun analyzeFrame(
        bytes: ByteArray,
        width: Int,
        height: Int,
        rotation: Int,
        mirrored: Boolean,
    ): Map<String, Any?> = withScanMats {
        check(openCvAvailable)
        require(width in 2..640 && height in 2..640 && bytes.size == width * height)
        val gray = own(Mat(height, width, CvType.CV_8UC1))
        gray.put(0, 0, bytes)
        val upright = if (rotation == 0) gray else own(Mat()).also {
            val code = when (rotation) {
                90 -> Core.ROTATE_90_CLOCKWISE
                180 -> Core.ROTATE_180
                270 -> Core.ROTATE_90_COUNTERCLOCKWISE
                else -> throw IllegalArgumentException("Unsupported frame rotation")
            }
            Core.rotate(gray, it, code)
        }
        if (mirrored) Core.flip(upright, upright, 1)

        val (candidate, strong) = detect(upright)
        val points = candidate?.corners
        result(upright, points, strong, quality(upright, points))
    }

    private fun detect(gray: Mat): Pair<Candidate?, Boolean> = withScanMats {
        val size = min(gray.rows(), gray.cols())
        if (size < 24) return@withScanMats Pair(null, false)

        val blurred = own(Mat())
        val edges = own(Mat())
        val closed = own(Mat())
        val adaptive = own(Mat())
        val kernelSize = (size / 240).coerceIn(1, 5) or 1
        val kernel = own(Imgproc.getStructuringElement(
            Imgproc.MORPH_RECT, Size(kernelSize.toDouble(), kernelSize.toDouble()),
        ))
        Imgproc.GaussianBlur(gray, blurred, Size(3.0, 3.0), 0.0)
        Imgproc.Canny(blurred, edges, 22.0, 72.0)
        Imgproc.morphologyEx(edges, closed, Imgproc.MORPH_CLOSE, kernel)
        val blockSize = (size / 13).coerceIn(9, 81) or 1
        Imgproc.adaptiveThreshold(
            blurred, adaptive, 255.0, Imgproc.ADAPTIVE_THRESH_GAUSSIAN_C,
            Imgproc.THRESH_BINARY_INV, blockSize, 11.0,
        )
        Imgproc.morphologyEx(adaptive, adaptive, Imgproc.MORPH_CLOSE, kernel)

        val source = Pixels(blurred)
        val gradient = Pixels(edges)
        val candidates = listOf(closed, adaptive)
            .flatMap { mask -> candidates(mask, source, gradient) }
            .sortedByDescending { it.score }
        val best = candidates.firstOrNull() ?: return@withScanMats Pair(null, false)
        val diagonal = hypot(source.width.toDouble(), source.height.toDouble())
        val ambiguous = candidates.drop(1).any { other ->
            other.score >= best.score - 0.045 &&
                best.corners.zip(other.corners).map { (a, b) -> distance(a, b) }.average() > 0.07 * diagonal
        }
        val confident = !ambiguous && best.sideSupport.average() >= 0.65 &&
            best.sideSupport.all { it >= 0.45 }
        Pair(best, confident)
    }

    private fun candidates(mask: Mat, gray: Pixels, edges: Pixels): List<Candidate> = withScanMats {
        val contours = mutableListOf<MatOfPoint>()
        try {
            Imgproc.findContours(mask, contours, own(Mat()), Imgproc.RETR_LIST, Imgproc.CHAIN_APPROX_SIMPLE)
        } finally {
            contours.forEach { own(it) }
        }
        val imageArea = gray.width.toDouble() * gray.height
        val minimumArea = imageArea * 0.025
        val contoursByArea = contours.asSequence()
            .map { it to Imgproc.contourArea(it) }
            .filter { (_, area) -> area >= minimumArea }
            .sortedByDescending { (_, area) -> area }.take(16)

        buildList {
            for ((contour, _) in contoursByArea) {
                withScanMats {
                    val curve = own(MatOfPoint2f(*contour.toArray()))
                    val approx = own(MatOfPoint2f())
                    val perimeter = Imgproc.arcLength(curve, true)
                    for (scale in doubleArrayOf(0.013, 0.023, 0.036)) {
                        Imgproc.approxPolyDP(curve, approx, scale * perimeter, true)
                        if (approx.total() != 4L) continue
                        val points = order(approx.toArray().toList())
                        val area = area(points) / imageArea
                        if (area < 0.025 || area > 0.965 || !validQuad(points, min(gray.width, gray.height) * 0.05)) {
                            continue
                        }
                        val supports = points.indices.map { index ->
                            sideSupport(gray, edges, points[index], points[(index + 1) % 4])
                        }
                        val weakest = supports.min()
                        val mean = supports.average()
                        if (mean < 0.50 || weakest < 0.29) continue
                        add(Candidate(points, 0.63 * mean + 0.25 * weakest + 0.12 * sqrt(area), supports))
                    }
                }
            }
        }
    }

    private fun sideSupport(gray: Pixels, edges: Pixels, start: Point, end: Point): Double {
        val length = distance(start, end)
        val nx = (start.y - end.y) / length
        val ny = (end.x - start.x) / length
        val band = (min(gray.width, gray.height) / 210).coerceIn(2, 7)
        var votes = 0
        for (sample in 0 until 30) {
            val t = 0.07 + 0.86 * (sample + 0.5) / 30
            val x = start.x + t * (end.x - start.x)
            val y = start.y + t * (end.y - start.y)
            val inner = gray.at(x + nx * (band + 3), y + ny * (band + 3))
            val outer = gray.at(x - nx * (band + 3), y - ny * (band + 3))
            if (inner < 0 || outer < 0) continue
            if (abs(inner - outer) >= 23 ||
                abs(inner - outer) >= 9 && (-band..band).any { offset ->
                    edges.at(x + nx * offset, y + ny * offset) > 0
                }) {
                votes++
            }
        }
        return votes / 30.0
    }

    private fun refine(gray: Mat, corners: List<Point>): List<Point> = withScanMats {
        val pixels = Pixels(gray)
        val radius = (min(pixels.width, pixels.height) / 130).coerceIn(3, 22)
        val lines = corners.indices.map { index ->
            val a = corners[index]
            val b = corners[(index + 1) % 4]
            val len = distance(a, b)
            val nx = (a.y - b.y) / len
            val ny = (b.x - a.x) / len
            val fitPoints = mutableListOf<Point>()
            for (sample in 0 until 32) {
                val t = 0.10 + 0.80 * (sample + 0.5) / 32
                val x = a.x + (b.x - a.x) * t
                val y = a.y + (b.y - a.y) * t
                var best = 13.0
                var point: Point? = null
                for (offset in -radius..radius) {
                    val px = x + nx * offset
                    val py = y + ny * offset
                    val l = pixels.at(px - 2 * nx, py - 2 * ny)
                    val r = pixels.at(px + 2 * nx, py + 2 * ny)
                    if (l < 0 || r < 0) continue
                    val strength = abs(l - r) - 0.5 * abs(offset)
                    if (strength > best) {
                        best = strength
                        point = Point(px, py)
                    }
                }
                point?.let(fitPoints::add)
            }
            if (fitPoints.size < 13) return@withScanMats corners
            val line = own(Mat())
            Imgproc.fitLine(
                own(MatOfPoint2f(*fitPoints.toTypedArray())), line, Imgproc.DIST_HUBER, 0.0, 0.02, 0.02,
            )
            FloatArray(4).also { line.get(0, 0, it) }
        }
        val refined = corners.indices.map { index ->
            val before = lines[(index + 3) % 4]
            val after = lines[index]
            val a = intersection(before, after) ?: return@withScanMats corners
            if (distance(a, corners[index]) > radius * 2.0) return@withScanMats corners
            Point(a.x.coerceIn(0.0, pixels.width - 1.0), a.y.coerceIn(0.0, pixels.height - 1.0))
        }
        if (validQuad(refined, 2.0)) refined else corners
    }

    private fun intersection(a: FloatArray, b: FloatArray): Point? {
        val determinant = a[0] * b[1] - a[1] * b[0]
        if (abs(determinant) < 0.10f) return null
        val t = ((b[2] - a[2]) * b[1] - (b[3] - a[3]) * b[0]) / determinant
        return Point((a[2] + t * a[0]).toDouble(), (a[3] + t * a[1]).toDouble())
    }

    private fun quality(gray: Mat, corners: List<Point>? = null): String? = withScanMats {
        val edge = min(gray.cols(), gray.rows())
        if (edge < 24) return@withScanMats null
        var sample = if (corners == null) gray else warpPage(gray, corners, 420)
        if (sample.cols() < 16 || sample.rows() < 16) return@withScanMats null
        val insetX = sample.cols() / 12
        val insetY = sample.rows() / 12
        sample = own(sample.submat(Rect(insetX, insetY, sample.cols() - 2 * insetX, sample.rows() - 2 * insetY)))
        sample = resized(sample, 380)
        val mean = own(MatOfDouble())
        val deviation = own(MatOfDouble())
        Core.meanStdDev(sample, mean, deviation)
        if (mean.toArray()[0] < 56) return@withScanMats "tooDark"
        if (corners == null) return@withScanMats null

        // Evaluate focus at a consistent size. Uniform sheets have little detail to assess.
        val contrast = deviation.toArray()[0]
        if (contrast >= 17) {
            val laplacian = own(Mat())
            Imgproc.Laplacian(sample, laplacian, CvType.CV_16S)
            Core.meanStdDev(laplacian, mean, deviation)
            val spread = deviation.toArray()[0]
            if (spread * spread < 32) return@withScanMats "blurry"
        }

        // A compact clipped highlight surrounded by darker paper suggests glare.
        val clipped = own(Mat())
        Imgproc.threshold(sample, clipped, 251.0, 255.0, Imgproc.THRESH_BINARY)
        val clippedFraction = Core.countNonZero(clipped).toDouble() / sample.total()
        if (clippedFraction in 0.015..0.32 && Core.mean(sample).`val`[0] < 218) {
            val blobs = mutableListOf<MatOfPoint>()
            try {
                Imgproc.findContours(clipped, blobs, own(Mat()), Imgproc.RETR_EXTERNAL, Imgproc.CHAIN_APPROX_SIMPLE)
                if (blobs.any { blob ->
                        val rect = Imgproc.boundingRect(blob)
                        val area = Imgproc.contourArea(blob)
                        area > 0.016 * sample.total() &&
                            rect.x > 0 && rect.y > 0 && rect.br().x < sample.cols() && rect.br().y < sample.rows() &&
                            rect.area() > 0 && area / rect.area() > 0.55
                    }) {
                    return@withScanMats "glare"
                }
            } finally {
                blobs.forEach { own(it) }
            }
        }
        null
    }

    private fun result(gray: Mat, corners: List<Point>?, strong: Boolean, issue: String?): Map<String, Any?> {
        val names = listOf("topLeft", "topRight", "bottomRight", "bottomLeft")
        val normalized = corners?.map {
            mapOf("x" to it.x / (gray.cols() - 1), "y" to it.y / (gray.rows() - 1))
        }
        return mapOf(
            "corners" to normalized?.let { names.zip(it).toMap() },
            "confidence" to if (corners == null) "none" else if (strong) "strong" else "tentative",
            "issue" to issue,
            "width" to gray.cols(),
            "height" to gray.rows(),
        )
    }

    private fun distance(a: Point, b: Point) = hypot(a.x - b.x, a.y - b.y)

    private fun area(points: List<Point>) = abs(points.indices.sumOf { index ->
        val a = points[index]
        val b = points[(index + 1) % 4]
        a.x * b.y - a.y * b.x
    }) / 2

    private fun validQuad(points: List<Point>, minSide: Double): Boolean = points.indices.all { i ->
        val a = points[i]
        val b = points[(i + 1) % 4]
        val c = points[(i + 2) % 4]
        val d1 = distance(a, b)
        val d2 = distance(b, c)
        val cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
        d1 >= minSide && cross > d1 * d2 * 0.21
    }

    private fun order(points: List<Point>): List<Point> {
        val centerX = points.map { it.x }.average()
        val centerY = points.map { it.y }.average()
        val clockwise = points.sortedBy { atan2(it.y - centerY, it.x - centerX) }
        val start = clockwise.indices.minBy { clockwise[it].x + clockwise[it].y }
        return clockwise.drop(start) + clockwise.take(start)
    }
}
