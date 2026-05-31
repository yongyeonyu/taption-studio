package com.soseolgayumossi.taption

import android.app.Activity
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.content.ContextWrapper
import android.net.Uri
import android.provider.OpenableColumns
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AssistChip
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.PlayerView
import com.soseolgayumossi.taption.billing.AndroidPremiumBillingBackend
import com.soseolgayumossi.taption.billing.PremiumBillingSnapshot
import com.soseolgayumossi.taption.billing.PremiumDebugOverride
import com.soseolgayumossi.taption.export.BurnedSubtitleVideoExportRequest
import com.soseolgayumossi.taption.export.BurnedSubtitleVideoExportResult
import com.soseolgayumossi.taption.export.BurnedSubtitleVideoExporter
import com.soseolgayumossi.taption.subtitle.FrameClockSync
import com.soseolgayumossi.taption.subtitle.SrtParser
import com.soseolgayumossi.taption.subtitle.SubtitleImportNormalizer
import com.soseolgayumossi.taption.subtitle.SubtitleSegment
import com.soseolgayumossi.taption.subtitle.SubtitleTimelineRows
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.util.UUID
import kotlin.math.max

@Composable
@UnstableApi
internal fun TaptionAndroidApp(viewModel: TaptionAndroidViewModel = viewModel()) {
    val context = LocalContext.current
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val hostActivity = remember(context) { context.findActivity() }
    val player = remember(context) {
        ExoPlayer.Builder(context).build().apply {
            playWhenReady = false
        }
    }

    LaunchedEffect(context.applicationContext) {
        viewModel.bootstrapPremiumBilling(context.applicationContext)
    }

    val openVideoLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument()
    ) { uri ->
        uri ?: return@rememberLauncherForActivityResult
        takePersistableReadPermission(context, uri)
        viewModel.onVideoSelected(context, uri)
    }

    val openSubtitleLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument()
    ) { uri ->
        uri ?: return@rememberLauncherForActivityResult
        takePersistableReadPermission(context, uri)
        viewModel.onSubtitleSelected(context, uri)
    }

    DisposableEffect(player) {
        val listener = object : Player.Listener {
            override fun onPlaybackStateChanged(playbackState: Int) {
                viewModel.onPlayerSnapshot(player.currentPosition, player.duration)
            }
        }
        player.addListener(listener)
        onDispose {
            player.removeListener(listener)
            player.release()
        }
    }

    LaunchedEffect(state.videoUri) {
        val videoUri = state.videoUri
        if (videoUri == null) {
            player.clearMediaItems()
            viewModel.onPlayerSnapshot(0L, 0L)
            return@LaunchedEffect
        }

        player.setMediaItem(MediaItem.fromUri(videoUri))
        player.prepare()
    }

    LaunchedEffect(state.videoUri, state.exportState.isRunning) {
        val videoUri = state.videoUri
        if (state.exportState.isRunning) {
            player.pause()
            player.stop()
            player.clearMediaItems()
            return@LaunchedEffect
        }

        if (videoUri == null) {
            return@LaunchedEffect
        }

        val currentUri = player.currentMediaItem?.localConfiguration?.uri
        if (currentUri != videoUri) {
            player.setMediaItem(MediaItem.fromUri(videoUri))
            player.prepare()
        }
    }

    LaunchedEffect(player) {
        while (true) {
            val videoFps = player.videoFormat?.frameRate?.takeIf { it.isFinite() && it > 0f }?.toDouble()
            viewModel.onVideoFpsDetected(videoFps)
            viewModel.onPlayerSnapshot(player.currentPosition, player.duration)
            delay(100)
        }
    }

    MaterialTheme {
        Surface(modifier = Modifier.fillMaxSize(), color = Color(0xFF090B10)) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp)
            ) {
                Header(
                    state = state,
                    onOpenVideo = { openVideoLauncher.launch(arrayOf("video/*")) },
                    onOpenSubtitle = {
                        openSubtitleLauncher.launch(
                            arrayOf("application/x-subrip", "text/plain", "text/*")
                        )
                    },
                    onExportBurnedVideo = {
                        player.pause()
                        player.stop()
                        player.clearMediaItems()
                        viewModel.onBurnedVideoExportTapped(context)
                    },
                    onPurchasePremium = {
                        val activity = hostActivity
                        if (activity == null) {
                            viewModel.onPremiumActivityUnavailable()
                        } else {
                            viewModel.onPremiumPurchaseRequested(activity)
                        }
                    },
                    onRestorePremium = { viewModel.onPremiumRestoreRequested() },
                    onDismissPremiumGate = { viewModel.dismissPremiumGate() },
                    onSelectDebugOverride = { override ->
                        viewModel.onPremiumDebugOverrideSelected(override)
                    },
                )

                PlayerCard(player = player, hasVideo = state.videoUri != null)

                TimelineCard(
                    state = state,
                    onSeekFraction = { fraction ->
                        val targetMs = (state.durationMs.toDouble() * fraction.toDouble())
                            .toLong()
                            .coerceIn(0L, max(0L, state.durationMs))
                        player.seekTo(targetMs)
                        viewModel.onPlayerSnapshot(targetMs, player.duration)
                    }
                )

                SubtitleListCard(
                    state = state,
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxWidth()
                )
            }
        }
    }
}

