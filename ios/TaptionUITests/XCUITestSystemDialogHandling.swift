import XCTest

/// Shared system-dialog / permission handling for the real-touch lane so an
/// unattended host-driven run never stalls on an iOS permission or system
/// alert.
///
/// Coverage is honest and layered:
///   * The app's own first-launch "Allow Folder Access" prompt is suppressed by
///     the `AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT` launch env (set by
///     `applyTaptionTestDefaults()` and by `run_all_taption_tests.sh`).
///   * Host-side Automation Mode (the gate that blocks XCUITest touch injection
///     on a physical device) is enabled out-of-band by
///     `Scripts/enable_xcui_host_automation.sh` and verified by the run script's
///     preflight — it is a Mac/device setup step, not something a test can do.
///   * Any *system* alert that still appears mid-run (a Files/Photos picker
///     permission, "Allow", "OK", "Select") is dismissed by the interruption
///     monitor below. UI interruption monitors only fire on the NEXT
///     interaction with the app, so callers must perform a benign tap after
///     arming it (the lane's first real gesture already does this).
extension XCTestCase {
    /// Common affirmative button labels on iOS system alerts / pickers.
    private static let systemDialogAllowLabels = [
        "Allow", "Allow Access to All Photos", "OK", "Select", "Continue",
        "허용", "확인", "선택",
    ]

    /// Arm a monitor that taps through any system permission/alert that appears
    /// during the test. Returns the registration token (kept alive by XCTest).
    @discardableResult
    func installSystemDialogAllowMonitor() -> NSObjectProtocol {
        return addUIInterruptionMonitor(withDescription: "system-dialog-allow") { element in
            for label in Self.systemDialogAllowLabels {
                let button = element.buttons[label]
                if button.exists && button.isHittable {
                    button.tap()
                    return true
                }
            }
            return false
        }
    }
}

extension XCUIApplication {
    /// Centralizes the launch flags every real-touch test needs to run
    /// unattended and deterministically (internal channel + suppressed
    /// folder prompt + fixed en-US locale). Opt-in — existing tests that set
    /// these inline keep working; new tests call this first.
    func applyTaptionTestDefaults() {
        launchEnvironment["AISS_SUPPRESS_STARTUP_FOLDER_ACCESS_PROMPT"] = "1"
        launchEnvironment["AISS_APP_CHANNEL"] = "internal"
        launchEnvironment["AISS_SUPPRESS_CORE_TUTORIAL"] = "1"
        launchArguments.append(contentsOf: ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
    }
}

// MARK: - Live playhead time/frame seam

/// The product renders ONE time/frame widget, and its location is a user
/// setting (`EditorInterfaceSettings.timeFrameWidgetLocation`). The current
/// default is `.playhead`, which publishes `widget.playhead.time_frame`
/// (`TimelinePlayheadView.PlayheadTimeFrameWidget`); the video-panel badge
/// `label.video.time` (`VideoPlayerPanelOverlays.PlaybackPositionBadgeView`)
/// only exists while the setting is `.videoWidget`.
///
/// A harness that hard-codes `label.video.time` therefore reports "Missing
/// video time label" on a default-configured device even though the product is
/// correct. Every lane must resolve whichever seam the live configuration
/// publishes.
enum TaptionPlayheadTimeSeam {
    static let playheadWidgetIdentifier = "widget.playhead.time_frame"
    static let videoBadgeIdentifier = "label.video.time"

    static func element(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier == %@ OR identifier == %@",
                playheadWidgetIdentifier,
                videoBadgeIdentifier
            )
        ).firstMatch
    }

    /// Which seam actually resolved, for failure text and attachments.
    static func resolvedSeamDescription(in app: XCUIApplication) -> String {
        let playhead = app.descendants(matching: .any)[playheadWidgetIdentifier].firstMatch
        let badge = app.descendants(matching: .any)[videoBadgeIdentifier].firstMatch
        return "playhead_widget=\(playhead.exists) video_badge=\(badge.exists)"
    }
}

