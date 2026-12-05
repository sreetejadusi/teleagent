package sreeteja.dev.teleagent

object TeleAgentConfig {
    const val METHOD_CHANNEL = "sreeteja.dev.teleagent/telephony"
    const val EVENT_CHANNEL = "sreeteja.dev.teleagent/events"

    const val CAMPAIGN_CHANNEL_ID = "teleagent_campaign_channel"
    const val INCOMING_CALL_CHANNEL_ID = "teleagent_incoming_call_channel"
    const val CAMPAIGN_NOTIFICATION_ID = 4101
    const val INCOMING_CALL_NOTIFICATION_ID = 4102

    const val ACTION_START_CAMPAIGN = "sreeteja.dev.teleagent.ACTION_START_CAMPAIGN"
    const val ACTION_PAUSE_CAMPAIGN = "sreeteja.dev.teleagent.ACTION_PAUSE_CAMPAIGN"
    const val ACTION_RESUME_CAMPAIGN = "sreeteja.dev.teleagent.ACTION_RESUME_CAMPAIGN"
    const val ACTION_STOP_CAMPAIGN = "sreeteja.dev.teleagent.ACTION_STOP_CAMPAIGN"
    const val ACTION_UPDATE_SETTINGS = "sreeteja.dev.teleagent.ACTION_UPDATE_SETTINGS"
    const val ACTION_NOTIFICATION_PAUSE_RESUME = "sreeteja.dev.teleagent.ACTION_NOTIF_PAUSE_RESUME"
    const val ACTION_NOTIFICATION_STOP = "sreeteja.dev.teleagent.ACTION_NOTIF_STOP"

    const val EXTRA_CAMPAIGN_JSON = "extra_campaign_json"
    const val EXTRA_AUDIO_MODE = "extra_audio_mode"
    const val EXTRA_PLAYBACK_GAIN = "extra_playback_gain"
    const val EXTRA_HANGUP_DELAY_MS = "extra_hangup_delay_ms"
    const val EXTRA_MAX_RING_TIMEOUT_MS = "extra_max_ring_timeout_ms"
    const val EXTRA_MUTED = "extra_muted"
    const val EXTRA_OPEN_CAMPAIGN_ID = "extra_open_campaign_id"

    const val AUDIO_MODE_WIRED_LOOPBACK = "WIRED_LOOPBACK"
    const val AUDIO_MODE_SPEAKERPHONE = "SPEAKERPHONE"

    const val STATUS_DRAFT = "DRAFT"
    const val STATUS_RUNNING = "RUNNING"
    const val STATUS_COOLING_DOWN = "COOLING_DOWN"
    const val STATUS_PAUSED = "PAUSED"
    const val STATUS_COMPLETED = "COMPLETED"
    const val STATUS_CANCELLED = "CANCELLED"

    const val SUBSTATUS_DIALING = "DIALING"
    const val SUBSTATUS_RINGING = "RINGING"
    const val SUBSTATUS_PLAYING = "PLAYING"
    const val SUBSTATUS_FINISHING = "FINISHING"
    const val SUBSTATUS_COOLDOWN = "COOLDOWN"
    const val SUBSTATUS_PAUSED = "PAUSED"
    const val SUBSTATUS_COMPLETED = "COMPLETED"
    const val SUBSTATUS_CANCELLED = "CANCELLED"

    const val OUTCOME_FULL_LISTEN = "FULL_LISTEN"
    const val OUTCOME_EARLY_HANGUP = "EARLY_HANGUP"
    const val OUTCOME_UNANSWERED = "UNANSWERED"
    const val OUTCOME_BUSY_REJECTED = "BUSY_REJECTED"
    const val OUTCOME_FAILED = "FAILED"
}