@UnstableApi
internal class TaptionAndroidViewModel : ViewModel() {
    private val _uiState = MutableStateFlow(TaptionAndroidUiState())
    val uiState: StateFlow<TaptionAndroidUiState> = _uiState.asStateFlow()

    private var rawSubtitles: List<SubtitleSegment> = emptyList()
    private var activeExporter: BurnedSubtitleVideoExporter? = null
    private var premiumBillingBackend: AndroidPremiumBillingBackend? = null

    fun bootstrapPremiumBilling(context: Context) {
        if (premiumBillingBackend != null) return

        val backend = AndroidPremiumBillingBackend(context) { snapshot ->
            applyPremiumBillingSnapshot(snapshot)
        }
        premiumBillingBackend = backend
        backend.start()
    }

    fun onVideoSelected(context: Context, uri: Uri) {
        val current = _uiState.value
        _uiState.value = current.copy(
            videoUri = uri,
            videoName = context.contentResolver.displayName(uri),
            currentPositionMs = 0L,
            currentFrame = 0,
            durationMs = 0L,
            activeSubtitleId = null,
            errorMessage = null,
            statusMessage = if (rawSubtitles.isEmpty()) {
                "Video ready. Open an SRT file to populate the timeline."
            } else {
                "Video reloaded. Subtitle timing will snap once media metadata arrives."
            },
        )
        reprojectSubtitles()
    }

    fun onSubtitleSelected(context: Context, uri: Uri) {
        val subtitleText = context.contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
        if (subtitleText.isNullOrBlank()) {
            _uiState.value = _uiState.value.copy(
                subtitleUri = uri,
                subtitleName = context.contentResolver.displayName(uri),
                errorMessage = "The selected subtitle file was empty.",
                statusMessage = "Subtitle import failed."
            )
            return
        }

        val parsed = SrtParser.parse(subtitleText)
        rawSubtitles = parsed
        _uiState.value = _uiState.value.copy(
            subtitleUri = uri,
            subtitleName = context.contentResolver.displayName(uri),
            errorMessage = null,
        )
        reprojectSubtitles()
    }

    fun onVideoFpsDetected(fps: Double?) {
        val nextFps = fps?.let(FrameClockSync::normalizeFps) ?: FrameClockSync.DEFAULT_FPS
        if (kotlin.math.abs(nextFps - _uiState.value.fps) <= 0.0001) return
        _uiState.value = _uiState.value.copy(fps = nextFps)
        reprojectSubtitles()
    }

    fun onPlayerSnapshot(positionMs: Long, durationMs: Long) {
        val safeDuration = when {
            durationMs == C.TIME_UNSET -> 0L
            durationMs < 0L -> 0L
            else -> durationMs
        }
        val safePosition = max(0L, positionMs)
        val previous = _uiState.value

        if (safeDuration != previous.durationMs) {
            _uiState.value = previous.copy(durationMs = safeDuration)
            reprojectSubtitles()
        }

        val current = _uiState.value
        val totalFrames = max(1, current.totalFrames)
        val currentFrame = FrameClockSync.clampedFrame(
            FrameClockSync.frameFor(safePosition / 1000.0, current.fps),
            totalFrames,
        )
        val activeSubtitleId = FrameClockSync.activeSegmentId(current.subtitles, currentFrame, current.fps)
        _uiState.value = current.copy(
            currentPositionMs = safePosition,
            currentFrame = currentFrame,
            activeSubtitleId = activeSubtitleId,
        )
    }

    fun onBurnedVideoExportTapped(context: Context) {
        val current = _uiState.value
        if (!current.premiumBilling.isPremiumActive) {
            _uiState.value = current.copy(isPremiumGateVisible = true)
            return
        }

        startBurnedVideoExport(context)
    }

