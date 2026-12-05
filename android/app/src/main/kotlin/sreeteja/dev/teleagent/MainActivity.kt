package sreeteja.dev.teleagent

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.role.RoleManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.telecom.TelecomManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

class MainActivity : FlutterActivity() {

    companion object {
        private const val REQ_PERMISSIONS = 9101
        private const val REQ_DEFAULT_DIALER = 9102
        private const val REQ_BATTERY_OPT = 9103
    }

    private lateinit var stateStore: CampaignStateStore
    private lateinit var audioController: AudioInjectionController
    private lateinit var recorderController: AudioRecorderController
    private lateinit var simSlotHelper: SimSlotHelper
    private lateinit var audioManager: AudioManager

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingDialerRoleResult: MethodChannel.Result? = null
    private var pendingBatteryResult: MethodChannel.Result? = null
    private var pendingOpenCampaignId: String? = null

    private val audioDeviceCallback = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>?) {
            emitAudioHardwareState()
        }

        override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>?) {
            emitAudioHardwareState()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIncomingIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        stateStore = CampaignStateStore(applicationContext)
        audioController = AudioInjectionController(applicationContext)
        recorderController = AudioRecorderController(applicationContext)
        simSlotHelper = SimSlotHelper(applicationContext)
        audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, TeleAgentConfig.METHOD_CHANNEL)
            .setMethodCallHandler(::onMethodCall)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, TeleAgentConfig.EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    TeleAgentEventBus.attachSink(events)
                    audioManager.registerAudioDeviceCallback(audioDeviceCallback, null)
                    emitAudioHardwareState()
                    pendingOpenCampaignId?.let { id ->
                        TeleAgentEventBus.emit("open_campaign", mapOf("campaignId" to id))
                        pendingOpenCampaignId = null
                    }
                }

                override fun onCancel(arguments: Any?) {
                    TeleAgentEventBus.attachSink(null)
                    try {
                        audioManager.unregisterAudioDeviceCallback(audioDeviceCallback)
                    } catch (_: Throwable) {
                    }
                }
            })
    }

    override fun onDestroy() {
        TeleAgentEventBus.attachSink(null)
        try {
            audioManager.unregisterAudioDeviceCallback(audioDeviceCallback)
        } catch (_: Throwable) {
        }
        super.onDestroy()
    }

    private fun handleIncomingIntent(intent: Intent?) {
        val campaignId = intent?.getStringExtra(TeleAgentConfig.EXTRA_OPEN_CAMPAIGN_ID)
        if (!campaignId.isNullOrBlank()) {
            pendingOpenCampaignId = campaignId
            TeleAgentEventBus.emit("open_campaign", mapOf("campaignId" to campaignId))
        }
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getPreflightStatus" -> {
                result.success(buildPreflightMap())
            }

            "requestAllPermissions" -> {
                requestAllRuntimePermissions(result)
            }

            "requestDefaultDialerRole" -> {
                requestDefaultDialer(result)
            }

            "requestIgnoreBatteryOptimizations" -> {
                requestIgnoreBatteryOptimization(result)
            }

            "getSimSlots" -> {
                result.success(simSlotHelper.getActiveSimSlots().map { it.toMap() })
            }

            "getAudioDeviceSummary" -> {
                result.success(audioController.getAudioDeviceSummary())
            }

            "startCampaign" -> {
                val payload = call.arguments as? Map<*, *>
                if (payload == null) {
                    result.error("INVALID_ARGS", "Campaign payload required", null)
                    return
                }
                val json = JSONObject(payload).toString()
                val intent = Intent(this, CampaignExecutorService::class.java).apply {
                    action = TeleAgentConfig.ACTION_START_CAMPAIGN
                    putExtra(TeleAgentConfig.EXTRA_CAMPAIGN_JSON, json)
                }
                ContextCompat.startForegroundService(this, intent)
                result.success(true)
            }

            "pauseCampaign" -> {
                val reason = call.argument<String>("reason") ?: "Paused by User"
                val intent = Intent(this, CampaignExecutorService::class.java).apply {
                    action = TeleAgentConfig.ACTION_PAUSE_CAMPAIGN
                    putExtra("reason", reason)
                }
                startService(intent)
                result.success(true)
            }

            "resumeCampaign" -> {
                val payload = call.arguments as? Map<*, *>
                val intent = Intent(this, CampaignExecutorService::class.java).apply {
                    action = TeleAgentConfig.ACTION_RESUME_CAMPAIGN
                    if (payload != null) {
                        putExtra(TeleAgentConfig.EXTRA_CAMPAIGN_JSON, JSONObject(payload).toString())
                    }
                }
                ContextCompat.startForegroundService(this, intent)
                result.success(true)
            }

            "stopCampaign" -> {
                val intent = Intent(this, CampaignExecutorService::class.java).apply {
                    action = TeleAgentConfig.ACTION_STOP_CAMPAIGN
                }
                startService(intent)
                result.success(true)
            }

            "updateLiveSettings" -> {
                val intent = Intent(this, CampaignExecutorService::class.java).apply {
                    action = TeleAgentConfig.ACTION_UPDATE_SETTINGS
                    call.argument<String>("audioMode")?.let {
                        putExtra(TeleAgentConfig.EXTRA_AUDIO_MODE, it)
                    }
                    call.argument<Int>("playbackGain")?.let {
                        putExtra(TeleAgentConfig.EXTRA_PLAYBACK_GAIN, it)
                    }
                    call.argument<Number>("hangupDelayMs")?.let {
                        putExtra(TeleAgentConfig.EXTRA_HANGUP_DELAY_MS, it.toLong())
                    }
                    call.argument<Number>("maxRingTimeoutMs")?.let {
                        putExtra(TeleAgentConfig.EXTRA_MAX_RING_TIMEOUT_MS, it.toLong())
                    }
                    call.argument<Boolean>("muted")?.let {
                        putExtra(TeleAgentConfig.EXTRA_MUTED, it)
                    }
                }
                if (CampaignExecutorService.getInstance() != null) {
                    startService(intent)
                }
                // Also update snapshot directly in store if paused
                stateStore.loadSnapshot()?.let { snap ->
                    stateStore.saveSnapshot(
                        snap.copy(
                            audioMode = call.argument<String>("audioMode") ?: snap.audioMode,
                            playbackGain = call.argument<Int>("playbackGain") ?: snap.playbackGain,
                            hangupDelayMs = call.argument<Number>("hangupDelayMs")?.toLong() ?: snap.hangupDelayMs,
                            maxRingTimeoutMs = call.argument<Number>("maxRingTimeoutMs")?.toLong() ?: snap.maxRingTimeoutMs,
                            muted = call.argument<Boolean>("muted") ?: snap.muted,
                            updatedAtMs = System.currentTimeMillis(),
                        )
                    )
                }
                result.success(true)
            }

            "reconcileNativeState" -> {
                val snap = stateStore.loadSnapshot()
                val logs = stateStore.loadPendingLogs().map { it.toMap() }
                result.success(
                    mapOf(
                        "snapshot" to snap?.toEventMap(),
                        "pendingLogs" to logs,
                        "serviceRunning" to (CampaignExecutorService.getInstance() != null),
                    )
                )
            }

            "ackSyncedLogs" -> {
                val ids = call.argument<List<String>>("ids") ?: emptyList()
                stateStore.acknowledgeLogs(ids)
                result.success(true)
            }

            "clearNativeSnapshot" -> {
                stateStore.clearSnapshot()
                result.success(true)
            }

            "startMicRecording" -> {
                if (!hasPermission(Manifest.permission.RECORD_AUDIO)) {
                    result.error("NO_MIC_PERMISSION", "Microphone permission is required", null)
                    return
                }
                val name = call.argument<String>("name") ?: "voice_clip"
                try {
                    val path = recorderController.startRecording(name) { amp, elapsedMs ->
                        TeleAgentEventBus.emit(
                            "recording_amplitude",
                            mapOf("amplitude" to amp, "elapsedMs" to elapsedMs),
                        )
                    }
                    result.success(path)
                } catch (t: Throwable) {
                    result.error("RECORD_ERROR", t.message, null)
                }
            }

            "stopMicRecording" -> {
                result.success(recorderController.stopRecording())
            }

            "cancelMicRecording" -> {
                recorderController.cancelRecording()
                result.success(true)
            }

            "copyAudioToInternal" -> {
                val sourcePath = call.argument<String>("sourcePath")
                val displayName = call.argument<String>("displayName")
                if (sourcePath.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "sourcePath is required", null)
                    return
                }
                try {
                    result.success(recorderController.copyAudioToInternal(sourcePath, displayName))
                } catch (t: Throwable) {
                    result.error("COPY_ERROR", t.message, null)
                }
            }

            "getAudioDurationMs" -> {
                val path = call.argument<String>("filePath") ?: ""
                result.success(recorderController.getAudioDurationMs(path))
            }

            "playPreviewAudio" -> {
                val path = call.argument<String>("filePath")
                val gain = call.argument<Int>("gainPercent") ?: 85
                audioController.playPreviewOrTestAudio(
                    filePath = path,
                    mode = TeleAgentConfig.AUDIO_MODE_SPEAKERPHONE,
                    gainPercent = gain,
                    useCommunicationRouting = false,
                    onTick = { played, total ->
                        TeleAgentEventBus.emit(
                            "preview_progress",
                            mapOf("playedMs" to played, "totalMs" to total),
                        )
                    },
                    onDone = {
                        TeleAgentEventBus.emit("preview_done", emptyMap())
                    },
                    onError = { msg ->
                        TeleAgentEventBus.emit("preview_error", mapOf("message" to msg))
                    },
                )
                result.success(true)
            }

            "testLoopbackAudio", "testLoopbackClarity" -> {
                val path = call.argument<String>("filePath")
                val mode = call.argument<String>("audioMode") ?: TeleAgentConfig.AUDIO_MODE_WIRED_LOOPBACK
                val defaultGain = if (mode == TeleAgentConfig.AUDIO_MODE_SPEAKERPHONE) 85 else 45
                val gain = call.argument<Int>("gainPercent") ?: defaultGain
                audioController.playPreviewOrTestAudio(
                    filePath = path,
                    mode = mode,
                    gainPercent = gain,
                    useCommunicationRouting = true,
                    onTick = { played, total ->
                        TeleAgentEventBus.emit(
                            "preview_progress",
                            mapOf("playedMs" to played, "totalMs" to total),
                        )
                    },
                    onDone = {
                        TeleAgentEventBus.emit("preview_done", emptyMap())
                    },
                    onError = { msg ->
                        TeleAgentEventBus.emit("preview_error", mapOf("message" to msg))
                    },
                )
                result.success(true)
            }

            "stopPreviewAudio" -> {
                audioController.stopAudioPlayback()
                result.success(true)
            }

            else -> result.notImplemented()
        }
    }

    private fun emitAudioHardwareState() {
        TeleAgentEventBus.emit("audio_hardware", audioController.getAudioDeviceSummary())
    }

    private fun buildPreflightMap(): Map<String, Any?> {
        val required = getRequiredPermissionsList()
        val missing = required.filter { !hasPermission(it) }
        val audioSummary = audioController.getAudioDeviceSummary()
        return mapOf(
            "isDefaultDialer" to isDefaultDialer(),
            "hasRequiredPermissions" to missing.isEmpty(),
            "missingPermissions" to missing,
            "isIgnoringBatteryOptimizations" to isIgnoringBatteryOptimizations(),
            "wiredLoopbackConnected" to (audioSummary["wiredLoopbackConnected"] as? Boolean ?: false),
            "audioDeviceName" to audioSummary["deviceName"],
            "simSlots" to simSlotHelper.getActiveSimSlots().map { it.toMap() },
        )
    }

    private fun isDefaultDialer(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val roleManager = getSystemService(Context.ROLE_SERVICE) as? RoleManager
            roleManager?.isRoleHeld(RoleManager.ROLE_DIALER) == true
        } else {
            val telecomManager = getSystemService(Context.TELECOM_SERVICE) as? TelecomManager
            telecomManager?.defaultDialerPackage == packageName
        }
    }

    private fun isIgnoringBatteryOptimizations(): Boolean {
        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return false
        return pm.isIgnoringBatteryOptimizations(packageName)
    }

    private fun getRequiredPermissionsList(): List<String> {
        val list = mutableListOf(
            Manifest.permission.CALL_PHONE,
            Manifest.permission.READ_PHONE_STATE,
            Manifest.permission.READ_PHONE_NUMBERS,
            Manifest.permission.ANSWER_PHONE_CALLS,
            Manifest.permission.RECORD_AUDIO,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            list.add(Manifest.permission.POST_NOTIFICATIONS)
            list.add(Manifest.permission.READ_MEDIA_AUDIO)
        } else {
            list.add(Manifest.permission.READ_EXTERNAL_STORAGE)
        }
        return list
    }

    private fun requestAllRuntimePermissions(result: MethodChannel.Result) {
        val missing = getRequiredPermissionsList().filter { !hasPermission(it) }
        if (missing.isEmpty()) {
            result.success(buildPreflightMap())
            return
        }
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(this, missing.toTypedArray(), REQ_PERMISSIONS)
    }

    @Suppress("DEPRECATION")
    private fun requestDefaultDialer(result: MethodChannel.Result) {
        if (isDefaultDialer()) {
            result.success(true)
            return
        }
        pendingDialerRoleResult = result
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val roleManager = getSystemService(Context.ROLE_SERVICE) as? RoleManager
            if (roleManager != null && roleManager.isRoleAvailable(RoleManager.ROLE_DIALER)) {
                val intent = roleManager.createRequestRoleIntent(RoleManager.ROLE_DIALER)
                startActivityForResult(intent, REQ_DEFAULT_DIALER)
                return
            }
        }
        val fallback = Intent(TelecomManager.ACTION_CHANGE_DEFAULT_DIALER).apply {
            putExtra(TelecomManager.EXTRA_CHANGE_DEFAULT_DIALER_PACKAGE_NAME, packageName)
        }
        startActivityForResult(fallback, REQ_DEFAULT_DIALER)
    }

    @SuppressLint("BatteryLife")
    private fun requestIgnoreBatteryOptimization(result: MethodChannel.Result) {
        if (isIgnoringBatteryOptimizations()) {
            result.success(true)
            return
        }
        pendingBatteryResult = result
        try {
            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                data = Uri.parse("package:$packageName")
            }
            startActivityForResult(intent, REQ_BATTERY_OPT)
        } catch (_: Throwable) {
            pendingBatteryResult = null
            result.success(false)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_PERMISSIONS) {
            pendingPermissionResult?.success(buildPreflightMap())
            pendingPermissionResult = null
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            REQ_DEFAULT_DIALER -> {
                pendingDialerRoleResult?.success(isDefaultDialer() || resultCode == Activity.RESULT_OK)
                pendingDialerRoleResult = null
            }
            REQ_BATTERY_OPT -> {
                pendingBatteryResult?.success(isIgnoringBatteryOptimizations())
                pendingBatteryResult = null
            }
        }
    }

    private fun hasPermission(permission: String): Boolean {
        return ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED
    }
}
