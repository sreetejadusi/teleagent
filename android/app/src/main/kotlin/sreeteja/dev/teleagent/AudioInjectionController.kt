package sreeteja.dev.teleagent

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.MediaPlayer
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.telecom.CallAudioState
import android.telecom.InCallService
import java.io.File
import kotlin.math.PI
import kotlin.math.roundToInt
import kotlin.math.sin

class AudioInjectionController(private val context: Context) {

    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val mainHandler = Handler(Looper.getMainLooper())

    private var mediaPlayer: MediaPlayer? = null
    private var testAudioTrack: AudioTrack? = null
    private var tickRunnable: Runnable? = null

    private var savedVoiceVolume: Int? = null
    private var savedMusicVolume: Int? = null
    private var savedSpeakerphone: Boolean? = null
    private var savedAudioMode: Int? = null

    private var activePlayingMs: Long = 0L
    private var activeTotalMs: Long = 0L

    fun isWiredLoopbackConnected(): Boolean {
        val inputs = audioManager.getDevices(AudioManager.GET_DEVICES_INPUTS)
        return inputs.any {
            it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                it.type == AudioDeviceInfo.TYPE_USB_HEADSET
        }
    }

    fun getAudioDeviceSummary(): Map<String, Any?> {
        val inputs = audioManager.getDevices(AudioManager.GET_DEVICES_INPUTS)
        val wiredDevice = inputs.firstOrNull {
            it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                it.type == AudioDeviceInfo.TYPE_USB_HEADSET
        }
        val outputs = audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        val bluetoothConnected = outputs.any {
            it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
                it.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP ||
                (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && it.type == AudioDeviceInfo.TYPE_BLE_HEADSET)
        }
        return mapOf(
            "wiredLoopbackConnected" to (wiredDevice != null),
            "deviceName" to wiredDevice?.productName?.toString(),
            "deviceType" to wiredDevice?.type,
            "bluetoothConnected" to bluetoothConnected,
        )
    }

    @Suppress("DEPRECATION")
    fun configureForActiveCall(
        mode: String,
        gainPercent: Int,
        muted: Boolean,
        inCallService: InCallService?,
    ) {
        if (savedVoiceVolume == null) {
            savedVoiceVolume = safeGetStreamVolume(AudioManager.STREAM_VOICE_CALL)
        }
        if (savedMusicVolume == null) {
            savedMusicVolume = safeGetStreamVolume(AudioManager.STREAM_MUSIC)
        }
        if (savedSpeakerphone == null) {
            savedSpeakerphone = audioManager.isSpeakerphoneOn
        }
        if (savedAudioMode == null) {
            savedAudioMode = audioManager.mode
        }

        if (mode == TeleAgentConfig.AUDIO_MODE_SPEAKERPHONE) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val speaker = audioManager.availableCommunicationDevices.firstOrNull {
                    it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
                }
                if (speaker != null) {
                    try {
                        audioManager.setCommunicationDevice(speaker)
                    } catch (_: Throwable) {
                    }
                } else {
                    audioManager.clearCommunicationDevice()
                }
            }
            audioManager.mode = AudioManager.MODE_IN_CALL
            audioManager.isSpeakerphoneOn = true
            inCallService?.setAudioRoute(CallAudioState.ROUTE_SPEAKER)