    fun onPremiumPurchaseRequested(activity: Activity) {
        _uiState.value = _uiState.value.copy(isPremiumGateVisible = true)
        premiumBillingBackend?.purchase(activity) ?: applyPremiumBillingSnapshot(
            _uiState.value.premiumBilling.copy(
                errorMessage = "Premium billing backend unavailable.",
            )
        )
    }

    fun onPremiumRestoreRequested() {
        _uiState.value = _uiState.value.copy(isPremiumGateVisible = true)
        premiumBillingBackend?.restore() ?: applyPremiumBillingSnapshot(
            _uiState.value.premiumBilling.copy(
                errorMessage = "Premium billing backend unavailable.",
            )
        )
    }

    fun dismissPremiumGate() {
        _uiState.value = _uiState.value.copy(isPremiumGateVisible = false)
    }

    fun onPremiumDebugOverrideSelected(override: PremiumDebugOverride) {
        _uiState.value = _uiState.value.copy(isPremiumGateVisible = true)
        premiumBillingBackend?.setDebugOverride(override) ?: applyPremiumBillingSnapshot(
            _uiState.value.premiumBilling.copy(
                debugOverride = override,
            )
        )
    }

    fun onPremiumActivityUnavailable() {
        _uiState.value = _uiState.value.copy(isPremiumGateVisible = true)
        applyPremiumBillingSnapshot(
            _uiState.value.premiumBilling.copy(
                errorMessage = "Premium purchase needs an Activity host.",
            )
        )
    }

    private fun startBurnedVideoExport(context: Context) {
        val current = _uiState.value
        val videoUri = current.videoUri
        if (videoUri == null) {
            _uiState.value = current.withExportState(
                BurnedVideoExportUiState.error("Open a video before exporting a burned-in subtitle video.")
            )
            return
        }
        if (current.subtitles.isEmpty()) {
            _uiState.value = current.withExportState(
                BurnedVideoExportUiState.error("Load subtitle rows before exporting a burned-in subtitle video.")
            )
            return
        }

        activeExporter?.cancel()
        val exporter = BurnedSubtitleVideoExporter(context.applicationContext)
        activeExporter = exporter
        _uiState.value = current.withExportState(
            BurnedVideoExportUiState.inFlight(
                message = "Preparing burned-in subtitle export..."
            )
        )

        exporter.export(
            request = BurnedSubtitleVideoExportRequest(
                videoUriString = videoUri.toString(),
                videoName = current.videoName ?: "video",
                subtitles = current.subtitles,
            ),
            callback = object : BurnedSubtitleVideoExporter.Callback {
                override fun onStarted(outputFile: java.io.File) {
                    _uiState.value = _uiState.value.withExportState(
                        BurnedVideoExportUiState.inFlight(
                            message = "Export started: ${outputFile.name}",
                            outputFileName = outputFile.name,
                            outputFilePath = outputFile.absolutePath,
                        )
                    )
                }

                override fun onProgress(progressState: Int, progressPercent: Int?) {
                    _uiState.value = _uiState.value.withExportState(
                        BurnedVideoExportUiState.inFlight(
                            message = exportProgressMessage(progressState, progressPercent),
                            progressPercent = progressPercent,
                            outputFileName = _uiState.value.exportState.outputFileName,
                            outputFilePath = _uiState.value.exportState.outputFilePath,
                        )
                    )
                }

                override fun onCompleted(result: BurnedSubtitleVideoExportResult) {
                    if (activeExporter === exporter) {
                        activeExporter = null
                    }
                    _uiState.value = _uiState.value.withExportState(
                        BurnedVideoExportUiState.success(
                            message = if (result.fallbackApplied) {
                                "Export completed with fallback: ${result.outputFile.name}"
                            } else {
                                "Export completed: ${result.outputFile.name}"
                            },
                            outputFileName = result.outputFile.name,
                            outputFilePath = result.outputFile.absolutePath,
                        )
                    )
                }

                override fun onError(message: String) {
                    if (activeExporter === exporter) {
                        activeExporter = null
                    }
                    _uiState.value = _uiState.value.withExportState(
                        BurnedVideoExportUiState.error(message)
                    )
                }
            }
        )
    }

    private fun applyPremiumBillingSnapshot(snapshot: PremiumBillingSnapshot) {
        val current = _uiState.value
        _uiState.value = current.copy(
            premiumBilling = snapshot,
            isPremiumGateVisible = if (snapshot.isPremiumActive) {
                false
            } else {
                current.isPremiumGateVisible
            },
        )
    }

