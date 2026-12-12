package cc.skysparkle.matewave

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Native bridges for the app:
 * - "matewave/sound": Lichess' standard board sounds in a SoundPool.
 * - "matewave/storage": the saved game, one JSON string in SharedPreferences.
 * - "matewave/nsd": LAN discovery for two-phone play (same Wi-Fi or one
 *   phone's hotspot). The game socket itself lives in Dart; native code
 *   only advertises/finds the host through Android NSD (mDNS).
 */
class MainActivity : FlutterActivity() {
    private var soundPool: SoundPool? = null
    private val soundIds = mutableMapOf<String, Int>()

    private var nsdChannel: MethodChannel? = null
    private var nsdManager: NsdManager? = null
    private var multicastLock: WifiManager.MulticastLock? = null
    private var registrationListener: NsdManager.RegistrationListener? = null
    private var discoveryListener: NsdManager.DiscoveryListener? = null

    // Android NSD resolves one service at a time (pre-API 34), so
    // found services queue up here.
    private val resolveQueue = ArrayDeque<NsdServiceInfo>()
    private var resolving = false

    private fun sendNsdEvent(args: Map<String, Any?>) {
        runOnUiThread { nsdChannel?.invokeMethod("event", args) }
    }

    private fun acquireMulticastLock() {
        if (multicastLock?.isHeld == true) return
        val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        multicastLock = wifi.createMulticastLock("chesskhalid").apply {
            setReferenceCounted(false)
            acquire()
        }
    }

    private fun releaseMulticastLock() {
        try {
            if (multicastLock?.isHeld == true) multicastLock?.release()
        } catch (e: Exception) {
            // Already released.
        }
        multicastLock = null
    }

    private fun stopNsd() {
        val manager = nsdManager ?: return
        registrationListener?.let {
            try {
                manager.unregisterService(it)
            } catch (e: Exception) {
                // Was not registered.
            }
        }
        registrationListener = null
        discoveryListener?.let {
            try {
                manager.stopServiceDiscovery(it)
            } catch (e: Exception) {
                // Was not discovering.
            }
        }
        discoveryListener = null
        synchronized(resolveQueue) {
            resolveQueue.clear()
            resolving = false
        }
        releaseMulticastLock()
    }

    private fun resolveNext(manager: NsdManager) {
        val next: NsdServiceInfo?
        synchronized(resolveQueue) {
            if (resolving) return
            next = resolveQueue.removeFirstOrNull()
            if (next == null) return
            resolving = true
        }
        @Suppress("DEPRECATION")
        manager.resolveService(next, object : NsdManager.ResolveListener {
            override fun onResolveFailed(serviceInfo: NsdServiceInfo, errorCode: Int) {
                synchronized(resolveQueue) { resolving = false }
                resolveNext(manager)
            }

            override fun onServiceResolved(serviceInfo: NsdServiceInfo) {
                @Suppress("DEPRECATION")
                val host = serviceInfo.host?.hostAddress
                if (host != null) {
                    sendNsdEvent(
                        mapOf(
                            "type" to "found",
                            "name" to serviceInfo.serviceName,
                            "host" to host,
                            "port" to serviceInfo.port
                        )
                    )
                }
                synchronized(resolveQueue) { resolving = false }
                resolveNext(manager)
            }
        })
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
                "premove", "scatter", "tick",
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
                    "saveAppearance" -> {
                        prefs.edit()
                            .putString("appearance", call.arguments as? String)
                            .apply()
                        result.success(null)
                    }
                    "loadAppearance" ->
                        result.success(prefs.getString("appearance", null))
                    "saveSettings" -> {
                        prefs.edit()
                            .putString("settings", call.arguments as? String)
                            .apply()
                        result.success(null)
                    }
                    "loadSettings" ->
                        result.success(prefs.getString("settings", null))
                    "saveSolved" -> {
                        prefs.edit()
                            .putString("solved_puzzles", call.arguments as? String)
                            .apply()
                        result.success(null)
                    }
                    "loadSolved" -> result.success(prefs.getString("solved_puzzles", null))
                    "saveHistory" -> {
                        prefs.edit()
                            .putString("game_history", call.arguments as? String)
                            .apply()
                        result.success(null)
                    }
                    "loadHistory" -> result.success(prefs.getString("game_history", null))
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

        // LAN discovery for two-phone play, "matewave/nsd" channel.
        val manager = getSystemService(Context.NSD_SERVICE) as NsdManager
        nsdManager = manager
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "matewave/nsd")
        nsdChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "register" -> {
                    stopNsd()
                    acquireMulticastLock()
                    val args = call.arguments as? Map<*, *>
                    val info = NsdServiceInfo().apply {
                        serviceName = args?.get("name") as? String ?: "chess.khalid"
                        serviceType = SERVICE_TYPE
                        port = (args?.get("port") as? Int) ?: 47474
                    }
                    val listener = object : NsdManager.RegistrationListener {
                        override fun onServiceRegistered(serviceInfo: NsdServiceInfo) {}
                        override fun onRegistrationFailed(
                            serviceInfo: NsdServiceInfo,
                            errorCode: Int
                        ) {
                        }

                        override fun onServiceUnregistered(serviceInfo: NsdServiceInfo) {}
                        override fun onUnregistrationFailed(
                            serviceInfo: NsdServiceInfo,
                            errorCode: Int
                        ) {
                        }
                    }
                    registrationListener = listener
                    manager.registerService(info, NsdManager.PROTOCOL_DNS_SD, listener)
                    result.success(null)
                }
                "discover" -> {
                    stopNsd()
                    acquireMulticastLock()
                    val listener = object : NsdManager.DiscoveryListener {
                        override fun onDiscoveryStarted(regType: String) {}
                        override fun onServiceFound(serviceInfo: NsdServiceInfo) {
                            if (serviceInfo.serviceType == SERVICE_TYPE) {
                                synchronized(resolveQueue) {
                                    resolveQueue.addLast(serviceInfo)
                                }
                                resolveNext(manager)
                            }
                        }

                        override fun onServiceLost(serviceInfo: NsdServiceInfo) {
                            sendNsdEvent(
                                mapOf(
                                    "type" to "lost",
                                    "name" to serviceInfo.serviceName
                                )
                            )
                        }

                        override fun onDiscoveryStopped(serviceType: String) {}
                        override fun onStartDiscoveryFailed(
                            serviceType: String,
                            errorCode: Int
                        ) {
                        }

                        override fun onStopDiscoveryFailed(
                            serviceType: String,
                            errorCode: Int
                        ) {
                        }
                    }
                    discoveryListener = listener
                    manager.discoverServices(
                        SERVICE_TYPE,
                        NsdManager.PROTOCOL_DNS_SD,
                        listener
                    )
                    result.success(null)
                }
                "stop" -> {
                    stopNsd()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        stopNsd()
        soundPool?.release()
        soundPool = null
        super.onDestroy()
    }

    private companion object {
        const val SERVICE_TYPE = "_chesskhalid._tcp"
    }
}
