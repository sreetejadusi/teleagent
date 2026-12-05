package sreeteja.dev.teleagent

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.telecom.Call
import android.telecom.CallAudioState
import android.telecom.DisconnectCause
import android.telecom.InCallService
import java.lang.ref.WeakReference

class TeleAgentInCallService : InCallService() {

    companion object {
        @Volatile
        private var instanceRef: WeakReference<TeleAgentInCallService>? = null

        @Volatile
        var activeCampaignCall: Call? = null
            private set

        @Volatile
        var activePersonalCall: Call? = null
            private set

        @Volatile
        private var personalCallListener: ((Int, String, Boolean) -> Unit)? = null

        fun getInstance(): TeleAgentInCallService? = instanceRef?.get()

        fun registerPersonalCallListener(listener: ((state: Int, number: String, isIncoming: Boolean) -> Unit)?) {
            personalCallListener = listener
        }

        fun disconnectCampaignCall() {
            try {
                activeCampaignCall?.disconnect()
            } catch (_: Throwable) {
            }
        }

        fun answerPersonalCall() {
            try {
                activePersonalCall?.answer(0)
            } catch (_: Throwable) {
            }
        }

        fun rejectOrDisconnectPersonalCall() {
            val call = activePersonalCall ?: return
            try {
                if (getCallState(call) == Call.STATE_RINGING) {
                    call.reject(false, null)
                } else {
                    call.disconnect()
                }
            } catch (_: Throwable) {
            }
        }

        fun setPersonalCallMuted(muted: Boolean) {
            try {
                getInstance()?.setMuted(muted)
            } catch (_: Throwable) {
            }
        }

        fun setPersonalCallSpeaker(speakerOn: Boolean) {
            try {
                getInstance()?.setAudioRoute(
                    if (speakerOn) CallAudioState.ROUTE_SPEAKER else CallAudioState.ROUTE_EARPIECE
                )
            } catch (_: Throwable) {
            }
        }

        @Suppress("DEPRECATION")
        fun getCallState(call: Call): Int {
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                call.details.state
            } else {
                call.state
            }
        }

