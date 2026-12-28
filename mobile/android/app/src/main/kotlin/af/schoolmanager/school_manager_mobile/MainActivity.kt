package af.schoolmanager.school_manager_mobile

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "school/phone")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // د ښوونځي په لیست کې: «Samsung SM-A145F».
                    "name" -> {
                        val maker = Build.MANUFACTURER.replaceFirstChar { it.uppercase() }
                        val model = Build.MODEL
                        result.success(
                            if (model.startsWith(maker, ignoreCase = true)) model else "$maker $model"
                        )
                    }
                    "maker" -> result.success(Build.MANUFACTURER.lowercase())
                    // د بټرۍ لیست — یوه ټولیزه پاڼه، ځانګړې اجازه نه غواړي.
                    "battery" -> result.success(
                        open(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)) ||
                            open(
                                Intent(
                                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                    Uri.fromParts("package", packageName, null)
                                )
                            )
                    )
                    else -> result.notImplemented()
                }
            }
    }

    private fun open(i: Intent): Boolean = try {
        startActivity(i)
        true
    } catch (e: Exception) {
        false
    }
}
