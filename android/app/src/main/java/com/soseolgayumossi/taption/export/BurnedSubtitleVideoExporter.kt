package com.soseolgayumossi.taption.export

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Environment
import android.os.Handler
import android.os.Looper
import androidx.media3.common.MediaItem
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.CanvasOverlay
import androidx.media3.effect.OverlayEffect
import androidx.media3.transformer.Composition
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.ProgressHolder
import androidx.media3.transformer.Transformer
import com.soseolgayumossi.taption.subtitle.SubtitleSegment
import java.io.File

internal data class BurnedSubtitleVideoExportRequest(
    val videoUriString: String,
    val videoName: String,
    val subtitles: List<SubtitleSegment>,
)

internal data class BurnedSubtitleVideoExportResult(
    val outputFile: File,
    val subtitleCount: Int,
    val fallbackApplied: Boolean,
)

@UnstableApi
internal class BurnedSubtitleVideoExporter(
    private val appContext: Context,
    private val handler: Handler = Handler(Looper.getMainLooper()),
) {
    interface Callback {
        fun onStarted(outputFile: File)
        fun onProgress(progressState: Int, progressPercent: Int?)
        fun onCompleted(result: BurnedSubtitleVideoExportResult)
        fun onError(message: String)
    }

    private var transformer: Transformer? = null
    private var progressRunnable: Runnable? = null

    fun export(request: BurnedSubtitleVideoExportRequest, callback: Callback) {
        if (Looper.myLooper() != handler.looper) {
            handler.post { export(request, callback) }
            return
        }

        cancel()

        val cues = BurnedSubtitleVideoExportContract.buildCues(request.subtitles)
        if (cues.isEmpty()) {
            callback.onError("Load subtitle rows before exporting a burned video.")
            return
        }

        val outputDirectory = resolveOutputDirectory()
        val outputFile = BurnedSubtitleVideoExportContract.uniqueOutputFile(
            baseDirectory = outputDirectory,
            sourceDisplayName = request.videoName,
            extension = "mp4",
        )
        outputFile.parentFile?.mkdirs()
        if (outputFile.exists()) {
            outputFile.delete()
        }

        val overlay = TimedSubtitleCanvasOverlay(cues)
        val effects = Effects(emptyList(), listOf(OverlayEffect(listOf(overlay))))
        val editedMediaItem = EditedMediaItem.Builder(MediaItem.fromUri(request.videoUriString))
            .setEffects(effects)
            .build()

        var fallbackApplied = false
        val listener = object : Transformer.Listener {
            override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                stopProgressPolling()
                releaseTransformer()
                callback.onCompleted(
                    BurnedSubtitleVideoExportResult(
                        outputFile = outputFile,
                        subtitleCount = cues.size,
                        fallbackApplied = fallbackApplied,
                    )
                )
            }

            override fun onError(
                composition: Composition,
                exportResult: ExportResult,
                exportException: ExportException,
            ) {
                stopProgressPolling()
                releaseTransformer()
                val message = exportException.localizedMessage?.takeIf { it.isNotBlank() }
                    ?: "Burned video export failed."
                callback.onError(message)
            }

            override fun onFallbackApplied(
                composition: Composition,
                originalTransformationRequest: androidx.media3.transformer.TransformationRequest,
                fallbackTransformationRequest: androidx.media3.transformer.TransformationRequest,
            ) {
                fallbackApplied = true
            }
        }

        val transformer = Transformer.Builder(appContext)
            .addListener(listener)
            .build()
        this.transformer = transformer

        callback.onStarted(outputFile)
        startProgressPolling(transformer, callback)

        try {
            transformer.start(editedMediaItem, outputFile.absolutePath)
        } catch (error: Throwable) {
            stopProgressPolling()
            releaseTransformer()
            callback.onError(error.localizedMessage ?: "Burned video export failed.")
        }
    }

    fun cancel() {
        if (Looper.myLooper() != handler.looper) {
            handler.post { cancel() }
            return
        }
        stopProgressPolling()
        transformer?.cancel()
        releaseTransformer()
    }

    private fun startProgressPolling(transformer: Transformer, callback: Callback) {
        val progressHolder = ProgressHolder()
        val runnable = object : Runnable {
            override fun run() {
                val state = transformer.getProgress(progressHolder)
                val percent = if (state == Transformer.PROGRESS_STATE_AVAILABLE) {
                    progressHolder.progress
                } else {
                    null
                }
                callback.onProgress(state, percent)
                if (this@BurnedSubtitleVideoExporter.transformer === transformer &&
                    state != Transformer.PROGRESS_STATE_NOT_STARTED
                ) {
                    handler.postDelayed(this, 250L)
                }
            }
        }
        progressRunnable = runnable
        handler.post(runnable)
    }

    private fun stopProgressPolling() {
        progressRunnable?.let(handler::removeCallbacks)
        progressRunnable = null
    }

    private fun releaseTransformer() {
        transformer?.removeAllListeners()
        transformer = null
    }

    private fun resolveOutputDirectory(): File {
        val preferred = appContext.getExternalFilesDir(Environment.DIRECTORY_MOVIES)
        return File(preferred ?: appContext.filesDir, "TaptionExports")
    }
}

@UnstableApi
private class TimedSubtitleCanvasOverlay(
    private val cues: List<BurnedSubtitleCue>,
) : CanvasOverlay(true) {
    private val backgroundPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = android.graphics.Color.argb(196, 0, 0, 0)
        style = Paint.Style.FILL
    }
    private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = android.graphics.Color.WHITE
        textAlign = Paint.Align.CENTER
        typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
        style = Paint.Style.FILL
        setShadowLayer(6f, 0f, 2f, android.graphics.Color.argb(128, 0, 0, 0))
    }

    override fun onDraw(canvas: Canvas, presentationTimeUs: Long) {
        canvas.drawColor(android.graphics.Color.TRANSPARENT, PorterDuff.Mode.CLEAR)

        val activeText = BurnedSubtitleVideoExportContract.activeTextAt(cues, presentationTimeUs)
            ?.takeIf { it.isNotBlank() }
            ?: return

        val lines = activeText.split('\n').filter { it.isNotBlank() }
        if (lines.isEmpty()) {
            return
        }

        textPaint.textSize = (canvas.height * 0.064f).coerceAtLeast(42f)
        val lineHeight = textPaint.fontSpacing
        val paddingX = canvas.width * 0.025f
        val paddingY = canvas.height * 0.018f
        val widestLine = lines.maxOf { line -> textPaint.measureText(line) }
        val lastBaseline = canvas.height - (canvas.height * 0.10f)
        val firstBaseline = lastBaseline - (lineHeight * (lines.lastIndex))
        val fontMetrics = textPaint.fontMetrics
        val rectTop = firstBaseline + fontMetrics.top - paddingY
        val rectBottom = lastBaseline + fontMetrics.bottom + paddingY
        val rectLeft = (canvas.width / 2f) - (widestLine / 2f) - paddingX
        val rectRight = (canvas.width / 2f) + (widestLine / 2f) + paddingX
        val roundRect = RectF(rectLeft, rectTop, rectRight, rectBottom)

        canvas.drawRoundRect(roundRect, paddingY, paddingY, backgroundPaint)

        lines.forEachIndexed { index, line ->
            val baseline = firstBaseline + (index * lineHeight)
            canvas.drawText(line, canvas.width / 2f, baseline, textPaint)
        }
    }
}
