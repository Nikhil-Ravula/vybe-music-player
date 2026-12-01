package com.vybe.music.vybe_music.bridge

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodChannel

/**
 * Handles minimal Android runtime permissions for local audio & media notifications
 * without adding third-party permission plugins.
 */
class PermissionHelper(private val activity: Activity) {

    companion object {
        private const val REQ_AUDIO = 4101
        private const val REQ_NOTIF = 4102
    }

    private var pendingAudioResult: MethodChannel.Result? = null
    private var pendingNotifResult: MethodChannel.Result? = null

    private val audioPermission: String
        get() = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }

    fun hasAudioPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            activity,
            audioPermission
        ) == PackageManager.PERMISSION_GRANTED
    }

    fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.POST_NOTIFICATIONS
        ) == PackageManager.PERMISSION_GRANTED
    }

    fun requestAudioPermission(result: MethodChannel.Result) {
        if (hasAudioPermission()) {
            result.success("granted")
            return
        }
        pendingAudioResult?.error("CANCELLED", "Superseded by a new permission request", null)
        pendingAudioResult = result
        ActivityCompat.requestPermissions(activity, arrayOf(audioPermission), REQ_AUDIO)
    }

    fun requestNotificationPermission(result: MethodChannel.Result) {
        if (hasNotificationPermission()) {
            result.success("granted")
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pendingNotifResult?.error("CANCELLED", "Superseded by a new notification request", null)
            pendingNotifResult = result
            ActivityCompat.requestPermissions(
                activity,
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                REQ_NOTIF
            )
        } else {
            result.success("granted")
        }
    }

    fun onRequestPermissionsResult(
        requestCode: Int,
        grantResults: IntArray
    ): Boolean {
        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        when (requestCode) {
            REQ_AUDIO -> {
                val res = pendingAudioResult ?: return false
                pendingAudioResult = null
                if (granted) {
                    res.success("granted")
                } else {
                    val showRationale = ActivityCompat.shouldShowRequestPermissionRationale(
                        activity,
                        audioPermission
                    )
                    res.success(if (showRationale) "denied" else "permanentlyDenied")
                }
                return true
            }
            REQ_NOTIF -> {
                val res = pendingNotifResult ?: return false
                pendingNotifResult = null
                if (granted) {
                    res.success("granted")
                } else {
                    val showRationale = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        ActivityCompat.shouldShowRequestPermissionRationale(
                            activity,
                            Manifest.permission.POST_NOTIFICATIONS
                        )
                    } else {
                        true
                    }
                    res.success(if (showRationale) "denied" else "permanentlyDenied")
                }
                return true
            }
            else -> return false
        }
    }

    fun openAppSettings() {
        val intent = Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.fromParts("package", activity.packageName, null)
        ).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        activity.startActivity(intent)
    }
}

