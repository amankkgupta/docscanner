package com.devhoppers.docscanner

import org.opencv.android.OpenCVLoader
import org.opencv.core.Mat
import org.opencv.core.Size
import org.opencv.imgproc.Imgproc
import kotlin.math.max
import kotlin.math.roundToInt

internal val openCvAvailable by lazy { OpenCVLoader.initLocal() }

internal class ScanMats {
    private val owned = mutableListOf<Mat>()

    fun <T : Mat> own(mat: T): T = mat.also { owned.add(it) }

    fun resized(source: Mat, maxSide: Int): Mat {
        val side = max(source.cols(), source.rows())
        if (side <= maxSide) return source
        val scale = maxSide.toDouble() / side
        val width = (source.cols() * scale).roundToInt().coerceAtLeast(1)
        val height = (source.rows() * scale).roundToInt().coerceAtLeast(1)
        return own(Mat()).also {
            Imgproc.resize(source, it, Size(width.toDouble(), height.toDouble()), 0.0, 0.0, Imgproc.INTER_AREA)
        }
    }

    fun release() = owned.asReversed().forEach { it.release() }
}

internal inline fun <T> withScanMats(block: ScanMats.() -> T): T {
    val scope = ScanMats()
    try {
        return scope.block()
    } finally {
        scope.release()
    }
}