    private fun reprojectSubtitles() {
        val current = _uiState.value
        val hasVideoTiming = current.durationMs > 0L
        val normalized = SubtitleImportNormalizer.normalizeImportedSubtitles(
            importedSegments = rawSubtitles,
            fps = current.fps,
            hasVideoTiming = hasVideoTiming,
        )
        val overlapIds = SubtitleTimelineRows.overlappingSegmentIds(normalized, current.fps)
        val durationSeconds = max(
            current.durationMs / 1000.0,
            normalized.maxOfOrNull { it.end } ?: 0.0
        )
        val totalFrames = max(
            FrameClockSync.frameCount(durationSeconds, current.fps),
            FrameClockSync.maxUpperFrame(normalized, current.fps),
        )
        val currentFrame = FrameClockSync.clampedFrame(
            FrameClockSync.frameFor(current.currentPositionMs / 1000.0, current.fps),
            totalFrames,
        )
        val activeSubtitleId = FrameClockSync.activeSegmentId(normalized, currentFrame, current.fps)
        val rows = SubtitleTimelineRows.rows(
            segments = normalized,
            duration = durationSeconds,
            fps = current.fps,
            includeLeading = true,
            includeTrailing = durationSeconds > 0.0,
        )
        val timelineRows = rows.map { segment ->
            val range = FrameClockSync.segmentFrameRange(segment, current.fps)
            TimelineSegmentUi(
                id = segment.id,
                label = if (segment.isGap) "Gap" else segment.text,
                startFrame = range.first,
                endFrame = range.last,
                isGap = segment.isGap,
                isOverlap = overlapIds.contains(segment.id),
            )
        }

        _uiState.value = current.copy(
            subtitles = normalized,
            timelineRows = timelineRows,
            overlapIds = overlapIds,
            totalFrames = totalFrames,
            currentFrame = currentFrame,
            activeSubtitleId = activeSubtitleId,
            errorMessage = current.errorMessage,
            statusMessage = buildStatusMessage(
                hasVideo = current.videoUri != null,
                subtitleCount = normalized.size,
                overlapCount = overlapIds.size,
            ),
        )
    }

    private fun buildStatusMessage(hasVideo: Boolean, subtitleCount: Int, overlapCount: Int): String {
        return when {
            !hasVideo && subtitleCount == 0 -> "Open a video and an SRT file to begin."
            hasVideo && subtitleCount == 0 -> "Video ready. Open an SRT file to populate the timeline."
            overlapCount > 0 -> "Loaded $subtitleCount subtitle rows. $overlapCount overlap markers need review."
            else -> "Loaded $subtitleCount subtitle rows."
        }
    }

    override fun onCleared() {
        activeExporter?.cancel()
        activeExporter = null
        premiumBillingBackend?.close()
        premiumBillingBackend = null
        super.onCleared()
    }
}

internal data class TaptionAndroidUiState(
    val videoUri: Uri? = null,
    val videoName: String? = null,
    val subtitleUri: Uri? = null,
    val subtitleName: String? = null,
    val subtitles: List<SubtitleSegment> = emptyList(),
    val timelineRows: List<TimelineSegmentUi> = emptyList(),
    val overlapIds: Set<UUID> = emptySet(),
    val fps: Double = FrameClockSync.DEFAULT_FPS,
    val durationMs: Long = 0L,
    val currentPositionMs: Long = 0L,
    val currentFrame: Int = 0,
    val totalFrames: Int = 0,
    val activeSubtitleId: UUID? = null,
    val statusMessage: String = "Open a video and an SRT file to begin.",
    val errorMessage: String? = null,
    val premiumBilling: PremiumBillingSnapshot = PremiumBillingSnapshot(),
    val isPremiumGateVisible: Boolean = false,
    val exportState: BurnedVideoExportUiState = BurnedVideoExportUiState(),
)

internal data class BurnedVideoExportUiState(
    val isRunning: Boolean = false,
    val isError: Boolean = false,
    val message: String? = null,
    val progressPercent: Int? = null,
    val outputFileName: String? = null,
    val outputFilePath: String? = null,
) {
    companion object {
        fun inFlight(
            message: String,
            progressPercent: Int? = null,
            outputFileName: String? = null,
            outputFilePath: String? = null,
        ) = BurnedVideoExportUiState(
            isRunning = true,
            isError = false,
            message = message,
            progressPercent = progressPercent,
            outputFileName = outputFileName,
            outputFilePath = outputFilePath,
        )

        fun success(
            message: String,
            outputFileName: String,
            outputFilePath: String,
        ) = BurnedVideoExportUiState(
            isRunning = false,
            isError = false,
            message = message,
            progressPercent = 100,
            outputFileName = outputFileName,
            outputFilePath = outputFilePath,
        )

        fun error(message: String) = BurnedVideoExportUiState(
            isRunning = false,
            isError = true,
            message = message,
            progressPercent = null,
        )
    }
}

