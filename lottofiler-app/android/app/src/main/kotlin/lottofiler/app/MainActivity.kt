package lottofiler.app

import android.annotation.SuppressLint
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // 개발자 기기 예외 판정용 기종명·Android ID를 Flutter에 전달합니다.
    @SuppressLint("HardwareIds")
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "lottofiler.app/device_identity",
        ).setMethodCallHandler { call, result ->
            if (call.method == "getDeviceIdentity") {
                val androidId = try {
                    Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID)
                } catch (_: Exception) {
                    null
                }
                result.success(
                    mapOf(
                        "model" to Build.MODEL,
                        "androidId" to androidId,
                    ),
                )
            } else {
                result.notImplemented()
            }
        }
    }
}