extension XCTestCase {
    /// Bounded wait that reports the MEASURED wait back to the caller so a
    /// failure message can separate "never happened" from "happened later than
    /// the harness budget". Never unwraps optimistically.
    @discardableResult
    func waitForHarnessCondition(
        timeout: TimeInterval,
        pollInterval: TimeInterval = 0.05,
        _ condition: () -> Bool
    ) -> (satisfied: Bool, waitedSeconds: Double) {
        let started = ProcessInfo.processInfo.systemUptime
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() {
                return (true, ProcessInfo.processInfo.systemUptime - started)
            }
            RunLoop.current.run(until: Date().addingTimeInterval(pollInterval))
        }
        let satisfied = condition()
        return (satisfied, ProcessInfo.processInfo.systemUptime - started)
    }

    /// Waits for the live playhead time/frame seam and fails as a HARNESS
    /// precondition (naming both candidate identifiers) instead of asserting a
    /// stale one.
    @discardableResult
    func waitForPlayheadTimeLabel(
        _ app: XCUIApplication,
        timeout: TimeInterval = 30,
        step: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> XCUIElement {
        let element = TaptionPlayheadTimeSeam.element(in: app)
        let outcome = waitForHarnessCondition(timeout: timeout) { element.exists }
        XCTAssertTrue(
            outcome.satisfied,
            "\(step): missing live playhead time seam after "
                + String(format: "%.2f", outcome.waitedSeconds)
                + "s; expected \(TaptionPlayheadTimeSeam.playheadWidgetIdentifier) "
                + "(default) or \(TaptionPlayheadTimeSeam.videoBadgeIdentifier) "
                + "(videoWidget setting); \(TaptionPlayheadTimeSeam.resolvedSeamDescription(in: app))",
            file: file,
            line: line
        )
        return element
    }
}

// MARK: - Trackpad special control set

/// The trackpad special grid publishes DIFFERENT controls per mode
/// (`TrackpadSpecialTouchAreaView.scriptKeyRows`):
///   * normal            -> previous / next / playback / repeat
///   * text-routed edit  -> backspace / space / cursor_left / cursor_right
///
/// Requiring `button.trackpad.special.next` unconditionally therefore fails the
/// moment a lane forces the timeline navigation overlay or enters editing.
enum TaptionTrackpadSpecialControlSet: String {
    case normal
    case editing
    case missing
}

extension XCTestCase {
    func trackpadSpecialControlSet(
        in app: XCUIApplication
    ) -> TaptionTrackpadSpecialControlSet {
        let next = app.descendants(matching: .any)["button.trackpad.special.next"].firstMatch
        if next.exists { return .normal }
        let cursorRight = app.descendants(matching: .any)["button.trackpad.special.cursor_right"].firstMatch
        if cursorRight.exists { return .editing }
        return .missing
    }

    /// Waits until EITHER control set is live and returns which one. Fails as a
    /// harness precondition naming both sets when neither appears.
    @discardableResult
    func waitForTrackpadSpecialControlSet(
        in app: XCUIApplication,
        timeout: TimeInterval = 30,
        step: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> TaptionTrackpadSpecialControlSet {
        var resolved: TaptionTrackpadSpecialControlSet = .missing
        let outcome = waitForHarnessCondition(timeout: timeout) {
            resolved = trackpadSpecialControlSet(in: app)
            return resolved != .missing
        }
        XCTAssertTrue(
            outcome.satisfied,
            "\(step): no trackpad special control set became live after "
                + String(format: "%.2f", outcome.waitedSeconds)
                + "s; expected normal (button.trackpad.special.next) or "
                + "edit (button.trackpad.special.cursor_right)",
            file: file,
            line: line
        )
        return resolved
    }
}

// MARK: - Gesture preconditions

/// Result of validating that an element can actually receive a drag. XCTest
/// resolves a stale/offscreen element to a `{-1, -1}` hit point and silently
/// sends the gesture nowhere, which then reads as a product failure.
struct TaptionGesturePrecondition {
    let isDraggable: Bool
    let summary: String
}

extension XCTestCase {
    /// TRUE when the element publishes a finite, non-degenerate frame whose
    /// center — XCTest's activation-point candidate — lies inside the app
    /// viewport with a small margin, i.e. a drag can actually start on it.
    /// Never touches `isHittable`, so it is safe to poll on elements that are
    /// currently off screen.
    func elementCenterIsInsideViewport(
        _ element: XCUIElement,
        app: XCUIApplication
    ) -> Bool {
        guard element.exists else { return false }
        let frame = element.frame
        guard frame.origin.x.isFinite, frame.origin.y.isFinite,
              frame.width > 1, frame.height > 1 else { return false }
        return app.frame.insetBy(dx: 8, dy: 8).contains(
            CGPoint(x: frame.midX, y: frame.midY)
        )
    }

