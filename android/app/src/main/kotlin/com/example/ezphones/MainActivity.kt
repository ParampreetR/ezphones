package com.example.ezphones

import android.Manifest
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.UUID
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val bluetoothWorker = Executors.newSingleThreadExecutor()
    private var socket: BluetoothSocket? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ezphones/probe")

        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "openBluetoothSettings" -> {
                        startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
                        result.success(null)
                    }
                    "open" -> openSocket(result)
                    "write" -> {
                        val current = checkNotNull(socket) { "Open the probe first." }
                        val bytes = call.arguments as? ByteArray
                            ?: return@setMethodCallHandler result.error(
                                "invalid_bytes", "Expected a byte array.", null
                            )
                        runIo(result, "write") {
                            current.outputStream.write(bytes)
                            null
                        }
                    }
                    "read" -> {
                        val current = checkNotNull(socket) { "Open the probe first." }
                        runIo(result, "read") {
                            // Forward exactly the bytes read. Dart assembles the reply.
                            val buffer = ByteArray(1024)
                            val count = current.inputStream.read(buffer)
                            check(count > 0) { "The earbuds closed the connection." }
                            buffer.copyOf(count)
                        }
                    }
                    "close" -> {
                        // Close directly so it can interrupt a read on the worker.
                        closeSocket()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: SecurityException) {
                result.error("permission", "Allow Nearby devices in Android Settings.", null)
            } catch (error: IllegalStateException) {
                result.error("probe", error.message, null)
            } catch (error: IOException) {
                result.error("open", "Could not create the Bluetooth socket.", null)
            }
        }
    }

    private fun openSocket(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT), 1)
            result.error("permission", "Allow Nearby devices and tap Read battery again.", null)
            return
        }

        check(socket == null) { "A probe is already open." }
        val adapter = getSystemService(BluetoothManager::class.java)?.adapter
            ?: error("This phone has no Bluetooth adapter.")
        check(adapter.isEnabled) { "Turn Bluetooth on in Android Settings." }

        // This probe uses the phone's existing pairing.
        val pairedEarbuds = adapter.bondedDevices.filter { device ->
            device.name.equals("realme Buds Air 5", ignoreCase = true)
        }
        check(pairedEarbuds.size == 1) {
            "Pair one device named realme Buds Air 5 in Android Settings."
        }

        val serialPortService = UUID.fromString("00001101-0000-1000-8000-00805f9b34fb")
        val newSocket = pairedEarbuds.single().createRfcommSocketToServiceRecord(serialPortService)
        // Keep the socket available to close while connect() is still waiting.
        socket = newSocket
        runIo(result, "connect") {
            newSocket.connect()
            null
        }
    }

    private fun runIo(result: MethodChannel.Result, operation: String, work: () -> Any?) {
        // Socket operations can block. Keep them off Android's UI thread.
        bluetoothWorker.execute {
            try {
                val value = work()
                runOnUiThread { result.success(value) }
            } catch (error: Exception) {
                runOnUiThread {
                    val message = when (error) {
                        is SecurityException -> "Allow Nearby devices in Android Settings."
                        is IllegalStateException -> error.message
                        else -> "Bluetooth $operation failed. Check that the earbuds are awake and nearby."
                    }
                    result.error(operation, message, null)
                }
            }
        }
    }

    private fun closeSocket() {
        val old = socket
        socket = null
        runCatching { old?.close() }
    }

    override fun onDestroy() {
        closeSocket()
        bluetoothWorker.shutdownNow()
        super.onDestroy()
    }
}
