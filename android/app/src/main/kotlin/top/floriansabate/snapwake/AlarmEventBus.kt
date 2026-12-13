package top.floriansabate.snapwake

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/**
 * Bridges native broadcast/service events to Flutter's EventChannel stream on
 * the main thread. Events emitted before Dart subscribes are queued (bounded)
 * and replayed in order, so e.g. "notification_opened" can no longer overwrite
 * "fired".
 */
object AlarmEventBus : EventChannel.StreamHandler {
    private const val MAX_PENDING_EVENTS = 16

    private val mainHandler = Handler(Looper.getMainLooper())

    // Only touched on the main thread.
    private var eventSink: EventChannel.EventSink? = null
    private val pendingEvents = ArrayDeque<Map<String, Any?>>()

    fun emit(payload: Map<String, Any?>) {
        mainHandler.post {
            val sink = eventSink
            if (sink != null) {
                sink.success(payload)
            } else {
                if (pendingEvents.size >= MAX_PENDING_EVENTS) pendingEvents.removeFirst()
                pendingEvents.addLast(payload)
            }
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        if (events == null) return
        while (pendingEvents.isNotEmpty()) {
            events.success(pendingEvents.removeFirst())
        }
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }
}
