package sreeteja.dev.teleagent

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaPlayer
import android.media.audiofx.DynamicsProcessing
import android.media.audiofx.Equalizer
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.telecom.CallAudioState
import android.telecom.InCallService
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Locale
import java.util.UUID
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin

class AudioInjectionController(private val context: Context) {

    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val mainHandler = Handler(Looper.getMainLooper())

    // Playback resources
    private var mediaPlayer: MediaPlayer? = null
    private var activeAudioTrack: AudioTrack? = null
    private var activeEqualizer: Equalizer? = null
    private var activeDynamics: DynamicsProcessing? = null
    private var playbackThread: Thread? = null
    private val playbackCancelled = AtomicBoolean(false)
    private var tickRunnable: Runnable? = null

    // Campaign-level volume snapshot (captured on campaign start, restored on pause/stop/finish)
    private var campaignSavedMusicVol: Int? = null
    private var campaignSavedVoiceVol: Int? = null
    private var campaignSavedRingVol: Int? = null
    private var campaignSavedSpeakerphone: Boolean? = null
    private var campaignSavedAudioMode: Int? = null
    private var campaignSavedVoiceMuted: Boolean? = null

    // Per-test snapshot
    private var testSavedMusicVol: Int? = null

    @Volatile
    private var activePlayingMs: Long = 0L

    @Volatile
    private var activeTotalMs: Long = 0L

    private var ttsEngine: TextToSpeech? = null
    private var routeVerifyRunnable: Runnable? = null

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

    /**
     * Snapshots current device volumes once at campaign start/resume so external
     * volume button changes during calls are overridden cleanly and restored later.
     */
    @Suppress("DEPRECATION")
    fun snapshotCampaignVolumes() {
        if (campaignSavedMusicVol == null) {
            campaignSavedMusicVol = safeGetStreamVolume(AudioManager.STREAM_MUSIC)
        }
        if (campaignSavedVoiceVol == null) {
            campaignSavedVoiceVol = safeGetStreamVolume(AudioManager.STREAM_VOICE_CALL)
        }
        if (campaignSavedRingVol == null) {
            campaignSavedRingVol = safeGetStreamVolume(AudioManager.STREAM_RING)
        }
        if (campaignSavedSpeakerphone == null) {
            campaignSavedSpeakerphone = audioManager.isSpeakerphoneOn
        }
        if (campaignSavedAudioMode == null) {
            campaignSavedAudioMode = audioManager.mode
        }
        if (campaignSavedVoiceMuted == null) {
            campaignSavedVoiceMuted = try {
                audioManager.isStreamMute(AudioManager.STREAM_VOICE_CALL)
            } catch (_: Throwable) {
                false
            }
        }
    }

    @Suppress("DEPRECATION")
    fun restoreCampaignVolumes(inCallService: InCallService?) {
        stopAudioPlayback()
        routeVerifyRunnable?.let { mainHandler.removeCallbacks(it) }
        routeVerifyRunnable = null

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            try {
                audioManager.clearCommunicationDevice()
            } catch (_: Throwable) {
            }
        }

        if (campaignSavedVoiceMuted == false) {
            try {
                audioManager.adjustStreamVolume(
                    AudioManager.STREAM_VOICE_CALL,
                    AudioManager.ADJUST_UNMUTE,
                    0,
                )
            } catch (_: Throwable) {
            }
        }

        campaignSavedSpeakerphone?.let {
            try {
                audioManager.isSpeakerphoneOn = it
            } catch (_: Throwable) {
            }
        }
        campaignSavedAudioMode?.let {
            try {
                audioManager.mode = it
            } catch (_: Throwable) {
            }
        }
        campaignSavedVoiceVol?.let { safeSetStreamVolume(AudioManager.STREAM_VOICE_CALL, it) }
        campaignSavedMusicVol?.let { safeSetStreamVolume(AudioManager.STREAM_MUSIC, it) }
        campaignSavedRingVol?.let { safeSetStreamVolume(AudioManager.STREAM_RING, it) }

        try {
            inCallService?.setAudioRoute(CallAudioState.ROUTE_EARPIECE)
        } catch (_: Throwable) {
        }

