// SPDX-License-Identifier: GPL-3.0-or-later
package app.cartouche.android.shaders

import android.util.AtomicFile
import app.cartouche.android.Code
import app.cartouche.android.Failed
import app.cartouche.android.Sent
import app.cartouche.android.art.Http
import app.cartouche.android.art.MemorySink
import app.cartouche.android.art.Progress
import app.cartouche.android.storage.StorageFailure
import app.cartouche.android.storage.read
import app.cartouche.android.storage.write
import arrow.core.Either
import arrow.core.Option
import arrow.core.firstOrNone
import arrow.core.getOrElse
import arrow.core.raise.Raise
import arrow.core.raise.catch
import arrow.core.raise.either
import arrow.core.raise.ensure
import arrow.core.right
import arrow.core.toOption
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.net.HttpURLConnection

/** The longest shader read, in bytes: far over any background's. */
internal const val LONGEST_SHADER = 256 * 1024

/**
 * The background shaders the player brought in, as the app's shell writes them (`shader_shelf.gd`): one text this side
 * keeps whole and never reads, in the app's private storage.
 */
internal class ShaderStore(file: File) {
    private val atomic = AtomicFile(file)

    /** The text kept last; empty before, or when it cannot be read. */
    @Synchronized
    fun text(): String = atomic.read("", { it }, String::right).getOrElse { "" }

    @Synchronized
    fun keep(text: String): Either<StorageFailure, Unit> {
        atomic.baseFile.parentFile.toOption().onSome { it.mkdirs() }
        return atomic.write(text)
    }
}

/**
 * The other texts the app's shell writes and reads alone, kept as the shaders are ([ShaderStore]), each in its own
 * [file]: how each console's games stand (`shelf_looks.gd`) and the player's folders (`game_folders.gd`), which name
 * games by their id. A folder may name a game that is not in the library now: its card may be out.
 */
internal enum class ShellText(val file: String) {
    LOOKS("looks.json"),
    FOLDERS("folders.json"),
    ;

    companion object {
        /** The text the shell calls [name], its own in lower case. */
        fun of(name: String): Option<ShellText> = entries.firstOrNone { it.name.lowercase() == name }
    }
}

/**
 * shader.gallery's collection of background shaders (MIT, each with its author), read only when the player opens it. A
 * name goes in an address only when it is one of the collection's: letters, digits and dashes.
 */
internal class ShaderGallery(private val http: Http) {
    /** The collection's list, as the site writes it. */
    suspend fun list(): Either<Failed, Sent.ShaderText> = either { Sent.ShaderText("", text("manifest.json"), "") }

    /** The shader [slug] with its description: its author, its sliders. */
    suspend fun shader(slug: String): Either<Failed, Sent.ShaderText> = either {
        ensure(SLUG.matches(slug)) { Failed(Code.INVALID_REQUEST, "no shader is named so") }
        Sent.ShaderText(slug, text("$slug/shader.frag"), text("$slug/meta.json"))
    }

    private suspend fun Raise<Failed>.text(path: String): String {
        val body = MemorySink(LONGEST_SHADER)
        val answer =
            http
                .get("$ADDRESS$path", Progress.NONE, body)
                .mapLeft { Failed(Code.SERVER_UNREACHABLE, "shader.gallery does not answer") }
                .bind()
        ensure(answer.status == HttpURLConnection.HTTP_OK && answer.kept) {
            Failed(Code.SERVER_UNREACHABLE, "shader.gallery answered ${answer.status}")
        }
        return body.bytes().decodeToString()
    }

    private companion object {
        const val ADDRESS = "https://shader.gallery/cdn/shaders/"
        val SLUG = Regex("[a-z0-9][a-z0-9-]{0,63}")
    }
}

/** The start of [stream], one byte past [LONGEST_SHADER] at most. */
private fun firstBytes(stream: InputStream): ByteArray {
    val buffer = ByteArray(LONGEST_SHADER + 1)
    var read = 0
    var count = stream.read(buffer, 0, buffer.size)
    while (count > 0) {
        read += count
        count = stream.read(buffer, read, buffer.size - read)
    }
    return buffer.copyOf(read)
}

/** The text of the shader file [name] the player picked, read from [open]: [LONGEST_SHADER] at most. */
internal fun pickedShader(name: String, open: () -> InputStream?): Either<Failed, Sent.ShaderText> = either {
    val bytes =
        catch({ open().toOption().map { it.use(::firstBytes) } }) { e: IOException ->
            raise(Failed(Code.FOLDER_UNAVAILABLE, "The file cannot be read: ${e.javaClass.simpleName}"))
        }.getOrElse { raise(Failed(Code.FOLDER_UNAVAILABLE, "The file cannot be read")) }
    ensure(bytes.size <= LONGEST_SHADER) { Failed(Code.UNSUPPORTED_FILE, "The file is too long for a shader") }
    Sent.ShaderText(name.substringBeforeLast('.'), bytes.decodeToString(), "")
}