    func validateDragPrecondition(
        _ element: XCUIElement,
        in app: XCUIApplication,
        step: String
    ) -> TaptionGesturePrecondition {
        let orientation = XCUIDevice.shared.orientation.rawValue
        guard element.exists else {
            return TaptionGesturePrecondition(
                isDraggable: false,
                summary: "\(step): element does not exist; orientation=\(orientation)"
            )
        }
        let frame = element.frame
        let appFrame = app.frame
        let window = app.windows.firstMatch
        let windowFrame = window.exists ? window.frame : appFrame
        let hasFiniteFrame = frame.origin.x.isFinite
            && frame.origin.y.isFinite
            && frame.size.width.isFinite
            && frame.size.height.isFinite
        let hasArea = frame.width > 1 && frame.height > 1
        let isOnScreen = hasFiniteFrame && appFrame.intersects(frame)
        // XCTest derives the hit point from the activation point (normally the
        // frame center). Asking `isHittable` while that point cannot resolve
        // records the opaque runtime error "Failed to determine hittability:
        // ... Activation point invalid and no suggested hit points based on
        // element frame" (660) instead of the geometry the reader needs. Only
        // query hittability when a valid on-screen hit point can exist; the
        // summary below carries the element frame and the app/window rects so
        // a PRODUCT accessibility-placement defect stays decidable.
        let activationCandidate = CGPoint(x: frame.midX, y: frame.midY)
        let activationPointOnScreen = hasFiniteFrame && hasArea
            && appFrame.contains(activationCandidate)
        let isHittable = activationPointOnScreen ? element.isHittable : false
        let summary = [
            "\(step): identifier=\(element.identifier)",
            "orientation=\(orientation)",
            "frame=\(NSCoder.string(for: frame))",
            "appFrame=\(NSCoder.string(for: appFrame))",
            "windowFrame=\(NSCoder.string(for: windowFrame))",
            "finite=\(hasFiniteFrame)",
            "hasArea=\(hasArea)",
            "onScreen=\(isOnScreen)",
            "activationPoint=(\(Int(activationCandidate.x)),\(Int(activationCandidate.y)))",
            "activationPointOnScreen=\(activationPointOnScreen)",
            "hittable=\(activationPointOnScreen ? String(isHittable) : "skipped_invalid_activation_point")"
        ].joined(separator: " ")
        return TaptionGesturePrecondition(
            isDraggable: hasFiniteFrame && hasArea && isOnScreen
                && activationPointOnScreen && isHittable,
            summary: summary
        )
    }

