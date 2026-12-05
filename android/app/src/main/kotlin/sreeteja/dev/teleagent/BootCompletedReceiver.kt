package sreeteja.dev.teleagent

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class BootCompletedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action == Intent.ACTION_BOOT_COMPLETED ||
            action == Intent.ACTION_LOCKED_BOOT_COMPLETED
        ) {
            val store = CampaignStateStore(context.applicationContext)
            val snap = store.loadSnapshot() ?: return
            if (snap.status == TeleAgentConfig.STATUS_RUNNING ||
                snap.status == TeleAgentConfig.STATUS_COOLING_DOWN
            ) {
                store.saveSnapshot(
                    snap.copy(
                        status = TeleAgentConfig.STATUS_PAUSED,
                        subStatus = TeleAgentConfig.SUBSTATUS_PAUSED,
                        pauseReason = "Device Restarted — Ready to Resume",
                        cooldownRemainingSeconds = 0,
                        playedMs = 0L,
                        updatedAtMs = System.currentTimeMillis(),
                    )
                )
            }
        }
    }
}
