package cc.skysparkle.matewave

import android.Manifest
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.SoundPool
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.google.android.gms.nearby.Nearby
import com.google.android.gms.nearby.connection.AdvertisingOptions
import com.google.android.gms.nearby.connection.ConnectionInfo
import com.google.android.gms.nearby.connection.ConnectionLifecycleCallback
import com.google.android.gms.nearby.connection.ConnectionResolution
import com.google.android.gms.nearby.connection.ConnectionsClient
import com.google.android.gms.nearby.connection.ConnectionsStatusCodes
import com.google.android.gms.nearby.connection.DiscoveredEndpointInfo
import com.google.android.gms.nearby.connection.DiscoveryOptions
import com.google.android.gms.nearby.connection.EndpointDiscoveryCallback
import com.google.android.gms.nearby.connection.Payload
import com.google.android.gms.nearby.connection.PayloadCallback
import com.google.android.gms.nearby.connection.PayloadTransferUpdate
import com.google.android.gms.nearby.connection.Strategy
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Native bridges for the app:
 * - "matewave/sound": Lichess' standard board sounds in a SoundPool.
 * - "matewave/storage": the saved game, one JSON string in SharedPreferences.
 * - "matewave/nearby": two-phone play over Nearby Connections (Bluetooth +
 *   Wi-Fi Direct), fully offline. Moves travel as plain-text payloads.
 */
class MainActivity : FlutterActivity() {
    private var soundPool: SoundPool? = null
    private val soundIds = mutableMapOf<String, Int>()

    private var nearbyChannel: MethodChannel? = null
    private var connectionsClient: ConnectionsClient? = null
    private var connectedEndpointId: String? = null
    private var localName: String = "Matewave"
    private var pendingPermissionResult: MethodChannel.Result? = null

    private fun sendEvent(
        type: String,
        id: String? = null,
        name: String? = null,
        text: String? = null
    ) {
        val args = mutableMapOf<String, Any?>("type" to type)
        if (id != null) args["id"] = id
        if (name != null) args["name"] = name
        if (text != null) args["text"] = text
        nearbyChannel?.invokeMethod("event", args)
    }

    private val payloadCallback = object : PayloadCallback() {
        override fun onPayloadReceived(endpointId: String, payload: Payload) {
            if (payload.type == Payload.Type.BYTES) {
                payload.asBytes()?.let {
                    sendEvent("payload", id = endpointId, text = String(it, Charsets.UTF_8))
                }
            }
        }

        override fun onPayloadTransferUpdate(
            endpointId: String,
            update: PayloadTransferUpdate
        ) {
        }
    }

    private val lifecycleCallback = object : ConnectionLifecycleCallback() {
        override fun onConnectionInitiated(endpointId: String, info: ConnectionInfo) {
            // Two friends side by side: accept automatically, no codes.
            connectionsClient?.acceptConnection(endpointId, payloadCallback)
            sendEvent("initiated", id = endpointId, name = info.endpointName)
        }

        override fun onConnectionResult(endpointId: String, result: ConnectionResolution) {
            if (result.status.statusCode == ConnectionsStatusCodes.STATUS_OK) {
                connectedEndpointId = endpointId
                sendEvent("connected", id = endpointId)
            }
        }

        override fun onDisconnected(endpointId: String) {
            if (connectedEndpointId == endpointId) {
                connectedEndpointId = null
            }
            sendEvent("disconnected", id = endpointId)
        }
    }

    private val discoveryCallback = object : EndpointDiscoveryCallback() {
        override fun onEndpointFound(endpointId: String, info: DiscoveredEndpointInfo) {
            sendEvent("found", id = endpointId, name = info.endpointName)
        }

        override fun onEndpointLost(endpointId: String) {
            sendEvent("lost", id = endpointId)
        }
    }

    private fun requiredPermissions(): Array<String> {
        val perms = mutableListOf<String>()
        when {
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU -> {
                perms += Manifest.permission.BLUETOOTH_SCAN
                perms += Manifest.permission.BLUETOOTH_ADVERTISE
                perms += Manifest.permission.BLUETOOTH_CONNECT
                perms += Manifest.permission.NEARBY_WIFI_DEVICES
            }
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.S -> {
                perms += Manifest.permission.BLUETOOTH_SCAN
                perms += Manifest.permission.BLUETOOTH_ADVERTISE
                perms += Manifest.permission.BLUETOOTH_CONNECT
                perms += Manifest.permission.ACCESS_FINE_LOCATION
            }
            else -> perms += Manifest.permission.ACCESS_FINE_LOCATION
        }
        return perms.toTypedArray()
    }