internal data class TimelineSegmentUi(
    val id: UUID,
    val label: String,
    val startFrame: Int,
    val endFrame: Int,
    val isGap: Boolean,
    val isOverlap: Boolean,
)

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Header(
    state: TaptionAndroidUiState,
    onOpenVideo: () -> Unit,
    onOpenSubtitle: () -> Unit,
    onExportBurnedVideo: () -> Unit,
    onPurchasePremium: () -> Unit,
    onRestorePremium: () -> Unit,
    onDismissPremiumGate: () -> Unit,
    onSelectDebugOverride: (PremiumDebugOverride) -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(
            text = "Taption Android Starter",
            style = MaterialTheme.typography.headlineSmall,
            color = Color.White,
            fontWeight = FontWeight.SemiBold,
        )

        Text(
            text = state.statusMessage,
            style = MaterialTheme.typography.bodyMedium,
            color = Color(0xFFB7C4D8),
        )

        state.errorMessage?.let { message ->
            Text(
                text = message,
                style = MaterialTheme.typography.bodyMedium,
                color = Color(0xFFFF7B7B),
            )
        }

        if (shouldShowPremiumStatusBanner(state.premiumBilling, state.isPremiumGateVisible)) {
            Text(
                text = state.premiumBilling.errorMessage ?: state.premiumBilling.statusMessage.orEmpty(),
                style = MaterialTheme.typography.bodyMedium,
                color = premiumStatusColor(state.premiumBilling),
            )
        }

        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            OutlinedButton(onClick = onOpenVideo) {
                Text("Open Video")
            }
            OutlinedButton(onClick = onOpenSubtitle) {
                Text("Open SRT")
            }
            OutlinedButton(
                onClick = onExportBurnedVideo,
                enabled = !state.exportState.isRunning &&
                    !state.premiumBilling.isPurchasing &&
                    !state.premiumBilling.isRestoring,
            ) {
                Text(
                    when {
                        state.exportState.isRunning -> "Exporting..."
                        state.premiumBilling.isPremiumActive -> "Export Burned Video"
                        else -> "Premium Export"
                    }
                )
            }
        }

        state.exportState.message?.let { message ->
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    text = message,
                    style = MaterialTheme.typography.bodyMedium,
                    color = when {
                        state.exportState.isError -> Color(0xFFFF8A8A)
                        state.exportState.isRunning -> Color(0xFFFFD36A)
                        else -> Color(0xFF76E4A3)
                    },
                )
                state.exportState.progressPercent?.takeIf { state.exportState.isRunning }?.let { progress ->
                    LinearProgressIndicator(
                        progress = { progress / 100f },
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                state.exportState.outputFilePath?.let { path ->
                    Text(
                        text = path,
                        style = MaterialTheme.typography.bodySmall,
                        color = Color(0xFF7F93B2),
                    )
                }
            }
        }

        if (state.isPremiumGateVisible) {
            PremiumGateCard(
                premiumBilling = state.premiumBilling,
                onPurchasePremium = onPurchasePremium,
                onRestorePremium = onRestorePremium,
                onDismissPremiumGate = onDismissPremiumGate,
                onSelectDebugOverride = onSelectDebugOverride,
            )
        }

        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            AssistChip(onClick = {}, label = {
                Text(state.videoName ?: "No video loaded")
            })
            AssistChip(onClick = {}, label = {
                Text(state.subtitleName ?: "No subtitle loaded")
            })
            AssistChip(onClick = {}, label = {
                Text("FPS ${"%.2f".format(state.fps)}")
            })
            AssistChip(onClick = {}, label = {
                Text("Rows ${state.subtitles.size}")
            })
            AssistChip(onClick = {}, label = {
                Text("Overlaps ${state.overlapIds.size}")
            })
            AssistChip(onClick = {}, label = {
                Text(if (state.premiumBilling.isPremiumActive) "Plan Premium" else "Plan Free")
            })
            AssistChip(onClick = {}, label = {
                Text(premiumModeChipText(state.premiumBilling))
            })
        }
    }
}

