package com.manav.expense.expense_tracker

import android.app.Activity
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.InstallStateUpdatedListener
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability
import com.google.android.play.core.review.ReviewManagerFactory
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

class PlayPrompts(private val activity: Activity, messenger: BinaryMessenger) {
    private val updates = AppUpdateManagerFactory.create(activity)
    private val channel = MethodChannel(messenger, "expencircle/play_prompts")
    private val listener = InstallStateUpdatedListener { state ->
        if (state.installStatus() == InstallStatus.DOWNLOADED) {
            channel.invokeMethod("downloaded", null)
        }
    }

    init {
        updates.registerListener(listener)
        channel.setMethodCallHandler { call, reply ->
            when (call.method) {
                "check" -> updates.appUpdateInfo.addOnCompleteListener { task ->
                    if (!task.isSuccessful) {
                        reply.success(null)
                        return@addOnCompleteListener
                    }
                    val info = task.result
                    val state = when {
                        info.installStatus() == InstallStatus.DOWNLOADED -> "downloaded"
                        info.updateAvailability() == UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS -> "resume"
                        info.installStatus() == InstallStatus.DOWNLOADING ||
                            info.installStatus() == InstallStatus.PENDING ||
                            info.installStatus() == InstallStatus.INSTALLING -> "busy"
                        info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE -> "available"
                        info.updateAvailability() == UpdateAvailability.UPDATE_NOT_AVAILABLE -> "current"
                        else -> "unknown"
                    }
                    reply.success(mapOf("state" to state, "code" to info.availableVersionCode(),
                        "flexible" to info.isUpdateTypeAllowed(AppUpdateType.FLEXIBLE),
                        "immediate" to info.isUpdateTypeAllowed(AppUpdateType.IMMEDIATE)))
                }
                "start" -> {
                    val code = call.argument<Int>("code")
                    val type = if (call.argument<Boolean>("immediate") == true)
                        AppUpdateType.IMMEDIATE else AppUpdateType.FLEXIBLE
                    // Play info is single-use. Recheck the exact offer after the user taps.
                    updates.appUpdateInfo.addOnCompleteListener { task ->
                        val started = runCatching {
                            val info = task.result
                            val offered = info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE ||
                                (type == AppUpdateType.IMMEDIATE && info.updateAvailability() ==
                                    UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS)
                            offered && info.availableVersionCode() == code && info.isUpdateTypeAllowed(type) &&
                                activity.hasWindowFocus() && !activity.isFinishing &&
                                updates.startUpdateFlowForResult(info, activity,
                                    AppUpdateOptions.newBuilder(type).build(), 8136)
                        }.getOrDefault(false)
                        reply.success(started)
                    }
                }
                "complete" -> updates.completeUpdate().addOnCompleteListener { reply.success(it.isSuccessful) }
                "review" -> {
                    val reviews = ReviewManagerFactory.create(activity)
                    reviews.requestReviewFlow().addOnCompleteListener { task ->
                        if (task.isSuccessful && activity.hasWindowFocus() && !activity.isFinishing) {
                            reviews.launchReviewFlow(activity, task.result).addOnCompleteListener {
                                reply.success(null)
                            }
                        } else reply.success(null)
                    }
                }
                else -> reply.notImplemented()
            }
        }
    }

    fun dispose() {
        updates.unregisterListener(listener)
        channel.setMethodCallHandler(null)
    }
}
