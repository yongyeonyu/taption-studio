import SwiftUI
import UIKit

// MARK: - UIKit gesture-backed volume slider track
// SwiftUI의 뷰 계층(EditorWidgetHostView/EditorCanvasView)에서
// _UIInheritedView가 clipsToBounds=true를 설정하여 터치가 차단됩니다.
// 이를 우회하기 위해:
// 1. didMoveToWindow에서 superview 체인의 clipsToBounds를 강제 해제
// 2. 제스처를 window에 추가하여 SwiftUI 터치 체인을 완전히 우회

final class VolumeSliderTrackUIView: UIView {
    var trackHeight: CGFloat = 180
    var verticalPadding: CGFloat = 6

    /// 현재 볼륨 (0~1). 외부에서 읽기용.
    private(set) var currentVolume: Float = 1.0

    var onVolumeChanged: ((Float) -> Void)?
    var onDragBegan: (() -> Void)?
    var onDragEnded: ((Float) -> Void)?

    /// Window에 추가된 제스처 (제거용). 게터는 배타성 계약 테스트가
    /// 실제 설치된 인식기의 설정을 검증할 수 있도록 internal.
    private(set) var windowPanGR: UIPanGestureRecognizer?
    private(set) var windowTapGR: UITapGestureRecognizer?

    // Track start volume when drag begins
    private var dragStartVolume: Float = 1.0

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        backgroundColor = .clear
        isUserInteractionEnabled = true
    }

    func setVolume(_ volume: Float) {
        currentVolume = min(1, max(0, volume))
    }

    // MARK: - Window lifecycle

    override func didMoveToWindow() {
        super.didMoveToWindow()

        // 이전 window의 제스처 제거
        removeWindowGestures()

        guard let window = window else { return }

        // 1. Superview 체인의 clipsToBounds 강제 해제
        disableParentClipping()

        // 2. 제스처를 Window에 직접 추가 (SwiftUI 터치 체인 완전 우회)
        // Owner 668: 볼륨 제스처는 배타적이다. `gestureRecognizerShouldBegin`이
        // 슬라이더 내부에서 시작한 터치만 통과시키므로, 인식된 순간부터는 이
        // 손가락을 다른 표면(타임라인 스크럽, ㄴ 핸들 윈도 팬, 스크롤 뷰)이
        // 함께 소비하지 못하게 터치를 취소한다. 예전의
        // `cancelsTouchesInView = false`는 볼륨을 움직이는 드래그를 아래
        // 표면에도 그대로 흘려보내 자막 에디터가 따라 스크롤되는 누수를 만들었다.
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleWindowPan(_:)))
        pan.cancelsTouchesInView =
            VolumeSliderGestureExclusivityPolicy.cancelsTouchesInView
        pan.delaysTouchesBegan = false
        pan.delaysTouchesEnded = false
        pan.delegate = self
        window.addGestureRecognizer(pan)
        windowPanGR = pan

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleWindowTap(_:)))
        tap.cancelsTouchesInView =
            VolumeSliderGestureExclusivityPolicy.cancelsTouchesInView
        tap.delegate = self
        window.addGestureRecognizer(tap)
        windowTapGR = tap

    }

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil {
            removeWindowGestures()
        }
    }

    private func removeWindowGestures() {
        if let pan = windowPanGR {
            pan.view?.removeGestureRecognizer(pan)
            windowPanGR = nil
        }
        if let tap = windowTapGR {
            tap.view?.removeGestureRecognizer(tap)
            windowTapGR = nil
        }
    }

    /// Superview 체인의 clipsToBounds를 false로 강제 설정
    private func disableParentClipping() {
        var sv = superview
        var depth = 0
        while let current = sv, depth < 4 {
            if current.clipsToBounds {
                current.clipsToBounds = false
            }
            sv = current.superview
            depth += 1
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // SwiftUI가 레이아웃 시 clipsToBounds를 다시 설정할 수 있으므로 매번 해제
        disableParentClipping()
    }

    // MARK: - 터치 위치 → 슬라이더 영역 판별

    /// Window 좌표의 터치가 이 슬라이더 영역 안인지 확인
    private func isPointInsideSlider(windowPoint: CGPoint) -> Bool {
        guard window != nil else { return false }
        let localPoint = convert(windowPoint, from: window)
        return bounds.contains(localPoint)
    }

    /// Window 좌표를 로컬 좌표로 변환
    private func localPoint(from windowPoint: CGPoint) -> CGPoint {
        return convert(windowPoint, from: window)
    }

    // MARK: - Window gesture handlers

    @objc private func handleWindowTap(_ gr: UITapGestureRecognizer) {
        let windowLoc = gr.location(in: window)
        guard isPointInsideSlider(windowPoint: windowLoc) else { return }

        let loc = localPoint(from: windowLoc)
        let newVolume = volumeFromY(loc.y)
        AutomationLogger.shared.log(
            "video_panel_volume_slider_uikit_tap",
            fields: [
                "tap_y": .double(Double(loc.y)),
                "volume": .double(Double(newVolume))
            ]
        )
        currentVolume = newVolume
        onVolumeChanged?(newVolume)
        onDragEnded?(newVolume)
    }

    /// Pan 제스처가 시작된 위치가 슬라이더 안이었는지 추적
    private var isPanningSlider = false

    @objc private func handleWindowPan(_ gr: UIPanGestureRecognizer) {
        let windowLoc = gr.location(in: window)

        switch gr.state {
        case .began:
            isPanningSlider = isPointInsideSlider(windowPoint: windowLoc)
            guard isPanningSlider else { return }

            dragStartVolume = currentVolume
            let loc = localPoint(from: windowLoc)
            AutomationLogger.shared.log(
                "video_panel_volume_slider_uikit_pan_began",
                fields: [
                    "start_y": .double(Double(loc.y)),
                    "start_volume": .double(Double(dragStartVolume))
                ]
            )
            onDragBegan?()
            // began에서도 즉시 볼륨 업데이트
            let newVolume = volumeFromY(loc.y)
            currentVolume = newVolume
            onVolumeChanged?(newVolume)

        case .changed:
            guard isPanningSlider else { return }
            let loc = localPoint(from: windowLoc)
            let newVolume = volumeFromY(loc.y)
            currentVolume = newVolume
            onVolumeChanged?(newVolume)

        case .ended, .cancelled:
            guard isPanningSlider else { return }
            let loc = localPoint(from: windowLoc)
            let newVolume = volumeFromY(loc.y)
            AutomationLogger.shared.log(
                "video_panel_volume_slider_uikit_pan_ended",
                fields: [
                    "end_y": .double(Double(loc.y)),
                    "volume": .double(Double(newVolume))
                ]
            )
            currentVolume = newVolume
            onDragEnded?(newVolume)
            isPanningSlider = false

        default:
            break
        }
    }

    private func volumeFromY(_ y: CGFloat) -> Float {
        let topPad = verticalPadding
        let trackTop = topPad
        let trackBottom = trackTop + trackHeight
        let clampedY = min(max(y, trackTop), trackBottom)
        let progress = 1.0 - (clampedY - trackTop) / trackHeight
        return Float(min(max(0, progress), 1))
    }
}