@Composable
private fun PremiumGateCard(
    premiumBilling: PremiumBillingSnapshot,
    onPurchasePremium: () -> Unit,
    onRestorePremium: () -> Unit,
    onDismissPremiumGate: () -> Unit,
    onSelectDebugOverride: (PremiumDebugOverride) -> Unit,
) {
    Card(
        modifier = Modifier.fillMaxWidth(),
        colors = CardDefaults.cardColors(containerColor = Color(0xFF121824)),
    ) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Text(
                text = "Premium",
                style = MaterialTheme.typography.titleMedium,
                color = Color.White,
                fontWeight = FontWeight.SemiBold,
            )
            Text(
                text = "Burned subtitle video export is a Premium action in the Android starter.",
                style = MaterialTheme.typography.bodyMedium,
                color = Color(0xFFDCE7F7),
            )
            Text(
                text = premiumBilling.product.description,
                style = MaterialTheme.typography.bodySmall,
                color = Color(0xFF9FB3D3),
            )
            premiumBilling.product.displayPrice
                .takeIf { it.isNotBlank() }
                ?.let { price ->
                    Text(
                        text = price,
                        style = MaterialTheme.typography.bodySmall,
                        color = Color(0xFFFFD36A),
                        fontWeight = FontWeight.SemiBold,
                    )
                }

            premiumBilling.errorMessage?.let { message ->
                Text(
                    text = message,
                    style = MaterialTheme.typography.bodySmall,
                    color = Color(0xFFFF8A8A),
                )
            } ?: premiumBilling.statusMessage?.let { message ->
                Text(
                    text = message,
                    style = MaterialTheme.typography.bodySmall,
                    color = premiumStatusColor(premiumBilling),
                )
            }

            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                OutlinedButton(
                    onClick = onPurchasePremium,
                    enabled = !premiumBilling.isPurchasing &&
                        !premiumBilling.isRestoring &&
                        premiumBilling.usesLiveBilling &&
                        premiumBilling.connectionState == com.soseolgayumossi.taption.billing.PremiumBillingConnectionState.READY,
                ) {
                    Text(if (premiumBilling.isPurchasing) "Purchasing..." else "Unlock Premium")
                }
                OutlinedButton(
                    onClick = onRestorePremium,
                    enabled = !premiumBilling.isPurchasing && !premiumBilling.isRestoring,
                ) {
                    Text(if (premiumBilling.isRestoring) "Restoring..." else "Restore Purchases")
                }
                OutlinedButton(
                    onClick = onDismissPremiumGate,
                    enabled = !premiumBilling.isPurchasing,
                ) {
                    Text("Not Now")
                }
            }

            if (BuildConfig.DEBUG) {
                HorizontalDivider(color = Color(0xFF243044))
                Text(
                    text = "Debug Premium Override",
                    style = MaterialTheme.typography.labelLarge,
                    color = Color(0xFF9FB3D3),
                )
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    DebugOverrideChip(
                        label = "Live",
                        isSelected = premiumBilling.debugOverride == PremiumDebugOverride.LIVE,
                        onClick = { onSelectDebugOverride(PremiumDebugOverride.LIVE) },
                    )
                    DebugOverrideChip(
                        label = "Free",
                        isSelected = premiumBilling.debugOverride == PremiumDebugOverride.FREE,
                        onClick = { onSelectDebugOverride(PremiumDebugOverride.FREE) },
                    )
                    DebugOverrideChip(
                        label = "Premium",
                        isSelected = premiumBilling.debugOverride == PremiumDebugOverride.PREMIUM,
                        onClick = { onSelectDebugOverride(PremiumDebugOverride.PREMIUM) },
                    )
                }
            }
        }
    }
}

@Composable
private fun DebugOverrideChip(
    label: String,
    isSelected: Boolean,
    onClick: () -> Unit,
) {
    AssistChip(
        onClick = onClick,
        label = { Text(label) },
        modifier = if (isSelected) {
            Modifier.border(1.dp, Color(0xFF76E4A3), RoundedCornerShape(999.dp))
        } else {
            Modifier
        },
    )
}

@Composable
private fun PlayerCard(player: ExoPlayer, hasVideo: Boolean) {
    Card(
        modifier = Modifier.fillMaxWidth(),
        colors = CardDefaults.cardColors(containerColor = Color(0xFF10141C))
    ) {
        if (hasVideo) {
            AndroidView(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(240.dp),
                factory = { context ->
                    PlayerView(context).apply {
                        useController = true
                        this.player = player
                    }
                },
                update = { view ->
                    view.player = player
                }
            )
        } else {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(240.dp)
                    .background(Color(0xFF0B0E14)),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = "Open a video to start playback.",
                    color = Color(0xFF93A3BC),
                    style = MaterialTheme.typography.bodyLarge,
                )
            }
        }
    }
}