    /// Fails the run as a HARNESS precondition rather than dragging from an
    /// invalid hit point.
    func assertDragPrecondition(
        _ element: XCUIElement,
        in app: XCUIApplication,
        step: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let precondition = validateDragPrecondition(element, in: app, step: step)
        let attachment = XCTAttachment(string: precondition.summary)
        attachment.name = "\(step)-drag-precondition"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertTrue(
            precondition.isDraggable,
            "Harness precondition unmet before drag — \(precondition.summary)",
            file: file,
            line: line
        )
    }
}

// MARK: - Handle-query join records (663 / D-3 stale resident page adjudication)

/// 663 adjudication material: trim/retime handles intermittently report XCUI
/// frames far outside the screen (e.g. midX = -5481.5). The suspected
/// mechanism is NOT an AX coordinate-transform defect but a retained lane's
/// resident page whose materialized offset lags the live content offset while
/// a physical gesture holds the re-materialization gate closed. Deciding
/// between the two requires joining the HARNESS side (when exactly a handle
/// frame was read, and what it said) against the app's AutomationLogger JSONL.
///
/// Join contract (harness attachments only — no product change):
///   * `query_started_at` / `query_returned_at` are device wall clock in the
///     exact `ISO8601DateFormatter` `.withInternetDateTime` +
///     `.withFractionalSeconds` format `AutomationLogger` writes into every
///     record's `timestamp` field. The UI-test runner executes ON the device,
///     so both processes share one clock. An `element.frame` read is an AX
///     round-trip, so the two stamps BRACKET the AX snapshot: any app record
///     ordered against the bracket is unambiguously before/inside/after the
///     harness read.
///   * `query_started_uptime_s` / `query_returned_uptime_s` mirror
///     `ProcessInfo.systemUptime` for app fields derived from uptime
///     (`lane_ages_ms`, `settle_materialization_ms`).
///   * `frame` / `center` are the handle's XCUI screen-space geometry;
///     the trail header's `app_frame` / `window_frame` are the screen rects it
///     was judged against.
///
/// Reading guide against existing app events (no new product fields needed):
///   * `timeline_engine_profile_sample` — `content_offset_x`,
///     `playhead_screen_x`: the LIVE offset domain at the bracket instant.
///     A stale resident page shows as a handle center displaced from the
///     expected screen X by roughly the offset the live domain moved since the
///     lane's page last materialized.
///   * `timeline_drag_surface_frame_sync` — `lane_clock_ids`,
///     `lane_record_counts`, `lane_ages_ms`, `lane_content_offset_span`,
///     `mounted_lane_roles`/`missing_lane_roles`: which lane went stale
///     (frozen record count / nonzero offset span) inside the bracket.
///   * `timeline_pinch_commit_handoff` / `timeline_pinch_gpu_transform_budget`
///     — `pending_materialization_count`, `settle_materialization_ms`: whether
///     a re-materialization was still pending when the harness read the frame.
struct TaptionHandleQuerySnapshot {
    let label: String
    let identifier: String
    let queryStartedAt: String
    let queryReturnedAt: String
    let queryStartedUptimeS: Double
    let queryReturnedUptimeS: Double
    let exists: Bool
    let frame: CGRect

    var midX: CGFloat { frame.midX }

    var record: String {
        [
            "handle_query label=\(label)",
            "id=\(identifier)",
            "query_started_at=\(queryStartedAt)",
            "query_returned_at=\(queryReturnedAt)",
            "query_started_uptime_s=" + String(format: "%.3f", queryStartedUptimeS),
            "query_returned_uptime_s=" + String(format: "%.3f", queryReturnedUptimeS),
            "exists=\(exists)",
            "frame=" + (exists ? NSCoder.string(for: frame) : "missing"),
            "center=" + (
                exists
                    ? String(format: "(%.1f,%.1f)", frame.midX, frame.midY)
                    : "missing"
            )
        ].joined(separator: " ")
    }
}

enum TaptionHandleQueryJoinClock {
    /// Byte-identical format to `AutomationLogger`'s `timestamp` field so a
    /// reader can sort/merge both streams without reparsing.
    static let isoFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    /// Changed-observation cap per trail so a long poll cannot bloat the
    /// result bundle; the terminal observation is always recorded past it.
    static let trailRecordCap = 40
}

// MARK: - Timeline projection seam (Debug builds only)

/// Shared resolver for the `diagnostic.timeline_projection.<role>` sentinel
/// (`TimelineViewportCanvas`, `#if DEBUG`). The projection string carries the
/// live viewport math (`viewport=;content=;offset=;playhead=;frame0=;
/// frameCurrent=`), which lets a real-touch lane convert a handle's XCUI
/// screen X into an exact timeline frame:
/// `frame(x) = (x - frame0) * totalFrames / content`.
///
/// The LABEL is authoritative — SwiftUI may inherit a hosted slider's
/// accessibility value onto the sentinel in normal mode, so the value string
/// can read "zoom" while the label keeps the projection (documented at the
/// sentinel itself).
enum TaptionTimelineProjectionSeam {
    static let waveformIdentifier = "diagnostic.timeline_projection.waveform_panel"

    /// Retained sibling render instances can each publish a probe during
    /// transitions; the largest one is the live surface.
    static func probe(in app: XCUIApplication) -> XCUIElement {
        let query = app.descendants(matching: .any)
            .matching(identifier: waveformIdentifier)
        return query.allElementsBoundByIndex.max {
            ($0.frame.width * $0.frame.height) < ($1.frame.width * $1.frame.height)
        } ?? query.firstMatch
    }