            val maxMusic = audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
            val targetMusic = (maxMusic * 0.85f).roundToInt().coerceAtLeast(1)
            safeSetStreamVolume(AudioManager.STREAM_MUSIC, targetMusic)
        } else {
            // WIRED_LOOPBACK mode: bind communication device to wired/USB headset so internal mic is locked out
            audioManager.isSpeakerphoneOn = false
            inCallService?.setAudioRoute(CallAudioState.ROUTE_WIRED_HEADSET)

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val wired = audioManager.availableCommunicationDevices.firstOrNull {
                    it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                        it.type == AudioDeviceInfo.TYPE_USB_HEADSET
                }
                if (wired != null) {
                    try {
                        audioManager.setCommunicationDevice(wired)
                    } catch (_: Throwable) {
                    }
                }
            }

            // Keep STREAM_MUSIC at calibrated headroom while MediaPlayer.setVolume applies exact gainPercent (default 25%)
            val maxMusic = audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
            val targetMusic = (maxMusic * 0.75f).roundToInt().coerceAtLeast(1)
            safeSetStreamVolume(AudioManager.STREAM_MUSIC, targetMusic)
        }

        // Ensure outgoing mic is NEVER muted (only downlink voice call stream is muted during quiet background run)
        try {
            inCallService?.setMuted(false)
        } catch (_: Throwable) {
        }

        setMonitorMuted(muted, mode, inCallService)
        updatePlaybackGain(gainPercent)
    }

    @Suppress("DEPRECATION")
    fun setMonitorMuted(
        muted: Boolean,
        mode: String,
        inCallService: InCallService?,
    ) {
        if (muted) {
            val minVoice = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                audioManager.getStreamMinVolume(AudioManager.STREAM_VOICE_CALL)
            } else {
                0
            }
            safeSetStreamVolume(AudioManager.STREAM_VOICE_CALL, minVoice)
            if (mode == TeleAgentConfig.AUDIO_MODE_WIRED_LOOPBACK) {
                audioManager.isSpeakerphoneOn = false
            }
        } else {
            val maxVoice = audioManager.getStreamMaxVolume(AudioManager.STREAM_VOICE_CALL)
            val audible = (savedVoiceVolume ?: 0).coerceAtLeast((maxVoice * 0.70f).roundToInt().coerceAtLeast(1))
            safeSetStreamVolume(AudioManager.STREAM_VOICE_CALL, audible.coerceAtMost(maxVoice))

            // In wired loopback mode, if a Bluetooth headset is available while live-monitoring, route monitor cleanly
            if (mode == TeleAgentConfig.AUDIO_MODE_WIRED_LOOPBACK && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val bt = audioManager.availableCommunicationDevices.firstOrNull {
                    it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
                        it.type == AudioDeviceInfo.TYPE_BLE_HEADSET
                }
                if (bt != null && isWiredLoopbackConnected()) {
                    // Keep wired headset for mic injection unless user deliberately listens via speaker/BT
                    // Restoring STREAM_VOICE_CALL makes downlink audible on connected headset/monitor
                }
            }
            if (mode == TeleAgentConfig.AUDIO_MODE_SPEAKERPHONE) {
                audioManager.isSpeakerphoneOn = true
                inCallService?.setAudioRoute(CallAudioState.ROUTE_SPEAKER)
            }
        }
    }

    fun updatePlaybackGain(gainPercent: Int) {
        val g = (gainPercent.coerceIn(0, 100) / 100f)
        try {
            mediaPlayer?.setVolume(g, g)
        } catch (_: Throwable) {
        }
    }

    fun startAudioPlayback(
        filePath: String,
        gainPercent: Int,
        onTick: (playedMs: Long, totalMs: Long) -> Unit,
        onComplete: (totalMs: Long) -> Unit,
        onError: (String) -> Unit,
    ) {
        stopAudioPlayback()

        val file = File(filePath)
        if (!file.exists()) {
            onError("Recording file not found: $filePath")
            return
        }

        val gainFloat = (gainPercent.coerceIn(0, 100) / 100f)
        activePlayingMs = 0L
        activeTotalMs = 0L

        try {
            val player = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build()
                )
                setDataSource(filePath)
                setOnPreparedListener { mp ->
                    activeTotalMs = mp.duration.toLong().coerceAtLeast(1L)
                    mp.setVolume(gainFloat, gainFloat)
                    mp.start()
                    onTick(0L, activeTotalMs)
                    startTickLoop(mp, onTick)
                }
                setOnCompletionListener { mp ->
                    stopTickLoop()
                    val finalDuration = activeTotalMs.coerceAtLeast(mp.duration.toLong())
                    activePlayingMs = finalDuration
                    releasePlayerSafely()
                    onComplete(finalDuration)
                }
                setOnErrorListener { _, what, extra ->
                    stopTickLoop()
                    releasePlayerSafely()
                    onError("Playback error ($what/$extra)")
                    true
                }
                prepareAsync()
            }
            mediaPlayer = player
        } catch (t: Throwable) {
            stopTickLoop()
            releasePlayerSafely()
            onError(t.message ?: "Failed to start audio playback")
        }
    }

    fun stopAudioPlayback(): Long {
        stopTickLoop()
        val captured = try {
            val pos = mediaPlayer?.currentPosition?.toLong() ?: activePlayingMs
            pos.coerceAtLeast(activePlayingMs)
        } catch (_: Throwable) {
            activePlayingMs
        }
        releasePlayerSafely()
        stopTestTone()
        return captured
    }

    @Suppress("DEPRECATION")
    fun restoreAfterCall(inCallService: InCallService?) {
        stopAudioPlayback()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            try {
                audioManager.clearCommunicationDevice()
            } catch (_: Throwable) {
            }
        }

        savedSpeakerphone?.let {
            try {
                audioManager.isSpeakerphoneOn = it
            } catch (_: Throwable) {
            }
        }
        savedAudioMode?.let {
            try {
                audioManager.mode = it
            } catch (_: Throwable) {
            }
        }
        savedVoiceVolume?.let { safeSetStreamVolume(AudioManager.STREAM_VOICE_CALL, it) }
        savedMusicVolume?.let { safeSetStreamVolume(AudioManager.STREAM_MUSIC, it) }

        try {
            inCallService?.setAudioRoute(CallAudioState.ROUTE_EARPIECE)
        } catch (_: Throwable) {
        }

        savedVoiceVolume = null
        savedMusicVolume = null
        savedSpeakerphone = null
        savedAudioMode = null
    }

    fun playPreviewOrTestAudio(
        filePath: String?,
        mode: String?,
        gainPercent: Int,
        useCommunicationRouting: Boolean,
        onTick: ((Long, Long) -> Unit)? = null,
        onDone: () -> Unit,
        onError: (String) -> Unit,
    ) {
        stopAudioPlayback()

        if (useCommunicationRouting) {
            val maxMusic = audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
            val targetMusic = if (mode == TeleAgentConfig.AUDIO_MODE_SPEAKERPHONE) {
                (maxMusic * 0.85f).roundToInt().coerceAtLeast(1)
            } else {
                (maxMusic * 0.75f).roundToInt().coerceAtLeast(1)
            }
            if (savedMusicVolume == null) {
                savedMusicVolume = safeGetStreamVolume(AudioManager.STREAM_MUSIC)
            }
            safeSetStreamVolume(AudioManager.STREAM_MUSIC, targetMusic)
        }

        if (!filePath.isNullOrBlank() && File(filePath).exists()) {
            startAudioPlayback(
                filePath = filePath,
                gainPercent = gainPercent,
                onTick = { played, total -> onTick?.invoke(played, total) },
                onComplete = {
                    if (useCommunicationRouting) {
                        savedMusicVolume?.let { safeSetStreamVolume(AudioManager.STREAM_MUSIC, it) }
                        savedMusicVolume = null
                    }
                    onDone()
                },
                onError = { msg ->
                    if (useCommunicationRouting) {
                        savedMusicVolume?.let { safeSetStreamVolume(AudioManager.STREAM_MUSIC, it) }
                        savedMusicVolume = null
                    }
                    onError(msg)
                },
            )
            return
        }

        // Play synthesized voice-band test tone (440/554/659 Hz chime) so Test Loopback works without needing a clip first
        playSynthesizedTestTone(gainPercent) {
            if (useCommunicationRouting) {
                savedMusicVolume?.let { safeSetStreamVolume(AudioManager.STREAM_MUSIC, it) }
                savedMusicVolume = null
            }
            onDone()
        }
    }

    private fun playSynthesizedTestTone(gainPercent: Int, onDone: () -> Unit) {
        Thread {
            try {
                val sampleRate = 44100
                val durationSec = 1.8
                val totalSamples = (sampleRate * durationSec).toInt()
                val pcm = ShortArray(totalSamples)
                val freqs = doubleArrayOf(523.25, 659.25, 783.99)
                val segLen = totalSamples / freqs.size
                val gain = (gainPercent.coerceIn(0, 100) / 100.0) * 0.65

                for (i in 0 until totalSamples) {
                    val segIdx = (i / segLen).coerceAtMost(freqs.size - 1)
                    val localIdx = i % segLen
                    val fadeSamples = 600
                    val env = when {
                        localIdx < fadeSamples -> localIdx.toDouble() / fadeSamples
                        localIdx > segLen - fadeSamples -> (segLen - localIdx).toDouble() / fadeSamples
                        else -> 1.0
                    }.coerceIn(0.0, 1.0)
                    val sample = sin(2.0 * PI * freqs[segIdx] * i / sampleRate) * env * gain
                    pcm[i] = (sample * Short.MAX_VALUE).toInt().coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
                }

                val bufferBytes = pcm.size * 2
                val track = AudioTrack.Builder()
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_MEDIA)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                            .build()
                    )
                    .setAudioFormat(
                        AudioFormat.Builder()
                            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                            .setSampleRate(sampleRate)
                            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                            .build()
                    )
                    .setBufferSizeInBytes(bufferBytes)
                    .setTransferMode(AudioTrack.MODE_STATIC)
                    .build()

                testAudioTrack = track
                track.write(pcm, 0, pcm.size)
                track.play()
                Thread.sleep((durationSec * 1000).toLong() + 80L)
                stopTestTone()
                mainHandler.post { onDone() }
            } catch (_: Throwable) {
                stopTestTone()
                mainHandler.post { onDone() }
            }
        }.start()
    }

    private fun stopTestTone() {
        try {
            testAudioTrack?.stop()
        } catch (_: Throwable) {
        }
        try {
            testAudioTrack?.release()
        } catch (_: Throwable) {
        }
        testAudioTrack = null
    }

    private fun startTickLoop(
        player: MediaPlayer,
        onTick: (playedMs: Long, totalMs: Long) -> Unit,
    ) {
        stopTickLoop()
        val runnable = object : Runnable {
            override fun run() {
                val mp = mediaPlayer ?: return
                try {
                    if (mp === player && mp.isPlaying) {
                        val pos = mp.currentPosition.toLong().coerceAtLeast(0L)
                        activePlayingMs = pos
                        onTick(pos, activeTotalMs)
                        mainHandler.postDelayed(this, 250L)
                    }
                } catch (_: Throwable) {
                }
            }
        }
        tickRunnable = runnable
        mainHandler.postDelayed(runnable, 250L)
    }

    private fun stopTickLoop() {
        tickRunnable?.let { mainHandler.removeCallbacks(it) }
        tickRunnable = null
    }

    private fun releasePlayerSafely() {
        try {
            mediaPlayer?.stop()
        } catch (_: Throwable) {
        }
        try {
            mediaPlayer?.release()
        } catch (_: Throwable) {
        }
        mediaPlayer = null
    }

    private fun safeGetStreamVolume(stream: Int): Int {
        return try {
            audioManager.getStreamVolume(stream)
        } catch (_: Throwable) {
            0
        }
    }

    private fun safeSetStreamVolume(stream: Int, index: Int) {
        try {
            audioManager.setStreamVolume(stream, index, 0)
        } catch (_: Throwable) {
        }
    }
}
