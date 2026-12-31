package app.overstimulation.launcher

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri

/** Opens what a launch asks for: the installed app, a link inside that app, the phone's own app (dialer, camera...), or the link. */
class AppOpener(private val context: Context) {
    fun open(url: String, packages: List<String>, intent: String?, useLink: Boolean): Boolean {
        val link = if (url.isEmpty()) null else Intent(if (url.startsWith("mailto:") || url.startsWith("sms:")) Intent.ACTION_SENDTO else Intent.ACTION_VIEW, Uri.parse(url))
        // the link itself matters (a chat, reels, a search): show it inside the app, if the app can
        if (useLink && link != null && packages.any { start(Intent(link).setPackage(it)) }) return true
        if (packages.any { p -> context.packageManager.getLaunchIntentForPackage(p)?.let(::start) == true }) return true
        if (intent != null && start(if (intent.contains(".category.")) Intent.makeMainSelectorActivity(Intent.ACTION_MAIN, intent) else Intent(intent))) return true
        return link != null && start(link)
    }

    private fun start(intent: Intent): Boolean = try {
        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: ActivityNotFoundException) {
        false
    } catch (e: SecurityException) { // an app that doesn't let others open that screen
        false
    }
}
