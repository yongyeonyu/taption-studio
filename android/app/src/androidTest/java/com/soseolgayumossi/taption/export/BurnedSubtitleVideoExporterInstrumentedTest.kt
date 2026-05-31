package com.soseolgayumossi.taption.export

import android.media.MediaMetadataRetriever
import android.os.Looper
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.soseolgayumossi.taption.subtitle.SrtParser
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference

@RunWith(AndroidJUnit4::class)
class BurnedSubtitleVideoExporterInstrumentedTest {
    @Test
    fun exportsBurnedSubtitleVideoFromFixture() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val workingDirectory = File(context.cacheDir, "burned-export-fixture").apply {
            mkdirs()
        }
        val testAssets = InstrumentationRegistry.getInstrumentation().context.assets
        val sourceVideo = copyAssetToFile(
            assetManager = testAssets,
            assetName = "no_audio_fallback_8s.mp4",
            outputFile = File(workingDirectory, "no_audio_fallback_8s.mp4"),
        )
        val subtitles = testAssets.open("no_audio_fallback_8s.srt")
            .bufferedReader()
            .use { reader -> SrtParser.parse(reader.readText()) }

        val exporter = BurnedSubtitleVideoExporter(context)
        val completionLatch = CountDownLatch(1)
        val resultRef = AtomicReference<BurnedSubtitleVideoExportResult?>()
        val errorRef = AtomicReference<String?>()

        InstrumentationRegistry.getInstrumentation().runOnMainSync {
            exporter.export(
                request = BurnedSubtitleVideoExportRequest(
                    videoUriString = sourceVideo.toURI().toString(),
                    videoName = sourceVideo.name,
                    subtitles = subtitles,
                ),
                callback = object : BurnedSubtitleVideoExporter.Callback {
                    override fun onStarted(outputFile: File) = Unit

                    override fun onProgress(progressState: Int, progressPercent: Int?) = Unit

                    override fun onCompleted(result: BurnedSubtitleVideoExportResult) {
                        resultRef.set(result)
                        completionLatch.countDown()
                    }

                    override fun onError(message: String) {
                        errorRef.set(message)
                        completionLatch.countDown()
                    }
                }
            )
        }

        assertTrue(
            "Timed out waiting for burned subtitle video export to finish.",
            completionLatch.await(45, TimeUnit.SECONDS),
        )

        val result = resultRef.get()
        val error = errorRef.get()
        assertNull("Exporter reported an error: $error", error)
        assertNotNull("Exporter did not produce a result.", result)

        result ?: return
        assertTrue(result.outputFile.exists())
        assertTrue(result.outputFile.name.endsWith("_자막입힘.mp4"))

        val durationMs = MediaMetadataRetriever().run {
            setDataSource(result.outputFile.absolutePath)
            extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
        }
        assertTrue(
            "Expected exported video to retain the full fixture duration, but got ${durationMs}ms.",
            durationMs >= 7_500L,
        )

        result.outputFile.delete()
        sourceVideo.delete()
        workingDirectory.deleteRecursively()
        assertTrue(Looper.getMainLooper().thread.isAlive)
    }

    private fun copyAssetToFile(
        assetManager: android.content.res.AssetManager,
        assetName: String,
        outputFile: File,
    ): File {
        outputFile.parentFile?.mkdirs()
        assetManager.open(assetName).use { input ->
            outputFile.outputStream().use { output ->
                input.copyTo(output)
            }
        }
        return outputFile
    }
}
