// SPDX-License-Identifier: GPL-3.0-or-later
package app.cartouche.android.apps

import app.cartouche.android.Code
import app.cartouche.android.Failed
import app.cartouche.android.Sent
import app.cartouche.android.art.ArtStore
import app.cartouche.android.art.FoundArt
import app.cartouche.android.art.LabelChoices
import app.cartouche.android.failed
import app.cartouche.android.invalid
import app.cartouche.android.launch.LaunchFailure
import app.cartouche.android.library.LibraryService
import app.cartouche.android.sent
import app.cartouche.android.trace
import app.cartouche.core.launch.Component
import app.cartouche.core.launch.RunningInstance
import app.cartouche.core.library.AppEntry
import app.cartouche.core.library.ArtSource
import app.cartouche.core.library.Game
import app.cartouche.core.library.GameId
import app.cartouche.core.library.LabelChoice
import app.cartouche.core.library.apps
import app.cartouche.core.library.withApps
import app.cartouche.core.library.withShortcut
import app.cartouche.core.library.withoutApp
import app.cartouche.core.platforms.Launch
import app.cartouche.core.platforms.LaunchError
import arrow.core.Either
import arrow.core.Option
import arrow.core.Some
import arrow.core.getOrElse
import arrow.core.raise.either
import java.util.UUID

/**
 * The entries of the Android console ([AppEntry]): the apps the user puts on it and the shortcuts they make, each with
 * the app's icon as its label until they choose a picture of their own. Runs on the library's thread.
 */
internal class AppsConsole(private val library: LibraryService, private val store: ArtStore, private val device: LauncherApps) {
    /**
     * What the console can hold: [installed], the device's apps, those on it marked, then those on it no longer
     * installed, and its shortcuts.
     */
    fun offered(installed: List<LauncherApp>, icons: Map<Component, String>): Sent.AppsAnswer {
        val entries = library.library().apps
        val held = entries.filter { (_, app) -> !app.isShortcut }.associate { (game, app) -> app.component to game }
        val known = installed.map { it.component }.toSet()
        return Sent.AppsAnswer(
            apps =
                installed.map { app ->
                    val icon = Option.fromNullable(icons[app.component])
                    Sent.InstalledApp(app.component.text, app.name, icon, app.component in held, installed = true)
                } +
                    held.filterKeys { it !in known }.map { (component, game) ->
                        Sent.InstalledApp(
                            component.text,
                            game.shownTitle,
                            store.stored(game.id).map { it.file.path },
                            true,
                            installed = false,
                        )
                    },
            shortcuts =
                entries.flatMap { (game, app) ->
                    app.arguments.map { Sent.AppShortcut(game.id.value, game.shownTitle, app.component.text, it) }.toList()
                },
        )
    }

    /** The apps [components] on the console from now on ([withApps]); one the device does not have keeps its name. */
    fun choose(components: List<String>): Either<Failed, Unit> = either {
        val names = device.all().associate { it.component to it.name }
        val held = library.library().apps.associate { (game, app) -> app.component to game.title }
        val chosen =
            components.map { componentOf(it).bind() }.associateWith { component ->
                Option.fromNullable(names[component] ?: held[component]).getOrElse { raise(notInstalled(component)) }
            }
        library.changeApps { withApps(chosen) }.mapLeft { it.failed }.bind()
        trace("apps") { "${chosen.size} apps on the console" }
        library.library().apps.forEach { (game, app) -> if (store.stored(game.id).isNone()) iconOf(game, app) }
    }

    /** How the app [component] opens, from the device's apps, on the console or not. */
    fun launchOf(component: String): Either<Failed, Launch> = either {
        val spec = AppEntry.app(componentOf(component).bind()).launch()
        Launch(spec.mapLeft { LaunchFailure.Rejected(LaunchError.InvalidTemplate(it)).failed }.bind(), RunningInstance.KEEP)
    }

    /** The shortcut [id], or a new one when none, named [name], opening [component] with [arguments] ([withShortcut]). */
    fun shortcut(id: Option<GameId>, name: String, component: String, arguments: String): Either<Failed, GameId> = either {
        val app = componentOf(component).bind()
        val kept = id.getOrElse { AppEntry.shortcutId(UUID.randomUUID().toString()) }
        val before = library.library().game(kept).flatMap { it.app }.map { it.component }
        val after = library.changeApps { withShortcut(kept, name, app, arguments) }.mapLeft { it.failed }.bind()
        trace("apps") { "shortcut '$name' to $component" }
        // Changed to open another app, it takes that app's icon, unless the user chose its picture.
        after.game(kept).onSome { game ->
            if (game.label == LabelChoice.Automatic && before != Some(app)) game.app.onSome { iconOf(game, it) }
        }
        kept
    }

    fun remove(id: GameId): Either<Failed, Unit> = library.changeApps { withoutApp(id) }.map {}.mapLeft { it.failed }

    /** The labels stored for the console's entries. */
    fun labels(): List<Sent.Art> =
        library.library().apps.flatMap { (game, _) -> store.stored(game.id).map { FoundArt(game.id, it).sent() }.toList() }

    /** What the label of [app] can show beside a picture of the user's own: the app's icon, while it is installed. */
    fun pictures(app: AppEntry): Sent.LabelVariants = Sent.LabelVariants(
        device
            .offered(app.component)
            .map { Sent.LabelVariant(region = "", source = ArtSource.APP, sourceName = ArtSource.APP.label, path = Some(it.path)) }
            .toList(),
    )

    /** [game]'s label shows the icon of its [app] again. */
    fun restoreIcon(game: Game, app: AppEntry): Either<Failed, Sent.ArtAnswer> = either {
        val icon = device.label(app.component).getOrElse { raise(notInstalled(app.component)) }
        Sent.ArtAnswer(FoundArt(game.id, LabelChoices(library, store).restore(game, icon).mapLeft { it.failed }.bind()).sent())
    }

    /** An icon that cannot be kept leaves the entry with its name drawn on its label. */
    private fun iconOf(game: Game, app: AppEntry) = device.label(app.component).onSome { icon ->
        store.save(game.id, icon).onLeft { trace("apps") { "icon of ${game.title} not kept: ${it.message}" } }
    }

    private fun componentOf(text: String): Either<Failed, Component> = Component.parse(text).toEither { invalid("$text names no app") }

    private fun notInstalled(component: Component) = Failed(Code.NOT_INSTALLED, "${component.text} is not installed")
}

/** As a request names an app, and [Component.parse] reads it. */
private val Component.text: String get() = "${packageName.value}/$className"
