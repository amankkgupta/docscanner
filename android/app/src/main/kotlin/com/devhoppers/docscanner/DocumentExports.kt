package com.devhoppers.docscanner

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.concurrent.Executors

internal class DocumentExports(private val activity: Activity) {
    private data class ExportFile(val source: File, val name: String)

    private data class PickerRequest(
        val code: Int,
        val files: List<ExportFile>,
        val result: MethodChannel.Result,
    )

    private val worker = Executors.newSingleThreadExecutor()
    private var picker: PickerRequest? = null
    private var busy = false

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (busy) {
            result.error("export_busy", "Wait for the current export to finish.", null)
            return
        }
        try {
            when (call.method) {
                "savePdf" -> {
                    val file = exportFile(call.argument("path"), call.argument("name"))
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                        .setType("application/pdf")
                        .putExtra(Intent.EXTRA_TITLE, file.name)
                    openPicker(intent, PDF_REQUEST, listOf(file), result)
                }
                "saveImages" -> {
                    val files = call.argument<List<Map<String, String>>>("images").orEmpty()
                        .map { exportFile(it["path"], it["name"]) }
                    require(files.isNotEmpty()) { "Add a page before exporting this scan." }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        val folder = requireNotNull(call.argument<String>("folder"))
                        require('/' !in folder && '\\' !in folder)
                        runExport(result) { saveToPictures(files, folder) }
                    } else {
                        openPicker(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), FOLDER_REQUEST, files, result)
                    }
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            picker = null
            busy = false
            result.error("export_failed", error.localizedMessage ?: "Could not start the export.", null)
        }
    }

    @Suppress("DEPRECATION")
    private fun openPicker(
        intent: Intent,
        code: Int,
        files: List<ExportFile>,
        result: MethodChannel.Result,
    ) {
        busy = true
        picker = PickerRequest(code, files, result)
        activity.startActivityForResult(intent, code)
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, intent: Intent?): Boolean {
        val request = picker ?: return false
        if (requestCode != request.code) return false
        picker = null
        val uri = intent?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            busy = false
            request.result.success(null)
            return true
        }
        runExport(request.result) {
            if (requestCode == PDF_REQUEST) {
                copyDocument(request.files.single(), uri)
                "PDF saved"
            } else {
                saveToFolder(request.files, uri)
            }
        }
        return true
    }

    fun close() {
        picker?.result?.success(null)
        picker = null
        worker.shutdown()
    }

    private fun runExport(result: MethodChannel.Result, action: () -> String) {
        busy = true
        worker.execute {
            try {
                val message = action()
                activity.runOnUiThread {
                    busy = false
                    result.success(message)
                }
            } catch (error: Exception) {
                activity.runOnUiThread {
                    busy = false
                    result.error("export_failed", error.localizedMessage ?: "Could not save the scan.", null)
                }
            }
        }
    }

    private fun exportFile(path: String?, name: String?): ExportFile {
        require(!path.isNullOrBlank() && !name.isNullOrBlank() && '/' !in name && '\\' !in name) {
            "Invalid export file."
        }
        val source = File(path)
        if (!source.isFile) throw IOException("A scan image or PDF is missing.")
        return ExportFile(source, name)
    }

    private fun copyDocument(file: ExportFile, uri: Uri) {
        try {
            copy(file, uri)
        } catch (error: Exception) {
            runCatching { DocumentsContract.deleteDocument(activity.contentResolver, uri) }
            throw error
        }
    }

    private fun copy(file: ExportFile, uri: Uri) {
        val output = activity.contentResolver.openOutputStream(uri, "w")
            ?: throw IOException("Could not open the export destination.")
        output.use { stream -> file.source.inputStream().use { it.copyTo(stream) } }
    }

    @android.annotation.TargetApi(Build.VERSION_CODES.Q)
    private fun saveToPictures(files: List<ExportFile>, folder: String): String {
        val resolver = activity.contentResolver
        val collection = MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val directory = "${Environment.DIRECTORY_PICTURES}/DocScan/$folder"
        val added = mutableListOf<Uri>()
        try {
            for (file in files) {
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, file.name)
                    put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
                    put(MediaStore.Images.Media.RELATIVE_PATH, directory)
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
                val uri = resolver.insert(collection, values)
                    ?: throw IOException("Could not create a JPG in Pictures.")
                added.add(uri)
                copy(file, uri)
            }
            val published = ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }
            for (uri in added) {
                if (resolver.update(uri, published, null, null) != 1) {
                    throw IOException("Could not publish the exported JPG.")
                }
            }
        } catch (error: Exception) {
            for (uri in added) runCatching { resolver.delete(uri, null, null) }
            throw error
        }
        return "${imageCount(files)} saved to $directory"
    }

    private fun saveToFolder(files: List<ExportFile>, tree: Uri): String {
        val resolver = activity.contentResolver
        val folder = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val added = mutableListOf<Uri>()
        try {
            for (file in files) {
                val uri = DocumentsContract.createDocument(resolver, folder, "image/jpeg", file.name)
                    ?: throw IOException("Could not create a JPG in the selected folder.")
                added.add(uri)
                copy(file, uri)
            }
        } catch (error: Exception) {
            for (uri in added) runCatching { DocumentsContract.deleteDocument(resolver, uri) }
            throw error
        }
        return "${imageCount(files)} saved to the selected folder"
    }

    private fun imageCount(files: List<ExportFile>): String =
        if (files.size == 1) "1 JPG" else "${files.size} JPGs"

    companion object {
        private const val PDF_REQUEST = 8141
        private const val FOLDER_REQUEST = 8142
    }
}
