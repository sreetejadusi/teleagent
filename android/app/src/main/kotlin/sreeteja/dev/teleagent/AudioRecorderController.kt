package sreeteja.dev.teleagent

import android.content.Context
import android.media.MediaMetadataRetriever
import android.media.MediaRecorder
import android.os.Build
import android.os.Handler
import android.os.Looper
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream

class AudioRecorderController(private val context: Context) {

    private var recorder: MediaRecorder? = null
    private var currentOutputFile: File? = null
    private var recordingStartedAtMs: Long = 0L
    private val mainHandler = Handler(Looper.getMainLooper())
    private var amplitudeRunnable: Runnable? = null

    fun recordingsDir(): File {
        val dir = File(context.filesDir, "teleagent_recordings")
        if (!dir.exists()) dir.mkdirs()
        return dir
    }

    fun startRecording(
        fileName: String,
        onAmplitude: (normalized: Double, elapsedMs: Long) -> Unit,
    ): String {
        stopRecordingInternal(deleteFile = true)

        val safeName = fileName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
        val file = File(recordingsDir(), "${safeName}_${System.currentTimeMillis()}.m4a")
        currentOutputFile = file
        recordingStartedAtMs = System.currentTimeMillis()

        val mr = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            MediaRecorder(context)
        } else {
            @Suppress("DEPRECATION")
            MediaRecorder()
        }

        mr.apply {
            setAudioSource(MediaRecorder.AudioSource.MIC)
            setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            setAudioSamplingRate(44100)
            setAudioEncodingBitRate(128000)
            setAudioChannels(1)
            setOutputFile(file.absolutePath)
            prepare()
            start()
        }
        recorder = mr

        val runnable = object : Runnable {
            override fun run() {
                val active = recorder ?: return
                val amp = try {
                    (active.maxAmplitude / 32767.0).coerceIn(0.0, 1.0)
                } catch (_: Throwable) {
                    0.0
                }
                val elapsed = (System.currentTimeMillis() - recordingStartedAtMs).coerceAtLeast(0L)
                onAmplitude(amp, elapsed)
                mainHandler.postDelayed(this, 80L)
            }
        }
        amplitudeRunnable = runnable
        mainHandler.post(runnable)

        return file.absolutePath
    }

    fun stopRecording(): Map<String, Any?> {
        val file = currentOutputFile
        val elapsedFallback = if (recordingStartedAtMs > 0L) {
            (System.currentTimeMillis() - recordingStartedAtMs).coerceAtLeast(0L)
        } else {
            0L
        }
        stopRecordingInternal(deleteFile = false)

        if (file == null || !file.exists()) {
            return mapOf(
                "filePath" to null,
                "durationMs" to 0L,
            )
        }

        val duration = getAudioDurationMs(file.absolutePath).let {
            if (it > 0L) it else elapsedFallback
        }
        return mapOf(
            "filePath" to file.absolutePath,
            "durationMs" to duration,
            "fileSize" to file.length(),
        )
    }

    fun cancelRecording() {
        stopRecordingInternal(deleteFile = true)
    }

    fun copyAudioToInternal(sourcePath: String, displayName: String?): Map<String, Any?> {
        val src = File(sourcePath)
        require(src.exists()) { "Source audio file does not exist" }
        val ext = src.extension.takeIf { it.isNotBlank() } ?: "m4a"
        val base = (displayName ?: src.nameWithoutExtension)
            .replace(Regex("[^a-zA-Z0-9._-]"), "_")
            .take(48)
        val dest = File(recordingsDir(), "${base}_${System.currentTimeMillis()}.$ext")
        FileInputStream(src).use { input ->
            FileOutputStream(dest).use { output ->
                input.copyTo(output)
            }
        }
        val durationMs = getAudioDurationMs(dest.absolutePath)
        return mapOf(
            "filePath" to dest.absolutePath,
            "durationMs" to durationMs,
            "fileSize" to dest.length(),
        )
    }

    fun getAudioDurationMs(path: String): Long {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(path)
            val raw = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
            raw?.toLongOrNull() ?: 0L
        } catch (_: Throwable) {
            0L
        } finally {
            try {
                retriever.release()
            } catch (_: Throwable) {
            }
        }
    }

    private fun stopRecordingInternal(deleteFile: Boolean) {
        amplitudeRunnable?.let { mainHandler.removeCallbacks(it) }
        amplitudeRunnable = null
        try {
            recorder?.stop()
        } catch (_: Throwable) {
        }
        try {
            recorder?.reset()
        } catch (_: Throwable) {
        }
        try {
            recorder?.release()
        } catch (_: Throwable) {
        }
        recorder = null
        if (deleteFile) {
            currentOutputFile?.delete()
            currentOutputFile = null
        }
    }
}
