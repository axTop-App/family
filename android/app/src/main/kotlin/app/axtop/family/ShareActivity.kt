package app.axtop.family

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle

/**
 * Takes what another app shares: text, a link, or one file, and a
 * calendar file or contact card opened with the app. It has no
 * screen of its own. It puts the shared thing down in the cache of the app
 * (see ShareDrop) and starts the app with the link `yuvomi://share/<id>`,
 * which `main.dart` reads.
 *
 * The file is copied here because the permission to read it belongs to
 * this activity only. MainActivity does not take `SEND` itself: it would
 * then run a second time inside the task of the sharing app.
 */
class ShareActivity : Activity() {
  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    try {
      when (intent?.action) {
        Intent.ACTION_SEND -> takeIn(intent)
        Intent.ACTION_VIEW -> open(intent)
      }
    } catch (e: Exception) {
      // Nothing was put down; the app opens as usual.
    }
    finish()
  }

  /** "Open with": a calendar file or a contact card another app shows. */
  private fun open(shown: Intent) {
    val file: Uri = shown.data ?: return
    val id = ShareDrop(this).put("", "", file, shown.type ?: contentResolver.getType(file))
    startActivity(
        Intent(Intent.ACTION_VIEW, Uri.parse("yuvomi://share/$id"))
            .setClass(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
  }

  private fun takeIn(shared: Intent) {
    val stream: Uri? =
        if (Build.VERSION.SDK_INT >= 33) {
          shared.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
          @Suppress("DEPRECATION") shared.getParcelableExtra(Intent.EXTRA_STREAM)
        }
    val id =
        ShareDrop(this)
            .put(
                shared.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString() ?: "",
                shared.getStringExtra(Intent.EXTRA_SUBJECT) ?: "",
                stream,
                shared.type)

    startActivity(
        Intent(Intent.ACTION_VIEW, Uri.parse("yuvomi://share/$id"))
            .setClass(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
  }
}
