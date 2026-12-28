package com.minhhai.amimate

import android.media.AudioAttributes
import android.media.SoundPool
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pool: SoundPool? = null
    private val sounds = mutableMapOf<String, Int>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "amimate/sound")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "load" -> {
                        load(call.arguments<Map<String, String>>().orEmpty())
                        result.success(null)
                    }
                    "play" -> {
                        sounds[call.arguments<String>()]?.let {
                            pool?.play(it, 1f, 1f, 1, 0, 1f)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** Loại tiếng giao diện: im khi máy để im lặng hoặc rung, không cắt nhạc đang nghe. */
    private fun load(assets: Map<String, String>) {
        pool?.release()
        sounds.clear()
        val newPool = SoundPool.Builder()
            .setMaxStreams(4)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            .build()
        val loader = FlutterInjector.instance().flutterLoader()
        for ((name, asset) in assets) {
            this.assets.openFd(loader.getLookupKeyForAsset(asset)).use {
                sounds[name] = newPool.load(it, 1)
            }
        }
        pool = newPool
    }

    override fun onDestroy() {
        pool?.release()
        pool = null
        super.onDestroy()
    }
}
