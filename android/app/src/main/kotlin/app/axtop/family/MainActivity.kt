package app.axtop.family

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.pdf.PdfRenderer
import android.media.AudioManager
import android.media.ExifInterface
import android.media.ToneGenerator
import android.net.ConnectivityManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.print.PrintAttributes
import android.print.PrintManager
import android.provider.MediaStore
import android.view.WindowManager
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.nio.ByteBuffer
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Besides showing the app, it gets files for new documents: `pick` opens
 * the file chooser of the system, where one file or several can be chosen,
 * `photo` the camera app. What comes back is put down like a shared file
 * (see ShareDrop), and the Dart side gets its id; `null` when the person
 * gave up, the error `no_app` when nothing on the device does it. `tree`
 * lets a whole folder be chosen and answers what lies in it, `fetch` gets
 * one of its files (see TreeReader). `send` goes the other way: it hands a
 * file the Dart side wrote into the cache to the share menu of the system,
 * `text` a text, and `print` opens the print dialog of the system with a
 * page the Dart side wrote. `jpeg` writes pixels the Dart side drew as a
 * JPEG, which Flutter cannot, and `pdfPage` draws a page of a PDF as a
 * picture, which Flutter cannot either. `keepScreenOn` keeps the screen on while
 * the app is in front, for a wall display. `chime` plays the three short
 * tones of the wall's kitchen timer.
 *
 * The sign-in of the administration has a channel of its own, see
 * AdminVault, and so have the place of the device, see PlaceFinder, and the
 * QR code of the sign-in, see QrScanner.
 *
 * The app does not hold the right to read files: the chooser hands over the
 * chosen files. The camera app takes the photo.
 */
class MainActivity : FlutterActivity() {
  private var pending: MethodChannel.Result? = null

  /** How many files one choice may bring; the Dart side says. */
  private var pickMax = 1

  /** How many files of a chosen folder are listed at most. */
  private var treeMax = 1

  /** The page given to the print dialog last, which reads it while open. */
  private var sheet: WebView? = null

  /** Says where the device is, and hears the answer about its permission. */
  private var places: PlaceFinder? = null

  /** Reads a QR code for the sign-in. */
  private var scanner: QrScanner? = null

