import Foundation

// MARK: - "프로젝트" menu → 프로젝트 내보내기 popup (owner 2026-07-21)
//
// One popup exposes both third-party exports:
//   • 루마퓨전 프로젝트로 내보내기  [출력]
//   • 파이널컷 프로젝트로 내보내기  [출력]  + 영상 제외(기본 ON) + 맥북/아이패드(기본 아이패드)
//
// Final Cut maps the two controls onto the existing FCPXML video modes; Luma just
// reuses the existing "new project" export (moved into this menu, behavior
// unchanged).
extension ContentViewModel {
    /// 영상 제외 체크 → .excludeVideo. 아니면 맥북/아이패드 토글로 .macbook / .ipad.
    var resolvedFCPExportVideoMode: FinalCutProjectExportVideoMode {
        if fcpExportExcludeVideo {
            return .excludeVideo
        }
        return fcpExportTargetIsMacbook ? .macbook : .ipad
    }

    func presentProjectExportPopup() {
        isProjectExportPopupPresented = true
    }

    func dismissProjectExportPopup() {
        isProjectExportPopupPresented = false
    }

    /// 파이널컷 프로젝트로 내보내기 "출력".
    func exportProjectAsFinalCut() {
        isProjectExportPopupPresented = false
        requestFCPXMLExport(videoMode: resolvedFCPExportVideoMode)
    }

    /// 루마퓨전 프로젝트로 내보내기 "출력".
    func exportProjectAsLuma() {
        isProjectExportPopupPresented = false
        requestLumaExport(action: .newProject)
    }
}
