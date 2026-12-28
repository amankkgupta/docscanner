package com.devhoppers.docscanner

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import android.content.Intent
import android.os.Handler
import android.os.Looper
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val exports = DocumentExports(this)
    private val channelName = "document_scanner/edge_detection"
    private val edgeDetectionExecutor = Executors.newSingleThreadExecutor()
    private val edgeDetector = DocumentEdgeDetector()
    private val imageProcessor = DocumentImageProcessor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "document_scanner/export")
            .setMethodCallHandler(exports::handle)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler(::handleScannerCall)
    }

    private fun handleScannerCall(call: MethodCall, result: MethodChannel.Result) {
        val action: () -> Any = when (call.method) {
            "analyzePhoto" -> ({
                edgeDetector.analyzePhoto(requireNotNull(call.argument<String>("imagePath")))
            })
            "analyzeFrame" -> ({
                edgeDetector.analyzeFrame(
                    requireNotNull(call.argument<ByteArray>("luma")),
                    requireNotNull(call.argument<Int>("width")),
                    requireNotNull(call.argument<Int>("height")),
                    requireNotNull(call.argument<Int>("rotation")),
                    call.argument<Boolean>("mirrored") ?: false,
                )
            })
            "renderDocument" -> ({
                imageProcessor.render(
                    requireNotNull(call.argument<String>("imagePath")),
                    call.argument<Map<String, Map<String, Double>>>("corners"),
                    requireNotNull(call.argument<String>("filter")),
                    call.argument<Boolean>("preview") ?: false,
                )
            })
            else -> {
                result.notImplemented()
                return
            }
        }
        edgeDetectionExecutor.execute {
            try {
                val output = action()
                mainHandler.post { result.success(output) }
            } catch (error: Exception) {
                mainHandler.post { result.error("scan_processing_failed", error.message, null) }
            } catch (error: LinkageError) {
                mainHandler.post { result.error("scanner_unavailable", error.message, null) }
            }
        }
    }

    @Deprecated("Deprecated in Android")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!exports.onActivityResult(requestCode, resultCode, data)) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onDestroy() {
        exports.close()
        edgeDetectionExecutor.shutdown()
        super.onDestroy()
    }
}
