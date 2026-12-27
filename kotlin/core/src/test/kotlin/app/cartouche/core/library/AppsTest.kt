// SPDX-License-Identifier: GPL-3.0-or-later
package app.cartouche.core.library

import app.cartouche.core.launch.Component
import app.cartouche.core.launch.TemplateError
import arrow.core.None
import arrow.core.Some
import arrow.core.getOrElse
import io.kotest.assertions.arrow.core.shouldBeLeft
import io.kotest.assertions.arrow.core.shouldBeRight
import io.kotest.matchers.collections.shouldContainExactlyInAnyOrder
import io.kotest.matchers.shouldBe
import org.junit.Test

class AppsTest {
    private fun component(text: String) = Component.parse(text).getOrElse { error("not a component") }

    private val player = component("org.example.player/.Main")
    private val browser = component("org.example.browser/.Home")
    private val console = Library().withSetup(AppEntry.PLATFORM, PlatformSetup())
    private val shortcut = AppEntry.shortcutId("one")

    private fun Library.titles() = apps.map { (game, _) -> game.shownTitle }

    @Test
    fun `the chosen apps are the console's, one kept keeping its name and its icon`() {
        val first = console.withApps(mapOf(player to "Player", browser to "Browser")).shouldBeRight()
        first.titles().shouldContainExactlyInAnyOrder("Player", "Browser")
        first.awaitingScan shouldBe emptySet()
        val id = AppEntry.idOf(player)
        val changed = first.withLabel(id, LabelChoice.Own).withDisplayName(id, DisplayName.of("Films"))
        val next = changed.withApps(mapOf(player to "Player")).shouldBeRight()
        next.titles() shouldBe listOf("Films")
        next.game(id).map { it.label } shouldBe Some(LabelChoice.Own)
    }

    @Test
    fun `a shortcut is an entry of its own, which choosing apps leaves alone`() {
        val with =
            console
                .withApps(
                    mapOf(player to "Player"),
                ).shouldBeRight()
                .withShortcut(shortcut, " Kids  films ", player, "--ez kids true")
        val library = with.shouldBeRight()
        library.titles().shouldContainExactlyInAnyOrder("Player", "Kids films")
        library.withApps(emptyMap()).shouldBeRight().titles() shouldBe listOf("Kids films")
        library.withoutApp(shortcut).shouldBeRight().titles() shouldBe listOf("Player")
    }

    @Test
    fun `a shortcut changed stays the same one, with its icon`() {
        val library = console.withShortcut(shortcut, "Films", player, "--ei page 1").shouldBeRight().withLabel(shortcut, LabelChoice.Own)
        val changed = library.withShortcut(shortcut, "News", browser, "https://example.org").shouldBeRight()
        changed.games.size shouldBe 1
        changed.game(shortcut).map { it.label } shouldBe Some(LabelChoice.Own)
        changed.game(shortcut).flatMap { it.app } shouldBe
            Some(AppEntry(browser.packageName, browser.className, Some("https://example.org")))
    }

    @Test
    fun `what cannot be kept is refused`() {
        Library().withApps(mapOf(player to "Player")).shouldBeLeft(AppError.NoConsole)
        console.withShortcut(shortcut, " ", player, "").shouldBeLeft(AppError.NoName)
        console.withShortcut(shortcut, "Films", player, "--ei page").shouldBeLeft(AppError.BadArguments(TemplateError.MissingValue("--ei")))
        console.withoutApp(shortcut).shouldBeLeft(AppError.Unknown(shortcut))
    }

    @Test
    fun `apps are stored and read back, and a game says nothing of them`() {
        val library =
            console
                .withApps(
                    mapOf(player to "Player"),
                ).shouldBeRight()
                .withShortcut(shortcut, "Films", player, "")
                .shouldBeRight()
        LibraryFormat.decode(LibraryFormat.encode(library)).shouldBeRight().library shouldBe library
        val game = library.games.first().copy(app = None)
        LibraryFormat.encode(Library(games = listOf(game))).contains("\"app\"") shouldBe false
    }
}