    static func state(of element: XCUIElement) -> String {
        element.exists ? element.label : ""
    }

    /// Extracts one `key=value` scalar from a projection state string.
    static func scalar(_ key: String, in state: String) -> Double? {
        guard let keyRange = state.range(of: "\(key)=") else { return nil }
        let suffix = state[keyRange.upperBound...]
        let valueText = suffix.prefix { $0 != ";" && !$0.isWhitespace }
        return Double(valueText)
    }

    /// Timeline frame for an on-screen X under the given projection state, or
    /// `nil` when the state lacks the required scalars (e.g. Release build
    /// without the Debug sentinel).
    static func frame(atScreenX x: CGFloat, state: String, totalFrames: Int) -> Int? {
        guard totalFrames > 0,
              let frame0 = scalar("frame0", in: state),
              let content = scalar("content", in: state),
              content > 0 else {
            return nil
        }
        let pointsPerFrame = content / Double(totalFrames)
        guard pointsPerFrame > 0 else { return nil }
        return Int(((Double(x) - frame0) / pointsPerFrame).rounded())
    }
}

extension XCTestCase {
    /// Bounded wait for the canonical projection state to leave `baseline`.
    @discardableResult
    func waitForTimelineProjectionChange(
        in app: XCUIApplication,
        from baseline: String,
        timeout: TimeInterval
    ) -> Bool {
        let outcome = waitForHarnessCondition(timeout: timeout) {
            TaptionTimelineProjectionSeam.state(
                of: TaptionTimelineProjectionSeam.probe(in: app)
            ) != baseline
        }
        return outcome.satisfied
    }
}

// MARK: - Lane-sync join bracket

/// Owner contract for the basic-interaction lane: every action leaves BEFORE /
/// AFTER wall-clock stamps in the result bundle so the host (Dex) can join the
/// harness gesture against the app's own
/// `timeline_drag_surface_frame_sync` / `timeline_seek_settle_frame_sync`
/// JSONL records. The UI-test runner executes ON the device, so both processes
/// share one clock; the stamps use the byte-identical ISO8601 fractional
/// format `AutomationLogger` writes (see `TaptionHandleQueryJoinClock`).
/// The runner cannot read the app container — adjudication of the app-side
/// records is explicitly the host's job.
struct TaptionLaneSyncBracket {
    let step: String
    let startedAt: String
    let startedUptimeS: Double
    var startFrame: Int?

