package sreeteja.dev.teleagent

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.telecom.Call
import android.telecom.DisconnectCause
import android.telecom.PhoneAccountHandle
import android.telecom.TelecomManager
import org.json.JSONObject
import java.lang.ref.WeakReference
import java.util.UUID
import kotlin.math.roundToInt

class CampaignExecutorService : Service() {

    companion object {
        @Volatile
        private var instanceRef: WeakReference<CampaignExecutorService>? = null

        fun getInstance(): CampaignExecutorService? = instanceRef?.get()

        fun onIncomingCallReceived(context: Context) {
            val svc = getInstance()
            if (svc != null) {
                svc.handleIncomingCallInterrupt()
                return
            }
            // Also safeguard persisted running snapshot if service wasn't bound yet
            val store = CampaignStateStore(context.applicationContext)
            val snap = store.loadSnapshot() ?: return
            if (snap.status == TeleAgentConfig.STATUS_RUNNING ||
                snap.status == TeleAgentConfig.STATUS_COOLING_DOWN
            ) {
                store.saveSnapshot(
                    snap.copy(
                        status = TeleAgentConfig.STATUS_PAUSED,
                        subStatus = TeleAgentConfig.SUBSTATUS_PAUSED,
                        pauseReason = "Incoming Call Received",
                        updatedAtMs = System.currentTimeMillis(),
                    )
                )
            }
        }
    }

    private lateinit var stateStore: CampaignStateStore
    private lateinit var audioController: AudioInjectionController
    private lateinit var simSlotHelper: SimSlotHelper
    private val mainHandler = Handler(Looper.getMainLooper())

    private var wakeLock: PowerManager.WakeLock? = null
    private var snapshot: ActiveCampaignSnapshot? = null

    // Per-call state tracking
    private var expectingOutboundCall = false
    private var expectedNumberDigits = ""
    private var expectingCallPlacedAtMs = 0L

    private var activeCall: Call? = null
    private var dialStartedAtMs = 0L
    private var activeStartedAtMs = 0L
    private var callAnswered = false
    private var callLoggedForAttempt = false
    private var advancedForAttempt = false
    private var ringTimeoutTriggered = false
    private var pauseAfterCurrentCallReason: String? = null
    private var stopAfterCurrentCall = false

    private var ringTimeoutRunnable: Runnable? = null
    private var callMissingWatchdogRunnable: Runnable? = null
    private var hangupDelayRunnable: Runnable? = null
    private var cooldownRunnable: Runnable? = null

