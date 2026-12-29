package app.overstimulation.launcher

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Opens what a launch asks for: the installed app, a link inside that app, the phone's own app (dialer, camera...), or the link. */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "overstimulation/open").setMethodCallHandler { call, result ->
            if (call.method != "open") return@setMethodCallHandler result.notImplemented()
            result.success(open(call.argument<String>("url").orEmpty(), call.argument<List<String>>("packages").orEmpty(),
                call.argument<String>("intent"), call.argument<Boolean>("useLink") == true))
        }
    }

    private fun open(url: String, packages: List<String>, intent: String?, useLink: Boolean): Boolean {
        val link = if (url.isEmpty()) null else Intent(if (url.startsWith("mailto:") || url.startsWith("sms:")) Intent.ACTION_SENDTO else Intent.ACTION_VIEW, Uri.parse(url))
        // the link itself matters (a chat, reels, a search): show it inside the app, if the app can
        if (useLink && link != null && packages.any { start(Intent(link).setPackage(it)) }) return true
        if (packages.any { p -> packageManager.getLaunchIntentForPackage(p)?.let(::start) == true }) return true
        if (intent != null && start(if (intent.contains(".category.")) Intent.makeMainSelectorActivity(Intent.ACTION_MAIN, intent) else Intent(intent))) return true
        return link != null && start(link)
    }

    private fun start(intent: Intent): Boolean = try {
        startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: ActivityNotFoundException) {
        false
    } catch (e: SecurityException) { // an app that doesn't let others open that screen
        false
    }
}