        fun getCallNumber(call: Call): String {
            return call.details?.handle?.schemeSpecificPart ?: "Unknown"
        }
    }

    private val trackedCallbacks = HashMap<Call, Call.Callback>()

    override fun onCreate() {
        super.onCreate()
        instanceRef = WeakReference(this)
        ensureIncomingNotificationChannel()
    }

    override fun onDestroy() {
        trackedCallbacks.forEach { (call, cb) ->
            try {
                call.unregisterCallback(cb)
            } catch (_: Throwable) {
            }
        }
        trackedCallbacks.clear()
        if (instanceRef?.get() === this) {
            instanceRef = null
        }
        super.onDestroy()
    }

    override fun onCallAdded(call: Call) {
        super.onCallAdded(call)
        val state = getCallState(call)
        val number = getCallNumber(call)
        val isIncoming = isIncomingCall(call, state)

        if (isIncoming) {
            handleIncomingPersonalCallAdded(call, state, number)
            return
        }

        // Outgoing call: check whether CampaignExecutorService expects this outbound campaign call
        val service = CampaignExecutorService.getInstance()
        if (service != null && service.shouldClaimOutgoingCall(number)) {
            attachCampaignCall(call, service)
        } else {
            attachPersonalCall(call, isIncoming = false, initialState = state, number = number)
        }
    }

    override fun onCallRemoved(call: Call) {
        super.onCallRemoved(call)
        trackedCallbacks.remove(call)?.let { cb ->
            try {
                call.unregisterCallback(cb)
            } catch (_: Throwable) {
            }
        }
        if (activeCampaignCall === call) {
            activeCampaignCall = null
        }
        if (activePersonalCall === call) {
            activePersonalCall = null
            cancelIncomingNotification()
            personalCallListener?.invoke(Call.STATE_DISCONNECTED, getCallNumber(call), false)
        }
    }

    private fun isIncomingCall(call: Call, state: Int): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val dir = call.details?.callDirection
            if (dir == Call.Details.DIRECTION_INCOMING) return true
            if (dir == Call.Details.DIRECTION_OUTGOING) return false
        }
        return state == Call.STATE_RINGING
    }

    private fun handleIncomingPersonalCallAdded(call: Call, state: Int, number: String) {
        // Immediately auto-pause active campaign without answering incoming call!
        CampaignExecutorService.onIncomingCallReceived(this)
        attachPersonalCall(call, isIncoming = true, initialState = state, number = number)
    }

    private fun attachCampaignCall(call: Call, service: CampaignExecutorService) {
        activeCampaignCall = call
        val callback = object : Call.Callback() {
            override fun onStateChanged(call: Call, state: Int) {
                if (state == Call.STATE_SELECT_PHONE_ACCOUNT) {
                    service.getPreferredPhoneAccountHandle()?.let { handle ->
                        try {
                            call.phoneAccountSelected(handle, false)
                        } catch (_: Throwable) {
                        }
                    }
                }
                val causeCode = call.details?.disconnectCause?.code ?: DisconnectCause.UNKNOWN
                service.onCampaignCallStateChanged(call, state, causeCode)
            }
        }
        trackedCallbacks[call] = callback
        call.registerCallback(callback)

        val initialState = getCallState(call)
        if (initialState == Call.STATE_SELECT_PHONE_ACCOUNT) {
            service.getPreferredPhoneAccountHandle()?.let { handle ->
                try {
                    call.phoneAccountSelected(handle, false)
                } catch (_: Throwable) {
                }
            }
        }
        val causeCode = call.details?.disconnectCause?.code ?: DisconnectCause.UNKNOWN
        service.onCampaignCallStateChanged(call, initialState, causeCode)
    }

    private fun attachPersonalCall(
        call: Call,
        isIncoming: Boolean,
        initialState: Int,
        number: String,
    ) {
        activePersonalCall = call
        val callback = object : Call.Callback() {
            override fun onStateChanged(call: Call, state: Int) {
                val num = getCallNumber(call)
                if (state != Call.STATE_RINGING) {
                    cancelIncomingNotification()
                }
                personalCallListener?.invoke(state, num, isIncoming)
                if (state == Call.STATE_DISCONNECTED) {
                    if (activePersonalCall === call) {
                        activePersonalCall = null
                    }
                    cancelIncomingNotification()
                }
            }
        }
        trackedCallbacks[call] = callback
        call.registerCallback(callback)

        if (isIncoming && initialState == Call.STATE_RINGING) {
            showIncomingCallNotificationAndScreen(number)
        } else {
            launchPersonalCallScreen(number, isIncoming = false, initialState = initialState)
        }
    }

    private fun showIncomingCallNotificationAndScreen(number: String) {
        ensureIncomingNotificationChannel()

        val fullScreenIntent = Intent(this, IncomingCallActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(IncomingCallActivity.EXTRA_NUMBER, number)
            putExtra(IncomingCallActivity.EXTRA_IS_INCOMING, true)
            putExtra(IncomingCallActivity.EXTRA_INITIAL_STATE, Call.STATE_RINGING)
        }
        val fullScreenPi = PendingIntent.getActivity(
            this,
            5100,
            fullScreenIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val answerIntent = Intent(this, IncomingCallActivity::class.java).apply {
            action = IncomingCallActivity.ACTION_ANSWER_FROM_NOTIF
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(IncomingCallActivity.EXTRA_NUMBER, number)
            putExtra(IncomingCallActivity.EXTRA_IS_INCOMING, true)
        }
        val answerPi = PendingIntent.getActivity(
            this,
            5101,
            answerIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val declineIntent = Intent(this, IncomingCallActivity::class.java).apply {
            action = IncomingCallActivity.ACTION_DECLINE_FROM_NOTIF
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val declinePi = PendingIntent.getActivity(
            this,
            5102,
            declineIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notif = Notification.Builder(this, TeleAgentConfig.INCOMING_CALL_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notification_teleagent)
            .setContentTitle("Incoming Call")
            .setContentText(number)
            .setCategory(Notification.CATEGORY_CALL)
            .setOngoing(true)
            .setColor(0xFFFF4A68.toInt())
            .setFullScreenIntent(fullScreenPi, true)
            .setContentIntent(fullScreenPi)
            .addAction(
                Notification.Action.Builder(
                    null,
                    "Decline",
                    declinePi,
                ).build()
            )
            .addAction(
                Notification.Action.Builder(
                    null,
                    "Answer",
                    answerPi,
                ).build()
            )
            .build()

        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(TeleAgentConfig.INCOMING_CALL_NOTIFICATION_ID, notif)

        try {
            startActivity(fullScreenIntent)
        } catch (_: Throwable) {
        }
    }

    private fun launchPersonalCallScreen(number: String, isIncoming: Boolean, initialState: Int) {
        val intent = Intent(this, IncomingCallActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(IncomingCallActivity.EXTRA_NUMBER, number)
            putExtra(IncomingCallActivity.EXTRA_IS_INCOMING, isIncoming)
            putExtra(IncomingCallActivity.EXTRA_INITIAL_STATE, initialState)
        }
        try {
            startActivity(intent)
        } catch (_: Throwable) {
        }
    }

    private fun cancelIncomingNotification() {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(TeleAgentConfig.INCOMING_CALL_NOTIFICATION_ID)
    }

    private fun ensureIncomingNotificationChannel() {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (nm.getNotificationChannel(TeleAgentConfig.INCOMING_CALL_CHANNEL_ID) == null) {
            val channel = NotificationChannel(
                TeleAgentConfig.INCOMING_CALL_CHANNEL_ID,
                "Incoming Personal Calls",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "Incoming call alerts when TeleAgent is your default phone app"
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            nm.createNotificationChannel(channel)
        }
    }
}
