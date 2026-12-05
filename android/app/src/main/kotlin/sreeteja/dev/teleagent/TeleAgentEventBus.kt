package sreeteja.dev.teleagent

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

object TeleAgentEventBus {
    private val mainHandler = Handler(Looper.getMainLooper())
    @Volatile
    private var eventSink: EventChannel.EventSink? = null

    fun attachSink(sink: EventChannel.EventSink?) {
        eventSink = sink
    }

    fun emit(type: String, payload: Map<String, Any?>) {
        val event = HashMap<String, Any?>(payload.size + 1)
        event.putAll(payload)
        event["eventType"] = type
        if (Looper.myLooper() == Looper.getMainLooper()) {
            eventSink?.success(event)
        } else {
            mainHandler.post {
                eventSink?.success(event)
            }
        }
    }
}
