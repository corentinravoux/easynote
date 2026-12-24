package io.easynote.onyx

import android.content.Context
import android.database.Cursor
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/** Only ever reads: the list of notebooks that the Notes app opens to other apps. */
class OnyxNotesPlugin : FlutterPlugin {
    private var channel: MethodChannel? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val context = binding.applicationContext
        val main = Handler(Looper.getMainLooper())
        channel = MethodChannel(binding.binaryMessenger, "easynote/onyx").apply {
            setMethodCallHandler { call, result ->
                if (call.method != "notes") return@setMethodCallHandler result.notImplemented()
                thread {
                    val rows = runCatching { notes(context) }
                    main.post {
                        rows.fold({ result.success(it) }, { result.error("notes", it.message, null) })
                    }
                }
            }
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    private fun notes(context: Context): List<Map<String, Any?>>? {
        val uri = Uri.parse("content://com.onyx.android.sdk.note.ContentProvider/NoteModel")
        val columns = arrayOf(
            "uniqueId", "parentUniqueId", "title", "type", "status", "encryptionType", "pageNameList",
        )
        return context.contentResolver.query(uri, columns, null, null, null)?.use { c ->
            buildList {
                while (c.moveToNext()) {
                    add(columns.indices.associate { i ->
                        columns[i] to if (c.getType(i) == Cursor.FIELD_TYPE_INTEGER) c.getLong(i) else c.getString(i)
                    })
                }
            }
        }
    }
}
