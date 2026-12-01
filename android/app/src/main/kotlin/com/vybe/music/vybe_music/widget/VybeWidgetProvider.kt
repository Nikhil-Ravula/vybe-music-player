package com.vybe.music.vybe_music.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import com.vybe.music.vybe_music.MainActivity
import com.vybe.music.vybe_music.R
import com.vybe.music.vybe_music.audio.VybePlaybackRuntime

/**
 * Futuristic Android Home-Screen music widget controlling MusicService
 * without waking the Flutter UI.
 */
class VybeWidgetProvider : AppWidgetProvider() {

    companion object {
        const val ACTION_PLAY_PAUSE = "com.vybe.music.widget.PLAY_PAUSE"
        const val ACTION_NEXT = "com.vybe.music.widget.NEXT"
        const val ACTION_PREV = "com.vybe.music.widget.PREV"

        fun updateAll(
            context: Context,
            title: String,
            artist: String,
            isPlaying: Boolean
        ) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, VybeWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(component)
            if (ids.isEmpty()) return

            for (id in ids) {
                val views = buildViews(context, title, artist, isPlaying)
                manager.updateAppWidget(id, views)
            }
        }

        private fun buildViews(
            context: Context,
            title: String,
            artist: String,
            isPlaying: Boolean
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.vybe_widget)
            views.setTextViewText(R.id.widget_title, title)
            views.setTextViewText(R.id.widget_artist, artist)
            views.setImageViewResource(
                R.id.widget_play_pause,
                if (isPlaying) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play
            )

            val openIntent = PendingIntent.getActivity(
                context,
                10,
                Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, openIntent)
            views.setOnClickPendingIntent(R.id.widget_prev, actionPendingIntent(context, ACTION_PREV, 11))
            views.setOnClickPendingIntent(R.id.widget_play_pause, actionPendingIntent(context, ACTION_PLAY_PAUSE, 12))
            views.setOnClickPendingIntent(R.id.widget_next, actionPendingIntent(context, ACTION_NEXT, 13))
            return views
        }

        private fun actionPendingIntent(context: Context, action: String, reqCode: Int): PendingIntent {
            val intent = Intent(context, VybeWidgetProvider::class.java).apply {
                this.action = action
            }
            return PendingIntent.getBroadcast(
                context,
                reqCode,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        val service = VybePlaybackRuntime.activeService
        val title = service?.currentTrackTitleOrDefault() ?: "VYBE Offline Music"
        val artist = service?.currentTrackArtistOrDefault() ?: "Tap to open player"
        val playing = VybePlaybackRuntime.isAudioPlaying
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, buildViews(context, title, artist, playing))
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val service = VybePlaybackRuntime.activeService
        when (intent.action) {
            ACTION_PLAY_PAUSE -> {
                if (service == null) {
                    launchApp(context)
                } else if (VybePlaybackRuntime.isAudioPlaying) {
                    service.pause()
                } else {
                    service.play()
                }
            }
            ACTION_NEXT -> service?.skipNext()
            ACTION_PREV -> service?.skipPrevious()
        }
    }

    private fun launchApp(context: Context) {
        val launch = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        context.startActivity(launch)
    }
}

