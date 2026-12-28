package app.axtop.family

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Opens the page that reads a QR code (ScanActivity) for the sign-in (see
 * qr_scanner.dart).
 *
 * Channel `yuvomi/scan`: `scan` with the texts of the page (`hint`,
 * `cancel`) answers the text of the code, or `null` when the person gave
 * up. It fails with `denied` (no permission), `no_camera` or `failed`.
 */
class QrScanner(private val activity: Activity) {
  private var pending: MethodChannel.Result? = null

  fun attach(messenger: BinaryMessenger) {
    MethodChannel(messenger, "yuvomi/scan").setMethodCallHandler { call, result ->
      when (call.method) {
        "scan" -> scan(call.argument("hint"), call.argument("cancel"), result)
        else -> result.notImplemented()
      }
    }
  }

  private fun scan(hint: String?, cancel: String?, result: MethodChannel.Result) {
    if (!activity.packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY)) {
      result.error(ScanActivity.NO_CAMERA, null, null)
      return
    }
    if (pending != null) {
      result.error(ScanActivity.FAILED, null, null)
      return
    }
    pending = result
    @Suppress("DEPRECATION")
    activity.startActivityForResult(
        Intent(activity, ScanActivity::class.java)
            .putExtra(ScanActivity.HINT, hint)
            .putExtra(ScanActivity.CANCEL, cancel),
        REQUEST)
  }

  /** The page closed. `false` when it was another one. */
  fun onResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
    if (requestCode != REQUEST) return false
    val result = pending
    pending = null
    val problem = data?.getStringExtra(ScanActivity.PROBLEM)
    when {
      result == null -> {}
      problem != null -> result.error(problem, null, null)
      resultCode == Activity.RESULT_OK -> result.success(data?.getStringExtra(ScanActivity.TEXT))
      else -> result.success(null)
    }
    return true
  }

  companion object {
    const val REQUEST = 4731
  }
}
