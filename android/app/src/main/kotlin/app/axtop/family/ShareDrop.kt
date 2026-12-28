package app.axtop.family

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import java.io.File
import java.util.UUID
import org.json.JSONArray
import org.json.JSONObject

/**
 * Where a file or a text is put down for the Dart side: in the cache of the
 * app, as `share/<id>.json` with a file next to it as `<id>.bin`, or
 * several as `<id>-<n>.bin`.
 * `SharedContent` in Dart reads it by its id.
 */
internal class ShareDrop(private val context: Context) {
  private val directory = File(context.cacheDir, "share")

  /**
   * Clears what has lain there for a day and names what comes next. What is
   * younger may still belong to an open form.
   */
  private fun fresh(): String {
    directory.mkdirs()
    val old = System.currentTimeMillis() - 24 * 60 * 60 * 1000L
    directory.listFiles()?.forEach { if (it.lastModified() < old) it.delete() }
    return UUID.randomUUID().toString()
  }

  /** Puts down text and, where given, the file behind [stream]; the id. */
  fun put(text: String, subject: String, stream: Uri?, type: String?): String {
    val id = fresh()
    val json = JSONObject()
    json.put("text", text)
    json.put("subject", subject)
    if (stream != null) {
      val copy = File(directory, "$id.bin")
      if (copyWithin(stream, copy)) {
        json.put("file", describe(copy, nameOf(stream), context.contentResolver.getType(stream) ?: type ?: ""))
      } else {
        copy.delete()
        json.put("too_large", true)
      }
    }
    File(directory, "$id.json").writeText(json.toString())
    return id
  }

  /**
   * Puts down the files behind [streams], at most [max] of them; the id.
   * The description lists those that were copied (`files`) and counts the
   * rest: larger than the app takes (`too_large`), not readable
   * (`unreadable`), more than [max] (`left_out`).
   */
  fun putAll(streams: List<Uri>, max: Int): String {
    val id = fresh()
    val files = JSONArray()
    var tooLarge = 0
    var unreadable = 0
    for ((index, stream) in streams.take(max).withIndex()) {
      val copy = File(directory, "$id-$index.bin")
      try {
        if (!copyWithin(stream, copy)) {
          copy.delete()
          tooLarge++
        } else if (!copy.exists()) {
          unreadable++
        } else {
          files.put(describe(copy, nameOf(stream), context.contentResolver.getType(stream) ?: ""))
        }
      } catch (e: Exception) {
        copy.delete()
        unreadable++
      }
    }
    val json = JSONObject()
    json.put("text", "")
    json.put("subject", "")
    json.put("files", files)
    json.put("too_large", tooLarge)
    json.put("unreadable", unreadable)
    json.put("left_out", maxOf(0, streams.size - max))
    File(directory, "$id.json").writeText(json.toString())
    return id
  }

  /** Puts down the file [write] fills, under [name]; the id. */
  fun putFile(name: String, mime: String, write: (File) -> Unit): String {
    val id = fresh()
    val file = File(directory, "$id.bin")
    write(file)
    val json = JSONObject()
    json.put("text", "")
    json.put("subject", "")
    json.put("file", describe(file, name, mime))
    File(directory, "$id.json").writeText(json.toString())
    return id
  }

  private fun describe(file: File, name: String, mime: String): JSONObject {
    val described = JSONObject()
    described.put("path", file.absolutePath)
    described.put("name", name)
    described.put("mime", mime)
    return described
  }

  /** Copies the file; `false` when it is larger than the app takes. */
  fun copyWithin(source: Uri, target: File): Boolean {
    val input = context.contentResolver.openInputStream(source) ?: return true
    input.use { stream ->
      target.outputStream().use { out ->
        val buffer = ByteArray(64 * 1024)
        var total = 0L
        while (true) {
          val read = stream.read(buffer)
          if (read < 0) break
          total += read
          if (total > MAX_BYTES) return false
          out.write(buffer, 0, read)
        }
      }
    }
    return true
  }

  private fun nameOf(source: Uri): String {
    try {
      context.contentResolver
          .query(source, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
          ?.use { if (it.moveToFirst() && !it.isNull(0)) return it.getString(0) }
    } catch (e: Exception) {
      // Not every app tells the name.
    }
    return if (source.scheme == "file") source.lastPathSegment ?: "" else ""
  }

  companion object {
    const val MAX_BYTES = 30L * 1024 * 1024
  }
}
