package com.example.ezphones

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.UUID
import java.util.concurrent.Executors

/** Owns the Android socket. Flutter owns frame decoding and command timing. */
class AndroidHeadsetBridge(
    private val activity: MainActivity,
    messenger: BinaryMessenger,
) : EventChannel.StreamHandler {
    private val methods = MethodChannel(messenger, "ezphones/headset")
    private val events = EventChannel(messenger, "ezphones/headset_events")
    private val input = Executors.newSingleThreadExecutor()
    private val output = Executors.newSingleThreadExecutor()

    // These fields are read and written on the UI thread.
    private var sink: EventChannel.EventSink? = null
    private var link: Link? = null
    private val permissionRequests = mutableListOf<MethodChannel.Result>()

    init {
        methods.setMethodCallHandler(::handleMethod)
        events.setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, eventSink: EventChannel.EventSink) {
        sink = eventSink
        eventSink.success(mapOf("type" to "ready"))
    }

    override fun onCancel(arguments: Any?) {
        sink = null
        link?.let(::closeLink)
    }

    private fun handleMethod(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "listPaired" -> listPaired(result)
                "connect" -> connect(call, result)
                "write" -> write(call, result)
                "disconnect" -> {
                    val id = call.argument<Number>("sessionId")?.toLong()
                    link?.takeIf { it.id == id }?.let(::closeLink)
                    result.success(null)
                }
                "openBluetoothSettings" -> {
                    activity.startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
                    result.success(null)
                }
                "openAppSettings" -> {
                    val uri = Uri.fromParts("package", activity.packageName, null)
                    activity.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, uri))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (error: BridgeFailure) {
            result.error(error.code, error.message, null)
        } catch (_: SecurityException) {
            result.error("permission_denied", "Allow Nearby devices in Android Settings.", null)
        } catch (_: Exception) {
            result.error("io_failed", "Android could not complete the Bluetooth operation.", null)
        }
    }

    private fun hasPermission(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            activity.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) ==
            PackageManager.PERMISSION_GRANTED

    private fun listPaired(result: MethodChannel.Result) {
        if (!hasPermission()) {
            permissionRequests.add(result)
            if (permissionRequests.size == 1) {
                try {
                    activity.requestPermissions(
                        arrayOf(Manifest.permission.BLUETOOTH_CONNECT), PERMISSION_REQUEST,
                    )
                } catch (_: Exception) {
                    onPermissionResult(PERMISSION_REQUEST)
                }
            }
            return
        }
        result.success(bondedDevices())
    }

    fun onPermissionResult(requestCode: Int) {
        if (requestCode != PERMISSION_REQUEST) return
        val waiting = permissionRequests.toList()
        permissionRequests.clear()
        for (result in waiting) {
            try {
                result.success(bondedDevices())
            } catch (error: BridgeFailure) {
                result.error(error.code, error.message, null)
            } catch (_: SecurityException) {
                result.error("permission_denied", "Allow Nearby devices in Android Settings.", null)
            }
        }
    }

    private fun adapter(): BluetoothAdapter {
        if (!hasPermission()) {
            throw BridgeFailure("permission_denied", "Allow Nearby devices in Android Settings.")
        }
        val adapter = activity.getSystemService(BluetoothManager::class.java)?.adapter
            ?: throw BridgeFailure("device_unavailable", "This phone has no Bluetooth adapter.")
        if (!adapter.isEnabled) {
            throw BridgeFailure("bluetooth_off", "Turn Bluetooth on in Android Settings.")
        }
        return adapter
    }

    private fun bondedDevices(): List<Map<String, String>> =
        adapter().bondedDevices.map { device ->
            mapOf("id" to device.address, "name" to (device.name ?: "Unnamed device"))
        }.sortedBy { it["name"] }

    private fun connect(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<Number>("sessionId")?.toLong()
        val deviceId = call.argument<String>("deviceId")
        if (id == null || deviceId == null || sink == null || link != null) {
            throw BridgeFailure("io_failed", "Bluetooth connection could not start.")
        }

        val device = adapter().bondedDevices.firstOrNull { it.address == deviceId }
            ?: throw BridgeFailure("device_unavailable", "Pair the earbuds in Android Settings.")
        val socket = device.createRfcommSocketToServiceRecord(SERIAL_PORT_PROFILE)
        val opening = Link(id, socket, result)
        link = opening

        input.execute {
            try {
                socket.connect()
            } catch (_: SecurityException) {
                activity.runOnUiThread {
                    failLink(opening, "permission_denied", "Allow Nearby devices in Android Settings.")
                }
                return@execute
            } catch (_: Exception) {
                activity.runOnUiThread {
                    failLink(opening, "io_failed", "Could not open the earbuds. Keep them awake and nearby.")
                }
                return@execute
            }

            activity.runOnUiThread {
                if (link === opening) {
                    opening.opening?.success(null)
                    opening.opening = null
                }
            }
            readUntilClosed(opening)
        }
    }

    private fun readUntilClosed(current: Link) {
        try {
            val buffer = ByteArray(1024)
            val stream = current.socket.inputStream
            while (true) {
                val count = stream.read(buffer)
                if (count < 0) break
                if (count == 0) continue
                val bytes = buffer.copyOf(count)
                activity.runOnUiThread {
                    if (link === current) {
                        sink?.success(mapOf("type" to "bytes", "sessionId" to current.id, "bytes" to bytes))
                    }
                }
            }
            activity.runOnUiThread {
                if (link === current) {
                    sink?.success(mapOf("type" to "closed", "sessionId" to current.id))
                    closeLink(current)
                }
            }
        } catch (_: Exception) {
            activity.runOnUiThread {
                failLink(current, "io_failed", "Bluetooth read failed.")
            }
        }
    }

    private fun write(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<Number>("sessionId")?.toLong()
        val bytes = call.argument<ByteArray>("bytes")
        val current = link
        if (current == null || current.id != id || bytes == null || current.opening != null) {
            throw BridgeFailure("io_failed", "Bluetooth connection is closed.")
        }

        // A blocking input read must not hold up the output queue.
        output.execute {
            try {
                current.socket.outputStream.write(bytes)
                activity.runOnUiThread { result.success(null) }
            } catch (_: Exception) {
                activity.runOnUiThread {
                    result.error("io_failed", "Bluetooth write failed.", null)
                    failLink(current, "io_failed", "Bluetooth write failed.")
                }
            }
        }
    }

    private fun failLink(current: Link, code: String, message: String) {
        if (link !== current) return
        val opening = current.opening
        current.opening = null
        if (opening != null) {
            opening.error(code, message, null)
        } else {
            sink?.success(mapOf("type" to "error", "sessionId" to current.id, "message" to message))
        }
        closeLink(current)
    }

    private fun closeLink(current: Link) {
        if (link !== current) return
        link = null
        current.opening?.error("io_failed", "Bluetooth connection closed.", null)
        current.opening = null
        // Closing the socket interrupts a blocked connect, read, or write.
        runCatching { current.socket.close() }
    }

    fun dispose() {
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
        sink?.endOfStream()
        sink = null
        link?.let(::closeLink)
        permissionRequests.forEach { it.error("io_failed", "Bluetooth bridge closed.", null) }
        permissionRequests.clear()
        input.shutdownNow()
        output.shutdown()
    }

    private class Link(
        val id: Long,
        val socket: BluetoothSocket,
        var opening: MethodChannel.Result?,
    )

    private class BridgeFailure(val code: String, override val message: String) : Exception(message)

    private companion object {
        const val PERMISSION_REQUEST = 1
        val SERIAL_PORT_PROFILE = UUID.fromString("00001101-0000-1000-8000-00805f9b34fb")
    }
}