    override fun onCreate() {
        super.onCreate()
        instanceRef = WeakReference(this)
        stateStore = CampaignStateStore(applicationContext)
        audioController = AudioInjectionController(applicationContext)
        simSlotHelper = SimSlotHelper(applicationContext)
        ensureNotificationChannel()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Deliberately keep running when user swipes TeleAgent from Recent Apps
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        cancelAllTimers()
        audioController.restoreCampaignVolumes(TeleAgentInCallService.getInstance())
        releaseWakeLock()
        if (instanceRef?.get() === this) {
            instanceRef = null
        }
        super.onDestroy()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        ensureNotificationChannel()

        if (intent == null) {
            // Restarted by OS via START_STICKY
            val restored = stateStore.loadSnapshot()
            if (restored != null &&
                (restored.status == TeleAgentConfig.STATUS_RUNNING ||
                    restored.status == TeleAgentConfig.STATUS_COOLING_DOWN)
            ) {
                snapshot = restored
                startForegroundCompat(buildNotification(restored))
                resumeExecutionFromSnapshot(restored)
                return START_STICKY
            } else {
                stopSelf()
                return START_NOT_STICKY
            }
        }

        when (intent.action) {
            TeleAgentConfig.ACTION_START_CAMPAIGN -> {
                val json = intent.getStringExtra(TeleAgentConfig.EXTRA_CAMPAIGN_JSON)
                if (!json.isNullOrBlank()) {
                    val snap = ActiveCampaignSnapshot.fromJson(JSONObject(json)).copy(
                        status = TeleAgentConfig.STATUS_RUNNING,
                        subStatus = TeleAgentConfig.SUBSTATUS_DIALING,
                        pauseReason = null,
                        updatedAtMs = System.currentTimeMillis(),
                    )
                    snapshot = snap
                    stateStore.saveSnapshot(snap)
                    audioController.snapshotCampaignVolumes()
                    startForegroundCompat(buildNotification(snap))
                    startNextCallOrFinish()
                }
            }

            TeleAgentConfig.ACTION_PAUSE_CAMPAIGN -> {
                val reason = intent.getStringExtra("reason") ?: "Paused by User"
                handlePauseRequest(reason)
            }

            TeleAgentConfig.ACTION_RESUME_CAMPAIGN -> {
                val json = intent.getStringExtra(TeleAgentConfig.EXTRA_CAMPAIGN_JSON)
                if (!json.isNullOrBlank()) {
                    val incomingSnap = ActiveCampaignSnapshot.fromJson(JSONObject(json))
                    val stored = stateStore.loadSnapshot()
                    val bestIndex = if (stored != null && stored.campaignId == incomingSnap.campaignId) {
                        maxOf(stored.currentQueueIndex, incomingSnap.currentQueueIndex)
                    } else {
                        incomingSnap.currentQueueIndex
                    }
                    snapshot = incomingSnap.copy(currentQueueIndex = bestIndex)
                }
                handleResumeRequest()
            }

            TeleAgentConfig.ACTION_STOP_CAMPAIGN,
            TeleAgentConfig.ACTION_NOTIFICATION_STOP -> {
                handleStopRequest()
            }

            TeleAgentConfig.ACTION_NOTIFICATION_PAUSE_RESUME -> {
                val snap = snapshot ?: stateStore.loadSnapshot()
                if (snap != null) {
                    if (snap.status == TeleAgentConfig.STATUS_PAUSED) {
                        handleResumeRequest()
                    } else {
                        handlePauseRequest("Paused by User")
                    }
                }
            }

            TeleAgentConfig.ACTION_UPDATE_SETTINGS -> {
                val snap = snapshot ?: return START_STICKY
                val updated = snap.copy(
                    audioMode = intent.getStringExtra(TeleAgentConfig.EXTRA_AUDIO_MODE) ?: snap.audioMode,
                    playbackGain = intent.getIntExtra(TeleAgentConfig.EXTRA_PLAYBACK_GAIN, snap.playbackGain),
                    hangupDelayMs = intent.getLongExtra(TeleAgentConfig.EXTRA_HANGUP_DELAY_MS, snap.hangupDelayMs),
                    maxRingTimeoutMs = intent.getLongExtra(TeleAgentConfig.EXTRA_MAX_RING_TIMEOUT_MS, snap.maxRingTimeoutMs),
                    muted = intent.getBooleanExtra(TeleAgentConfig.EXTRA_MUTED, snap.muted),
                    updatedAtMs = System.currentTimeMillis(),
                )
                snapshot = updated
                stateStore.saveSnapshot(updated)

                if (callAnswered && activeCall != null) {
                    audioController.setMonitorMuted(
                        updated.muted,
                        updated.audioMode,
                        TeleAgentInCallService.getInstance(),
                    )
                    audioController.updatePlaybackGain(updated.audioMode, updated.playbackGain)
                }
                emitSnapshot(updated)
            }
        }

        return START_STICKY
    }

    fun shouldClaimOutgoingCall(dialedNumber: String): Boolean {
        if (!expectingOutboundCall) return false
        if (SystemClock.elapsedRealtime() - expectingCallPlacedAtMs > 15_000L) {
            expectingOutboundCall = false
            return false
        }
        val incomingDigits = dialedNumber.filter { it.isDigit() }
        if (expectedNumberDigits.isEmpty() || incomingDigits.isEmpty()) return true
        val tailExpected = expectedNumberDigits.takeLast(8)
        val tailIncoming = incomingDigits.takeLast(8)
        return tailExpected == tailIncoming || incomingDigits.endsWith(tailExpected) || expectedNumberDigits.endsWith(tailIncoming)
    }

    fun getPreferredPhoneAccountHandle(): PhoneAccountHandle? {
        val snap = snapshot ?: return null
        return simSlotHelper.resolvePhoneAccountHandle(snap.simSlotIndex, snap.phoneAccountHandleId)
    }

    fun handleIncomingCallInterrupt() {
        mainHandler.post {
            val snap = snapshot ?: return@post
            if (snap.status != TeleAgentConfig.STATUS_RUNNING &&
                snap.status != TeleAgentConfig.STATUS_COOLING_DOWN
            ) {
                return@post
            }

            if (snap.status == TeleAgentConfig.STATUS_COOLING_DOWN) {
                cancelCooldownTimer()
                pauseCampaignNow("Incoming Call Received")
                return@post
            }

            // If call hasn't connected yet (still dialing/ringing), cancel dialing cleanly WITHOUT advancing queueIndex
            if (!callAnswered) {
                cancelCallTimers()
                expectingOutboundCall = false
                callLoggedForAttempt = true // prevent logging this interrupted pre-answer dial as failure
                try {
                    activeCall?.disconnect()
                } catch (_: Throwable) {
                }
                activeCall = null
                pauseCampaignNow("Incoming Call Received")
            } else {
                // Already in active playback: mark pause after current call completes/disconnects
                pauseAfterCurrentCallReason = "Incoming Call Received"
                val updated = snap.copy(
                    pauseReason = "Pausing after call (Incoming Call)",
                    updatedAtMs = System.currentTimeMillis(),
                )
                snapshot = updated
                stateStore.saveSnapshot(updated)
                updateNotification(updated)
                emitSnapshot(updated)
            }
        }
    }

