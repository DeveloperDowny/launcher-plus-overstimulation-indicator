package app.overstimulation.launcher

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "overstimulation/open").setMethodCallHandler { call, result ->
            if (call.method != "open") return@setMethodCallHandler result.notImplemented()
            result.success(AppOpener(this).open(call.argument<String>("url").orEmpty(), call.argument<List<String>>("packages").orEmpty(),
                call.argument<String>("intent"), call.argument<Boolean>("useLink") == true))
        }
    }
}
