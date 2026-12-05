package sreeteja.dev.teleagent

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.telecom.PhoneAccountHandle
import android.telecom.TelecomManager
import android.telephony.SubscriptionInfo
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import androidx.core.content.ContextCompat

data class SimSlotInfo(
    val subscriptionId: Int,
    val slotIndex: Int,
    val displayName: String,
    val carrierName: String,
    val number: String,
    val phoneAccountHandleId: String?,
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "subscriptionId" to subscriptionId,
        "slotIndex" to slotIndex,
        "displayName" to displayName,
        "carrierName" to carrierName,
        "number" to number,
        "phoneAccountHandleId" to phoneAccountHandleId,
    )
}

class SimSlotHelper(private val context: Context) {

    @SuppressLint("MissingPermission")
    fun getActiveSimSlots(): List<SimSlotInfo> {
        if (!hasPermission(Manifest.permission.READ_PHONE_STATE)) {
            return emptyList()
        }

        val subscriptionManager =
            context.getSystemService(Context.TELEPHONY_SUBSCRIPTION_SERVICE) as? SubscriptionManager
                ?: return emptyList()
        val telecomManager =
            context.getSystemService(Context.TELECOM_SERVICE) as? TelecomManager
        val telephonyManager =
            context.getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager

        val subscriptions: List<SubscriptionInfo> = try {
            subscriptionManager.activeSubscriptionInfoList ?: emptyList()
        } catch (_: SecurityException) {
            emptyList()
        }

        val handles: List<PhoneAccountHandle> = try {
            if (hasPermission(Manifest.permission.READ_PHONE_STATE)) {
                telecomManager?.callCapablePhoneAccounts ?: emptyList()
            } else {
                emptyList()
            }
        } catch (_: SecurityException) {
            emptyList()
        }

        return subscriptions
            .sortedBy { it.simSlotIndex }
            .map { sub ->
                val matchedHandle = matchHandle(sub, handles, telephonyManager)
                val phoneNumber = resolveNumber(subscriptionManager, sub)
                val carrier = sub.carrierName?.toString()?.takeIf { it.isNotBlank() } ?: "SIM ${sub.simSlotIndex + 1}"
                val display = sub.displayName?.toString()?.takeIf { it.isNotBlank() } ?: carrier
                SimSlotInfo(
                    subscriptionId = sub.subscriptionId,
                    slotIndex = sub.simSlotIndex,
                    displayName = display,
                    carrierName = carrier,
                    number = phoneNumber,
                    phoneAccountHandleId = matchedHandle?.id,
                )
            }
    }

    @SuppressLint("MissingPermission")
    fun resolvePhoneAccountHandle(slotIndex: Int, preferredHandleId: String?): PhoneAccountHandle? {
        if (!hasPermission(Manifest.permission.READ_PHONE_STATE)) return null
        val telecomManager =
            context.getSystemService(Context.TELECOM_SERVICE) as? TelecomManager ?: return null
        val handles = try {
            telecomManager.callCapablePhoneAccounts
        } catch (_: SecurityException) {
            emptyList()
        }
        if (handles.isEmpty()) return null

        if (!preferredHandleId.isNullOrBlank()) {
            handles.firstOrNull { it.id == preferredHandleId }?.let { return it }
        }

        val subscriptionManager =
            context.getSystemService(Context.TELEPHONY_SUBSCRIPTION_SERVICE) as? SubscriptionManager
        val telephonyManager =
            context.getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
        val subs = try {
            subscriptionManager?.activeSubscriptionInfoList ?: emptyList()
        } catch (_: SecurityException) {
            emptyList()
        }
        val targetSub = subs.firstOrNull { it.simSlotIndex == slotIndex }
        if (targetSub != null) {
            matchHandle(targetSub, handles, telephonyManager)?.let { return it }
        }

        return handles.getOrNull(slotIndex) ?: handles.firstOrNull()
    }

    private fun matchHandle(
        sub: SubscriptionInfo,
        handles: List<PhoneAccountHandle>,
        telephonyManager: TelephonyManager?,
    ): PhoneAccountHandle? {
        if (handles.isEmpty()) return null

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && telephonyManager != null) {
            for (handle in handles) {
                try {
                    val subId = telephonyManager.getSubscriptionId(handle)
                    if (subId == sub.subscriptionId) return handle
                } catch (_: Throwable) {
                }
            }
        }

        val subIdStr = sub.subscriptionId.toString()
        val iccId = try {
            sub.iccId ?: ""
        } catch (_: Throwable) {
            ""
        }

        for (handle in handles) {
            val id = handle.id
            if (id == subIdStr || id.contains(subIdStr) || (iccId.isNotBlank() && id.contains(iccId))) {
                return handle
            }
        }

        return handles.getOrNull(sub.simSlotIndex)
    }

    @SuppressLint("MissingPermission")
    @Suppress("DEPRECATION")
    private fun resolveNumber(
        subscriptionManager: SubscriptionManager,
        sub: SubscriptionInfo,
    ): String {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                if (hasPermission(Manifest.permission.READ_PHONE_NUMBERS) ||
                    hasPermission(Manifest.permission.READ_PHONE_STATE)
                ) {
                    subscriptionManager.getPhoneNumber(sub.subscriptionId)
                } else {
                    ""
                }
            } else {
                sub.number ?: ""
            }
        } catch (_: Throwable) {
            ""
        }
    }

    private fun hasPermission(permission: String): Boolean {
        return ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED
    }
}
