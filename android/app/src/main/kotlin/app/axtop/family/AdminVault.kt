package app.axtop.family

import android.app.Activity
import android.app.KeyguardManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.util.Base64
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import java.security.UnrecoverableKeyException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Keeps one secret of the Dart side, the sign-in of the administration (see
 * admin_vault.dart), so that only the person holding the device gets it
 * back.
 *
 * The secret is sealed with a key of the Android Keystore that the system
 * sets free for one use at a time, after a fingerprint or face of the
 * strong class or the lock of the device (PIN, pattern, password). What is
 * sealed lies in the folder the system leaves out of every backup.
 *
 * A key that also takes the lock of the device survives a newly enrolled
 * fingerprint. So a second key stands watch that takes fingerprint and face
 * alone: the system makes it useless when one is enrolled or all are
 * removed. Where none was enrolled when the secret was sealed, one enrolled
 * later is the change. After such a change the secret is removed, and the
 * Dart side asks for the password again.
 *
 * Before Android 11 the system has no such key; then nothing is kept.
 *
 * Channel `yuvomi/vault`: `ready` answers `ok`, `no_lock` or `unsupported`,
 * `holds` whether a secret is kept, `seal` keeps one in place of the last,
 * `open` gives it back, `forget` removes it. `seal` and `open` ask the
 * person first and fail with `canceled`, `lockout`, `unavailable`,
 * `invalidated` (the secret can never be read again and was removed) or
 * `none` (nothing is kept). `confirm` only asks, for the lock of the whole
 * app, and fails like them. `biometric` answers whether a fingerprint or
 * face of the strong class is enrolled.
 *
 * `seal`, `open` and `confirm` take `biometricOnly`: the question then
 * offers no lock of the device, only fingerprint or face. The key itself
 * still takes both; what is narrowed is what this app asks for.
 */
class AdminVault(private val activity: Activity) {
  /** One question to the person at a time. */
  private var asking = false

  private val sealed: File
    get() = File(activity.noBackupFilesDir, "admin_vault")

