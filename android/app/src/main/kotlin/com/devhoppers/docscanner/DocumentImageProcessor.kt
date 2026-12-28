package com.devhoppers.docscanner

import org.opencv.core.Core
import org.opencv.core.CvType
import org.opencv.core.Mat
import org.opencv.core.MatOfByte
import org.opencv.core.MatOfInt
import org.opencv.core.MatOfPoint2f
import org.opencv.core.Point
import org.opencv.core.Scalar
import org.opencv.core.Size
import org.opencv.imgcodecs.Imgcodecs
import org.opencv.imgproc.Imgproc
import kotlin.math.hypot
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

internal class DocumentImageProcessor {
    fun render(
        path: String,
        corners: Map<String, Map<String, Double>>?,
        filter: String,
        preview: Boolean,
    ): Map<String, Any> = withScanMats {
        check(openCvAvailable)
        val decoded = own(Imgcodecs.imread(path, Imgcodecs.IMREAD_COLOR))
        require(decoded.cols() >= 2 && decoded.rows() >= 2) { "Unable to read the captured image." }

        val source = if (preview && corners == null) resized(decoded, 1400) else decoded
        val page = if (corners == null) source else {
            val points = listOf("topLeft", "topRight", "bottomRight", "bottomLeft").map { key ->
                val point = requireNotNull(corners[key])
                val x = requireNotNull(point["x"])
                val y = requireNotNull(point["y"])
                require(x in 0.0..1.0 && y in 0.0..1.0)
                Point(x * (source.cols() - 1), y * (source.rows() - 1))
            }
            warpPage(source, points, if (preview) 1400 else null)
        }
        val rendered = when (filter) {
            "original" -> page
            "autoEnhance" -> enhanceColor(page)
            "grayscale" -> normalizePaper(gray(page))
            "blackWhite" -> blackWhite(normalizePaper(gray(page)))
            else -> throw IllegalArgumentException("Unknown scan filter")
        }

        val encoded = own(MatOfByte())
        val options = own(MatOfInt(Imgcodecs.IMWRITE_JPEG_QUALITY, if (preview) 90 else 96))
        check(Imgcodecs.imencode(".jpg", rendered, encoded, options)) { "Could not encode the scan." }
        mapOf("bytes" to encoded.toArray(), "width" to rendered.cols(), "height" to rendered.rows())
    }

    private fun ScanMats.gray(page: Mat) = own(Mat()).also {
        Imgproc.cvtColor(page, it, Imgproc.COLOR_BGR2GRAY)
    }

    private fun ScanMats.enhanceColor(page: Mat): Mat {
        val lab = own(Mat())
        Imgproc.cvtColor(page, lab, Imgproc.COLOR_BGR2Lab)
        val luminance = own(Mat())
        Core.extractChannel(lab, luminance, 0)
        Core.insertChannel(normalizePaper(luminance), lab, 0)
        return own(Mat()).also { Imgproc.cvtColor(lab, it, Imgproc.COLOR_Lab2BGR) }
    }

    private fun ScanMats.normalizePaper(luminance: Mat): Mat {
        // Estimate the slowly varying paper illumination at low resolution.
        val sampled = resized(luminance, 150)
        val window = (min(sampled.cols(), sampled.rows()) / 10).coerceIn(3, 17) or 1
        val kernel = own(Imgproc.getStructuringElement(
            Imgproc.MORPH_ELLIPSE, Size(window.toDouble(), window.toDouble()),
        ))
        val background = own(Mat())
        Imgproc.morphologyEx(sampled, background, Imgproc.MORPH_CLOSE, kernel)
        Imgproc.GaussianBlur(background, background, Size(0.0, 0.0), 1.8)
        Core.max(background, Scalar(125.0), background)
        Core.min(background, Scalar(245.0), background)

        val shading = own(Mat())
        Imgproc.resize(background, shading, luminance.size(), 0.0, 0.0, Imgproc.INTER_LINEAR)
        val corrected = own(Mat(luminance.rows(), luminance.cols(), CvType.CV_8UC1))
        // Keep floating-point gains bounded even for the camera's largest stills.
        for (top in 0 until luminance.rows() step 256) {
            val bottom = min(top + 256, luminance.rows())
            withScanMats {
                val input = own(luminance.rowRange(top, bottom))
                val output = own(corrected.rowRange(top, bottom))
                val strip = own(shading.rowRange(top, bottom))
                val gains = own(Mat())
                Core.divide(245.0, strip, gains, CvType.CV_32F)
                Core.multiply(input, gains, output, 1.0, CvType.CV_8U)
                Core.addWeighted(output, 0.84, input, 0.16, 0.0, output)
            }
        }
        return corrected
    }

    private fun ScanMats.blackWhite(luminance: Mat): Mat {
        val output = own(Mat())
        val side = min(luminance.cols(), luminance.rows())
        if (side < 12) {
            Imgproc.threshold(luminance, output, 0.0, 255.0, Imgproc.THRESH_BINARY or Imgproc.THRESH_OTSU)
        } else {
            val block = (side / 32).coerceIn(11, 95) or 1
            Imgproc.adaptiveThreshold(
                luminance, output, 255.0, Imgproc.ADAPTIVE_THRESH_GAUSSIAN_C,
                Imgproc.THRESH_BINARY, block, 10.0,
            )
        }
        return output
    }
}

internal fun ScanMats.warpPage(source: Mat, points: List<Point>, limit: Int? = null): Mat {
    fun distance(a: Point, b: Point) = hypot(a.x - b.x, a.y - b.y)
    val (tl, tr, br, bl) = points
    val width = maxOf(distance(tl, tr), distance(bl, br)) + 1
    val height = maxOf(distance(tl, bl), distance(tr, br)) + 1
    val areaScale = sqrt(min(1.0, source.total() / (width * height)))
    val scale = if (limit == null) areaScale else min(areaScale, limit / maxOf(width, height))
    val w = (width * scale).roundToInt().coerceAtLeast(2)
    val h = (height * scale).roundToInt().coerceAtLeast(2)
    val to = own(MatOfPoint2f(
        Point(0.0, 0.0), Point(w - 1.0, 0.0), Point(w - 1.0, h - 1.0), Point(0.0, h - 1.0),
    ))
    val transform = own(Imgproc.getPerspectiveTransform(own(MatOfPoint2f(*points.toTypedArray())), to))
    return own(Mat()).also {
        Imgproc.warpPerspective(source, it, transform, Size(w.toDouble(), h.toDouble()), Imgproc.INTER_CUBIC)
    }
}
