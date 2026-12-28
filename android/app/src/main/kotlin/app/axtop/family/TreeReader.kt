package app.axtop.family

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import java.io.File
import java.text.Normalizer
import java.util.UUID
import org.json.JSONArray
import org.json.JSONObject

/**
 * Reads a folder the person chose in the chooser of the system: which files
 * lie in it and under it, and one of them at a time into the cache of the
 * app (`tree/<id>.bin`). Nothing is copied before it is asked for.
 */
internal class TreeReader(private val context: Context) {
  private val directory = File(context.cacheDir, "tree")

  /**
   * The files under [tree], at most [max], as JSON: the `name` of the
   * folder, `files` with `path` (from the folder on, the folder first),
   * `uri`, `mime` and `size`, and `more` where it holds more than that.
   */
  fun read(tree: Uri, max: Int): String {
    directory.deleteRecursively()
    val resolver = context.contentResolver
    val rootId = DocumentsContract.getTreeDocumentId(tree)
    var rootName = ""
    resolver
        .query(
            DocumentsContract.buildDocumentUriUsingTree(tree, rootId),
            arrayOf(Document.COLUMN_DISPLAY_NAME),
            null,
            null,
            null)
        ?.use { if (it.moveToFirst() && !it.isNull(0)) rootName = named(it.getString(0)) }
    if (rootName.isEmpty()) rootName = named(rootId.substringAfterLast('/').substringAfterLast(':'))

    val files = JSONArray()
    var more = false
    // The folders still to read, each with its path.
    val waiting = ArrayDeque<Pair<String, String>>()
    waiting.add(rootId to rootName)
    var read = 0
    while (waiting.isNotEmpty() && !more) {
      val (id, path) = waiting.removeFirst()
      if (++read > MAX_FOLDERS) {
        more = true
        break
      }
      val cursor =
          resolver.query(
              DocumentsContract.buildChildDocumentsUriUsingTree(tree, id),
              arrayOf(
                  Document.COLUMN_DOCUMENT_ID,
                  Document.COLUMN_DISPLAY_NAME,
                  Document.COLUMN_MIME_TYPE,
                  Document.COLUMN_SIZE),
              null,
              null,
              null) ?: continue
      try {
        while (cursor.moveToNext()) {
          if (cursor.isNull(0) || cursor.isNull(1)) continue
          val childId = cursor.getString(0)
          val childPath = path + "/" + named(cursor.getString(1))
          val mime = if (cursor.isNull(2)) "" else cursor.getString(2)
          if (mime == Document.MIME_TYPE_DIR) {
            waiting.add(childId to childPath)
            continue
          }
          if (files.length() >= max) {
            more = true
            break
          }
          val file = JSONObject()
          file.put("path", childPath)
          file.put("uri", DocumentsContract.buildDocumentUriUsingTree(tree, childId).toString())
          file.put("mime", mime)
          if (!cursor.isNull(3)) file.put("size", cursor.getLong(3))
          files.put(file)
        }
      } finally {
        cursor.close()
      }
    }
    val json = JSONObject()
    json.put("name", rootName)
    json.put("files", files)
    json.put("more", more)
    return json.toString()
  }

  /**
   * Copies the file behind [source] into the cache; its path, or `null`
   * when it is larger than the app takes. Throws where it cannot be read.
   */
  fun fetch(source: Uri): String? {
    directory.mkdirs()
    val copy = File(directory, UUID.randomUUID().toString() + ".bin")
    try {
      if (!ShareDrop(context).copyWithin(source, copy)) {
        copy.delete()
        return null
      }
    } catch (e: Exception) {
      copy.delete()
      throw e
    }
    if (!copy.exists()) throw java.io.IOException("The file could not be opened.")
    return copy.absolutePath
  }

  // A name as one part of a path, written the one way the server compares.
  private fun named(raw: String): String =
      Normalizer.normalize(raw, Normalizer.Form.NFC).replace('/', '_')

  companion object {
    /** How many folders are read at most, so that no tree takes forever. */
    const val MAX_FOLDERS = 500
  }
}
