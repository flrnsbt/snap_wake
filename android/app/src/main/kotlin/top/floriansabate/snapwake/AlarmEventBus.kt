package top.floriansabate.snapwake

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/**
 * Bridges native broadcast/service events to Flutter's EventChannel stream on
 * the main thread, buffering the latest event if Dart has not subscribed yet.
 */
object AlarmEventBus : EventChannel.StreamHandler {
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var eventSink: EventChannel.EventSink? = null
    private var pendingEvent: Map<String, Any?>? = null

    fun emit(payload: Map<String, Any?>) {
        mainHandler.post {
            val sink = eventSink
            if (sink != null) {
                sink.success(payload)
            } else {
                pendingEvent = payload
            }
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        val queued = pendingEvent
        if (queued != null && events != null) {
            pendingEvent = null
            events.success(queued)
        }
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }
}