@Composable
private fun TimelineCard(
    state: TaptionAndroidUiState,
    onSeekFraction: (Float) -> Unit,
) {
    Card(
        modifier = Modifier.fillMaxWidth(),
        colors = CardDefaults.cardColors(containerColor = Color(0xFF10141C))
    ) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "Timeline",
                    style = MaterialTheme.typography.titleMedium,
                    color = Color.White,
                    fontWeight = FontWeight.Medium,
                )
                Text(
                    text = "${FrameClockSync.clockTextMillis(state.currentPositionMs)} / ${FrameClockSync.clockTextMillis(state.durationMs)}",
                    style = MaterialTheme.typography.bodyMedium,
                    color = Color(0xFF9DB4D4),
                )
            }

            TimelineOverview(
                state = state,
                onSeekFraction = onSeekFraction,
            )

            Slider(
                value = if (state.durationMs > 0L) {
                    (state.currentPositionMs.toFloat() / state.durationMs.toFloat()).coerceIn(0f, 1f)
                } else {
                    0f
                },
                onValueChange = { onSeekFraction(it) },
                enabled = state.durationMs > 0L,
            )

            Text(
                text = "Playhead F ${state.currentFrame} / ${state.totalFrames}",
                style = MaterialTheme.typography.bodySmall,
                color = Color(0xFF91A6C4),
            )
        }
    }
}

@Composable
private fun TimelineOverview(
    state: TaptionAndroidUiState,
    onSeekFraction: (Float) -> Unit,
) {
    val totalFrames = max(1, state.totalFrames)
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(108.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(Color(0xFF0B0E14))
            .border(1.dp, Color(0xFF243044), RoundedCornerShape(16.dp))
            .pointerInput(totalFrames) {
                detectTapGestures { offset ->
                    val width = size.width.toFloat().coerceAtLeast(1f)
                    onSeekFraction((offset.x / width).coerceIn(0f, 1f))
                }
            }
    ) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val frameWidth = size.width / totalFrames.toFloat()

            for (segment in state.timelineRows) {
                val startX = segment.startFrame * frameWidth
                val endX = segment.endFrame * frameWidth
                val width = (endX - startX).coerceAtLeast(2f)
                val color = when {
                    segment.isGap -> Color(0xFF1D232F)
                    segment.isOverlap -> Color(0xFFFF6B6B)
                    state.activeSubtitleId == segment.id -> Color(0xFF73D7FF)
                    else -> Color(0xFF2E9BFF)
                }
                drawRoundRect(
                    color = color,
                    topLeft = Offset(startX, if (segment.isGap) size.height * 0.62f else size.height * 0.18f),
                    size = androidx.compose.ui.geometry.Size(width, if (segment.isGap) size.height * 0.16f else size.height * 0.44f),
                    cornerRadius = CornerRadius(12f, 12f),
                )
            }

            val playheadX = state.currentFrame * frameWidth
            drawLine(
                color = Color(0xFFFF6E6E),
                start = Offset(playheadX, 0f),
                end = Offset(playheadX, size.height),
                strokeWidth = 3f,
            )
        }
    }
}

