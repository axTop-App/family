package app.axtop.family

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Says where the device is, for the place of the weather (see
 * device_place.dart). It asks the location service of the system, not
 * Google's, and only for the approximate place: the app holds
 * ACCESS_COARSE_LOCATION alone.
 *
 * Channel `yuvomi/place`: `locate` answers `lat` and `lon`. With `ask` the
 * person is asked for the permission where the app does not hold it;
 * without, that fails. It fails with `denied` (no permission), `off` (the
 * location of the device is switched off) or `failed` (nothing on the
 * device finds places, or none said where it is in time).
 *
 * A place a provider remembers from the last ten minutes counts at once:
 * with the approximate permission the system gives no newer one in that
 * time anyway (measured on Android 14: a question asked three minutes after
 * the last answer got none). Otherwise every provider that is switched on is
 * asked at once, and the first answer counts. When none answers in time,
 * the newest place one of them remembers counts, if it is younger than an
 * hour.
 */
class PlaceFinder(private val activity: Activity) {
  /** The answer still owed to the Dart side: one question at a time. */
  private var pending: MethodChannel.Result? = null

  /** Ends what the running question started. */
  private var stop: (() -> Unit)? = null

  private val main = Handler(Looper.getMainLooper())

  private val service: LocationManager
    get() = activity.getSystemService(Context.LOCATION_SERVICE) as LocationManager

  fun attach(messenger: BinaryMessenger) {
    MethodChannel(messenger, "yuvomi/place").setMethodCallHandler { call, result ->
      when (call.method) {
        "locate" -> locate(call.argument<Boolean>("ask") ?: false, result)
        else -> result.notImplemented()
      }
    }
  }

  private fun locate(ask: Boolean, result: MethodChannel.Result) {
    if (pending != null) {
      result.error("failed", null, null)
      return
    }
    if (allowed()) {
      pending = result
      find()
    } else if (ask) {
      pending = result
      activity.requestPermissions(arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION), REQUEST)
    } else {
      result.error("denied", null, null)
    }
  }

  private fun allowed() =
      activity.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) ==
          PackageManager.PERMISSION_GRANTED

  /**
   * The person answered a question for a permission. `false` when it was
   * not the one asked here.
   */
  fun onPermission(requestCode: Int): Boolean {
    if (requestCode != REQUEST) return false
    if (pending != null) {
      if (allowed()) find() else fail("denied")
    }
    return true
  }

  @SuppressLint("MissingPermission")
  private fun find() {
    val service = service
    val providers =
        wanted().filter { name ->
          try {
            service.allProviders.contains(name) && service.isProviderEnabled(name)
          } catch (e: RuntimeException) {
            false
          }
        }
    val on =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) service.isLocationEnabled
        else providers.isNotEmpty()
    if (!on) return fail("off")
    remembered(service, providers, FRESH_NANOS)?.let {
      return finish(it)
    }

    // One signal for each question: a signal ends only the question it was
    // given to last.
    val signals = mutableListOf<CancellationSignal>()
    val listeners = mutableListOf<LocationListener>()
    val late = Runnable { finish(remembered(service, providers, MAX_AGE_NANOS)) }
    stop = {
      signals.forEach { it.cancel() }
      listeners.forEach { service.removeUpdates(it) }
      main.removeCallbacks(late)
    }
    var asked = 0
    for (name in providers) {
      try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
          val signal = CancellationSignal()
          signals += signal
          service.getCurrentLocation(name, signal, activity.mainExecutor) { place ->
            if (place != null) finish(place)
          }
        } else {
          val listener =
              object : LocationListener {
                override fun onLocationChanged(place: Location) = finish(place)

                @Deprecated("Deprecated in Java")
                override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}

                override fun onProviderEnabled(provider: String) {}

                override fun onProviderDisabled(provider: String) {}
              }
          listeners += listener
          @Suppress("DEPRECATION")
          service.requestSingleUpdate(name, listener, Looper.getMainLooper())
        }
        asked++
      } catch (e: SecurityException) {
        // The system keeps this provider for the precise permission.
      } catch (e: IllegalArgumentException) {
        // The provider went away in between.
      }
    }
    if (asked == 0) return fail("failed")
    main.postDelayed(late, WAIT_MILLIS)
  }

  /** The providers worth asking, the one that combines the others first. */
  private fun wanted(): List<String> {
    val both = listOf(LocationManager.NETWORK_PROVIDER, LocationManager.GPS_PROVIDER)
    return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
      listOf(LocationManager.FUSED_PROVIDER) + both
    } else {
      both
    }
  }

  /** The newest place a provider remembers, if it is no older than [maxAgeNanos]. */
  @SuppressLint("MissingPermission")
  private fun remembered(
      service: LocationManager,
      providers: List<String>,
      maxAgeNanos: Long
  ): Location? {
    val newest =
        providers
            .mapNotNull { name ->
              try {
                service.getLastKnownLocation(name)
              } catch (e: RuntimeException) {
                null
              }
            }
            .maxByOrNull { it.elapsedRealtimeNanos } ?: return null
    val age = SystemClock.elapsedRealtimeNanos() - newest.elapsedRealtimeNanos
    return if (age <= maxAgeNanos) newest else null
  }

  private fun finish(place: Location?) {
    val result = pending ?: return
    pending = null
    stop?.invoke()
    stop = null
    if (place == null) {
      result.error("failed", null, null)
    } else {
      result.success(mapOf("lat" to place.latitude, "lon" to place.longitude))
    }
  }

  private fun fail(code: String) {
    val result = pending ?: return
    pending = null
    stop?.invoke()
    stop = null
    result.error(code, null, null)
  }

  companion object {
    const val REQUEST = 4721
    const val WAIT_MILLIS = 15_000L
    const val FRESH_NANOS = 600_000_000_000L
    const val MAX_AGE_NANOS = 3_600_000_000_000L
  }
}
