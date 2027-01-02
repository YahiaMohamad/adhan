package com.salahpath.app.adhan_app

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent

class NextPrayerWidget : AppWidgetProvider() {
    companion object {
        const val REDRAW = "com.salahpath.app.adhan.REDRAW_WIDGET"
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == REDRAW) NextPrayer.refresh(context)
        else super.onReceive(context, intent)
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        NextPrayer.updateWidgets(context)
    }

    override fun onEnabled(context: Context) {
        KeepAliveService.start(context)
    }
}
