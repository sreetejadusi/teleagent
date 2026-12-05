package sreeteja.dev.teleagent

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream

data class QueueContact(
    val contactId: String,
    val name: String,
    val phone: String,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("contactId", contactId)
        put("name", name)
        put("phone", phone)
    }

    companion object {
        fun fromJson(obj: JSONObject): QueueContact = QueueContact(
            contactId = obj.optString("contactId", ""),
            name = obj.optString("name", ""),
            phone = obj.optString("phone", ""),
        )
    }
}

data class ActiveCampaignSnapshot(
    val campaignId: String,
    val campaignName: String,
    val status: String,
    val subStatus: String,
    val pauseReason: String?,
    val currentQueueIndex: Int,
    val contactQueue: List<QueueContact>,
    val recordingId: String,
    val recordingPath: String,
    val recordingDurationMs: Long,
    val simSlotIndex: Int,
    val phoneAccountHandleId: String?,
    val cooldownSeconds: Int,
    val audioMode: String,
    val playbackGain: Int,
    val hangupDelayMs: Long,
    val maxRingTimeoutMs: Long,
    val muted: Boolean,
    val cooldownRemainingSeconds: Int,
    val playedMs: Long,
    val updatedAtMs: Long,
) {
    fun currentContact(): QueueContact? =
        if (currentQueueIndex in contactQueue.indices) contactQueue[currentQueueIndex] else null

    fun toJson(): JSONObject = JSONObject().apply {
        put("campaignId", campaignId)
        put("campaignName", campaignName)
        put("status", status)
        put("subStatus", subStatus)
        put("pauseReason", pauseReason ?: JSONObject.NULL)
        put("currentQueueIndex", currentQueueIndex)
        put("totalContacts", contactQueue.size)
        put("contactQueue", JSONArray().apply {
            contactQueue.forEach { put(it.toJson()) }
        })
        put("recordingId", recordingId)
        put("recordingPath", recordingPath)
        put("recordingDurationMs", recordingDurationMs)
        put("simSlotIndex", simSlotIndex)
        put("phoneAccountHandleId", phoneAccountHandleId ?: JSONObject.NULL)
        put("cooldownSeconds", cooldownSeconds)
        put("audioMode", audioMode)
        put("playbackGain", playbackGain)
        put("hangupDelayMs", hangupDelayMs)
        put("maxRingTimeoutMs", maxRingTimeoutMs)
        put("muted", muted)
        put("cooldownRemainingSeconds", cooldownRemainingSeconds)
        put("playedMs", playedMs)
        put("updatedAtMs", updatedAtMs)
    }

    fun toEventMap(): Map<String, Any?> {
        val contact = currentContact()
        return mapOf(
            "campaignId" to campaignId,
            "campaignName" to campaignName,
            "status" to status,
            "subStatus" to subStatus,
            "pauseReason" to pauseReason,
            "currentQueueIndex" to currentQueueIndex,
            "totalContacts" to contactQueue.size,
            "currentContactId" to contact?.contactId,
            "currentContactName" to contact?.name,
            "currentContactPhone" to contact?.phone,
            "recordingDurationMs" to recordingDurationMs,
            "playedMs" to playedMs,
            "cooldownSeconds" to cooldownSeconds,
            "cooldownRemainingSeconds" to cooldownRemainingSeconds,
            "simSlotIndex" to simSlotIndex,
            "audioMode" to audioMode,
            "playbackGain" to playbackGain,
            "muted" to muted,
            "updatedAtMs" to updatedAtMs,
        )
    }

    companion object {
        fun fromJson(obj: JSONObject): ActiveCampaignSnapshot {
            val arr = obj.optJSONArray("contactQueue") ?: JSONArray()
            val queue = ArrayList<QueueContact>(arr.length())
            for (i in 0 until arr.length()) {
                val item = arr.optJSONObject(i) ?: continue
                queue.add(QueueContact.fromJson(item))
            }
            val rawPause = obj.opt("pauseReason")
            val pauseReason = if (rawPause == null || rawPause == JSONObject.NULL) null else rawPause.toString()
            val rawHandle = obj.opt("phoneAccountHandleId")
            val handleId = if (rawHandle == null || rawHandle == JSONObject.NULL) null else rawHandle.toString()

            return ActiveCampaignSnapshot(
                campaignId = obj.getString("campaignId"),
                campaignName = obj.optString("campaignName", "Campaign"),
                status = obj.optString("status", TeleAgentConfig.STATUS_PAUSED),
                subStatus = obj.optString("subStatus", TeleAgentConfig.SUBSTATUS_PAUSED),
                pauseReason = pauseReason,
                currentQueueIndex = obj.optInt("currentQueueIndex", 0),
                contactQueue = queue,
                recordingId = obj.optString("recordingId", ""),
                recordingPath = obj.optString("recordingPath", ""),
                recordingDurationMs = obj.optLong("recordingDurationMs", 0L),
                simSlotIndex = obj.optInt("simSlotIndex", 0),
                phoneAccountHandleId = handleId,
                cooldownSeconds = obj.optInt("cooldownSeconds", 60),
                audioMode = obj.optString("audioMode", TeleAgentConfig.AUDIO_MODE_WIRED_LOOPBACK),
                playbackGain = obj.optInt("playbackGain", 25),
                hangupDelayMs = obj.optLong("hangupDelayMs", 1000L),
                maxRingTimeoutMs = obj.optLong("maxRingTimeoutMs", 30000L),
                muted = obj.optBoolean("muted", true),
                cooldownRemainingSeconds = obj.optInt("cooldownRemainingSeconds", 0),
                playedMs = obj.optLong("playedMs", 0L),
                updatedAtMs = obj.optLong("updatedAtMs", System.currentTimeMillis()),
            )
        }
    }
}

