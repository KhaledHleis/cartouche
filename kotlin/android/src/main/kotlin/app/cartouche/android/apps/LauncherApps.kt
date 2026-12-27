// SPDX-License-Identifier: GPL-3.0-or-later
package app.cartouche.android.apps

import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ResolveInfo
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.drawable.AdaptiveIconDrawable
import android.graphics.drawable.Drawable
import android.os.Build
import android.util.AtomicFile
import app.cartouche.android.art.ArtImages
import app.cartouche.android.storage.write
import app.cartouche.core.PackageName
import app.cartouche.core.launch.Component
import arrow.core.None
import arrow.core.Option
import arrow.core.Some
import arrow.core.raise.catch
import arrow.core.toOption
import java.io.File
import kotlin.math.roundToInt

/** An app as the home screen shows it. */
internal data class LauncherApp(val component: Component, val name: String)

/**
 * The apps with an icon on the home screen, and their icons as pictures: square and without transparency, as a label is
 * drawn. The list's small pictures are kept in [folder]; Android empties it when it needs the room.
 */
internal class LauncherApps(private val packages: PackageManager, private val ownPackage: String, private val folder: File) {
    /** Every such app but Cartouche, by name. */
    fun all(): List<LauncherApp> {
        val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val found =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packages.queryIntentActivities(home, PackageManager.ResolveInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION") // Replaced by the ResolveInfoFlags overload from API 33.
                packages.queryIntentActivities(home, 0)
            }
        return found
            .filter { it.activityInfo.packageName != ownPackage }
            .flatMap { app(it).toList() }
            .distinctBy { it.component }
            .sortedWith(compareBy(String.CASE_INSENSITIVE_ORDER) { it.name })
    }

    private fun app(found: ResolveInfo): Option<LauncherApp> = PackageName.parse(found.activityInfo.packageName).map { packageName ->
        val name = found.loadLabel(packages).toString().trim()
        LauncherApp(Component(packageName, found.activityInfo.name), name.ifEmpty { packageName.value })
    }

    /** [component]'s icon as a label's picture; none once it is not installed. */
    fun label(component: Component): Option<ByteArray> = picture(component, LABEL_PX)

    /** [component]'s icon as a small picture for the list, drawn again once the app is updated. */
    fun listed(component: Component): Option<File> {
        val file = File(folder, "${component.packageName.value}-${component.className.hashCode().toUInt()}.jpg")
        return updated(component.packageName).flatMap { updated ->
            if (file.lastModified() > updated) {
                Some(file)
            } else {
                folder.mkdirs()
                picture(component, LISTED_PX).filter { AtomicFile(file).write(it).isRight() }.map { file }
            }
        }
    }

    /** The label's picture of [component]'s icon as a file, to be shown before it is chosen. */
    fun offered(component: Component): Option<File> {
        val file = File(folder, "offered.jpg")
        folder.mkdirs()
        return label(component).filter { AtomicFile(file).write(it).isRight() }.map { file }
    }

    private fun updated(packageName: PackageName): Option<Long> = catch({
        val info =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packages.getPackageInfo(packageName.value, PackageManager.PackageInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION") // Replaced by the PackageInfoFlags overload from API 33.
                packages.getPackageInfo(packageName.value, 0)
            }
        Some(info.lastUpdateTime)
    }) { _: PackageManager.NameNotFoundException -> None }

    private fun picture(component: Component, size: Int): Option<ByteArray> = catch({
        val icon = packages.getActivityIcon(ComponentName(component.packageName.value, component.className))
        val bitmap = drawn(icon, size)
        try {
            Some(ArtImages.jpeg(bitmap))
        } finally {
            bitmap.recycle()
        }
    }) { _: PackageManager.NameNotFoundException -> None }

    private fun drawn(icon: Drawable, size: Int): Bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888).also { bitmap ->
        val canvas = Canvas(bitmap)
        canvas.drawColor(Color.WHITE)
        if (icon is AdaptiveIconDrawable) {
            // Its layers fill the square, the tile cutting its corners; they reach beyond the part an icon shows.
            val beyond = (size * AdaptiveIconDrawable.getExtraInsetFraction()).roundToInt()
            listOf(icon.background, icon.foreground).forEach { layer ->
                layer.toOption().onSome {
                    it.setBounds(-beyond, -beyond, size + beyond, size + beyond)
                    it.draw(canvas)
                }
            }
        } else {
            val margin = size / PLAIN_MARGIN
            icon.setBounds(margin, margin, size - margin, size - margin)
            icon.draw(canvas)
        }
    }

    private companion object {
        const val LABEL_PX = 512
        const val LISTED_PX = 128

        /** An icon of its own shape stands on white, an eighth of the square from its edges. */
        const val PLAIN_MARGIN = 8
    }
}
