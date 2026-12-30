// SPDX-License-Identifier: GPL-3.0-or-later
package app.cartouche.android

import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.graphics.Color
import android.graphics.ImageDecoder
import android.graphics.drawable.ColorDrawable
import android.net.Uri
import android.os.Looper
import android.provider.DocumentsContract
import app.cartouche.android.art.OwnPictures
import app.cartouche.android.art.png
import app.cartouche.android.server.DirectoryDocuments
import app.cartouche.android.server.installDirectory
import app.cartouche.android.storage.AUTHORITY
import app.cartouche.android.storage.LibraryStore
import app.cartouche.android.storage.fileRow
import app.cartouche.android.storage.installDocuments
import app.cartouche.android.storage.rows
import app.cartouche.core.FileName
import app.cartouche.core.library.AppEntry
import app.cartouche.core.library.Arriving
import app.cartouche.core.library.Disc
import app.cartouche.core.library.Library
import app.cartouche.core.library.ListedFile
import app.cartouche.core.library.PlatformSetup
import app.cartouche.core.library.apps
import app.cartouche.core.library.game
import app.cartouche.core.platforms.PlatformId
import app.cartouche.core.platforms.definition
import app.cartouche.core.platforms.playerJson
import app.cartouche.core.server.Arrival
import app.cartouche.core.server.Downloads
import app.cartouche.core.server.LandedFile
import app.cartouche.core.server.ServerKey
import app.cartouche.core.server.Stage
import app.cartouche.core.server.TransferBook
import app.cartouche.core.server.TransferBookFormat
import app.cartouche.core.settings.Setting
import app.cartouche.core.settings.Settings
import app.cartouche.core.settings.SettingsFormat
import app.cartouche.core.settings.settings
import app.cartouche.core.uri
import arrow.core.None
import arrow.core.Some
import arrow.core.nonEmptyListOf
import io.kotest.assertions.arrow.core.shouldBeRight
import io.kotest.assertions.withClue
import io.kotest.matchers.collections.shouldBeEmpty
import io.kotest.matchers.collections.shouldNotContain
import io.kotest.matchers.nulls.shouldBeNull
import io.kotest.matchers.nulls.shouldNotBeNull
import io.kotest.matchers.shouldBe
import io.kotest.matchers.string.shouldContain
import io.kotest.property.Arb
import io.kotest.property.arbitrary.string
import io.kotest.property.checkAll
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runCurrent
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import org.godotengine.godot.Dictionary
import org.godotengine.godot.Godot
import org.godotengine.godot.GodotHost
import org.godotengine.godot.GodotRenderView
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.lang.reflect.Proxy
import java.nio.ByteBuffer
import java.util.concurrent.Executor

