// SPDX-License-Identifier: GPL-3.0-or-later
@file:UseSerializers(OptionSerializer::class)

package app.cartouche.core.library

import app.cartouche.core.ContentUri
import app.cartouche.core.FileName
import app.cartouche.core.PackageName
import app.cartouche.core.launch.AppLaunch
import app.cartouche.core.launch.Component
import app.cartouche.core.launch.LaunchSpec
import app.cartouche.core.launch.TemplateError
import app.cartouche.core.platforms.PlatformId
import arrow.core.Either
import arrow.core.None
import arrow.core.Option
import arrow.core.Some
import arrow.core.getOrElse
import arrow.core.nonEmptyListOf
import arrow.core.raise.either
import arrow.core.raise.ensure
import arrow.core.raise.withError
import arrow.core.serialization.OptionSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.UseSerializers

/**
 * What an entry of the Android console opens: an app, by the activity the home screen opens, and a shortcut's
 * [arguments] as the user typed them ([AppLaunch]), none for the app itself.
 */
@Serializable
public data class AppEntry(public val packageName: PackageName, public val activity: String, public val arguments: Option<String>) {
    public val component: Component get() = Component(packageName, activity)

    public val isShortcut: Boolean get() = arguments.isSome()

    public fun launch(): Either<TemplateError, LaunchSpec> = AppLaunch.of(component, arguments)

    /**
     * The library's entry for it. It has no file: the one listed only stands for it, under an address no provider
     * answers.
     */
    internal fun entry(id: GameId, title: String): Game = Game(
        id = id,
        platform = PLATFORM,
        title = title,
        regions = emptyList(),
        languages = emptyList(),
        version = None,
        serials = emptyList(),
        redumpName = None,
        discs = nonEmptyListOf(Disc(None, ListedFile(FileName(packageName.value), ContentUri.of(AUTHORITY, id.value), None, None))),
        app = Some(this),
    )

    public companion object {
        /** The Android console, whose entries the user chooses: it has no folder, and no scan replaces them. */
        public val PLATFORM: PlatformId = PlatformId("android")

        private const val AUTHORITY = "app.cartouche.apps"

        /** The app [component] as the home screen opens it. */
        public fun app(component: Component): AppEntry = AppEntry(component.packageName, component.className, None)

        /** An app by its activity: a package may show several on the home screen. */
        public fun idOf(component: Component): GameId = GameId("${PLATFORM.value}/${component.packageName.value}/${component.className}")

        /** A shortcut by its [key], so that it stays the same one whatever it is changed to open. */
        public fun shortcutId(key: String): GameId = GameId("${PLATFORM.value}/shortcut/$key")
    }
}

/** Why the entries of the Android console were not changed. */
public sealed interface AppError {
    /** The Android console is not in the library. */
    public data object NoConsole : AppError

    /** A shortcut's name is blank. */
    public data object NoName : AppError

    public data class BadArguments(public val error: TemplateError) : AppError

    /** No entry of the Android console has [id]. */
    public data class Unknown(public val id: GameId) : AppError

    /** English description, for logs. */
    public val message: String
        get() =
            when (this) {
                NoConsole -> "The Android console is not in the library"
                NoName -> "A shortcut needs a name"
                is BadArguments -> error.message
                is Unknown -> "No app or shortcut ${id.value}"
            }
}

/** The entries of the Android console, apps and shortcuts, each with what it opens. */
public val Library.apps: List<Pair<Game, AppEntry>> get() = games.flatMap { game -> game.app.map { game to it }.toList() }

/**
 * The apps on the Android console from now on, [chosen] with the name of each; one already there keeps what the user
 * chose for it, and the shortcuts stay.
 */
public fun Library.withApps(chosen: Map<Component, String>): Either<AppError, Library> = either {
    ensure(AppEntry.PLATFORM in setups) { AppError.NoConsole }
    val (theirs, others) = games.partition { game -> game.app.isSome { !it.isShortcut } }
    val held = theirs.associateBy { it.id }
    val apps =
        chosen.map { (component, name) ->
            val id = AppEntry.idOf(component)
            AppEntry.app(component).entry(id, name).keeping(Option.fromNullable(held[id]))
        }
    copy(games = others + apps, awaitingScan = awaitingScan - AppEntry.PLATFORM)
}

/**
 * The shortcut [id] ([AppEntry.shortcutId]), added or changed: [name] opens [app] with [arguments], checked now so that
 * a mistake is told where it is typed. Changed, it keeps its label.
 */
public fun Library.withShortcut(id: GameId, name: String, app: Component, arguments: String): Either<AppError, Library> = either {
    ensure(AppEntry.PLATFORM in setups) { AppError.NoConsole }
    val title = DisplayName.of(name).getOrElse { raise(AppError.NoName) }.text
    val entry = AppEntry(app.packageName, app.className, Some(arguments.trim()))
    withError(AppError::BadArguments) { entry.launch().bind() }
    val made = game(id).fold({ entry.entry(id, title) }) { entry.entry(id, title).copy(label = it.label) }
    copy(games = games.filter { it.id != id } + made)
}

/** The Android console without the app or shortcut [id]. */
public fun Library.withoutApp(id: GameId): Either<AppError, Library> = either {
    ensure(game(id).isSome { it.app.isSome() }) { AppError.Unknown(id) }
    copy(games = games.filter { it.id != id })
}

private fun Game.keeping(held: Option<Game>): Game = held.fold({ this }) { copy(label = it.label, displayName = it.displayName) }
