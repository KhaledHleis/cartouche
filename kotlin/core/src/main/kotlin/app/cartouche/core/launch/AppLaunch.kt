// SPDX-License-Identifier: GPL-3.0-or-later
package app.cartouche.core.launch

import arrow.core.Either
import arrow.core.Option
import arrow.core.Some
import arrow.core.getOrElse
import arrow.core.raise.either
import arrow.core.raise.ensure
import arrow.core.right

/**
 * How an app of the Android console opens: as the home screen opens it, or, for a shortcut, with the arguments the
 * user typed. They are `am start`'s, in the grammar of [LaunchTemplate], but need not say what they open:
 * - extras alone (`--es level 3`) are handed to the app's own activity;
 * - an action or a data URI (`-a android.intent.action.VIEW -d https://example.org`) goes to whichever of the app's
 *   activities takes it, `VIEW` when no action is given; an address typed alone (`https://example.org`) is that URI;
 * - `-n` names another activity of the app.
 *
 * They never open another app, and hand no `content:` URI, as no game is launched.
 */
public object AppLaunch {
    private const val MAIN = "android.intent.action.MAIN"
    private const val VIEW = "android.intent.action.VIEW"
    private const val LAUNCHER = "android.intent.category.LAUNCHER"
    private val ADDRESS = Regex("""[A-Za-z][A-Za-z0-9+.-]*:\S+""")

    /** The launch of [app], the activity the home screen opens, with [arguments] if any. */
    public fun of(app: Component, arguments: Option<String>): Either<TemplateError, LaunchSpec> = either {
        val typed = arguments.map { read(it.trim()).bind() }.getOrElse { Template.EMPTY }
        typed.targetPackage.onSome { ensure(it == app.packageName) { TemplateError.OtherApp(it) } }
        val aimed =
            when {
                typed.component.isSome() -> typed
                typed.action.isNone() && typed.data.isNone() ->
                    typed.copy(component = Some(app), action = Some(MAIN), categories = listOf(LAUNCHER) + typed.categories)
                else -> typed.copy(action = Some(typed.action.getOrElse { VIEW }), within = Some(app.packageName))
            }
        aimed.resolveAlone().bind()
    }

    private fun read(arguments: String): Either<TemplateError, Template> = if (ADDRESS.matches(arguments)) {
        Template.EMPTY.copy(data = Some(arguments)).right()
    } else {
        LaunchTemplate.arguments(arguments)
    }
}
