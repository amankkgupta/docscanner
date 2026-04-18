package com.devhoppers.docscanner

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.os.Handler
import android.os.Looper
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val channelName = "document_scanner/edge_detection"
    private val edgeDetectionExecutor = Executors.newSingleThreadExecutor()
    private val edgeDetector = DocumentEdgeDetector()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "detectEdges" -> {
                        val imagePath = call.argument<String>("imagePath")
                        if (imagePath.isNullOrBlank()) {
                            result.error("invalid_path", "Missing image path", null)
                            return@setMethodCallHandler
                        }

                        edgeDetectionExecutor.execute {
                            try {
                                // OpenCV-based contour detection is the common native scanner
                                // approach for finding 4 document corners with good offline speed.
                                val corners = edgeDetector.detectDocumentCorners(imagePath)
                                mainHandler.post {
                                    result.success(corners)
                                }
                            } catch (error: Exception) {
                                mainHandler.post {
                                    result.error(
                                        "edge_detection_failed",
                                        error.message,
                                        null,
                                    )
                                }
                            }
                        }
                    }
                    "warpDocument" -> {
                        val imagePath = call.argument<String>("imagePath")
                        val corners =
                            call.argument<Map<String, Map<String, Double>>>("corners")
                        if (imagePath.isNullOrBlank() || corners == null) {
                            result.error(
                                "invalid_warp_args",
                                "Missing image path or corners",
                                null,
                            )
                            return@setMethodCallHandler
                        }

                        edgeDetectionExecutor.execute {
                            try {
                                val warpedBytes = edgeDetector.warpDocument(
                                    imagePath,
                                    corners,
                                )
                                mainHandler.post {
                                    result.success(warpedBytes)
                                }
                            } catch (error: Exception) {
                                mainHandler.post {
                                    result.error(
                                        "warp_failed",
                                        error.message,
                                        null,
                                    )
                                }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        edgeDetectionExecutor.shutdown()
        super.onDestroy()
    }
}
