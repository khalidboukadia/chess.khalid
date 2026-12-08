package cc.skysparkle.matewave

import android.media.AudioAttributes
import android.media.SoundPool
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Hosts the board sounds (Lichess' standard set, bundled in
 * assets/sounds) in a SoundPool and plays them on request from Dart
 * over the "matewave/sound" channel.
 */
class MainActivity : FlutterActivity() {
    private var soundPool: SoundPool? = null
    private val soundIds = mutableMapOf<String, Int>()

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
        for (name in listOf("move", "capture", "end")) {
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
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        soundPool?.release()
        soundPool = null
        super.onDestroy()
    }
}
