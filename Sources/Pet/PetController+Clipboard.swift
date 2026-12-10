import SwiftUI

extension PetController {
    // MARK: Pano paneli

    /// Yeni bir şey kopyalanınca beyin "yutar"
    func brainSwallow() {
        brainV -= 200
        brainTiltV += .random(in: -40...40)
        guard effects else { return }
        burst(.spark, at: world(charFX().brain.x, charFX().brain.y), count: 4, speed: 20...70, life: 0.4...0.7, size: 2.5...4,
              colors: [charFX().accent, 0xFFD1E6, 0xFFFFFF], up: true)
    }

    func toggleClipboard() { clipIsOpen ? closeClipboard() : openClipboard() }

    func openClipboard() {
        popups.open(.clipboard, card: clipModel) {
            closeMenu()
            state.brainHover = false
            clipModel.items = clipStore.items
            clipModel.copiedID = nil
            brainV -= 260
            sqV += 0.8
            return NSHostingView(rootView: ClipboardView(m: clipModel))
        }
    }

    func closeClipboard() { popups.close(.clipboard) }

    func copyFromHistory(_ item: ClipItem) {
        Analytics.track("clip_copy")
        clipStore.copy(item)
        clipModel.copiedID = clipStore.items.first?.id
        chomp(CACurrentMediaTime())
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in self?.closeClipboard() }
    }
}