    fun onCampaignCallStateChanged(call: Call, state: Int, disconnectCauseCode: Int) {
        mainHandler.post {
            val snap = snapshot ?: return@post
            if (activeCall != null && activeCall !== call && state != Call.STATE_DISCONNECTED) {
                return@post
            }
            activeCall = call
            expectingOutboundCall = false
            cancelMissingWatchdog()

            when (state) {
                Call.STATE_DIALING, Call.STATE_CONNECTING -> {
                    val updated = snap.copy(
                        status = TeleAgentConfig.STATUS_RUNNING,
                        subStatus = TeleAgentConfig.SUBSTATUS_DIALING,
                        updatedAtMs = System.currentTimeMillis(),
                    )
                    snapshot = updated
                    updateNotification(updated)
                    emitSnapshot(updated)
                }

                Call.STATE_RINGING -> {
                    val updated = snap.copy(
                        status = TeleAgentConfig.STATUS_RUNNING,
                        subStatus = TeleAgentConfig.SUBSTATUS_RINGING,
                        updatedAtMs = System.currentTimeMillis(),
                    )
                    snapshot = updated
                    updateNotification(updated)
                    emitSnapshot(updated)
                }

                Call.STATE_ACTIVE -> {
                    if (callAnswered) return@post
                    callAnswered = true
                    cancelRingTimeout()
                    activeStartedAtMs = SystemClock.elapsedRealtime()
                    val ringMs = (activeStartedAtMs - dialStartedAtMs).coerceAtLeast(0L)

                    val updated = snap.copy(
                        status = TeleAgentConfig.STATUS_RUNNING,
                        subStatus = TeleAgentConfig.SUBSTATUS_PLAYING,
                        playedMs = 0L,
                        updatedAtMs = System.currentTimeMillis(),
                    )
                    snapshot = updated
                    updateNotification(updated)
                    emitSnapshot(updated)

                    startInjectingAudio(updated, ringMs)
                }

                Call.STATE_DISCONNECTED -> {
                    onCallDisconnected(disconnectCauseCode)
                }
            }
        }
    }

    private fun startInjectingAudio(snap: ActiveCampaignSnapshot, ringDurationMs: Long) {
        val inCallService = TeleAgentInCallService.getInstance()
        audioController.configureForActiveCall(
            mode = snap.audioMode,
            gainPercent = snap.playbackGain,
            muted = snap.muted,
            inCallService = inCallService,
        )

        audioController.startAudioPlayback(
            filePath = snap.recordingPath,
            mode = snap.audioMode,
            gainPercent = snap.playbackGain,
            onTick = { playedMs, totalMs ->
                val cur = snapshot ?: return@startAudioPlayback
                val updated = cur.copy(
                    playedMs = playedMs,
                    recordingDurationMs = if (totalMs > 0L) totalMs else cur.recordingDurationMs,
                    updatedAtMs = System.currentTimeMillis(),
                )
                snapshot = updated
                updateNotification(updated)
                emitSnapshot(updated)
            },
            onComplete = { totalMs ->
                val cur = snapshot ?: return@startAudioPlayback
                val finalDuration = totalMs.coerceAtLeast(cur.recordingDurationMs)
                val updated = cur.copy(
                    subStatus = TeleAgentConfig.SUBSTATUS_FINISHING,
                    playedMs = finalDuration,
                    recordingDurationMs = finalDuration,
                    updatedAtMs = System.currentTimeMillis(),
                )
                snapshot = updated
                updateNotification(updated)
                emitSnapshot(updated)

                val delay = cur.hangupDelayMs.coerceIn(0L, 3000L)
                val runnable = Runnable {
                    hangupDelayRunnable = null
                    if (!callLoggedForAttempt) {
                        val talkMs = (SystemClock.elapsedRealtime() - activeStartedAtMs).coerceAtLeast(finalDuration)
                        completeCurrentCall(
                            ringDurationMs = ringDurationMs,
                            talkDurationMs = talkMs,
                            recordingDurationMs = finalDuration,
                            listenPercentage = 100.0,
                            outcome = TeleAgentConfig.OUTCOME_FULL_LISTEN,
                        )
                        try {
                            activeCall?.disconnect()
                        } catch (_: Throwable) {
                        }
                        mainHandler.postDelayed({
                            if (!advancedForAttempt && callLoggedForAttempt) {
                                audioController.restoreAfterCall(TeleAgentInCallService.getInstance())
                                activeCall = null
                                advanceAfterCallLogged()
                            }
                        }, 3000L)
                    }
                }
                hangupDelayRunnable = runnable
                mainHandler.postDelayed(runnable, delay)
            },
            onError = { _ ->
                if (!callLoggedForAttempt) {
                    val talkMs = (SystemClock.elapsedRealtime() - activeStartedAtMs).coerceAtLeast(0L)
                    completeCurrentCall(
                        ringDurationMs = ringDurationMs,
                        talkDurationMs = talkMs,
                        recordingDurationMs = snap.recordingDurationMs,
                        listenPercentage = 0.0,
                        outcome = TeleAgentConfig.OUTCOME_FAILED,
                    )
                    try {
                        activeCall?.disconnect()
                    } catch (_: Throwable) {
                    }
                }
            },
        )
    }

