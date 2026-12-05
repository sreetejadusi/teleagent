package sreeteja.dev.teleagent

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.telecom.Call
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

class IncomingCallActivity : Activity() {

    companion object {
        const val EXTRA_NUMBER = "extra_number"
        const val EXTRA_IS_INCOMING = "extra_is_incoming"
        const val EXTRA_INITIAL_STATE = "extra_initial_state"
        const val ACTION_ANSWER_FROM_NOTIF = "sreeteja.dev.teleagent.ACTION_ANSWER_FROM_NOTIF"
        const val ACTION_DECLINE_FROM_NOTIF = "sreeteja.dev.teleagent.ACTION_DECLINE_FROM_NOTIF"
    }

    private lateinit var statusView: TextView
    private lateinit var numberView: TextView
    private lateinit var noticeView: TextView
    private lateinit var incomingControls: LinearLayout
    private lateinit var activeControls: LinearLayout
    private lateinit var muteBtn: Button
    private lateinit var speakerBtn: Button

    private val handler = Handler(Looper.getMainLooper())
    private var isMuted = false
    private var isSpeaker = false
    private var activeStartMs = 0L
    private var currentState = Call.STATE_RINGING

    private val durationTick = object : Runnable {
        override fun run() {
            if (currentState == Call.STATE_ACTIVE && activeStartMs > 0L) {
                val sec = ((System.currentTimeMillis() - activeStartMs) / 1000L).coerceAtLeast(0L)
                val m = sec / 60
                val s = sec % 60
                statusView.text = String.format("On Call • %02d:%02d", m, s)
                handler.postDelayed(this, 1000L)
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        configureLockScreenFlags()
        buildUi()
        handleIntentAction(intent)
        bindToPersonalCall()
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        if (intent != null) {
            setIntent(intent)
            handleIntentAction(intent)
        }
    }

    override fun onDestroy() {
        handler.removeCallbacks(durationTick)
        TeleAgentInCallService.registerPersonalCallListener(null)
        super.onDestroy()
    }

    private fun configureLockScreenFlags() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
            val km = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
            km?.requestDismissKeyguard(this, null)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
            )
        }
    }

    private fun buildUi() {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setBackgroundColor(Color.parseColor("#141218"))
            setPadding(64, 140, 64, 100)
        }

        val badge = TextView(this).apply {
            text = "TELEAGENT PHONE"
            textSize = 12f
            setTextColor(Color.parseColor("#FF4A68"))
            gravity = Gravity.CENTER
            setPadding(28, 12, 28, 12)
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#2BFF4A68"))
                cornerRadius = 40f
            }
        }

        statusView = TextView(this).apply {
            text = "Incoming Call"
            textSize = 17f
            setTextColor(Color.parseColor("#D0C9D6"))
            gravity = Gravity.CENTER
            setPadding(0, 48, 0, 12)
        }

        numberView = TextView(this).apply {
            text = intent.getStringExtra(EXTRA_NUMBER) ?: "Unknown"
            textSize = 30f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            setPadding(0, 8, 0, 24)
        }

        noticeView = TextView(this).apply {
            text = "Active TeleAgent campaign auto-paused safely."
            textSize = 13f
            setTextColor(Color.parseColor("#FFB4C0"))
            gravity = Gravity.CENTER
            visibility = View.GONE
            setPadding(24, 12, 24, 12)
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#24FF4A68"))
                cornerRadius = 20f
            }
        }

        val spacer = View(this).apply {
            layoutParams = LinearLayout.LayoutParams(1, 0, 1f)
        }

        incomingControls = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            val declineBtn = makePillButton("Decline", Color.parseColor("#E53935")) {
                TeleAgentInCallService.rejectOrDisconnectPersonalCall()
                finish()
            }
            val gap = View(this@IncomingCallActivity).apply {
                layoutParams = LinearLayout.LayoutParams(40, 1)
            }
            val answerBtn = makePillButton("Answer", Color.parseColor("#2E7D32")) {
                TeleAgentInCallService.answerPersonalCall()
            }
            addView(declineBtn)
            addView(gap)
            addView(answerBtn)
        }

        activeControls = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            visibility = View.GONE

            val row = LinearLayout(this@IncomingCallActivity).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER
            }
            muteBtn = makePillButton("Mute", Color.parseColor("#2E2936")) {
                isMuted = !isMuted
                TeleAgentInCallService.setPersonalCallMuted(isMuted)
                muteBtn.text = if (isMuted) "Unmute" else "Mute"
            }
            val gap = View(this@IncomingCallActivity).apply {
                layoutParams = LinearLayout.LayoutParams(32, 1)
            }
            speakerBtn = makePillButton("Speaker", Color.parseColor("#2E2936")) {
                isSpeaker = !isSpeaker
                TeleAgentInCallService.setPersonalCallSpeaker(isSpeaker)
                speakerBtn.text = if (isSpeaker) "Earpiece" else "Speaker"
            }
            row.addView(muteBtn)
            row.addView(gap)
            row.addView(speakerBtn)

            val verticalGap = View(this@IncomingCallActivity).apply {
                layoutParams = LinearLayout.LayoutParams(1, 36)
            }
            val endBtn = makePillButton("End Call", Color.parseColor("#E53935")) {
                TeleAgentInCallService.rejectOrDisconnectPersonalCall()
                finish()
            }

            addView(row)
            addView(verticalGap)
            addView(endBtn)
        }

        root.addView(badge)
        root.addView(statusView)
        root.addView(numberView)
        root.addView(noticeView)
        root.addView(spacer)
        root.addView(incomingControls)
        root.addView(activeControls)
        setContentView(root)
    }

    private fun makePillButton(label: String, bgColor: Int, onClick: () -> Unit): Button {
        return Button(this).apply {
            text = label
            setTextColor(Color.WHITE)
            textSize = 15f
            isAllCaps = false
            setPadding(56, 32, 56, 32)
            background = GradientDrawable().apply {
                setColor(bgColor)
                cornerRadius = 100f
            }
            setOnClickListener { onClick() }
        }
    }

    private fun handleIntentAction(intent: Intent) {
        when (intent.action) {
            ACTION_ANSWER_FROM_NOTIF -> TeleAgentInCallService.answerPersonalCall()
            ACTION_DECLINE_FROM_NOTIF -> {
                TeleAgentInCallService.rejectOrDisconnectPersonalCall()
                finish()
            }
        }
    }

    private fun bindToPersonalCall() {
        val activeSnap = CampaignStateStore(this).loadSnapshot()
        if (activeSnap?.pauseReason == "Incoming Call Received") {
            noticeView.visibility = View.VISIBLE
        }

        val call = TeleAgentInCallService.activePersonalCall
        if (call != null) {
            val state = TeleAgentInCallService.getCallState(call)
            val num = TeleAgentInCallService.getCallNumber(call)
            updateForState(state, num, intent.getBooleanExtra(EXTRA_IS_INCOMING, true))
        } else {
            val initState = intent.getIntExtra(EXTRA_INITIAL_STATE, Call.STATE_RINGING)
            updateForState(
                initState,
                intent.getStringExtra(EXTRA_NUMBER) ?: "Unknown",
                intent.getBooleanExtra(EXTRA_IS_INCOMING, true),
            )
        }

        TeleAgentInCallService.registerPersonalCallListener { state, number, isIncoming ->
            runOnUiThread {
                updateForState(state, number, isIncoming)
            }
        }
    }

    private fun updateForState(state: Int, number: String, isIncoming: Boolean) {
        currentState = state
        numberView.text = number
        when (state) {
            Call.STATE_RINGING -> {
                statusView.text = if (isIncoming) "Incoming Call" else "Ringing..."
                incomingControls.visibility = if (isIncoming) View.VISIBLE else View.GONE
                activeControls.visibility = if (isIncoming) View.GONE else View.VISIBLE
            }
            Call.STATE_DIALING, Call.STATE_CONNECTING -> {
                statusView.text = "Dialing..."
                incomingControls.visibility = View.GONE
                activeControls.visibility = View.VISIBLE
            }
            Call.STATE_ACTIVE -> {
                if (activeStartMs == 0L) activeStartMs = System.currentTimeMillis()
                incomingControls.visibility = View.GONE
                activeControls.visibility = View.VISIBLE
                handler.removeCallbacks(durationTick)
                handler.post(durationTick)
            }
            Call.STATE_DISCONNECTED -> {
                handler.removeCallbacks(durationTick)
                statusView.text = "Call Ended"
                finish()
            }
        }
    }
}