  /** What waits for the permission to use the camera. */
  private var onCamera: ((Boolean) -> Unit)? = null

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    AdminVault(this).attach(flutterEngine.dartExecutor.binaryMessenger)
    places = PlaceFinder(this).also { it.attach(flutterEngine.dartExecutor.binaryMessenger) }
    scanner = QrScanner(this).also { it.attach(flutterEngine.dartExecutor.binaryMessenger) }
    // Whether there is any network: a request without one is not even tried.
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yuvomi/network")
        .setMethodCallHandler { call, result ->
          if (call.method == "any") {
            result.success(getSystemService(ConnectivityManager::class.java)?.activeNetwork != null)
          } else {
            result.notImplemented()
          }
        }
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yuvomi/files")
        .setMethodCallHandler { call, result ->
          when (call.method) {
            "pick" -> {
              pickMax = maxOf(1, call.argument<Int>("max") ?: 1)
              ask(result, PICK) { chooser(call.argument<List<String>>("types")) }
            }
            "photo" -> photo(result)
            "tree" -> {
              treeMax = maxOf(1, call.argument<Int>("max") ?: 1)
              ask(result, TREE) { Intent(Intent.ACTION_OPEN_DOCUMENT_TREE) }
            }
            "fetch" -> fetch(call.argument<String>("uri"), result)
            "send" -> send(call.argument<String>("path"), call.argument<String>("mime"), result)
            "text" -> text(call.argument<String>("text"), call.argument<String>("subject"), result)
            "print" -> print(call.argument<String>("html"), call.argument<String>("name"), result)
            "jpeg" ->
                jpeg(
                    call.argument<ByteArray>("pixels"),
                    call.argument<Int>("width") ?: 0,
                    call.argument<Int>("height") ?: 0,
                    call.argument<Int>("quality") ?: 88,
                    result)
            "pdfPage" ->
                pdfPage(
                    call.argument<String>("path"),
                    call.argument<Int>("page") ?: 0,
                    call.argument<Int>("width") ?: 0,
                    result)
            "keepScreenOn" -> {
              if (call.argument<Boolean>("on") == true) {
                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
              } else {
                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
              }
              result.success(null)
            }
            "chime" -> {
              chime()
              result.success(null)
            }
            else -> result.notImplemented()
          }
        }
  }

  /**
   * Three short beeps, 0.45 s apart, as the web app's wall plays them. On the
   * alarm stream, so that a muted media volume does not swallow the timer.
   * No tone is better than an error on the wall.
   */
  private fun chime() {
    val tones =
        try {
          ToneGenerator(AudioManager.STREAM_ALARM, 80)
        } catch (e: RuntimeException) {
          return
        }
    val main = Handler(Looper.getMainLooper())
    for (i in 0 until 3) {
      main.postDelayed({ tones.startTone(ToneGenerator.TONE_PROP_BEEP, 320) }, i * 450L)
    }
    main.postDelayed({ tones.release() }, 3 * 450L + 400L)
  }

  private fun ask(result: MethodChannel.Result, code: Int, intent: () -> Intent) {
    if (pending != null) {
      result.error("busy", "Another file is being chosen.", null)
      return
    }
    try {
      pending = result
      startActivityForResult(intent(), code)
    } catch (e: ActivityNotFoundException) {
      pending = null
      result.error("no_app", "Nothing on the device does this.", null)
    } catch (e: Exception) {
      pending = null
      result.error("failed", e.message, null)
    }
  }

  /**
   * Takes a photo with the camera app. An app that holds CAMERA in its
   * manifest, as this one does for the QR codes, may only open the camera
   * app once the person granted it.
   */
  private fun photo(result: MethodChannel.Result) {
    if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
      ask(result, PHOTO) { camera() }
      return
    }
    if (onCamera != null) {
      result.error("busy", "The permission is being asked for.", null)
      return
    }
    onCamera = { granted ->
      if (granted) ask(result, PHOTO) { camera() }
      else result.error("denied", "The camera is not allowed.", null)
    }
    requestPermissions(arrayOf(Manifest.permission.CAMERA), CAMERA)
  }

  /** Copies one file of a chosen folder into the cache; its path. */
  private fun fetch(uri: String?, result: MethodChannel.Result) {
    if (uri.isNullOrEmpty()) {
      result.error("unreadable", "No file was named.", null)
      return
    }
    Thread {
          var path: String? = null
          var failed = false
          try {
            path = TreeReader(this).fetch(Uri.parse(uri))
          } catch (e: Throwable) {
            failed = true
          }
          runOnUiThread {
            if (failed) result.error("unreadable", "The file could not be read.", null)
            else if (path == null) result.error("too_large", "The file is too large.", null)
            else result.success(path)
          }
        }
        .start()
  }

  /**
   * Hands the file at [path], which lies in a folder of the cache that the
   * provider gives out, to the share menu of the system. This app takes
   * shared files itself and is left out there: its own file need not come
   * back to it.
   */
  private fun send(path: String?, mime: String?, result: MethodChannel.Result) {
    if (path.isNullOrEmpty()) {
      result.error("unreadable", "No file was named.", null)
      return
    }
    try {
      val uri = FileProvider.getUriForFile(this, "$packageName.capture", File(path))
      val send =
          Intent(Intent.ACTION_SEND)
              .setType(if (mime.isNullOrEmpty()) "*/*" else mime)
              .putExtra(Intent.EXTRA_STREAM, uri)
              .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
      // Both ways of saying that the other app may read it.
      send.clipData = ClipData.newRawUri("", uri)
      val menu = Intent.createChooser(send, null)
      menu.putExtra(
          Intent.EXTRA_EXCLUDE_COMPONENTS,
          arrayOf(ComponentName(this, ShareActivity::class.java)))
      startActivity(menu)
      result.success(true)
    } catch (e: ActivityNotFoundException) {
      result.error("no_app", "Nothing on the device does this.", null)
    } catch (e: Exception) {
      result.error("unreadable", e.message, null)
    }
  }

  /**
   * Hands [text] to the share menu of the system, with [subject] for apps
   * that have a subject line. This app is left out there, as in [send].
   */
  private fun text(text: String?, subject: String?, result: MethodChannel.Result) {
    if (text.isNullOrEmpty()) {
      result.error("unreadable", "No text was given.", null)
      return
    }
    try {
      val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
      if (!subject.isNullOrEmpty()) {
        send.putExtra(Intent.EXTRA_SUBJECT, subject).putExtra(Intent.EXTRA_TITLE, subject)
      }
      val menu = Intent.createChooser(send, null)
      menu.putExtra(
          Intent.EXTRA_EXCLUDE_COMPONENTS,
          arrayOf(ComponentName(this, ShareActivity::class.java)))
      startActivity(menu)
      result.success(true)
    } catch (e: ActivityNotFoundException) {
      result.error("no_app", "Nothing on the device does this.", null)
    } catch (e: Exception) {
      result.error("unreadable", e.message, null)
    }
  }

  /**
   * Opens the print dialog of the system with the page [html]; [name] names
   * the print job, and the PDF where the person saves one. A WebView that is
   * never shown lays the page out. It runs no script and loads nothing: the
   * page brings all it needs.
   */
  private fun print(html: String?, name: String?, result: MethodChannel.Result) {
    if (html.isNullOrEmpty()) {
      result.error("unreadable", "No page was given.", null)
      return
    }
    val manager = getSystemService(Context.PRINT_SERVICE) as? PrintManager
    if (manager == null) {
      result.error("no_app", "This device does not print.", null)
      return
    }
    val view =
        try {
          WebView(this)
        } catch (e: Exception) {
          // The device has no WebView, or it is switched off.
          result.error("no_app", "Nothing on the device lays the page out.", null)
          return
        }
    view.settings.javaScriptEnabled = false
    view.settings.blockNetworkLoads = true
    view.settings.allowFileAccess = false
    view.settings.allowContentAccess = false
    val job = if (name.isNullOrBlank()) "Yuvomi" else name
    var answered = false
    view.webViewClient =
        object : WebViewClient() {
          override fun onPageFinished(page: WebView, url: String?) {
            if (answered) return
            answered = true
            try {
              manager.print(
                  job, page.createPrintDocumentAdapter(job), PrintAttributes.Builder().build())
              result.success(true)
            } catch (e: Exception) {
              result.error("unreadable", e.message, null)
            }
          }
        }
    sheet = view
    view.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null)
  }

  /**
   * Answers the page [page] (from 0) of the PDF at [path] as a PNG [width]
   * pixels wide on white, with how many pages the PDF has. Drawn off the
   * main thread; a PDF that cannot be read (damaged, locked) is the error
   * `unreadable`.
   */
  private fun pdfPage(path: String?, page: Int, width: Int, result: MethodChannel.Result) {
    if (path.isNullOrEmpty() || page < 0 || width <= 0) {
      result.error("unreadable", "No page was named.", null)
      return
    }
    Thread {
          val answer: Any =
              try {
                // The renderer closes the descriptor with itself; where it
                // never came to be, the descriptor closes here.
                ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY).use {
                    descriptor ->
                  PdfRenderer(descriptor).use { pdf ->
                    if (page >= pdf.pageCount) throw IOException("No such page.")
                    pdf.openPage(page).use { sheet ->
                      val w = width.coerceAtMost(2400)
                      val h =
                          (w.toLong() * sheet.height / maxOf(1, sheet.width))
                              .toInt()
                              .coerceIn(1, 6000)
                      val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                      bitmap.eraseColor(Color.WHITE)
                      sheet.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                      val written = ByteArrayOutputStream()
                      bitmap.compress(Bitmap.CompressFormat.PNG, 100, written)
                      bitmap.recycle()
                      mapOf(
                          "png" to written.toByteArray(),
                          "pages" to pdf.pageCount,
                          "width" to w,
                          "height" to h)
                    }
                  }
                }
              } catch (e: Throwable) {
                e
              }
          runOnUiThread {
            if (answer is Throwable) result.error("unreadable", answer.message, null)
            else result.success(answer)
          }
        }
        .start()
  }

  /**
   * Answers the picture of [width] by [height] in [pixels] (four bytes a
   * pixel: red, green, blue, alpha, row by row) as a JPEG.
   */
  private fun jpeg(
      pixels: ByteArray?,
      width: Int,
      height: Int,
      quality: Int,
      result: MethodChannel.Result
  ) {
    if (pixels == null || width <= 0 || height <= 0 || pixels.size != width * height * 4) {
      result.error("unreadable", "No picture was given.", null)
      return
    }
    try {
      val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
      bitmap.copyPixelsFromBuffer(ByteBuffer.wrap(pixels))
      val written = ByteArrayOutputStream()
      val done = bitmap.compress(Bitmap.CompressFormat.JPEG, quality.coerceIn(1, 100), written)
      bitmap.recycle()
      if (done) result.success(written.toByteArray())
      else result.error("unreadable", "The picture could not be written.", null)
    } catch (e: Throwable) {
      result.error("unreadable", e.message, null)
    }
  }

  private fun chooser(types: List<String>?): Intent {
    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
    intent.type = "*/*"
    if (!types.isNullOrEmpty()) intent.putExtra(Intent.EXTRA_MIME_TYPES, types.toTypedArray())
    if (pickMax > 1) intent.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
    return intent
  }

  private fun photoFile(): File = File(File(cacheDir, "capture"), "photo.jpg")

  private fun camera(): Intent {
    val file = photoFile()
    file.parentFile?.deleteRecursively()
    file.parentFile?.mkdirs()
    val uri = FileProvider.getUriForFile(this, "$packageName.capture", file)
    val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).putExtra(MediaStore.EXTRA_OUTPUT, uri)
    // Both ways of saying that the camera app may write there.
    intent.clipData = ClipData.newRawUri("", uri)
    intent.addFlags(
        Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
    return intent
  }

  override fun onRequestPermissionsResult(
      requestCode: Int,
      permissions: Array<String>,
      grantResults: IntArray
  ) {
    if (places?.onPermission(requestCode) == true) return
    if (requestCode == CAMERA) {
      val then = onCamera
      onCamera = null
      then?.invoke(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
      return
    }
    super.onRequestPermissionsResult(requestCode, permissions, grantResults)
  }

  override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
    if (scanner?.onResult(requestCode, resultCode, data) == true) return
    if (requestCode != PICK && requestCode != PHOTO && requestCode != TREE) {
      super.onActivityResult(requestCode, resultCode, data)
      return
    }
    val result = pending
    pending = null
    if (requestCode == TREE) {
      val tree = if (resultCode == RESULT_OK) data?.data else null
      if (result == null || tree == null) {
        result?.success(null)
        return
      }
      // A large folder takes a moment to read.
      Thread {
            val listed =
                try {
                  TreeReader(this).read(tree, treeMax)
                } catch (e: Throwable) {
                  null
                }
            runOnUiThread {
              if (listed == null) result.error("unreadable", "The folder could not be read.", null)
              else result.success(listed)
            }
          }
          .start()
      return
    }
    if (result == null && resultCode == RESULT_OK) {
      rescue(requestCode, data)
      return
    }
    if (result == null || resultCode != RESULT_OK) {
      photoFile().delete()
      result?.success(null)
      return
    }
    // Copying and shrinking take a moment: not on the thread that draws.
    Thread {
          val id =
              try {
                if (requestCode == PICK) {
                  // Several files come as a clip, one alone as the data.
                  val chosen = mutableListOf<Uri>()
                  val clip = data?.clipData
                  if (clip != null) {
                    for (index in 0 until clip.itemCount) {
                      clip.getItemAt(index).uri?.let { chosen.add(it) }
                    }
                  } else {
                    data?.data?.let { chosen.add(it) }
                  }
                  if (chosen.isEmpty()) throw IOException("No file came back.")
                  ShareDrop(this).putAll(chosen, pickMax)
                } else {
                  ShareDrop(this).putFile(photoName(), "image/jpeg") { shrink(photoFile(), it) }
                }
              } catch (e: Throwable) {
                // Also a photo too large for the memory of the device.
                null
              }
          photoFile().delete()
          runOnUiThread {
            if (id == null) result.error("unreadable", "The file could not be read.", null)
            else result.success(id)
          }
        }
        .start()
  }

  private fun photoName() =
      "IMG_" + SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date()) + ".jpg"

  /**
   * Android ended the app while the camera or the chooser was open: who
   * asked is gone. The photo or the file is put down like something shared,
   * and the app opens with it.
   */
  private fun rescue(code: Int, data: Intent?) {
    Thread {
          val id =
              try {
                val chosen = data?.data
                if (code == PHOTO) {
                  ShareDrop(this).putFile(photoName(), "image/jpeg") { shrink(photoFile(), it) }
                } else if (chosen != null) {
                  ShareDrop(this).put("", "", chosen, null)
                } else {
                  null
                }
              } catch (e: Throwable) {
                null
              }
          photoFile().delete()
          if (id != null) {
            runOnUiThread {
              startActivity(
                  Intent(Intent.ACTION_VIEW, Uri.parse("yuvomi://share/$id?rescued=1"))
                      .setClass(this, MainActivity::class.java)
                      .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP))
            }
          }
        }
        .start()
  }

  /**
   * Writes the photo [source] into [target] upright and with its longer
   * edge at most [MAX_EDGE] points, so that it stays under what a server
   * takes as one document.
   */
  private fun shrink(source: File, target: File) {
    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeFile(source.path, bounds)
    var sample = 1
    while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= MAX_EDGE) sample *= 2
    val bitmap =
        BitmapFactory.decodeFile(source.path, BitmapFactory.Options().apply { inSampleSize = sample })
            ?: throw IOException("The photo could not be read.")
    val longest = maxOf(bitmap.width, bitmap.height)
    val scale = if (longest > MAX_EDGE) MAX_EDGE.toFloat() / longest else 1f
    val degrees =
        when (ExifInterface(source.path)
            .getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
          ExifInterface.ORIENTATION_ROTATE_90 -> 90f
          ExifInterface.ORIENTATION_ROTATE_180 -> 180f
          ExifInterface.ORIENTATION_ROTATE_270 -> 270f
          else -> 0f
        }
    val matrix = Matrix()
    matrix.postScale(scale, scale)
    matrix.postRotate(degrees)
    val upright = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
    target.outputStream().use { upright.compress(Bitmap.CompressFormat.JPEG, 85, it) }
  }

  companion object {
    const val PICK = 4711
    const val PHOTO = 4712
    const val TREE = 4713
    const val CAMERA = 4714
    const val MAX_EDGE = 2400
  }
}
