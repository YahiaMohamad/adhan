package com.salahpath.app.adhan_app

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context

class NextPrayerWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        NextPrayer.updateWidgets(context)
    }

    override fun onEnabled(context: Context) {
        KeepAliveService.start(context)
    }
}