    private fun onCallDisconnected(disconnectCauseCode: Int) {
        cancelCallTimers()
        val playedMs = audioController.stopAudioPlayback()
        audioController.restoreAfterCall(TeleAgentInCallService.getInstance())
        activeCall = null
        expectingOutboundCall = false

        if (callLoggedForAttempt) {
            // Already logged on natural playback completion before disconnect arrived
            advanceAfterCallLogged()
            return
        }

        val snap = snapshot ?: return
        val nowElapsed = SystemClock.elapsedRealtime()

        if (!callAnswered) {
            val ringMs = (nowElapsed - dialStartedAtMs).coerceAtLeast(0L)
            val outcome = when {
                ringTimeoutTriggered -> TeleAgentConfig.OUTCOME_UNANSWERED
                disconnectCauseCode == DisconnectCause.BUSY ||
                    disconnectCauseCode == DisconnectCause.REJECTED -> TeleAgentConfig.OUTCOME_BUSY_REJECTED
                disconnectCauseCode == DisconnectCause.MISSED -> TeleAgentConfig.OUTCOME_UNANSWERED
                disconnectCauseCode == DisconnectCause.ERROR ||
                    disconnectCauseCode == DisconnectCause.RESTRICTED -> TeleAgentConfig.OUTCOME_FAILED
                disconnectCauseCode == DisconnectCause.REMOTE -> TeleAgentConfig.OUTCOME_BUSY_REJECTED
                else -> TeleAgentConfig.OUTCOME_UNANSWERED
            }
            completeCurrentCall(
                ringDurationMs = ringMs,
                talkDurationMs = 0L,
                recordingDurationMs = snap.recordingDurationMs,
                listenPercentage = 0.0,
                outcome = outcome,
            )
        } else {
            val ringMs = (activeStartedAtMs - dialStartedAtMs).coerceAtLeast(0L)
            val talkMs = (nowElapsed - activeStartedAtMs).coerceAtLeast(0L)
            val totalRecMs = snap.recordingDurationMs.coerceAtLeast(1L)
            val listenedMs = playedMs.coerceAtMost(totalRecMs).coerceAtLeast(0L)
            val pct = ((listenedMs.toDouble() / totalRecMs.toDouble()) * 100.0).coerceIn(0.0, 100.0)
            val roundedPct = (pct * 10.0).roundToInt() / 10.0
            val outcome = if (roundedPct >= 90.0) {
                TeleAgentConfig.OUTCOME_FULL_LISTEN
            } else {
                TeleAgentConfig.OUTCOME_EARLY_HANGUP
            }
            completeCurrentCall(
                ringDurationMs = ringMs,
                talkDurationMs = talkMs,
                recordingDurationMs = snap.recordingDurationMs,
                listenPercentage = roundedPct,
                outcome = outcome,
            )
        }

        advanceAfterCallLogged()
    }

