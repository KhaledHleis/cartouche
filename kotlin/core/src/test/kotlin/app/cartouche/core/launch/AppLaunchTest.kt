// SPDX-License-Identifier: GPL-3.0-or-later
package app.cartouche.core.launch

import app.cartouche.core.PackageName
import arrow.core.None
import arrow.core.Option
import arrow.core.Some
import arrow.core.getOrElse
import io.kotest.assertions.arrow.core.shouldBeLeft
import io.kotest.assertions.arrow.core.shouldBeRight
import io.kotest.matchers.shouldBe
import org.junit.Test

class AppLaunchTest {
    private val app = Component.parse("org.example.player/.Main").getOrElse { error("not a component") }

    private fun opened(arguments: Option<String>) = AppLaunch.of(app, arguments).shouldBeRight()

    @Test
    fun `an app opens as the home screen opens it, and so does a shortcut without arguments`() {
        listOf(None, Some(""), Some("  ")).forEach {
            val spec = opened(it)
            spec.component shouldBe Some(app)
            spec.action shouldBe Some("android.intent.action.MAIN")
            spec.categories shouldBe listOf("android.intent.category.LAUNCHER")
            spec.extras shouldBe emptyList()
            spec.grant shouldBe None
        }
    }

    @Test
    fun `extras alone go to the app's own activity`() {
        val spec = opened(Some("--es profile 'Living room' --ei level 3 --ez kiosk true"))
        spec.component shouldBe Some(app)
        spec.extras shouldBe
            listOf(
                Extra("profile", ExtraValue.Text("Living room")),
                Extra("level", ExtraValue.IntNumber(3)),
                Extra("kiosk", ExtraValue.Flag(true)),
            )
    }

    @Test
    fun `an action or an address goes to the activity of the app that takes it, never to another app`() {
        listOf("https://example.org/a?b=c", "-d https://example.org/a?b=c").forEach {
            val spec = opened(Some(it))
            spec.component shouldBe None
            spec.action shouldBe Some("android.intent.action.VIEW")
            spec.data shouldBe Some("https://example.org/a?b=c")
            spec.within shouldBe Some(app.packageName)
            spec.targetPackage shouldBe Some(app.packageName)
        }
        val search = opened(Some("-a android.intent.action.SEARCH --es query cats"))
        search.action shouldBe Some("android.intent.action.SEARCH")
        search.within shouldBe Some(app.packageName)
    }

    @Test
    fun `another activity of the app may be named, another app may not`() {
        opened(Some("-n org.example.player/.Settings")).component.map { it.className } shouldBe Some("org.example.player.Settings")
        val other = PackageName.parse("org.example.other").getOrElse { error("not a package") }
        listOf("-n org.example.other/.Main", "-p org.example.other -a android.intent.action.VIEW").forEach {
            AppLaunch.of(app, Some(it)).shouldBeLeft(TemplateError.OtherApp(other))
        }
    }

    @Test
    fun `no game is launched, so no file is handed and no access granted`() {
        AppLaunch.of(app, Some("-d {file.uri}")).shouldBeLeft(TemplateError.UnknownPlaceholder("file.uri"))
        listOf("content://contacts/1", "-d content://contacts/1", "--eu photo content://media/1").forEach {
            val refused = AppLaunch.of(app, Some(it)).shouldBeLeft()
            (refused is TemplateError.ForeignUri) shouldBe true
        }
        AppLaunch.of(app, Some("-f 1")).shouldBeLeft(TemplateError.ForbiddenFlags(1))
    }

    @Test
    fun `a mistake in the arguments is told`() {
        AppLaunch.of(app, Some("--es name")).shouldBeLeft(TemplateError.MissingValue("--es"))
        AppLaunch.of(app, Some("--ei level high")).shouldBeLeft(TemplateError.InvalidValue("--ei", "high"))
        AppLaunch.of(app, Some("fullscreen")).shouldBeLeft(TemplateError.UnknownOption("fullscreen"))
    }
}