  fun attach(messenger: BinaryMessenger) {
    MethodChannel(messenger, "yuvomi/vault").setMethodCallHandler { call, result ->
      if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
        when (call.method) {
          "ready" -> result.success("unsupported")
          "holds", "biometric" -> result.success(false)
          "forget" -> result.success(null)
          "seal", "open", "confirm" -> result.error("unavailable", null, null)
          else -> result.notImplemented()
        }
      } else {
        when (call.method) {
          "ready" -> result.success(ready())
          "holds" -> result.success(sealed.exists())
          "biometric" -> result.success(enrolled())
          "seal" ->
              seal(
                  call.argument<String>("secret") ?: "",
                  call.argument<String>("title"),
                  call.argument<String>("subtitle"),
                  call.argument<Boolean>("biometricOnly") ?: false,
                  result)
          "open" ->
              open(
                  call.argument<String>("title"),
                  call.argument<String>("subtitle"),
                  call.argument<Boolean>("biometricOnly") ?: false,
                  result)
          "forget" -> {
            forget()
            result.success(null)
          }
          "confirm" ->
              confirm(
                  call.argument<String>("title"),
                  call.argument<String>("subtitle"),
                  call.argument<Boolean>("biometricOnly") ?: false,
                  result)
          else -> result.notImplemented()
        }
      }
    }
  }

  @RequiresApi(Build.VERSION_CODES.R)
  private fun ready(): String {
    val keyguard = activity.getSystemService(KeyguardManager::class.java)
    if (keyguard?.isDeviceSecure != true) return "no_lock"
    val manager = activity.getSystemService(BiometricManager::class.java)
    return if (manager?.canAuthenticate(EITHER) == BiometricManager.BIOMETRIC_SUCCESS) "ok"
    else "unsupported"
  }

  /** Whether a fingerprint or face of the strong class is enrolled. */
  @RequiresApi(Build.VERSION_CODES.R)
  private fun enrolled(): Boolean =
      activity
          .getSystemService(BiometricManager::class.java)
          ?.canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG) ==
          BiometricManager.BIOMETRIC_SUCCESS

  private fun store(): KeyStore = KeyStore.getInstance(STORE).apply { load(null) }

  /** A key that is set free for one use by what [type] names. */
  @RequiresApi(Build.VERSION_CODES.R)
  private fun makeKey(alias: String, type: Int) {
    val spec =
        KeyGenParameterSpec.Builder(
                alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .setUserAuthenticationRequired(true)
            .setUserAuthenticationParameters(0, type)
            .setInvalidatedByBiometricEnrollment(true)
            .build()
    KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, STORE).apply { init(spec) }.generateKey()
  }

  /**
   * Sets the watch over fingerprints and faces: `key` with the second key,
   * `none` where nothing is enrolled, `off` where the device makes no such
   * key and nothing can be watched.
   */
  @RequiresApi(Build.VERSION_CODES.R)
  private fun startWatch(): String {
    if (!enrolled()) return "none"
    return try {
      makeKey(WATCH, KeyProperties.AUTH_BIOMETRIC_STRONG)
      "key"
    } catch (e: Exception) {
      "off"
    }
  }

  /** Whether fingerprints or faces changed since the secret was sealed. */
  @RequiresApi(Build.VERSION_CODES.R)
  private fun changed(watch: String): Boolean =
      when (watch) {
        "key" ->
            try {
              val key = store().getKey(WATCH, null) as? SecretKey
              if (key == null) {
                true
              } else {
                // Asks nobody: the system refuses a key it gave up at once.
                Cipher.getInstance(CIPHER).init(Cipher.ENCRYPT_MODE, key)
                false
              }
            } catch (e: Exception) {
              true
            }
        "none" -> enrolled()
        else -> false
      }

  @RequiresApi(Build.VERSION_CODES.R)
  private fun seal(
      secret: String,
      title: String?,
      subtitle: String?,
      strict: Boolean,
      result: MethodChannel.Result,
  ) {
    if (asking) return result.error("unavailable", null, null)
    forget()
    val watch: String
    val cipher: Cipher
    try {
      makeKey(
          KEY, KeyProperties.AUTH_BIOMETRIC_STRONG or KeyProperties.AUTH_DEVICE_CREDENTIAL)
      watch = startWatch()
      cipher = Cipher.getInstance(CIPHER)
      cipher.init(Cipher.ENCRYPT_MODE, store().getKey(KEY, null))
    } catch (e: Exception) {
      forget()
      return result.error("unavailable", e.message, null)
    }
    ask(cipher, title, subtitle, strict, result, { forget() }) { given ->
      val ready = given ?: cipher
      val text = ready.doFinal(secret.toByteArray(Charsets.UTF_8))
      sealed.writeText(listOf(watch, encode(ready.iv), encode(text)).joinToString("\n"))
      null
    }
  }

  @RequiresApi(Build.VERSION_CODES.R)
  private fun open(
      title: String?,
      subtitle: String?,
      strict: Boolean,
      result: MethodChannel.Result,
  ) {
    if (asking) return result.error("unavailable", null, null)
    val parts = if (sealed.exists()) sealed.readText().split("\n") else emptyList()
    if (parts.size != 3) {
      forget()
      return result.error("none", null, null)
    }
    if (changed(parts[0])) {
      forget()
      return result.error("invalidated", null, null)
    }
    val text: ByteArray
    val cipher: Cipher
    try {
      text = Base64.decode(parts[2], Base64.NO_WRAP)
      val key = store().getKey(KEY, null) as? SecretKey
      if (key == null) {
        forget()
        return result.error("invalidated", null, null)
      }
      cipher = Cipher.getInstance(CIPHER)
      cipher.init(
          Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, Base64.decode(parts[1], Base64.NO_WRAP)))
    } catch (e: KeyPermanentlyInvalidatedException) {
      forget()
      return result.error("invalidated", null, null)
    } catch (e: UnrecoverableKeyException) {
      forget()
      return result.error("invalidated", null, null)
    } catch (e: Exception) {
      return result.error("unavailable", e.message, null)
    }
    ask(cipher, title, subtitle, strict, result, {}) { given ->
      String((given ?: cipher).doFinal(text), Charsets.UTF_8)
    }
  }

  /**
   * Asks the person as [ask] does, but sets no key free: answers `true` once
   * the person proved who they are.
   */
  @RequiresApi(Build.VERSION_CODES.R)
  private fun confirm(
      title: String?,
      subtitle: String?,
      strict: Boolean,
      result: MethodChannel.Result,
  ) {
    if (asking) return result.error("unavailable", null, null)
    if (ready() != "ok") return result.error("unavailable", null, null)
    ask(null, title, subtitle, strict, result, {}) { true }
  }

  /**
   * Shows the question of the system. The person can answer with a
   * fingerprint or face, or choose the lock of the device there; with
   * [strict] the lock of the device is not offered, and a button to give
   * up stands in its place (the system wants one then). [done] gets the
   * cipher once it is set free (none where [cipher] is `null`); what it
   * returns is the answer.
   */
  @RequiresApi(Build.VERSION_CODES.R)
  private fun ask(
      cipher: Cipher?,
      title: String?,
      subtitle: String?,
      strict: Boolean,
      result: MethodChannel.Result,
      refused: () -> Unit,
      done: (Cipher?) -> Any?,
  ) {
    // The system answers once; the button to give up may come beside it.
    var answered = false
    fun gaveUp(code: String, message: String?) {
      if (answered) return
      answered = true
      asking = false
      refused()
      result.error(code, message, null)
    }
    val builder =
        BiometricPrompt.Builder(activity)
            .setTitle(if (title.isNullOrEmpty()) "Yuvomi" else title)
            .setAllowedAuthenticators(
                if (strict) BiometricManager.Authenticators.BIOMETRIC_STRONG else EITHER)
    if (strict) {
      builder.setNegativeButton(
          activity.getString(android.R.string.cancel), activity.mainExecutor) { _, _ ->
            gaveUp("canceled", null)
          }
    }
    if (!subtitle.isNullOrEmpty()) builder.setSubtitle(subtitle)
    asking = true
    val callback =
        object : BiometricPrompt.AuthenticationCallback() {
          override fun onAuthenticationSucceeded(
              answer: BiometricPrompt.AuthenticationResult
          ) {
            if (answered) return
            answered = true
            asking = false
            try {
              result.success(done(answer.cryptoObject?.cipher ?: cipher))
            } catch (e: Exception) {
              refused()
              result.error("unavailable", e.message, null)
            }
          }

          override fun onAuthenticationError(code: Int, message: CharSequence?) {
            gaveUp(
                when (code) {
                  BiometricPrompt.BIOMETRIC_ERROR_USER_CANCELED,
                  BiometricPrompt.BIOMETRIC_ERROR_CANCELED -> "canceled"
                  BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT,
                  BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT_PERMANENT -> "lockout"
                  else -> "unavailable"
                },
                message?.toString())
          }
        }
    try {
      val prompt = builder.build()
      if (cipher == null) {
        prompt.authenticate(CancellationSignal(), activity.mainExecutor, callback)
      } else {
        prompt.authenticate(
            BiometricPrompt.CryptoObject(cipher),
            CancellationSignal(),
            activity.mainExecutor,
            callback)
      }
    } catch (e: Exception) {
      gaveUp("unavailable", e.message)
    }
  }

  private fun forget() {
    sealed.delete()
    try {
      val store = store()
      for (alias in listOf(KEY, WATCH)) {
        if (store.containsAlias(alias)) store.deleteEntry(alias)
      }
    } catch (e: Exception) {
      // Without the sealed text the keys guard nothing.
    }
  }

  private fun encode(bytes: ByteArray): String = Base64.encodeToString(bytes, Base64.NO_WRAP)

  private companion object {
    const val STORE = "AndroidKeyStore"
    const val KEY = "yuvomi_admin"
    const val WATCH = "yuvomi_admin_watch"
    const val CIPHER = "AES/GCM/NoPadding"

    @RequiresApi(Build.VERSION_CODES.R)
    const val EITHER =
        BiometricManager.Authenticators.BIOMETRIC_STRONG or
            BiometricManager.Authenticators.DEVICE_CREDENTIAL
  }
}