@Composable
private fun SubtitleListCard(
    state: TaptionAndroidUiState,
    modifier: Modifier = Modifier,
) {
    Card(
        modifier = modifier,
        colors = CardDefaults.cardColors(containerColor = Color(0xFF10141C))
    ) {
        Column(modifier = Modifier.fillMaxSize()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(16.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "Subtitles",
                    style = MaterialTheme.typography.titleMedium,
                    color = Color.White,
                    fontWeight = FontWeight.Medium,
                )
                Text(
                    text = "${state.subtitles.size} rows",
                    style = MaterialTheme.typography.bodyMedium,
                    color = Color(0xFF91A6C4),
                )
            }

            HorizontalDivider(color = Color(0xFF222C3D))

            if (state.subtitles.isEmpty()) {
                Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = "No subtitle rows loaded yet.",
                        color = Color(0xFF8C9CB3),
                        style = MaterialTheme.typography.bodyLarge,
                    )
                }
            } else {
                LazyColumn(
                    modifier = Modifier.fillMaxSize(),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    items(state.subtitles, key = { it.id }) { segment ->
                        SubtitleRow(
                            segment = segment,
                            isActive = state.activeSubtitleId == segment.id,
                            isOverlap = state.overlapIds.contains(segment.id),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun SubtitleRow(
    segment: SubtitleSegment,
    isActive: Boolean,
    isOverlap: Boolean,
) {
    val borderColor = when {
        isOverlap -> Color(0xFFFF6B6B)
        isActive -> Color(0xFF5DD2FF)
        else -> Color(0xFF1E2633)
    }
    val background = when {
        isOverlap -> Color(0x332D0F14)
        isActive -> Color(0x1F4DAEFF)
        else -> Color.Transparent
    }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(background)
            .border(1.dp, borderColor, RoundedCornerShape(14.dp))
            .padding(horizontal = 14.dp, vertical = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = "%02d".format(segment.index),
            color = Color(0xFF91A6C4),
            style = MaterialTheme.typography.labelLarge,
            fontWeight = FontWeight.SemiBold,
        )

        Text(
            text = "${FrameClockSync.clockTextMillis((segment.start * 1000).toLong())} - ${FrameClockSync.clockTextMillis((segment.end * 1000).toLong())}",
            color = Color(0xFFDCE7F7),
            style = MaterialTheme.typography.bodySmall,
            modifier = Modifier.width(112.dp),
        )

        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = segment.text,
                color = Color.White,
                style = MaterialTheme.typography.bodyLarge,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            if (segment.speaker != null) {
                Spacer(modifier = Modifier.size(4.dp))
                Text(
                    text = "Speaker ${segment.speaker}",
                    color = Color(0xFF7AB9FF),
                    style = MaterialTheme.typography.labelMedium,
                )
            }
        }

        if (isOverlap) {
            Text(
                text = "Overlap",
                color = Color(0xFFFF8A8A),
                style = MaterialTheme.typography.labelMedium,
                fontWeight = FontWeight.SemiBold,
            )
        }
    }
}

private fun takePersistableReadPermission(context: Context, uri: Uri) {
    runCatching {
        context.contentResolver.takePersistableUriPermission(
            uri,
            Intent.FLAG_GRANT_READ_URI_PERMISSION
        )
    }
}

private fun ContentResolver.displayName(uri: Uri): String {
    query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
        val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
        if (nameIndex >= 0 && cursor.moveToFirst()) {
            return cursor.getString(nameIndex)
        }
    }
    return uri.lastPathSegment ?: "Unnamed file"
}

private fun TaptionAndroidUiState.withExportState(exportState: BurnedVideoExportUiState): TaptionAndroidUiState {
    return copy(
        exportState = exportState,
        errorMessage = if (exportState.isError) exportState.message else null,
    )
}

@UnstableApi
private fun exportProgressMessage(progressState: Int, progressPercent: Int?): String {
    return when {
        progressPercent != null -> "Exporting burned video... $progressPercent%"
        progressState == androidx.media3.transformer.Transformer.PROGRESS_STATE_WAITING_FOR_AVAILABILITY ->
            "Waiting for export progress..."
        progressState == androidx.media3.transformer.Transformer.PROGRESS_STATE_AVAILABLE ->
            "Exporting burned video..."
        progressState == androidx.media3.transformer.Transformer.PROGRESS_STATE_UNAVAILABLE ->
            "Export is running. Progress unavailable on this device."
        else -> "Preparing burned-in subtitle export..."
    }
}

private fun shouldShowPremiumStatusBanner(
    premiumBilling: PremiumBillingSnapshot,
    isGateVisible: Boolean,
): Boolean {
    if (isGateVisible) return false
    if (premiumBilling.errorMessage != null) return true
    if (premiumBilling.isPurchasing || premiumBilling.isRestoring) return true
    if (premiumBilling.debugOverride != PremiumDebugOverride.LIVE) return true
    if (premiumBilling.entitlement.isPremiumActive) return true
    return premiumBilling.entitlement.status == com.soseolgayumossi.taption.billing.PremiumEntitlementStatus.PENDING
}

private fun premiumStatusColor(premiumBilling: PremiumBillingSnapshot): Color {
    return when {
        premiumBilling.errorMessage != null -> Color(0xFFFF8A8A)
        premiumBilling.isPremiumActive -> Color(0xFF76E4A3)
        premiumBilling.isPurchasing || premiumBilling.isRestoring -> Color(0xFFFFD36A)
        premiumBilling.debugOverride != PremiumDebugOverride.LIVE -> Color(0xFF7BC3FF)
        else -> Color(0xFF9FB3D3)
    }
}

private fun premiumModeChipText(premiumBilling: PremiumBillingSnapshot): String {
    return when (premiumBilling.debugOverride) {
        PremiumDebugOverride.LIVE -> "Mode Live"
        PremiumDebugOverride.FREE -> "Mode Debug Free"
        PremiumDebugOverride.PREMIUM -> "Mode Debug Premium"
    }
}

private tailrec fun Context.findActivity(): Activity? {
    return when (this) {
        is Activity -> this
        is ContextWrapper -> baseContext.findActivity()
        else -> null
    }
}