    init(step: String, startFrame: Int?) {
        self.step = step
        self.startedAt = TaptionHandleQueryJoinClock.isoFormatter.string(from: Date())
        self.startedUptimeS = ProcessInfo.processInfo.systemUptime
        self.startFrame = startFrame
    }
}

extension XCTestCase {
    /// Closes a bracket and attaches it with the join keys named, one line per
    /// field, so the reader can merge against the app JSONL without a rerun.
    func attachLaneSyncBracket(
        _ bracket: TaptionLaneSyncBracket,
        endFrame: Int?,
        extraLines: [String] = []
    ) {
        let endedAt = TaptionHandleQueryJoinClock.isoFormatter.string(from: Date())
        let endedUptime = ProcessInfo.processInfo.systemUptime
        let lines = [
            "step=\(bracket.step)",
            "started_at=\(bracket.startedAt)",
            "ended_at=\(endedAt)",
            "started_uptime_s=" + String(format: "%.3f", bracket.startedUptimeS),
            "ended_uptime_s=" + String(format: "%.3f", endedUptime),
            "start_frame=\(bracket.startFrame.map(String.init) ?? "unknown")",
            "end_frame=\(endFrame.map(String.init) ?? "unknown")",
            "join_events=timeline_drag_surface_frame_sync,timeline_seek_settle_frame_sync",
            "join_keys=timestamp within [started_at, ended_at] (device wall clock, "
                + "same ISO8601 fractional format as AutomationLogger)",
            "adjudication=host-side (runner cannot read the app container)"
        ] + extraLines
        let attachment = XCTAttachment(string: lines.joined(separator: "\n"))
        attachment.name = "\(bracket.step)-lane-sync-bracket"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

extension XCTestCase {
    /// Captures one handle-frame query as a joinable snapshot. Performs the
    /// SAME `exists` + `frame` reads a caller would have performed inline —
    /// callers must decide from the returned snapshot instead of re-querying,
    /// so instrumentation never doubles AX traffic inside a polling loop.
    func captureHandleQuerySnapshot(
        _ element: XCUIElement,
        identifier: String,
        label: String
    ) -> TaptionHandleQuerySnapshot {
        let startedAt = TaptionHandleQueryJoinClock.isoFormatter.string(from: Date())
        let startedUptime = ProcessInfo.processInfo.systemUptime
        let exists = element.exists
        let frame = exists ? element.frame : .null
        let returnedUptime = ProcessInfo.processInfo.systemUptime
        let returnedAt = TaptionHandleQueryJoinClock.isoFormatter.string(from: Date())
        return TaptionHandleQuerySnapshot(
            label: label,
            identifier: identifier,
            queryStartedAt: startedAt,
            queryReturnedAt: returnedAt,
            queryStartedUptimeS: startedUptime,
            queryReturnedUptimeS: returnedUptime,
            exists: exists,
            frame: frame
        )
    }

    /// Mirror of `elementCenterIsInsideViewport` decided from an
    /// already-captured snapshot, so the recorded frame and the decided frame
    /// are the same AX read.
    func snapshotCenterIsInsideViewport(
        _ snapshot: TaptionHandleQuerySnapshot,
        app: XCUIApplication
    ) -> Bool {
        guard snapshot.exists else { return false }
        let frame = snapshot.frame
        guard frame.origin.x.isFinite, frame.origin.y.isFinite,
              frame.width > 1, frame.height > 1 else { return false }
        return app.frame.insetBy(dx: 8, dy: 8).contains(
            CGPoint(x: frame.midX, y: frame.midY)
        )
    }

    /// Records the first observation and any observation that CHANGED
    /// (existence flip or >0.5 pt of movement), capped by
    /// `TaptionHandleQueryJoinClock.trailRecordCap` so a long poll's trail is
    /// proportional to what the AX tree actually reported, not the poll rate.
    func recordHandleObservationIfChanged(
        _ snapshot: TaptionHandleQuerySnapshot,
        into joinTrail: inout [TaptionHandleQuerySnapshot]
    ) {
        guard joinTrail.count < TaptionHandleQueryJoinClock.trailRecordCap else { return }
        guard let previous = joinTrail.last else {
            joinTrail.append(snapshot)
            return
        }
        let changed = snapshot.exists != previous.exists
            || (snapshot.exists && previous.exists
                && abs(snapshot.midX - previous.midX) > 0.5)
        if changed {
            joinTrail.append(snapshot)
        }
    }

    /// The terminal observation (success or timeout) is always recorded, even
    /// past the cap, so the trail's last line is the decisive read.
    func appendTerminalHandleObservation(
        _ snapshot: TaptionHandleQuerySnapshot,
        into joinTrail: inout [TaptionHandleQuerySnapshot]
    ) {
        if joinTrail.last?.queryStartedAt != snapshot.queryStartedAt
            || joinTrail.last?.label != snapshot.label {
            joinTrail.append(snapshot)
        }
    }

    /// Attaches an ordered join trail — one header line with the screen rects
    /// (read once, not per record) followed by one record per query.
    func attachHandleQueryJoinTrail(
        _ snapshots: [TaptionHandleQuerySnapshot],
        in app: XCUIApplication,
        name: String
    ) {
        guard !snapshots.isEmpty else { return }
        let window = app.windows.firstMatch
        let appFrame = app.frame
        let header = [
            "join_context attached_at="
                + TaptionHandleQueryJoinClock.isoFormatter.string(from: Date()),
            "app_frame=\(NSCoder.string(for: appFrame))",
            "window_frame=\(NSCoder.string(for: window.exists ? window.frame : appFrame))",
            "join_hint=app AutomationLogger JSONL `timestamp` uses the same "
                + "ISO8601 fractional format; bracket = "
                + "[query_started_at, query_returned_at]"
        ].joined(separator: " ")
        let attachment = XCTAttachment(
            string: ([header] + snapshots.map(\.record)).joined(separator: "\n")
        )
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
