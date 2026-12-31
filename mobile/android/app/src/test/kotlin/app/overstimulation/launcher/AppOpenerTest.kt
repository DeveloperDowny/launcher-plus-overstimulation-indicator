package app.overstimulation.launcher

import android.app.Application
import android.content.ComponentName
import android.content.Intent
import android.content.IntentFilter
import android.net.Uri
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import org.robolectric.annotation.SQLiteMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
@GraphicsMode(GraphicsMode.Mode.LEGACY)
@SQLiteMode(SQLiteMode.Mode.LEGACY)
class AppOpenerTest {
    private val app = RuntimeEnvironment.getApplication()
    private val opener = AppOpener(app)

    private fun install(pkg: String, filter: IntentFilter) = ComponentName(pkg, "$pkg.Main").let {
        shadowOf(app.packageManager).run { addActivityIfNotPresent(it); addIntentFilterForActivity(it, filter) }
    }
    private fun launcher(vararg more: String) = IntentFilter(Intent.ACTION_MAIN).apply { addCategory(Intent.CATEGORY_LAUNCHER); addCategory(Intent.CATEGORY_DEFAULT); more.forEach(::addCategory) }
    private fun view(scheme: String, action: String = Intent.ACTION_VIEW, host: String? = null) =
        IntentFilter(action).apply { addCategory(Intent.CATEGORY_DEFAULT); addDataScheme(scheme); host?.let { addDataAuthority(it, null) } }
    private fun started() = shadowOf(app).nextStartedActivity

    @Before fun strict() {
        shadowOf(app).checkActivities(true) // like a phone: starting what isn't installed throws
        install("browser", view("https"))
    }

    @Test fun `an installed app opens itself, not its website`() {
        install("com.reddit.frontpage", launcher())
        assertTrue(opener.open("https://www.reddit.com/", listOf("com.reddit.frontpage"), null, false))
        started().run { assertEquals("com.reddit.frontpage", component?.packageName); assertNull(data); assertTrue(flags and Intent.FLAG_ACTIVITY_NEW_TASK != 0) }
    }

    @Test fun `an app that is not installed opens its link`() {
        assertTrue(opener.open("https://www.reddit.com/", listOf("com.reddit.frontpage"), null, false))
        started().run { assertEquals(Uri.parse("https://www.reddit.com/"), data); assertNull(`package`) }
    }

    @Test fun `a link that matters opens inside the app`() {
        install("com.instagram.android", launcher()); install("com.instagram.android", view("https", host = "www.instagram.com"))
        assertTrue(opener.open("https://www.instagram.com/reels/", listOf("com.instagram.android"), null, true))
        started().run { assertEquals("com.instagram.android", `package`); assertEquals("/reels/", data?.path) }
    }

    @Test fun `an app that cannot show the link is still opened`() {
        install("some.app", launcher())
        assertTrue(opener.open("https://example.com/x", listOf("missing.app", "some.app"), null, true))
        assertEquals("some.app", started().component?.packageName)
    }

    @Test fun `the phone's own apps`() {
        install("dialer", IntentFilter(Intent.ACTION_DIAL).apply { addCategory(Intent.CATEGORY_DEFAULT) })
        assertTrue(opener.open("", emptyList(), Intent.ACTION_DIAL, false))
        assertEquals(Intent.ACTION_DIAL, started().action)
        install("mail", view("mailto", Intent.ACTION_SENDTO))
        assertTrue(opener.open("mailto:", emptyList(), null, false))
        assertEquals(Intent.ACTION_SENDTO, started().action)
    }

    @Test fun `nothing can open it`() {
        assertFalse(opener.open("weird:thing", listOf("missing.app"), "android.intent.action.NOPE", true))
        assertFalse(opener.open("", emptyList(), null, false))
        assertNull(started())
    }
}