data class PendingCallLog(
    val id: String,
    val campaignId: String,
    val contactId: String,
    val contactName: String,
    val phoneNumber: String,
    val ringDurationMs: Long,
    val talkDurationMs: Long,
    val recordingDurationMs: Long,
    val listenPercentage: Double,
    val outcome: String,
    val simSlotUsed: Int,
    val timestampMs: Long,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id)
        put("campaignId", campaignId)
        put("contactId", contactId)
        put("contactName", contactName)
        put("phoneNumber", phoneNumber)
        put("ringDurationMs", ringDurationMs)
        put("talkDurationMs", talkDurationMs)
        put("recordingDurationMs", recordingDurationMs)
        put("listenPercentage", listenPercentage)
        put("outcome", outcome)
        put("simSlotUsed", simSlotUsed)
        put("timestampMs", timestampMs)
    }

    fun toMap(): Map<String, Any?> = mapOf(
        "id" to id,
        "campaignId" to campaignId,
        "contactId" to contactId,
        "contactName" to contactName,
        "phoneNumber" to phoneNumber,
        "ringDurationMs" to ringDurationMs,
        "talkDurationMs" to talkDurationMs,
        "recordingDurationMs" to recordingDurationMs,
        "listenPercentage" to listenPercentage,
        "outcome" to outcome,
        "simSlotUsed" to simSlotUsed,
        "timestampMs" to timestampMs,
    )

    companion object {
        fun fromJson(obj: JSONObject): PendingCallLog = PendingCallLog(
            id = obj.getString("id"),
            campaignId = obj.getString("campaignId"),
            contactId = obj.optString("contactId", ""),
            contactName = obj.optString("contactName", ""),
            phoneNumber = obj.optString("phoneNumber", ""),
            ringDurationMs = obj.optLong("ringDurationMs", 0L),
            talkDurationMs = obj.optLong("talkDurationMs", 0L),
            recordingDurationMs = obj.optLong("recordingDurationMs", 0L),
            listenPercentage = obj.optDouble("listenPercentage", 0.0),
            outcome = obj.optString("outcome", TeleAgentConfig.OUTCOME_FAILED),
            simSlotUsed = obj.optInt("simSlotUsed", 0),
            timestampMs = obj.optLong("timestampMs", System.currentTimeMillis()),
        )
    }
}

class CampaignStateStore(private val context: Context) {
    private val lock = Any()

    private fun stateDir(): File {
        val dir = File(context.filesDir, "teleagent_state")
        if (!dir.exists()) dir.mkdirs()
        return dir
    }

    private fun snapshotFile(): File = File(stateDir(), "campaign_snapshot.json")
    private fun logsFile(): File = File(stateDir(), "pending_logs.json")

    fun saveSnapshot(snapshot: ActiveCampaignSnapshot) {
        synchronized(lock) {
            writeAtomically(snapshotFile(), snapshot.toJson().toString())
        }
    }

    fun loadSnapshot(): ActiveCampaignSnapshot? {
        synchronized(lock) {
            val file = snapshotFile()
            if (!file.exists()) return null
            return try {
                val raw = file.readText()
                if (raw.isBlank()) null else ActiveCampaignSnapshot.fromJson(JSONObject(raw))
            } catch (_: Throwable) {
                null
            }
        }
    }

    fun clearSnapshot() {
        synchronized(lock) {
            val file = snapshotFile()
            if (file.exists()) file.delete()
        }
    }

    fun appendPendingLog(log: PendingCallLog) {
        synchronized(lock) {
            val list = loadPendingLogsInternal().toMutableList()
            if (list.none { it.id == log.id }) {
                list.add(log)
            }
            val arr = JSONArray()
            list.forEach { arr.put(it.toJson()) }
            writeAtomically(logsFile(), arr.toString())
        }
    }

    fun loadPendingLogs(): List<PendingCallLog> {
        synchronized(lock) {
            return loadPendingLogsInternal()
        }
    }

    fun acknowledgeLogs(ids: List<String>) {
        if (ids.isEmpty()) return
        val idSet = ids.toSet()
        synchronized(lock) {
            val remaining = loadPendingLogsInternal().filterNot { idSet.contains(it.id) }
            val arr = JSONArray()
            remaining.forEach { arr.put(it.toJson()) }
            writeAtomically(logsFile(), arr.toString())
        }
    }

    private fun loadPendingLogsInternal(): List<PendingCallLog> {
        val file = logsFile()
        if (!file.exists()) return emptyList()
        return try {
            val raw = file.readText()
            if (raw.isBlank()) return emptyList()
            val arr = JSONArray(raw)
            val result = ArrayList<PendingCallLog>(arr.length())
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                result.add(PendingCallLog.fromJson(obj))
            }
            result
        } catch (_: Throwable) {
            emptyList()
        }
    }

    private fun writeAtomically(target: File, content: String) {
        val tmp = File(target.parentFile, "${target.name}.tmp")
        FileOutputStream(tmp).use { out ->
            out.write(content.toByteArray(Charsets.UTF_8))
            out.flush()
            out.fd.sync()
        }
        if (!tmp.renameTo(target)) {
            target.writeText(content, Charsets.UTF_8)
            tmp.delete()
        }
    }
}
