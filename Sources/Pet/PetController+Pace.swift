import SwiftUI

extension PetController {
    // MARK: Kare hızı (kademeleri FramePacer seçer)

    /// Karenin sonu: ekran saatinin hızını duruma göre ayarlar ve pet penceresini yeniden çizdirir.
    /// Pencere kaldırılmışken (gizli, başka Mac'te) ekran saati durur, kareyi idleTick/fxTick sürer; çizilecek bir şey yok.
    /// occlusionState değil: saydam pencerede ekran saati çalışırken de "görünmez" diyebiliyor, pet donardı.
    func pace(now: CFTimeInterval) {
        guard panel.isVisible else { return }
        let old = pacer.pace
        let p = pacer.update(state, moving: outgoing != nil || windows.game != nil || basket.busy || typing.busy, chewing: chompStart != nil, now: now)
        if p != old { displayLink?.preferredFrameRateRange = p.range }
        pacer.t = Date().timeIntervalSinceReferenceDate                 // tıklama testleri (brainHit, maske) de bu saati kullanır
    }
}
