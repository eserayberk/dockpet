import SwiftUI

// MARK: - Kartlı paneller
// (hangisinin açık olduğu, pencere, dışarı tıklama ve yerleşim Popups'ta; burada karakterin tepkisi ve panellerin temizliği)

extension PetController: PopupHost {
    var settingsIsOpen: Bool { popups.current == .settings }
    var clipIsOpen: Bool { popups.current == .clipboard }
    var dropIsOpen: Bool { popups.current == .drop }
    var chatIsOpen: Bool { popups.current == .chat }
    var visitIsOpen: Bool { popups.current == .visit }

    func popupScreen(for f: NSRect) -> CGRect { body.currentScreen(for: f).visible }

    func popupWillOpen(_ k: PopupKind) {
        Analytics.track("panel", ["panel": "\(k)"])
        body.walkingNow = false
        state.walking = false
    }

    func popupDidClose(_ k: PopupKind) {
        switch k {
        case .settings:
            stopRecording()
        case .visit:
            visitModel.showIP = false
            visitModel.showGIFs = false
            visitModel.peerQuery = ""
            visitModel.showRecent = false
            visitModel.showBlocked = false
            visitModel.dropTarget = false
        case .typing:
            typing.stop()
        case .clipboard, .drop, .chat, .games:
            break
        }
        body.nextSwitch = CACurrentMediaTime() + 2
    }
}
