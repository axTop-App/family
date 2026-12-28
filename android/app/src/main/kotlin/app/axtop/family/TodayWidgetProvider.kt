package app.axtop.family

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.DateFormat
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * The home screen widget "Today". It draws what the app put down for it:
 * the lines of the day the app worked them out on, and of the day after.
 * Which of the two applies is decided here, by the date of the device, so
 * the widget is right after midnight without the app having run.
 */
class TodayWidgetProvider : HomeWidgetProvider() {
  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    val now = Date()
    val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(now)
    val body =
        when {
          !widgetData.getBoolean("today_signed_in", false) ->
              context.getString(
                  if (widgetData.contains("today_signed_in")) R.string.today_widget_signed_out
                  else R.string.today_widget_open_app)
          widgetData.getString("today_day0", null) == today ->
              widgetData.getString("today_text0", null)
          widgetData.getString("today_day1", null) == today ->
              widgetData.getString("today_text1", null)
          else -> null
        } ?: context.getString(R.string.today_widget_open_app)

    val open =
        PendingIntent.getActivity(
            context,
            0,
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    for (id in appWidgetIds) {
      val views = RemoteViews(context.packageName, R.layout.today_widget)
      views.setTextViewText(R.id.today_widget_title, context.getString(R.string.today_widget_title))
      views.setTextViewText(
          R.id.today_widget_date, DateFormat.getDateInstance(DateFormat.FULL).format(now))
      views.setTextViewText(R.id.today_widget_body, body)
      views.setOnClickPendingIntent(R.id.today_widget_root, open)
      appWidgetManager.updateAppWidget(id, views)
    }
  }
}