    private fun ensurePermissions(result: MethodChannel.Result) {
        val missing = requiredPermissions().filter {
            ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED
        }
        if (missing.isEmpty()) {
            result.success(true)
            return
        }
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(this, missing.toTypedArray(), REQ_NEARBY)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_NEARBY) {
            val ok = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pendingPermissionResult?.success(ok)
            pendingPermissionResult = null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_GAME)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val pool = SoundPool.Builder()
            .setMaxStreams(4)
            .setAudioAttributes(attributes)
            .build()
        soundPool = pool
        for (name in listOf(
                "move", "capture", "check", "win", "lose", "draw",
                "puzzle-correct", "puzzle-wrong", "illegal", "castle",
                "premove", "scatter",
            )) {
            assets.openFd("sounds/$name.mp3").use { fd ->
                soundIds[name] = pool.load(fd, 1)
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "matewave/sound")
            .setMethodCallHandler { call, result ->
                if (call.method == "play") {
                    val id = soundIds[call.arguments as? String]
                    if (id != null) {
                        pool.play(id, 1f, 1f, 1, 0, 1f)
                    }
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }

        // Saved-game storage for the "matewave/storage" channel: one JSON
        // string in SharedPreferences, fully offline.
        val prefs = getSharedPreferences("matewave", MODE_PRIVATE)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "matewave/storage")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "save" -> {
                        prefs.edit()
                            .putString("saved_game", call.arguments as? String)
                            .apply()
                        result.success(null)
                    }
                    "load" -> result.success(prefs.getString("saved_game", null))
                    "clear" -> {
                        prefs.edit().remove("saved_game").apply()
                        result.success(null)
                    }
                    "saveLang" -> {
                        prefs.edit()
                            .putString("ui_lang", call.arguments as? String)
                            .apply()
                        result.success(null)
                    }
                    "loadLang" -> result.success(prefs.getString("ui_lang", null))
                    "saveSolved" -> {
                        prefs.edit()
                            .putString("solved_puzzles", call.arguments as? String)
                            .apply()
                        result.success(null)
                    }
                    "loadSolved" -> result.success(prefs.getString("solved_puzzles", null))
                    else -> result.notImplemented()
                }
            }

        // Stockfish engine location for the "matewave/engine" channel:
        // the bundled binary rides as a native library so Android
        // extracts it to a path the app may execute.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "matewave/engine")
            .setMethodCallHandler { call, result ->
                if (call.method == "enginePath") {
                    val lib = java.io.File(applicationInfo.nativeLibraryDir, "libstockfish.so")
                    result.success(lib.absolutePath)
                } else {
                    result.notImplemented()
                }
            }

        // Two-phone play for the "matewave/nearby" channel.
        val client = Nearby.getConnectionsClient(this)
        connectionsClient = client
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "matewave/nearby")
        nearbyChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "ensurePermissions" -> ensurePermissions(result)
                "startHost" -> {
                    localName = call.arguments as? String ?: "Matewave"
                    client.startAdvertising(
                        localName,
                        SERVICE_ID,
                        lifecycleCallback,
                        AdvertisingOptions.Builder()
                            .setStrategy(Strategy.P2P_STAR)
                            .build()
                    ).addOnSuccessListener { result.success(null) }
                        .addOnFailureListener { e ->
                            result.error("advertise_failed", e.message, null)
                        }
                }
                "startJoin" -> {
                    localName = call.arguments as? String ?: "Matewave"
                    client.startDiscovery(
                        SERVICE_ID,
                        discoveryCallback,
                        DiscoveryOptions.Builder()
                            .setStrategy(Strategy.P2P_STAR)
                            .build()
                    ).addOnSuccessListener { result.success(null) }
                        .addOnFailureListener { e ->
                            result.error("discovery_failed", e.message, null)
                        }
                }
                "connect" -> {
                    val id = call.arguments as? String
                    if (id == null) {
                        result.error("bad_args", "endpoint id missing", null)
                    } else {
                        client.requestConnection(localName, id, lifecycleCallback)
                            .addOnSuccessListener { result.success(null) }
                            .addOnFailureListener { e ->
                                result.error("connect_failed", e.message, null)
                            }
                    }
                }
                "send" -> {
                    val text = call.arguments as? String
                    val target = connectedEndpointId
                    if (text != null && target != null) {
                        client.sendPayload(
                            target,
                            Payload.fromBytes(text.toByteArray(Charsets.UTF_8))
                        )
                    }
                    result.success(null)
                }
                "stopSearch" -> {
                    client.stopAdvertising()
                    client.stopDiscovery()
                    result.success(null)
                }
                "stopAll" -> {
                    client.stopAdvertising()
                    client.stopDiscovery()
                    client.stopAllEndpoints()
                    connectedEndpointId = null
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        try {
            connectionsClient?.stopAllEndpoints()
        } catch (e: Exception) {
            // Already gone.
        }
        soundPool?.release()
        soundPool = null
        super.onDestroy()
    }

    private companion object {
        const val SERVICE_ID = "cc.skysparkle.matewave"
        const val REQ_NEARBY = 4471
    }
}