    private fun completeCurrentCall(
        ringDurationMs: Long,
        talkDurationMs: Long,
        recordingDurationMs: Long,
        listenPercentage: Double,
        outcome: String,
    ) {
        if (callLoggedForAttempt) return
        callLoggedForAttempt = true

        val snap = snapshot ?: return
        val contact = snap.currentContact() ?: return
        val log = PendingCallLog(
            id = UUID.randomUUID().toString(),
            campaignId = snap.campaignId,
            contactId = contact.contactId,
            contactName = contact.name,
            phoneNumber = contact.phone,
            ringDurationMs = ringDurationMs,
            talkDurationMs = talkDurationMs,
            recordingDurationMs = recordingDurationMs,
            listenPercentage = listenPercentage,
            outcome = outcome,
            simSlotUsed = snap.simSlotIndex,
            timestampMs = System.currentTimeMillis(),
        )

        // Persist BOTH log and incremented queue index atomically after every single call!
        stateStore.appendPendingLog(log)
        val nextIndex = (snap.currentQueueIndex + 1).coerceAtMost(snap.contactQueue.size)
        val updated = snap.copy(
            currentQueueIndex = nextIndex,
            playedMs = 0L,
            updatedAtMs = System.currentTimeMillis(),
        )
        snapshot = updated
        stateStore.saveSnapshot(updated)

        TeleAgentEventBus.emit("call_logged", log.toMap())
        emitSnapshot(updated)
    }

    private fun advanceAfterCallLogged() {
        if (advancedForAttempt) return
        advancedForAttempt = true
        val snap = snapshot ?: return
        if (stopAfterCurrentCall) {
            stopAfterCurrentCall = false
            finalizeCancelled(snap)
            return
        }

        val pauseReason = pauseAfterCurrentCallReason
        if (pauseReason != null) {
            pauseAfterCurrentCallReason = null
            pauseCampaignNow(pauseReason)
            return
        }

        if (snap.currentQueueIndex >= snap.contactQueue.size) {
            finalizeCompleted(snap)
            return
        }

        if (snap.cooldownSeconds > 0) {
            startCooldown(snap)
        } else {
            startNextCallOrFinish()
        }
    }

    private fun startCooldown(baseSnap: ActiveCampaignSnapshot) {
        cancelCooldownTimer()
        acquireWakeLock()

        var remaining = baseSnap.cooldownSeconds
        val initial = baseSnap.copy(
            status = TeleAgentConfig.STATUS_COOLING_DOWN,
            subStatus = TeleAgentConfig.SUBSTATUS_COOLDOWN,
            cooldownRemainingSeconds = remaining,
            playedMs = 0L,
            updatedAtMs = System.currentTimeMillis(),
        )
        snapshot = initial
        stateStore.saveSnapshot(initial)
        updateNotification(initial)
        emitSnapshot(initial)

        val runnable = object : Runnable {
            override fun run() {
                val cur = snapshot ?: return
                if (cur.status != TeleAgentConfig.STATUS_COOLING_DOWN) return

                remaining -= 1
                if (remaining <= 0) {
                    cooldownRunnable = null
                    val ready = cur.copy(
                        status = TeleAgentConfig.STATUS_RUNNING,
                        subStatus = TeleAgentConfig.SUBSTATUS_DIALING,
                        cooldownRemainingSeconds = 0,
                        updatedAtMs = System.currentTimeMillis(),
                    )
                    snapshot = ready
                    stateStore.saveSnapshot(ready)
                    startNextCallOrFinish()
                } else {
                    val ticked = cur.copy(
                        cooldownRemainingSeconds = remaining,
                        updatedAtMs = System.currentTimeMillis(),
                    )
                    snapshot = ticked
                    updateNotification(ticked)
                    emitSnapshot(ticked)
                    mainHandler.postDelayed(this, 1000L)
                }
            }
        }
        cooldownRunnable = runnable
        mainHandler.postDelayed(runnable, 1000L)
    }

