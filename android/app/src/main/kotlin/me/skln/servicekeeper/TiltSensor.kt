package me.skln.servicekeeper

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.view.Surface
import android.view.WindowManager
import io.flutter.plugin.common.EventChannel

/** Gravity along the screen's width and height, from -1 to 1, however the phone is turned. */
internal class TiltSensor(private val context: Context) : EventChannel.StreamHandler, SensorEventListener {
    private val manager = context.getSystemService(SensorManager::class.java)
    private var sink: EventChannel.EventSink? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        val sensor = manager.getDefaultSensor(Sensor.TYPE_GRAVITY)
            ?: manager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) ?: return events.endOfStream()
        sink = events
        manager.registerListener(this, sensor, 33_000)
    }

    override fun onCancel(arguments: Any?) {
        manager.unregisterListener(this)
        sink = null
    }

    override fun onSensorChanged(event: SensorEvent) {
        val x = (event.values[0] / SensorManager.GRAVITY_EARTH).toDouble().coerceIn(-1.0, 1.0)
        val y = (event.values[1] / SensorManager.GRAVITY_EARTH).toDouble().coerceIn(-1.0, 1.0)
        @Suppress("DEPRECATION")
        val rotation = context.getSystemService(WindowManager::class.java).defaultDisplay.rotation
        sink?.success(when (rotation) {
            Surface.ROTATION_90 -> listOf(-y, x)
            Surface.ROTATION_180 -> listOf(-x, -y)
            Surface.ROTATION_270 -> listOf(y, -x)
            else -> listOf(x, y)
        })
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
}
