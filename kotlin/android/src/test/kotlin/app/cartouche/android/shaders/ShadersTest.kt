// SPDX-License-Identifier: GPL-3.0-or-later
package app.cartouche.android.shaders

import app.cartouche.android.Code
import app.cartouche.android.art.Answer
import app.cartouche.android.art.Http
import app.cartouche.android.art.JavaHttp
import app.cartouche.android.art.Unanswered
import arrow.core.left
import arrow.core.right
import io.kotest.assertions.arrow.core.shouldBeLeft
import io.kotest.assertions.arrow.core.shouldBeRight
import io.kotest.matchers.collections.shouldBeEmpty
import io.kotest.matchers.collections.shouldContainExactly
import io.kotest.matchers.shouldBe
import io.kotest.matchers.string.shouldContain
import kotlinx.coroutines.test.runTest
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.io.IOException

@RunWith(RobolectricTestRunner::class)
class ShadersTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val asked = mutableListOf<String>()

    private fun site(vararg pages: Pair<String, String>) = Http { url, _, body ->
        asked += url
        mapOf(*pages)[url.removePrefix("https://shader.gallery/cdn/shaders/")]
            ?.encodeToByteArray()
            ?.let { Answer(200, body.take(it, it.size)).right() }
            ?: Answer(404, kept = false).right()
    }

    @Test
    fun `the shaders kept come back after a restart, and none are kept before the first`() {
        val file = folder.root.resolve("new/shaders.json")
        ShaderStore(file).text() shouldBe ""
        ShaderStore(file).keep("{\"é\": 1}").shouldBeRight()
        ShaderStore(file).text() shouldBe "{\"é\": 1}"
    }

    @Test
    fun `a shader of the gallery comes with its description`() = runTest {
        val gallery = ShaderGallery(site("wax/shader.frag" to "void main() {}", "wax/meta.json" to "{}"))
        val shader = gallery.shader("wax").shouldBeRight()
        listOf(shader.name, shader.source, shader.about) shouldContainExactly listOf("wax", "void main() {}", "{}")
    }

    @Test
    fun `a name that is not one of the gallery's asks nothing of it`() = runTest {
        for (name in listOf("", "../secret", "a/b", "a?b", "A", "x".repeat(65))) {
            ShaderGallery(site()).shader(name).shouldBeLeft().code shouldBe Code.INVALID_REQUEST
        }
        asked.shouldBeEmpty()
    }

    @Test
    fun `a gallery out of reach, without the shader or sending too much is told`() = runTest {
        ShaderGallery { _, _, _ -> Unanswered.TimedOut.left() }.list().shouldBeLeft().code shouldBe Code.SERVER_UNREACHABLE
        ShaderGallery(site()).shader("wax").shouldBeLeft().code shouldBe Code.SERVER_UNREACHABLE
        ShaderGallery(site("manifest.json" to "x".repeat(LONGEST_SHADER + 1))).list().shouldBeLeft().code shouldBe
            Code.SERVER_UNREACHABLE
    }

    @Test
    fun `a file picked is named without its extension, and one unreadable or too long is refused`() {
        val picked = pickedShader("my.waves.glsl") { "void main() {}".byteInputStream() }.shouldBeRight()
        (picked.name to picked.source) shouldBe ("my.waves" to "void main() {}")
        pickedShader("a.frag") { null }.shouldBeLeft().code shouldBe Code.FOLDER_UNAVAILABLE
        pickedShader("a.frag") { throw IOException("gone") }.shouldBeLeft().code shouldBe Code.FOLDER_UNAVAILABLE
        pickedShader("a.frag") { ByteArray(LONGEST_SHADER + 1).inputStream() }.shouldBeLeft().code shouldBe Code.UNSUPPORTED_FILE
    }

    /** Reads the real site, only when asked to (`SHADER_GALLERY_LIVE=1`). */
    @Test
    fun `the real gallery answers in the shape read here`() = runTest {
        assumeTrue(System.getenv("SHADER_GALLERY_LIVE") == "1")
        val gallery = ShaderGallery(JavaHttp("Cartouche"))
        gallery.list().shouldBeRight().source shouldContain "\"mandorla\""
        val shader = gallery.shader("mandorla").shouldBeRight()
        shader.source shouldContain "void main()"
        shader.about shouldContain "\"params\""
    }
}