    @SuppressLint("MissingPermission")
    private fun startNextCallOrFinish() {
        val snap = snapshot ?: return
        if (snap.currentQueueIndex >= snap.contactQueue.size) {
            finalizeCompleted(snap)
            return
        }

        val contact = snap.currentContact() ?: run {
            finalizeCompleted(snap)
            return
        }

        acquireWakeLock()
        cancelCallTimers()

        callAnswered = false
        callLoggedForAttempt = false
        advancedForAttempt = false
        ringTimeoutTriggered = false
        activeCall = null
        dialStartedAtMs = SystemClock.elapsedRealtime()
        activeStartedAtMs = 0L
        expectingOutboundCall = true
        expectedNumberDigits = contact.phone.filter { it.isDigit() }
        expectingCallPlacedAtMs = dialStartedAtMs

        val updated = snap.copy(
            status = TeleAgentConfig.STATUS_RUNNING,
            subStatus = TeleAgentConfig.SUBSTATUS_DIALING,
            pauseReason = null,
            cooldownRemainingSeconds = 0,
            playedMs = 0L,
            updatedAtMs = System.currentTimeMillis(),
        )
        snapshot = updated
        stateStore.saveSnapshot(updated)
        updateNotification(updated)
        emitSnapshot(updated)

        val telecomManager = getSystemService(Context.TELECOM_SERVICE) as TelecomManager
        val extras = Bundle()
        val handle = simSlotHelper.resolvePhoneAccountHandle(snap.simSlotIndex, snap.phoneAccountHandleId)
        if (handle != null) {
            extras.putParcelable(TelecomManager.EXTRA_PHONE_ACCOUNT_HANDLE, handle)
        }

        try {
            val uri = Uri.fromParts("tel", contact.phone, null)
            telecomManager.placeCall(uri, extras)
        } catch (_: Throwable) {
            expectingOutboundCall = false
            completeCurrentCall(
                ringDurationMs = 0L,
                talkDurationMs = 0L,
                recordingDurationMs = snap.recordingDurationMs,
                listenPercentage = 0.0,
                outcome = TeleAgentConfig.OUTCOME_FAILED,
            )
            advanceAfterCallLogged()
            return
        }

        // Watchdog if InCallService never receives the call (e.g., not Default Dialer or call blocked immediately)
        val missingWatchdog = Runnable {
            callMissingWatchdogRunnable = null
            if (activeCall == null && !callLoggedForAttempt) {
                expectingOutboundCall = false
                completeCurrentCall(
                    ringDurationMs = 0L,
                    talkDurationMs = 0L,
                    recordingDurationMs = snap.recordingDurationMs,
                    listenPercentage = 0.0,
                    outcome = TeleAgentConfig.OUTCOME_FAILED,
                )
                advanceAfterCallLogged()
            }
        }
        callMissingWatchdogRunnable = missingWatchdog
        mainHandler.postDelayed(missingWatchdog, 12_000L)

        // Ring timeout watchdog (20–45s)
        val ringWatchdog = Runnable {
            ringTimeoutRunnable = null
            if (!callAnswered && !callLoggedForAttempt) {
                ringTimeoutTriggered = true
                val call = activeCall
                if (call != null) {
                    try {
                        call.disconnect()
                    } catch (_: Throwable) {
                    }
                    // Safety fallback if disconnect callback doesn't arrive within 2s
                    mainHandler.postDelayed({
                        if (!callLoggedForAttempt && !callAnswered) {
                            onCallDisconnected(DisconnectCause.MISSED)
                        }
                    }, 2000L)
                } else {
                    onCallDisconnected(DisconnectCause.MISSED)
                }
            }
        }
        ringTimeoutRunnable = ringWatchdog
        mainHandler.postDelayed(ringWatchdog, snap.maxRingTimeoutMs.coerceIn(15_000L, 60_000L))
    }

    private fun handlePauseRequest(reason: String) {
        val snap = snapshot ?: stateStore.loadSnapshot() ?: return
        if (snap.status == TeleAgentConfig.STATUS_PAUSED) return

        if (snap.status == TeleAgentConfig.STATUS_COOLING_DOWN) {
            cancelCooldownTimer()
            pauseCampaignNow(reason)
            return
        }

        if (activeCall != null || expectingOutboundCall) {
            // Manual Pause completes the currently active call cleanly, then pauses before next number
            pauseAfterCurrentCallReason = reason
            val updated = snap.copy(
                pauseReason = "Pausing after current call...",
                updatedAtMs = System.currentTimeMillis(),
            )
            snapshot = updated
            stateStore.saveSnapshot(updated)
            updateNotification(updated)
            emitSnapshot(updated)
        } else {
            pauseCampaignNow(reason)
        }
    }

    private fun pauseCampaignNow(reason: String) {
        cancelAllTimers()
        audioController.restoreCampaignVolumes(TeleAgentInCallService.getInstance())
        releaseWakeLock()
        val snap = snapshot ?: return
        val paused = snap.copy(
            status = TeleAgentConfig.STATUS_PAUSED,
            subStatus = TeleAgentConfig.SUBSTATUS_PAUSED,
            pauseReason = reason,
            cooldownRemainingSeconds = 0,
            playedMs = 0L,
            updatedAtMs = System.currentTimeMillis(),
        )
        snapshot = paused
        stateStore.saveSnapshot(paused)
        updateNotification(paused)
        emitSnapshot(paused)
    }

    private fun handleResumeRequest() {
        val snap = snapshot ?: stateStore.loadSnapshot() ?: return
        pauseAfterCurrentCallReason = null
        stopAfterCurrentCall = false

        if (snap.currentQueueIndex >= snap.contactQueue.size) {
            finalizeCompleted(snap)
            return
        }

        val resumed = snap.copy(
            status = TeleAgentConfig.STATUS_RUNNING,
            subStatus = TeleAgentConfig.SUBSTATUS_DIALING,
            pauseReason = null,
            cooldownRemainingSeconds = 0,
            updatedAtMs = System.currentTimeMillis(),
        )
        snapshot = resumed
        stateStore.saveSnapshot(resumed)
        audioController.snapshotCampaignVolumes()
        startForegroundCompat(buildNotification(resumed))
        startNextCallOrFinish()
    }