        campaignSavedMusicVol = null
        campaignSavedVoiceVol = null
        campaignSavedRingVol = null
        campaignSavedSpeakerphone = null
        campaignSavedAudioMode = null
        campaignSavedVoiceMuted = null
    }

    @Suppress("DEPRECATION")
    fun configureForActiveCall(
        mode: String,
        gainPercent: Int,
        muted: Boolean,
        inCallService: InCallService?,
    ) {
        snapshotCampaignVolumes()

        // Ensure MODE_IN_CALL is active before binding communication device
        try {
            if (audioManager.mode != AudioManager.MODE_IN_CALL) {
                audioManager.mode = AudioManager.MODE_IN_CALL
            }
        } catch (_: Throwable) {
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
                    try {
                        audioManager.clearCommunicationDevice()
                    } catch (_: Throwable) {
                    }
                }
            }
            audioManager.isSpeakerphoneOn = true
            inCallService?.setAudioRoute(CallAudioState.ROUTE_SPEAKER)
        } else {
            // WIRED_LOOPBACK: lock communication device to wired/USB headset so internal mic is bypassed
            audioManager.isSpeakerphoneOn = false
            inCallService?.setAudioRoute(CallAudioState.ROUTE_WIRED_HEADSET)
            lockWiredCommunicationDeviceWithVerify(inCallService)
        }

        // Programmatically lock STREAM_MUSIC to exact calibrated target index
        lockMusicStreamVolume(mode, gainPercent)

        // Ensure uplink mic stays open (never muted!) while downlink voice stream respects mute toggle
        try {
            inCallService?.setMuted(false)
        } catch (_: Throwable) {
        }

        setMonitorMuted(muted, mode, inCallService)
    }

    private fun lockWiredCommunicationDeviceWithVerify(inCallService: InCallService?) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        val wired = audioManager.availableCommunicationDevices.firstOrNull {
            it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                it.type == AudioDeviceInfo.TYPE_USB_HEADSET
        } ?: return

        try {
            audioManager.setCommunicationDevice(wired)
        } catch (_: Throwable) {
        }

        val currentType = try {
            audioManager.communicationDevice?.type
        } catch (_: Throwable) {
            null
        }
        if (currentType != AudioDeviceInfo.TYPE_WIRED_HEADSET &&
            currentType != AudioDeviceInfo.TYPE_USB_HEADSET
        ) {
            routeVerifyRunnable?.let { mainHandler.removeCallbacks(it) }
            val verify = Runnable {
                try {
                    if (audioManager.mode != AudioManager.MODE_IN_CALL) {
                        audioManager.mode = AudioManager.MODE_IN_CALL
                    }
                    audioManager.isSpeakerphoneOn = false
                    inCallService?.setAudioRoute(CallAudioState.ROUTE_WIRED_HEADSET)
                    audioManager.setCommunicationDevice(wired)
                } catch (_: Throwable) {
                }
            }
            routeVerifyRunnable = verify
            mainHandler.postDelayed(verify, 80L)
        }
    }

    private fun lockMusicStreamVolume(mode: String, gainPercent: Int) {
        val defaultPct = if (mode == TeleAgentConfig.AUDIO_MODE_SPEAKERPHONE) 85 else 45
        val effectivePct = gainPercent.takeIf { it >= 0 } ?: defaultPct
        val maxMusic = audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
        val targetIndex = if (effectivePct <= 0) {
            0
        } else {
            (maxMusic * (effectivePct.coerceIn(1, 100) / 100f)).roundToInt().coerceIn(1, maxMusic)
        }
        try {
            audioManager.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_UNMUTE, 0)
        } catch (_: Throwable) {
        }
        safeSetStreamVolume(AudioManager.STREAM_MUSIC, targetIndex)
    }

    @Suppress("DEPRECATION")
    fun setMonitorMuted(
        muted: Boolean,
        mode: String,
        inCallService: InCallService?,
    ) {
        if (muted) {
            try {
                audioManager.adjustStreamVolume(
                    AudioManager.STREAM_VOICE_CALL,
                    AudioManager.ADJUST_MUTE,
                    0,
                )
            } catch (_: Throwable) {
            }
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
            try {
                audioManager.adjustStreamVolume(
                    AudioManager.STREAM_VOICE_CALL,
                    AudioManager.ADJUST_UNMUTE,
                    0,
                )
            } catch (_: Throwable) {
            }
            val maxVoice = audioManager.getStreamMaxVolume(AudioManager.STREAM_VOICE_CALL).coerceAtLeast(1)
            val audible = (campaignSavedVoiceVol ?: 0)
                .coerceAtLeast((maxVoice * 0.70f).roundToInt().coerceAtLeast(1))
            safeSetStreamVolume(AudioManager.STREAM_VOICE_CALL, audible.coerceAtMost(maxVoice))

            if (mode == TeleAgentConfig.AUDIO_MODE_SPEAKERPHONE) {
                audioManager.isSpeakerphoneOn = true
                inCallService?.setAudioRoute(CallAudioState.ROUTE_SPEAKER)
            }
        }
    }

    fun updatePlaybackGain(mode: String, gainPercent: Int) {
        lockMusicStreamVolume(mode, gainPercent)
    }

    fun startAudioPlayback(
        filePath: String,
        mode: String,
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

        lockMusicStreamVolume(mode, gainPercent)
        activePlayingMs = 0L
        activeTotalMs = readDurationMs(filePath).coerceAtLeast(1L)
        playbackCancelled.set(false)

        val thread = Thread {
            Process.setThreadPriority(Process.THREAD_PRIORITY_AUDIO)
            val decodedOk = playFileAsMonoSpeechAudioTrack(
                filePath = filePath,
                onTick = onTick,
                onComplete = onComplete,
            )
            if (!decodedOk && !playbackCancelled.get()) {
                mainHandler.post {
                    if (!playbackCancelled.get()) {
                        startMediaPlayerFallback(
                            filePath = filePath,
                            onTick = onTick,
                            onComplete = onComplete,
                            onError = onError,
                        )
                    }
                }
            }
        }.apply {
            name = "TeleAgent-MonoAudio"
            start()
        }
        playbackThread = thread
    }

    /**
     * Decodes any audio file (.m4a, .mp3, .wav, .ogg, .aac) to PCM, sums stereo L+R cleanly
     * into Mono (eliminating TRS phase cancellation), applies a 150 Hz high-pass filter,
     * and plays through a CHANNEL_OUT_MONO AudioTrack with Speech Clarity Equalizer + DynamicsProcessing.
     */
    private fun playFileAsMonoSpeechAudioTrack(
        filePath: String,
        onTick: (playedMs: Long, totalMs: Long) -> Unit,
        onComplete: (totalMs: Long) -> Unit,
    ): Boolean {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        var audioTrack: AudioTrack? = null

        try {
            extractor.setDataSource(filePath)
            var audioTrackIndex = -1
            var inputFormat: MediaFormat? = null

            for (i in 0 until extractor.trackCount) {
                val fmt = extractor.getTrackFormat(i)
                val mime = fmt.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) {
                    audioTrackIndex = i
                    inputFormat = fmt
                    break
                }
            }

            if (audioTrackIndex < 0 || inputFormat == null) {
                return false
            }

            extractor.selectTrack(audioTrackIndex)
            val mime = inputFormat.getString(MediaFormat.KEY_MIME) ?: return false
            val durationUs = if (inputFormat.containsKey(MediaFormat.KEY_DURATION)) {
                inputFormat.getLong(MediaFormat.KEY_DURATION)
            } else {
                activeTotalMs * 1000L
            }
            val totalMs = (durationUs / 1000L).coerceAtLeast(activeTotalMs).coerceAtLeast(1L)
            activeTotalMs = totalMs

            var sampleRate = if (inputFormat.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                inputFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            } else {
                44100
            }
            var channelCount = if (inputFormat.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                inputFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            } else {
                1
            }

            // High-pass filter state (150 Hz speech clarity cut)
            var hpPrevIn = 0.0
            var hpPrevOut = 0.0
            var playedFrames = 0L
            var lastTickAt = 0L

            fun ensureTrack(sr: Int): AudioTrack {
                val existing = audioTrack
                if (existing != null) return existing

                val minBuf = AudioTrack.getMinBufferSize(
                    sr,
                    AudioFormat.CHANNEL_OUT_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                ).coerceAtLeast(4096)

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
                            .setSampleRate(sr)
                            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                            .build()
                    )
                    .setBufferSizeInBytes(minBuf * 2)
                    .setTransferMode(AudioTrack.MODE_STREAM)
                    .build()

                attachSpeechClarityEffects(track.audioSessionId)
                track.setVolume(1.0f)
                track.play()
                activeAudioTrack = track
                audioTrack = track
                return track
            }

            fun writePcmChunk(byteBuf: ByteBuffer, byteLen: Int, sr: Int, ch: Int) {
                if (byteLen <= 1 || playbackCancelled.get()) return
                val track = ensureTrack(sr)
                byteBuf.order(ByteOrder.LITTLE_ENDIAN)
                val shortCount = byteLen / 2
                val frameCount = (shortCount / ch.coerceAtLeast(1)).coerceAtLeast(0)
                if (frameCount == 0) return

                val monoOut = ShortArray(frameCount)
                val rc = 1.0 / (2.0 * PI * 150.0)
                val dt = 1.0 / sr.coerceAtLeast(8000)
                val alpha = rc / (rc + dt)

                for (f in 0 until frameCount) {
                    var sum = 0
                    for (c in 0 until ch) {
                        sum += byteBuf.short.toInt()
                    }
                    val rawMono = (sum.toDouble() / ch.coerceAtLeast(1))
                    val filtered = alpha * (hpPrevOut + rawMono - hpPrevIn)
                    hpPrevIn = rawMono
                    hpPrevOut = filtered
                    // Apply +1.5dB clean speech headroom without clipping
                    val boosted = (filtered * 1.18).roundToInt()
                        .coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt())
                    monoOut[f] = boosted.toShort()
                }

                var written = 0
                while (written < frameCount && !playbackCancelled.get()) {
                    val res = track.write(
                        monoOut,
                        written,
                        frameCount - written,
                        AudioTrack.WRITE_BLOCKING,
                    )
                    if (res <= 0) break
                    written += res
                }

                playedFrames += written
                val playedMs = ((playedFrames * 1000L) / sr.coerceAtLeast(8000))
                    .coerceAtMost(totalMs)
                activePlayingMs = playedMs

                val now = System.currentTimeMillis()
                if (now - lastTickAt >= 240L) {
                    lastTickAt = now
                    mainHandler.post {
                        if (!playbackCancelled.get()) {
                            onTick(playedMs, totalMs)
                        }
                    }
                }
            }

            mainHandler.post {
                if (!playbackCancelled.get()) onTick(0L, totalMs)
            }

            if (mime == "audio/raw") {
                val buf = ByteBuffer.allocateDirect(16384)
                while (!playbackCancelled.get()) {
                    buf.clear()
                    val sampleSize = extractor.readSampleData(buf, 0)
                    if (sampleSize < 0) break
                    buf.limit(sampleSize)
                    writePcmChunk(buf, sampleSize, sampleRate, channelCount)
                    extractor.advance()
                }
            } else {
                val decoder = MediaCodec.createDecoderByType(mime)
                codec = decoder
                decoder.configure(inputFormat, null, null, 0)
                decoder.start()

                val bufferInfo = MediaCodec.BufferInfo()
                var sawInputEos = false
                var sawOutputEos = false

                while (!sawOutputEos && !playbackCancelled.get()) {
                    if (!sawInputEos) {
                        val inIdx = decoder.dequeueInputBuffer(10_000L)
                        if (inIdx >= 0) {
                            val inBuf = decoder.getInputBuffer(inIdx)
                            if (inBuf != null) {
                                val sampleSize = extractor.readSampleData(inBuf, 0)
                                if (sampleSize < 0) {
                                    decoder.queueInputBuffer(
                                        inIdx,
                                        0,
                                        0,
                                        0L,
                                        MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                                    )
                                    sawInputEos = true
                                } else {
                                    decoder.queueInputBuffer(
                                        inIdx,
                                        0,
                                        sampleSize,
                                        extractor.sampleTime,
                                        0,
                                    )
                                    extractor.advance()
                                }
                            }
                        }
                    }

                    val outIdx = decoder.dequeueOutputBuffer(bufferInfo, 10_000L)
                    when {
                        outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                            val newFmt = decoder.outputFormat
                            if (newFmt.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                                sampleRate = newFmt.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                            }
                            if (newFmt.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                                channelCount = newFmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                            }
                        }
                        outIdx >= 0 -> {
                            val outBuf = decoder.getOutputBuffer(outIdx)
                            if (outBuf != null && bufferInfo.size > 0) {
                                outBuf.position(bufferInfo.offset)
                                outBuf.limit(bufferInfo.offset + bufferInfo.size)
                                val slice = outBuf.slice()
                                writePcmChunk(slice, bufferInfo.size, sampleRate, channelCount)
                            }
                            decoder.releaseOutputBuffer(outIdx, false)
                            if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                                sawOutputEos = true
                            }
                        }
                    }
                }
            }

            if (!playbackCancelled.get()) {
                // Allow streaming AudioTrack buffer to drain cleanly to hardware before signaling completion
                val track = audioTrack
                if (track != null) {
                    val waitDeadline = System.currentTimeMillis() + 1500L
                    while (!playbackCancelled.get() &&
                        track.playbackHeadPosition.toLong() < playedFrames &&
                        System.currentTimeMillis() < waitDeadline
                    ) {
                        Thread.sleep(40L)
                    }
                }
                val finalMs = ((playedFrames * 1000L) / sampleRate.coerceAtLeast(8000))
                    .coerceAtLeast(totalMs)
                activePlayingMs = finalMs
                releaseAudioTrackAndEffects()
                mainHandler.post {
                    if (!playbackCancelled.get()) {
                        onComplete(finalMs)
                    }
                }
            }
            return true
        } catch (_: Throwable) {
            releaseAudioTrackAndEffects()
            return false
        } finally {
            try {
                codec?.stop()
            } catch (_: Throwable) {
            }
            try {
                codec?.release()
            } catch (_: Throwable) {
            }
            try {
                extractor.release()
            } catch (_: Throwable) {
            }
        }
    }

    private fun startMediaPlayerFallback(
        filePath: String,
        onTick: (playedMs: Long, totalMs: Long) -> Unit,
        onComplete: (totalMs: Long) -> Unit,
        onError: (String) -> Unit,
    ) {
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
                    attachSpeechClarityEffects(mp.audioSessionId)
                    mp.setVolume(1.0f, 1.0f)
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

    private fun attachSpeechClarityEffects(audioSessionId: Int) {
        releaseEffectsOnly()

        try {
            val eq = Equalizer(0, audioSessionId).apply {
                val range = bandLevelRange
                val minMb = range[0].toInt()
                val maxMb = range[1].toInt()
                val bands = numberOfBands.toInt()
                for (b in 0 until bands) {
                    val centerMhz = getCenterFreq(b.toShort())
                    val targetMb = when {
                        centerMhz < 180_000 -> maxOf(minMb, -1000)
                        centerMhz < 600_000 -> minOf(maxMb, 100)
                        centerMhz <= 3_600_000 -> minOf(maxMb, 550)
                        centerMhz <= 6_500_000 -> minOf(maxMb, 200)
                        else -> maxOf(minMb, -300)
                    }
                    setBandLevel(b.toShort(), targetMb.toShort())
                }
                enabled = true
            }
            activeEqualizer = eq
        } catch (_: Throwable) {
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                val config = DynamicsProcessing.Config.Builder(
                    DynamicsProcessing.VARIANT_FAVOR_FREQUENCY_RESOLUTION,
                    1,
                    true,
                    4,
                    false,
                    0,
                    false,
                    0,
                    true,
                ).build()

                val preEq = config.getPreEqByChannelIndex(0)
                preEq.isEnabled = true
                preEq.getBand(0).apply {
                    isEnabled = true
                    cutoffFrequency = 150f
                    gain = -10f
                }
                preEq.getBand(1).apply {
                    isEnabled = true
                    cutoffFrequency = 800f
                    gain = 2.0f
                }
                preEq.getBand(2).apply {
                    isEnabled = true
                    cutoffFrequency = 2400f
                    gain = 4.5f
                }
                preEq.getBand(3).apply {
                    isEnabled = true
                    cutoffFrequency = 6000f
                    gain = -1.5f
                }

                config.getLimiterByChannelIndex(0).apply {
                    isEnabled = true
                    threshold = -2.0f
                    ratio = 4.0f
                    attackTime = 3.0f
                    releaseTime = 60.0f
                    postGain = 1.5f
                }

                val dp = DynamicsProcessing(0, audioSessionId, config).apply {
                    enabled = true
                }
                activeDynamics = dp
            } catch (_: Throwable) {
            }
        }
    }

    fun stopAudioPlayback(): Long {
        playbackCancelled.set(true)
        stopTickLoop()

        val captured = try {
            val mpPos = mediaPlayer?.currentPosition?.toLong()
            (mpPos ?: activePlayingMs).coerceAtLeast(activePlayingMs)
        } catch (_: Throwable) {
            activePlayingMs
        }

        releasePlayerSafely()
        releaseAudioTrackAndEffects()
        playbackThread = null
        return captured
    }

    @Suppress("DEPRECATION")
    fun restoreAfterCall(inCallService: InCallService?) {
        stopAudioPlayback()
        routeVerifyRunnable?.let { mainHandler.removeCallbacks(it) }
        routeVerifyRunnable = null

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            try {
                audioManager.clearCommunicationDevice()
            } catch (_: Throwable) {
            }
        }

        try {
            inCallService?.setAudioRoute(CallAudioState.ROUTE_EARPIECE)
        } catch (_: Throwable) {
        }
    }

    /**
     * Plays a recording or a real offline TTS spoken test phrase through the EXACT
     * Mono AudioTrack + Speech DSP + STREAM_MUSIC lock pipeline used during live calls.
     */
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
        val effectiveMode = mode ?: TeleAgentConfig.AUDIO_MODE_WIRED_LOOPBACK

        if (useCommunicationRouting) {
            if (testSavedMusicVol == null) {
                testSavedMusicVol = safeGetStreamVolume(AudioManager.STREAM_MUSIC)
            }
            lockMusicStreamVolume(effectiveMode, gainPercent)
        }

        fun restoreTestVol() {
            if (useCommunicationRouting) {
                testSavedMusicVol?.let { safeSetStreamVolume(AudioManager.STREAM_MUSIC, it) }
                testSavedMusicVol = null
            }
        }

        if (!filePath.isNullOrBlank() && File(filePath).exists()) {
            startAudioPlayback(
                filePath = filePath,
                mode = effectiveMode,
                gainPercent = gainPercent,
                onTick = { played, total -> onTick?.invoke(played, total) },
                onComplete = {
                    restoreTestVol()
                    onDone()
                },
                onError = { msg ->
                    restoreTestVol()
                    onError(msg)
                },
            )
            return
        }

        // Synthesize offline spoken clarity test phrase via TextToSpeech -> play via exact Mono DSP pipeline
        synthesizeSpeechClarityWav { wavFile ->
            if (wavFile != null && wavFile.exists()) {
                startAudioPlayback(
                    filePath = wavFile.absolutePath,
                    mode = effectiveMode,
                    gainPercent = gainPercent,
                    onTick = { played, total -> onTick?.invoke(played, total) },
                    onComplete = {
                        restoreTestVol()
                        onDone()
                    },
                    onError = {
                        playSpeechFormantFallbackThroughDsp(
                            onDone = {
                                restoreTestVol()
                                onDone()
                            },
                        )
                    },
                )
            } else {
                playSpeechFormantFallbackThroughDsp(
                    onDone = {
                        restoreTestVol()
                        onDone()
                    },
                )
            }
        }
    }

    private fun synthesizeSpeechClarityWav(onReady: (File?) -> Unit) {
        val outFile = File(context.cacheDir, "teleagent_clarity_test.wav")
        if (outFile.exists() && outFile.length() > 4096L) {
            onReady(outFile)
            return
        }

        var completed = false
        val timeout = Runnable {
            if (!completed) {
                completed = true
                onReady(null)
            }
        }
        mainHandler.postDelayed(timeout, 2500L)

        try {
            val utteranceId = UUID.randomUUID().toString()
            var tts: TextToSpeech? = null
            tts = TextToSpeech(context.applicationContext) { status ->
                if (completed) return@TextToSpeech
                if (status != TextToSpeech.SUCCESS) {
                    completed = true
                    mainHandler.removeCallbacks(timeout)
                    onReady(null)
                    return@TextToSpeech
                }
                val engine = tts ?: return@TextToSpeech
                engine.language = Locale.US
                engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(id: String?) {}
                    override fun onDone(id: String?) {
                        if (completed) return
                        completed = true
                        mainHandler.removeCallbacks(timeout)
                        mainHandler.post { onReady(outFile) }
                    }

                    @Deprecated("Deprecated in Java")
                    override fun onError(id: String?) {
                        if (completed) return
                        completed = true
                        mainHandler.removeCallbacks(timeout)
                        mainHandler.post { onReady(null) }
                    }
                })
                engine.synthesizeToFile(
                    "Hello, this is a TeleAgent voice clarity and loopback volume test. One, two, three.",
                    Bundle(),
                    outFile,
                    utteranceId,
                )
            }
            ttsEngine?.shutdown()
            ttsEngine = tts
        } catch (_: Throwable) {
            if (!completed) {
                completed = true
                mainHandler.removeCallbacks(timeout)
                onReady(null)
            }
        }
    }

    private fun playSpeechFormantFallbackThroughDsp(onDone: () -> Unit) {
        playbackCancelled.set(false)
        Thread {
            Process.setThreadPriority(Process.THREAD_PRIORITY_AUDIO)
            try {
                val sampleRate = 16000
                val durationSec = 2.0
                val totalSamples = (sampleRate * durationSec).toInt()
                val pcm = ShortArray(totalSamples)

                for (i in 0 until totalSamples) {
                    val t = i.toDouble() / sampleRate
                    // Syllabic speech envelope at 4 Hz
                    val env = (0.5 + 0.5 * sin(2.0 * PI * 4.0 * t)) *
                        if (t < 0.05) (t / 0.05) else if (t > durationSec - 0.08) ((durationSec - t) / 0.08).coerceAtLeast(0.0) else 1.0
                    // Speech formants inside AMR-WB vocal passband (350 Hz, 920 Hz, 2100 Hz)
                    val voice = 0.45 * sin(2.0 * PI * 180.0 * t) +
                        0.35 * sin(2.0 * PI * 540.0 * t) +
                        0.20 * sin(2.0 * PI * 1450.0 * t) * cos(2.0 * PI * 3.0 * t)
                    pcm[i] = (voice * env * 0.72 * Short.MAX_VALUE)
                        .roundToInt()
                        .coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt())
                        .toShort()
                }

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
                    .setBufferSizeInBytes(pcm.size * 2)
                    .setTransferMode(AudioTrack.MODE_STATIC)
                    .build()

                activeAudioTrack = track
                attachSpeechClarityEffects(track.audioSessionId)
                track.write(pcm, 0, pcm.size)
                track.play()

                val endAt = System.currentTimeMillis() + (durationSec * 1000).toLong() + 120L
                while (!playbackCancelled.get() && System.currentTimeMillis() < endAt) {
                    Thread.sleep(50L)
                }
            } catch (_: Throwable) {
            } finally {
                releaseAudioTrackAndEffects()
                mainHandler.post { onDone() }
            }
        }.start()
    }

    private fun readDurationMs(path: String): Long {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(path)
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
        } catch (_: Throwable) {
            0L
        } finally {
            try {
                retriever.release()
            } catch (_: Throwable) {
            }
        }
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
                        mainHandler.postDelayed(this, 240L)
                    }
                } catch (_: Throwable) {
                }
            }
        }
        tickRunnable = runnable
        mainHandler.postDelayed(runnable, 240L)
    }

    private fun stopTickLoop() {
        tickRunnable?.let { mainHandler.removeCallbacks(it) }
        tickRunnable = null
    }

    private fun releaseEffectsOnly() {
        try {
            activeEqualizer?.release()
        } catch (_: Throwable) {
        }
        activeEqualizer = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                activeDynamics?.release()
            } catch (_: Throwable) {
            }
            activeDynamics = null
        }
    }

    private fun releaseAudioTrackAndEffects() {
        releaseEffectsOnly()
        try {
            activeAudioTrack?.pause()
        } catch (_: Throwable) {
        }
        try {
            activeAudioTrack?.flush()
        } catch (_: Throwable) {
        }
        try {
            activeAudioTrack?.stop()
        } catch (_: Throwable) {
        }
        try {
            activeAudioTrack?.release()
        } catch (_: Throwable) {
        }
        activeAudioTrack = null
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