/** The plugin's operations, answered on the test's scheduler, read back from the files they write. */
@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class CartouchePluginTest {
    private val context = RuntimeEnvironment.getApplication()

    /** The plugin, its catalog loaded as Godot starts unless [cold], as when the app comes to the screen first. */
    private inner class Plugin(private val coming: Array<String> = arrayOf(), cold: Boolean = false) {
        val scope = TestScope(StandardTestDispatcher())

        // Godot's instance, made once, keeps the context of the first test: the plugin's files are there.
        private val godot = Godot.getInstance(context)
        val files: File = godot.context.filesDir
        val cache: File = godot.context.cacheDir

        // Every answer the plugin hands Godot, read back as JSON: the render thread's queue is where its signals go.
        val answers = mutableListOf<JsonObject>()
        private var requests = 0
        private val scheduled = StandardTestDispatcher(scope.testScheduler)

        // Planning never runs: no art is looked for, and nothing reaches the network.
        val plugin =
            CartouchePlugin(
                godot,
                Threads(scope, scheduled, Executor { }.asCoroutineDispatcher(), scheduled, Dispatchers.IO, scheduled, scheduled),
            )

        init {
            godot.renderView = queueReadingAnswers()
            // Godot registers the signals natively at start; here they are put where emitting looks them up.
            @Suppress("UNCHECKED_CAST")
            val registered =
                GodotPlugin::class.java
                    .getDeclaredField("registeredSignals")
                    .apply {
                        isAccessible = true
                    }.get(plugin) as MutableMap<String, SignalInfo>
            plugin.pluginSignals.forEach { registered[it.name] = it }
            files.listFiles().orEmpty().forEach { it.deleteRecursively() }
            LibraryStore(File(files, "library.json")).save(Library(games = listOf(game("Okage")))).shouldBeRight()
            if (!cold) loadCatalog()
        }

        fun loadCatalog() {
            val definitions = Dictionary().apply { definition(playerJson("p")).let { put(it.name, it.text) } }
            val profile = """{"media": "dvd", "medium": {"default": "ps2_dvd"}, "minimumGameBytes": 1}"""
            plugin.loadCatalog(definitions, """{"ps2": $profile}""", "", "", "{}", arrayOf("ps2"), coming)
        }

        fun settings(): Settings = File(files, "settings.json").let {
            if (it.exists()) SettingsFormat.decode(it.readText()).shouldBeRight() else Settings()
        }

        fun backdrop() = Json.parseToJsonElement(plugin.backdrop()).jsonObject

        /** The answer to the call [ask] makes with a fresh request id. */
        fun answerTo(ask: (Int) -> Unit): JsonObject {
            val id = ++requests
            ask(id)
            // A step on the main thread (a launch's start) runs in between.
            scope.runCurrent()
            shadowOf(Looper.getMainLooper()).idle()
            scope.runCurrent()
            return answers.last { it.getValue("request_id").jsonPrimitive.int == id }
        }

        // A signal's arguments are the lambda's captured array: its first one is the text Godot receives.
        private fun queueReadingAnswers(): GodotRenderView =
            Proxy.newProxyInstance(GodotRenderView::class.java.classLoader, arrayOf(GodotRenderView::class.java)) { _, method, args ->
                check(method.name == "queueOnRenderThread") { "The plugin used ${method.name}" }
                val event = args.single()
                val captured = event.javaClass.declaredFields.map { it.apply { isAccessible = true }.get(event) }
                val signal = captured.filterIsInstance<Array<*>>()
                // The server's signals make their text on the render thread: run there, they emit it.
                if (signal.isEmpty()) (event as Runnable).run()
                signal.forEach { answers += Json.parseToJsonElement(it.single() as String).jsonObject }
                null
            } as GodotRenderView

        /** Godot hosted by [activity], as in the app: the plugin starts activities from it. */
        fun hostedBy(activity: Activity) {
            val host =
                Proxy.newProxyInstance(GodotHost::class.java.classLoader, arrayOf(GodotHost::class.java)) { _, method, _ ->
                    when (method.name) {
                        "getActivity" -> activity
                        "getGodot" -> godot
                        else -> null
                    }
                } as GodotHost
            primaryHost.set(godot, host)
        }

        private val primaryHost = Godot::class.java.getDeclaredField("primaryHost").apply { isAccessible = true }

        fun done() {
            scope.runCurrent()
            scope.cancel()
            godot.renderView = null
            primaryHost.set(godot, null)
        }
    }

    private fun JsonObject.text(key: String) = getValue(key).jsonPrimitive.content

    @Test
    fun `INV-15 any setting saved is stored and drawn from at the next start, and a value it does not take changes nothing`() =
        runBlocking<Unit> {
            val h = Plugin()
            var request = 0

            fun save(setting: Setting, written: String) {
                h.plugin.saveSetting(++request, setting.key, written)
                h.scope.runCurrent()
            }
            checkAll(20, settings, Arb.string(0..6)) { wanted, junk ->
                Setting.all.forEach { setting ->
                    setting.valueIn(wanted).onSome { value ->
                        val before = h.settings()
                        save(setting, value.written)
                        h.settings() shouldBe setting.change(before, value.written).shouldBeRight()
                    }
                    val kept = h.settings()
                    if (setting.change(kept, junk).isLeft()) {
                        save(setting, junk)
                        h.settings() shouldBe kept
                    }
                }
                h.backdrop() shouldBe Json.parseToJsonElement(jsonOf(h.settings().sentBackdrop())).jsonObject
            }
            h.done()
        }

    @Test
    fun `a console whose model the app names coming is not added, and one ready is`() {
        val setup =
            Dictionary().apply {
                put("disc_grouping", "grouped")
                put("folder_depth", "subfolders")
            }
        for ((coming, added) in listOf(arrayOf("ps2_slim") to false, arrayOf("ps2_fat") to true)) {
            val h = Plugin(coming)
            h.plugin.setUpPlatform(1, "ps2", setup)
            h.scope.runCurrent()
            val store = LibraryStore(File(h.files, "library.json"))
            (PlatformId("ps2") in store.load().shouldBeRight().library.setups) shouldBe added
            h.done()
        }
    }

    @Test
    fun `INV-15 a console is placed once asked, kept after a restart, and a gap out of range changes nothing`() {
        val h = Plugin()
        val store = LibraryStore(File(h.files, "library.json"))
        store.save(store.load().shouldBeRight().library.withSetup(PlatformId("ps2"), PlatformSetup())).shouldBeRight()
        h.plugin.placeConsole(1, "ps2", 5)
        h.scope.runCurrent()
        store.load().shouldBeRight().library.consoleOrder.shouldBeEmpty()
        h.plugin.placeConsole(2, "ps2", 0)
        h.scope.runCurrent()
        store.load().shouldBeRight().library.consoleOrder shouldBe listOf(PlatformId("ps2"))
        h.done()
    }

    /** Calls that write the library, each as Godot makes it; the game and the console exist in the library already. */
    private fun Plugin.writingCalls(): List<Pair<String, (Int) -> Unit>> {
        val okage = "ps2/Okage"
        val setup =
            Dictionary().apply {
                put("disc_grouping", "grouped")
                put("folder_depth", "subfolders")
            }
        return listOf(
            "setUpPlatform" to { id -> plugin.setUpPlatform(id, "ps2", setup) },
            "renameGame" to { id -> plugin.renameGame(id, okage, "Okage, a shadow king") },
            "orderConsoles" to { id -> plugin.orderConsoles(id, arrayOf("ps2")) },
            "placeConsole" to { id -> plugin.placeConsole(id, "ps2", 0) },
            "removePlatform" to { id -> plugin.removePlatform(id, "ps2") },
        )
    }

    private fun Plugin.revisionTold(answer: JsonObject): Int = answer.getValue("revision").jsonPrimitive.int

    @Test
    fun `every call that writes the library answers the revision after its write`() {
        val h = Plugin()
        var told = h.revisionTold(h.answerTo(h.plugin::currentLibrary))
        for ((name, call) in h.writingCalls()) {
            val answer = h.answerTo(call)
            "$name ok" to answer.getValue("ok").jsonPrimitive.content shouldBe ("$name ok" to "true")
            "$name revision" to h.revisionTold(answer) shouldBe ("$name revision" to told + 1)
            told += 1
        }
        h.done()
    }

    @Test
    fun `a library file that cannot be read is answered empty with why, once, and kept aside`() {
        val h = Plugin()
        File(h.files, "library.json").writeText("{\"version\": 2, \"libr")
        val answer = h.answerTo(h.plugin::library)
        withClue(answer.toString()) { answer.getValue("load_problem").jsonPrimitive.content shouldContain "cannot be read" }
        answer.getValue("library").jsonObject.getValue("games").jsonArray.shouldBeEmpty()
        h.files.list().orEmpty().filter { it.startsWith("library.json.unreadable-") }.size shouldBe 1
        h.answerTo(h.plugin::currentLibrary).keys shouldNotContain "load_problem"
        h.done()
    }

    /** Without the revision, Godot would show a re-read's older library over the label just kept. */
    @Test
    fun `keeping an own label answers the revision after its write`() {
        val h = Plugin()
        val told = h.revisionTold(h.answerTo(h.plugin::currentLibrary))
        OwnPictures(File(h.cache, "own-label")).keep(ImageDecoder.createSource(ByteBuffer.wrap(png(400, 200)))).shouldBeRight()
        val answer = h.answerTo { h.plugin.keepOwnLabel(it, "ps2/Okage", 1.0, 0.5, 0.5, 1.0) }
        withClue(answer.toString()) { answer.getValue("ok").jsonPrimitive.content shouldBe "true" }
        h.revisionTold(answer) shouldBe told + 1
        h.done()
    }

    @Test
    fun `coming to the screen reads and deletes nothing of the art on the main thread before any art is asked`() {
        val h = Plugin()
        val left = File(File(h.files, "art/downloads").apply { mkdirs() }, "image.part")
        left.writeText("a download a stopped process left")
        h.plugin.onMainResume()
        h.plugin.onMainPause()
        h.plugin.onMainResume()
        left.exists() shouldBe true
        h.done()
    }

    @Test
    fun `INV-21 a launch whose start comes after the user left Cartouche starts nothing and is told too late`() {
        val h = Plugin()
        installDocuments(document = { rows(fileRow(it)) }) { rows() }
        val file = ListedFile(FileName("Okage.chd"), uri("content://$AUTHORITY/tree/root/document/root%2FOkage.chd"), None, Some(1L))
        LibraryStore(File(h.files, "library.json"))
            .save(Library(games = listOf(game("Okage", discs = nonEmptyListOf(Disc(None, file))))))
            .shouldBeRight()
        val definitions =
            Dictionary().apply {
                definition(playerJson("p", "-a android.intent.action.VIEW -d {file.uri}")).let { put(it.name, it.text) }
            }
        h.plugin.loadCatalog(
            definitions,
            """{"ps2": {"media": "dvd", "medium": {"default": "ps2_dvd"}, "minimumGameBytes": 1}}""",
            "",
            "",
            "{}",
            arrayOf("ps2"),
            arrayOf(),
        )
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        h.hostedBy(activity)
        val request =
            Dictionary().apply {
                put("game_id", "ps2/Okage")
                put("within_ms", 60_000)
            }
        // Asked while on screen, the game starts.
        h.answerTo { h.plugin.launchGame(it, request) }.text("ok") shouldBe "true"
        shadowOf(activity).nextStartedActivity.shouldNotBeNull()
        h.plugin.onMainResume()
        // Asked, then Home pressed before the library thread gets to it.
        val late =
            h.answerTo {
                h.plugin.launchGame(it, request)
                h.plugin.onMainPause()
            }
        late.text("code") shouldBe "too_late"
        shadowOf(activity).nextStartedActivity.shouldBeNull()
        h.done()
    }

    @Test
    fun `a game downloaded whose file the player deleted is told only on the server as soon as its shelf opens`() {
        val h = Plugin()
        val key = ServerKey(PlatformId("ps2"), 7)
        val name = FileName("Okage (Europe).iso")
        val folder = File(h.cache, "ps2-folder").apply { deleteRecursively() }
        installDirectory(folder)
        val ready = File(folder, Arriving.nameOf(name).value).apply { writeText("whole") }
        val document = DocumentsContract.buildDocumentUriUsingTree(Uri.parse(DirectoryDocuments.TREE.value), ready.name)
        val arrival = Arrival(key, DirectoryDocuments.TREE, landed = listOf(LandedFile(name, uri(document.toString()), Stage.CHECKED)))
        val book = TransferBook.of(Downloads().askAll(listOf(key)).arrived(key), listOf(arrival), emptyList(), None, emptyMap())
        File(h.files, "remote/transfers.json").apply { parentFile?.mkdirs() }.writeText(TransferBookFormat.encode(book))

        fun told(): List<Long> = h.answers
            .last {
                "games" in it
            }.getValue("games")
            .jsonArray
            .map { it.jsonObject.getValue("id").jsonPrimitive.long }
        h.plugin.serverShelfOpened("ps2")
        h.scope.runCurrent()
        Json.parseToJsonElement(h.plugin.serverDownloads()).jsonObject.getValue("games").jsonArray.size shouldBe 1
        ready.delete()
        h.plugin.serverShelfOpened("ps2")
        h.scope.runCurrent()
        told().shouldBeEmpty()
        h.done()
    }

    @Test
    fun `a download the app's end cut goes on at a cold start, where the app comes to the screen before the catalog loads`() {
        val h = Plugin(cold = true)
        val key = ServerKey(PlatformId("ps2"), 7)
        val book =
            TransferBook.of(
                Downloads().askAll(listOf(key)),
                listOf(Arrival(key, DirectoryDocuments.TREE)),
                emptyList(),
                None,
                emptyMap(),
            )
        File(h.files, "remote/transfers.json").apply { parentFile?.mkdirs() }.writeText(TransferBookFormat.encode(book))

        fun state() = Json.parseToJsonElement(h.plugin.serverDownloads()).jsonObject.getValue("games").jsonArray.single().jsonObject

        h.plugin.onMainResume()
        h.scope.runCurrent()
        h.loadCatalog()
        h.scope.runCurrent()
        // Its worker ran: no server paired here, so it failed, as a download that could not reach its server.
        state().text("state") shouldBe "failed"
        h.done()
    }

    private val player = ComponentName("org.example.player", "org.example.player.Main")

    /** An app of the home screen, its icon one colour. */
    private fun install(app: ComponentName, icon: Int) {
        val packages = shadowOf(context.packageManager)
        packages.installPackage(
            PackageInfo().apply {
                packageName = app.packageName
                applicationInfo =
                    ApplicationInfo().apply {
                        packageName = app.packageName
                        enabled = true
                        nonLocalizedLabel = app.packageName.substringAfterLast('.')
                    }
            },
        )
        packages.addActivityIfNotPresent(app)
        packages.addIntentFilterForActivity(app, IntentFilter(Intent.ACTION_MAIN).apply { addCategory(Intent.CATEGORY_LAUNCHER) })
        packages.addActivityIcon(app, ColorDrawable(icon))
    }

    private fun JsonObject.items(key: String) = getValue(key).jsonArray.map { it.jsonObject }

    /** The plugin, the Android console on its library. */
    private fun withAndroid() = Plugin().apply {
        val store = LibraryStore(File(files, "library.json"))
        store.save(Library().withSetup(AppEntry.PLATFORM, PlatformSetup())).shouldBeRight()
    }

    private fun Plugin.offered() =
        answerTo { plugin.installedApps(it) }.items("apps").single { it.text("component") == player.flattenToString() }

    private fun shortcut(arguments: String, name: String = "Night radio") = Dictionary().apply {
        put("name", name)
        put("component", player.flattenToString())
        put("arguments", arguments)
    }

    @Test
    fun `an app put on the Android console is offered as chosen, shows its icon, and stays after a restart`() {
        install(player, Color.RED)
        val h = withAndroid()
        val before = h.offered()
        before.text("chosen") shouldBe "false"
        File(before.text("icon")).exists() shouldBe true
        val chosen = h.answerTo { h.plugin.chooseApps(it, arrayOf(player.flattenToString())) }
        withClue(chosen) { chosen.text("ok") shouldBe "true" }
        chosen.items("art").size shouldBe 1
        h.offered().text("chosen") shouldBe "true"
        val kept = LibraryStore(File(h.files, "library.json")).load().shouldBeRight().library
        kept.apps.map { (game, _) -> game.title } shouldBe listOf("player")
        h.done()
    }

    @Test
    fun `an app the device does not have is not put on the console, one on it that is gone is still listed`() {
        install(player, Color.RED)
        val h = withAndroid()
        h.answerTo { h.plugin.chooseApps(it, arrayOf("org.example.absent/.Main")) }.text("code") shouldBe "not_installed"
        h.answerTo { h.plugin.chooseApps(it, arrayOf(player.flattenToString())) }.text("ok") shouldBe "true"
        shadowOf(context.packageManager).removePackage(player.packageName)
        shadowOf(context.packageManager).removeActivity(player)
        val gone = h.answerTo { h.plugin.installedApps(it) }.items("apps").single()
        gone.text("name") shouldBe "player"
        gone.text("installed") shouldBe "false"
        h.done()
    }

    @Test
    fun `a shortcut starts its app with its arguments, and an app starts as from the home screen`() {
        install(player, Color.RED)
        val h = withAndroid()
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        h.hostedBy(activity)
        h.answerTo { h.plugin.saveShortcut(it, shortcut("--es mode night --ez loud true")) }.text("ok") shouldBe "true"
        h.answerTo { h.plugin.chooseApps(it, arrayOf(player.flattenToString())) }.text("ok") shouldBe "true"

        fun launched(game: String): Intent {
            val request =
                Dictionary().apply {
                    put("game_id", game)
                    put("within_ms", 60_000)
                }
            val answer = h.answerTo { h.plugin.launchGame(it, request) }
            withClue(answer) { answer.text("ok") shouldBe "true" }
            return shadowOf(activity).nextStartedActivity.shouldNotBeNull()
        }
        val made = h.answerTo { h.plugin.installedApps(it) }.items("shortcuts").single()
        val started = launched(made.text("game_id"))
        started.component shouldBe player
        started.getStringExtra("mode") shouldBe "night"
        started.getBooleanExtra("loud", false) shouldBe true
        val home = launched("android/${player.packageName}/${player.className}")
        home.component shouldBe player
        home.action shouldBe Intent.ACTION_MAIN
        home.hasCategory(Intent.CATEGORY_LAUNCHER) shouldBe true
        home.extras?.keySet().orEmpty().shouldBeEmpty()
        h.done()
    }

    @Test
    fun `a shortcut with wrong arguments or no name is refused with its reason, and one removed is gone`() {
        install(player, Color.RED)
        val h = withAndroid()
        val wrong = h.answerTo { h.plugin.saveShortcut(it, shortcut("--nonsense x")) }
        wrong.text("code") shouldBe "bad_arguments"
        wrong.text("detail") shouldContain "nonsense"
        h.answerTo { h.plugin.saveShortcut(it, shortcut("", name = " ")) }.text("code") shouldBe "no_name"
        h.answerTo { h.plugin.saveShortcut(it, shortcut("")) }.text("ok") shouldBe "true"
        val made = h.answerTo { h.plugin.installedApps(it) }.items("shortcuts").single()
        h.answerTo { h.plugin.removeApp(it, made.text("game_id")) }.text("ok") shouldBe "true"
        h.answerTo { h.plugin.installedApps(it) }.items("shortcuts").shouldBeEmpty()
        h.done()
    }

    @Test
    fun `an app's label offers its icon, and shows it again once chosen`() {
        install(player, Color.RED)
        val h = withAndroid()
        h.answerTo { h.plugin.chooseApps(it, arrayOf(player.flattenToString())) }.text("ok") shouldBe "true"
        val id = "android/${player.packageName}/${player.className}"
        val icon = h.answerTo { h.plugin.labelVariants(it, id) }.items("variants").single()
        val restored = h.answerTo { h.plugin.chooseLabel(it, id, icon.text("region"), icon.text("source")) }
        withClue(restored) { restored.text("ok") shouldBe "true" }
        h.done()
    }

    @Test
    fun `any app of the device opens, with no Android console, and one that is gone is told`() {
        install(player, Color.RED)
        val h = Plugin()
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        h.hostedBy(activity)
        h.offered().text("chosen") shouldBe "false"
        h.answerTo { h.plugin.openApp(it, player.flattenToString()) }.text("ok") shouldBe "true"
        val opened = shadowOf(activity).nextStartedActivity.shouldNotBeNull()
        opened.component shouldBe player
        opened.action shouldBe Intent.ACTION_MAIN
        h.answerTo { h.plugin.openApp(it, "org.example.absent/.Main") }.text("code") shouldBe "not_installed"
        h.answerTo { h.plugin.openApp(it, "nonsense") }.text("ok") shouldBe "false"
        h.done()
    }

    @Test
    fun `the shell's looks and folders are kept apart, and a text it does not have is refused`() {
        val h = Plugin()
        h.plugin.keptText("folders") shouldBe ""
        h.answerTo { h.plugin.keepText(it, "folders", "{\"folders\":[]}") }.text("ok") shouldBe "true"
        h.answerTo { h.plugin.keepText(it, "looks", "{}") }.text("ok") shouldBe "true"
        h.plugin.keptText("folders") shouldBe "{\"folders\":[]}"
        h.plugin.keptText("looks") shouldBe "{}"
        h.plugin.keptText("library") shouldBe ""
        h.answerTo { h.plugin.keepText(it, "library", "{}") }.text("code") shouldBe "invalid_request"
        h.done()
    }
}