// MARK: - UIGestureRecognizerDelegate

extension VolumeSliderTrackUIView: UIGestureRecognizerDelegate {

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        // Owner 668: 볼륨 드래그는 배타적. 자기 형제 제스처(윈도 pan/tap은 같은
        // 윈도 터치를 함께 관찰한다)와만 동시 인식하고, 그 외 어떤 제스처와도
        // 같은 손가락을 나눠 갖지 않는다. 슬라이더 밖에서 시작한 터치는
        // `gestureRecognizerShouldBegin`이 이 제스처를 실패시키므로 다른
        // 표면의 정상 제스처에는 영향이 없다.
        VolumeSliderGestureExclusivityPolicy.allowsSimultaneousRecognition(
            isOtherRecognizerOwnedByVolumeSlider:
                otherGestureRecognizer === windowPanGR
                || otherGestureRecognizer === windowTapGR
        )
    }

    /// pan/tap이 window에 직접 붙어 있어(위 didMoveToWindow) 손바닥이 화면 어디에 닿든
    /// 이 제스처까지 도달합니다. iOS에는 palm 터치 타입이 없어 손바닥은 손가락과 똑같은
    /// `.direct`로 들어오므로 모양으로 걸러낼 방법이 없고, Pencil이 살아있는 동안
    /// non-Pencil 터치를 받지 않는 것만이 유일한 방어입니다. 터치 단위로 판정하므로
    /// 세션 도중 정책이 켜져도 무효화할 상태가 없습니다.
    /// 정책이 잠들어 있으면 `shouldIgnore`가 false → 기존과 동일하게 모두 통과합니다.
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldReceive touch: UITouch
    ) -> Bool {
        // Owner (07-18): volume is chrome, not an editing surface.
        PencilInputPolicy.noteTouches([touch])
        return true
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        return false
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        return false
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        // Window 제스처: 슬라이더 영역일 때만 시작
        if gestureRecognizer === windowPanGR || gestureRecognizer === windowTapGR {
            let loc = gestureRecognizer.location(in: window)
            if let window, VideoSurfaceControlExclusionRegistry.contains(loc, in: window) { return false }
            return isPointInsideSlider(windowPoint: loc)
        }
        return true
    }
}

// MARK: - SwiftUI Wrapper

struct VolumeSliderTrackRepresentable: UIViewRepresentable {
    @Binding var volume: Float
    let trackHeight: CGFloat
    let verticalPadding: CGFloat
    var onDragBegan: () -> Void
    var onDragEnded: (Float) -> Void

    func makeUIView(context: Context) -> VolumeSliderTrackUIView {
        let view = VolumeSliderTrackUIView()
        view.setVolume(volume)
        bind(view)
        return view
    }

    /// REVIEW1128 #24: the player and the keyboard-preserving flag can change
    /// while the slider stays mounted, and these closures capture them, so
    /// every update rebinds the metrics and callbacks.
    private func bind(_ view: VolumeSliderTrackUIView) {
        view.trackHeight = trackHeight
        view.verticalPadding = verticalPadding
        view.onVolumeChanged = { newVolume in
            volume = newVolume
        }
        view.onDragBegan = onDragBegan
        view.onDragEnded = { finalVolume in
            onDragEnded(finalVolume)
        }
    }

    func updateUIView(_ uiView: VolumeSliderTrackUIView, context: Context) {
        bind(uiView)
        if abs(uiView.currentVolume - volume) > 0.01 {
            uiView.setVolume(volume)
        }
    }
}
