package app.axtop.family

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.os.Bundle
import android.util.Size
import android.view.Gravity
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.Button
import android.widget.FrameLayout
import android.widget.TextView
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import com.google.zxing.BinaryBitmap
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.ReaderException
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader
import java.util.concurrent.Executors

/**
 * Shows the camera until it sees a QR code and gives back its text (see
 * QrScanner). The pictures stay in memory: each is read and let go.
 *
 * ZXing reads the code on the device. Neither it nor CameraX needs the
 * services of Google.
 */
class ScanActivity : ComponentActivity() {
  private val worker = Executors.newSingleThreadExecutor()
  private lateinit var preview: PreviewView

  private val permission =
      registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) start() else end(DENIED)
      }

  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    setContentView(page())
    if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
      start()
    } else if (savedInstanceState == null) {
      permission.launch(Manifest.permission.CAMERA)
    }
  }

  override fun onDestroy() {
    worker.shutdown()
    super.onDestroy()
  }

  private fun page(): FrameLayout {
    preview = PreviewView(this)
    val pad = (24 * resources.displayMetrics.density).toInt()
    val hint =
        TextView(this).apply {
          text = intent.getStringExtra(HINT)
          textSize = 18f
          setTextColor(Color.WHITE)
          setBackgroundColor(0x99000000.toInt())
          setPadding(pad, pad / 2, pad, pad / 2)
        }
    val cancel =
        Button(this).apply {
          text = intent.getStringExtra(CANCEL)
          isAllCaps = false
          textSize = 16f
          setOnClickListener { finish() }
        }
    val bars =
        FrameLayout(this).apply {
          addView(hint, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.TOP))
          addView(
              cancel,
              FrameLayout.LayoutParams(
                      WRAP_CONTENT, WRAP_CONTENT, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL)
                  .apply { bottomMargin = pad })
        }
    // The system draws its bars over the page.
    ViewCompat.setOnApplyWindowInsetsListener(bars) { view, insets ->
      val taken =
          insets.getInsets(
              WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout())
      view.setPadding(taken.left, taken.top, taken.right, taken.bottom)
      insets
    }
    return FrameLayout(this).apply {
      setBackgroundColor(Color.BLACK)
      addView(preview, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
      addView(bars, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
    }
  }

  private fun start() {
    val coming = ProcessCameraProvider.getInstance(this)
    coming.addListener(
        {
          if (isDestroyed) return@addListener
          try {
            show(coming.get())
          } catch (e: Exception) {
            end(FAILED)
          }
        },
        ContextCompat.getMainExecutor(this))
  }

  private fun show(cameras: ProcessCameraProvider) {
    val camera =
        listOf(CameraSelector.DEFAULT_BACK_CAMERA, CameraSelector.DEFAULT_FRONT_CAMERA)
            .firstOrNull { cameras.hasCamera(it) } ?: return end(NO_CAMERA)
    val picture = Preview.Builder().build()
    picture.surfaceProvider = preview.surfaceProvider
    val sizes =
        ResolutionSelector.Builder()
            .setResolutionStrategy(
                ResolutionStrategy(
                    Size(1280, 720),
                    ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER))
            .build()
    val reading =
        ImageAnalysis.Builder()
            .setResolutionSelector(sizes)
            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
            .build()
    val reader = QRCodeReader()
    reading.setAnalyzer(worker) { image ->
      val text = image.use { read(reader, it) }
      if (text != null) runOnUiThread { found(text) }
    }
    cameras.bindToLifecycle(this, camera, picture, reading)
  }

  /** The text of a QR code in [image], or `null`. A code may stand at any angle. */
  private fun read(reader: QRCodeReader, image: ImageProxy): String? {
    val plane = image.planes[0]
    val bytes = ByteArray(plane.buffer.remaining()).also { plane.buffer.get(it) }
    // The rows may be padded, and the last one ends without the padding.
    val whole =
        if (bytes.size < plane.rowStride * image.height) bytes.copyOf(plane.rowStride * image.height)
        else bytes
    val source =
        PlanarYUVLuminanceSource(
            whole, plane.rowStride, image.height, 0, 0, image.width, image.height, false)
    return try {
      reader.decode(BinaryBitmap(HybridBinarizer(source))).text
    } catch (e: ReaderException) {
      null
    } finally {
      reader.reset()
    }
  }

  private fun found(text: String) {
    if (isFinishing) return
    setResult(RESULT_OK, Intent().putExtra(TEXT, text))
    finish()
  }

  private fun end(problem: String) {
    if (isFinishing) return
    setResult(RESULT_CANCELED, Intent().putExtra(PROBLEM, problem))
    finish()
  }

  companion object {
    const val HINT = "hint"
    const val CANCEL = "cancel"
    const val TEXT = "text"
    const val PROBLEM = "problem"
    const val DENIED = "denied"
    const val NO_CAMERA = "no_camera"
    const val FAILED = "failed"
  }
}