    private fun handleStopRequest() {
        val snap = snapshot ?: stateStore.loadSnapshot()
        if (snap == null) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return
        }

        cancelAllTimers()
        if (activeCall != null && callAnswered && !callLoggedForAttempt) {
            stopAfterCurrentCall = true
            try {
                activeCall?.disconnect()
            } catch (_: Throwable) {
                finalizeCancelled(snap)
            }
        } else {
            if (activeCall != null) {
                callLoggedForAttempt = true // don't log aborted pre-answer dial on explicit stop
                try {
                    activeCall?.disconnect()
                } catch (_: Throwable) {
                }
                activeCall = null
            }
            expectingOutboundCall = false
            audioController.restoreAfterCall(TeleAgentInCallService.getInstance())
            finalizeCancelled(snap)
        }
    }

    private fun resumeExecutionFromSnapshot(restored: ActiveCampaignSnapshot) {
        if (restored.currentQueueIndex >= restored.contactQueue.size) {
            finalizeCompleted(restored)
            return
        }
        if (restored.status == TeleAgentConfig.STATUS_COOLING_DOWN &&
            restored.cooldownRemainingSeconds > 0
        ) {
            startCooldown(restored.copy(cooldownSeconds = restored.cooldownRemainingSeconds))
        } else {
            startNextCallOrFinish()
        }
    }

    private fun finalizeCompleted(base: ActiveCampaignSnapshot) {
        cancelAllTimers()
        audioController.restoreCampaignVolumes(TeleAgentInCallService.getInstance())
        releaseWakeLock()
        val done = base.copy(
            status = TeleAgentConfig.STATUS_COMPLETED,
            subStatus = TeleAgentConfig.SUBSTATUS_COMPLETED,
            pauseReason = null,
            cooldownRemainingSeconds = 0,
            playedMs = 0L,
            updatedAtMs = System.currentTimeMillis(),
        )
        snapshot = done
        stateStore.saveSnapshot(done)
        emitSnapshot(done)
        showTerminalNotification(
            title = done.campaignName,
            text = "Completed • ${done.contactQueue.size}/${done.contactQueue.size} contacts processed",
            campaignId = done.campaignId,
        )
        stopForeground(STOP_FOREGROUND_DETACH)
        stopSelf()
    }

    private fun finalizeCancelled(base: ActiveCampaignSnapshot) {
        cancelAllTimers()
        audioController.restoreCampaignVolumes(TeleAgentInCallService.getInstance())
        releaseWakeLock()
        val cancelled = base.copy(
            status = TeleAgentConfig.STATUS_CANCELLED,
            subStatus = TeleAgentConfig.SUBSTATUS_CANCELLED,
            pauseReason = "Stopped by User",
            cooldownRemainingSeconds = 0,
            playedMs = 0L,
            updatedAtMs = System.currentTimeMillis(),
        )
        snapshot = cancelled
        stateStore.saveSnapshot(cancelled)
        emitSnapshot(cancelled)
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun emitSnapshot(snap: ActiveCampaignSnapshot) {
        TeleAgentEventBus.emit("campaign_state", snap.toEventMap())
    }

    private fun acquireWakeLock() {
        if (wakeLock?.isHeld == true) return
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "TeleAgent::CampaignWakeLock").apply {
            setReferenceCounted(false)
            acquire(60 * 60 * 1000L) // up to 1h renewed per call/cooldown cycle
        }
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        } catch (_: Throwable) {
        }
    }

    private fun cancelCallTimers() {
        cancelRingTimeout()
        cancelMissingWatchdog()
        hangupDelayRunnable?.let { mainHandler.removeCallbacks(it) }
        hangupDelayRunnable = null
    }

    private fun cancelRingTimeout() {
        ringTimeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        ringTimeoutRunnable = null
    }

    private fun cancelMissingWatchdog() {
        callMissingWatchdogRunnable?.let { mainHandler.removeCallbacks(it) }
        callMissingWatchdogRunnable = null
    }

    private fun cancelCooldownTimer() {
        cooldownRunnable?.let { mainHandler.removeCallbacks(it) }
        cooldownRunnable = null
    }

    private fun cancelAllTimers() {
        cancelCallTimers()
        cancelCooldownTimer()
    }

    private fun startForegroundCompat(notification: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val fgsType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                ServiceInfo.FOREGROUND_SERVICE_TYPE_PHONE_CALL or
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            } else {
                ServiceInfo.FOREGROUND_SERVICE_TYPE_PHONE_CALL or
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            }
            startForeground(TeleAgentConfig.CAMPAIGN_NOTIFICATION_ID, notification, fgsType)
        } else {
            startForeground(TeleAgentConfig.CAMPAIGN_NOTIFICATION_ID, notification)
        }
    }

    private fun updateNotification(snap: ActiveCampaignSnapshot) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(TeleAgentConfig.CAMPAIGN_NOTIFICATION_ID, buildNotification(snap))
    }

    private fun buildNotification(snap: ActiveCampaignSnapshot): Notification {
        val contact = snap.currentContact()
        val contactLine = if (contact != null) {
            "${contact.name.ifBlank { "Contact" }} • ${contact.phone}"
        } else {
            "Queue finished"
        }

        val statusLabel = when {
            snap.status == TeleAgentConfig.STATUS_PAUSED -> {
                val r = snap.pauseReason ?: "Paused"
                "Paused — $r"
            }
            snap.status == TeleAgentConfig.STATUS_COOLING_DOWN -> {
                val mins = snap.cooldownRemainingSeconds / 60
                val secs = snap.cooldownRemainingSeconds % 60
                String.format("Cooldown %02d:%02d", mins, secs)
            }
            snap.subStatus == TeleAgentConfig.SUBSTATUS_PLAYING -> {
                "Playing Audio ${formatSec(snap.playedMs)}/${formatSec(snap.recordingDurationMs)}"
            }
            snap.subStatus == TeleAgentConfig.SUBSTATUS_FINISHING -> "Disconnecting..."
            snap.subStatus == TeleAgentConfig.SUBSTATUS_RINGING -> "Ringing..."
            else -> "Dialing..."
        }

        val progressText = "${snap.currentQueueIndex} / ${snap.contactQueue.size}"
        val contentIntent = PendingIntent.getActivity(
            this,
            4001,
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra(TeleAgentConfig.EXTRA_OPEN_CAMPAIGN_ID, snap.campaignId)
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val pauseResumeLabel = if (snap.status == TeleAgentConfig.STATUS_PAUSED) "Resume" else "Pause"
        val pauseResumePi = PendingIntent.getService(
            this,
            4002,
            Intent(this, CampaignExecutorService::class.java).apply {
                action = TeleAgentConfig.ACTION_NOTIFICATION_PAUSE_RESUME
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val stopPi = PendingIntent.getService(
            this,
            4003,
            Intent(this, CampaignExecutorService::class.java).apply {
                action = TeleAgentConfig.ACTION_NOTIFICATION_STOP
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = Notification.Builder(this, TeleAgentConfig.CAMPAIGN_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notification_teleagent)
            .setContentTitle("${snap.campaignName} ($progressText)")
            .setContentText("$statusLabel • $contactLine")
            .setStyle(
                Notification.BigTextStyle()
                    .bigText("$statusLabel\n$contactLine\nProgress: $progressText")
            )
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setColor(0xFFFF4A68.toInt())
            .setContentIntent(contentIntent)
            .addAction(Notification.Action.Builder(null, pauseResumeLabel, pauseResumePi).build())
            .addAction(Notification.Action.Builder(null, "Stop", stopPi).build())

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }

        return builder.build()
    }

    private fun showTerminalNotification(title: String, text: String, campaignId: String) {
        val contentIntent = PendingIntent.getActivity(
            this,
            4004,
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra(TeleAgentConfig.EXTRA_OPEN_CAMPAIGN_ID, campaignId)
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notif = Notification.Builder(this, TeleAgentConfig.CAMPAIGN_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notification_teleagent)
            .setContentTitle(title)
            .setContentText(text)
            .setOngoing(false)
            .setAutoCancel(true)
            .setColor(0xFFFF4A68.toInt())
            .setContentIntent(contentIntent)
            .build()
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(TeleAgentConfig.CAMPAIGN_NOTIFICATION_ID, notif)
    }

    private fun ensureNotificationChannel() {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (nm.getNotificationChannel(TeleAgentConfig.CAMPAIGN_CHANNEL_ID) == null) {
            val channel = NotificationChannel(
                TeleAgentConfig.CAMPAIGN_CHANNEL_ID,
                "Campaign Dialer Execution",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Live status and controls for automated TeleAgent campaigns"
                setShowBadge(false)
            }
            nm.createNotificationChannel(channel)
        }
    }

    private fun formatSec(ms: Long): String {
        val total = (ms / 1000L).coerceAtLeast(0L)
        val m = total / 60L
        val s = total % 60L
        return String.format("%d:%02d", m, s)
    }
}
