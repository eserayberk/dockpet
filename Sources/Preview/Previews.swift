import AppKit
import AVFoundation
import Carbon
import Network
import SystemConfiguration
import CoreAudio
import IOKit.ps
import IOKit.pwr_mgt
import NaturalLanguage
import PDFKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers
import Vision
import WebKit
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Önizleme (DockPet --render klasör)

struct PetStill: View {
    let state: PetState
    let t: Double
    var backdrop = false
    var dark = false
    var wall: (minX: CGFloat, maxX: CGFloat, front: Bool)?    // önizleme: başka uygulamanın penceresi (front: karakteri örter)
    var body: some View {
        Canvas { g, size in renderScene(&g, size: size, t: t, s: state) }
            .frame(width: winSize().width, height: winSize().height)
            .overlay(alignment: .bottomLeading) { if let w = wall, w.front { fakeWindow(w) } }
            .background(alignment: .bottomLeading) { if let w = wall, !w.front { fakeWindow(w) } }
            .background(backdrop ? AnyView(DesktopBackdrop(dark: dark)) : AnyView(Color(white: 0.82)))
            .clipped()
    }
    func fakeWindow(_ w: (minX: CGFloat, maxX: CGFloat, front: Bool)) -> some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(white: 0.97))
            .overlay(alignment: .top) { Color(white: 0.86).frame(height: 24) }
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.black.opacity(0.25), lineWidth: 1))
            .frame(width: w.maxX - w.minX, height: winSize().height * 0.9)
            .offset(x: w.minX, y: -kFootPad)
    }
}

/// Karakter önizleme sayfası: açık ve koyu masaüstünde, 1× boyutta zombinin yanında
struct BlobSheet: View {
    var kind: CharKind = .blob
    func st(_ setup: (PetState) -> Void = { _ in }) -> PetState {
        let s = PetState()
        s.charOverride = kind
        setup(s)
        return s
    }
    func zzz(_ s: PetState) {
        s.sleep = 1; s.mouth = 0.4
        for (i, (x, y)) in [(150.0, 140.0), (166.0, 162.0), (182.0, 186.0)].enumerated() {
            var q = Particle(kind: .zzz, p: pt(CGFloat(x), CGFloat(y)), v: .zero, life: 3, size: 13, color: 0xFFFFFF)
            q.age = 0.6 + CGFloat(i) * 0.8; q.seed = i == 1 ? 0.2 : 0.8
            s.particles.append(q)
        }
    }
    func row(dark: Bool) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            PetStill(state: st(), t: 1.0, backdrop: true, dark: dark)
            PetStill(state: st { $0.waving = true; $0.mouth = 1.12; $0.look = CGPoint(x: 0.5, y: -0.5) }, t: 1.3, backdrop: true, dark: dark)
            PetStill(state: st { zzz($0) }, t: 1.0, backdrop: true, dark: dark)
            VStack(spacing: 4) {
                Text("gerçek boyut").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.6))
                HStack(spacing: 0) {
                    PetStill(state: { let z = PetState(); z.charOverride = .zombie; return z }(), t: 1.0, backdrop: true, dark: dark)
                        .scaleEffect(0.5).frame(width: winSize().width / 2, height: winSize().height / 2)
                    PetStill(state: st(), t: 1.0, backdrop: true, dark: dark)
                        .scaleEffect(0.5).frame(width: winSize().width / 2, height: winSize().height / 2)
                }
            }
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(kind.title).font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundColor(.white)
            row(dark: false)
            row(dark: true)
        }
        .padding(18)
        .background(Color(white: 0.11))
    }
}

/// Önizleme arka planı: duvar kâğıdı + Dock (saydamlığı görmek için)
struct DesktopBackdrop: View {
    var dark = false
    var body: some View {
        ZStack(alignment: .bottom) {
            if dark {
                LinearGradient(colors: [hex(0x0E1630), hex(0x1F2D5C), hex(0x3A2F6B)], startPoint: .top, endPoint: .bottom)
            } else {
                LinearGradient(colors: [hex(0xDDE9F7), hex(0xB9D3EE), hex(0xF3E3D3)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            HStack(spacing: 6) {
                ForEach([0x4C8DFF, 0xFF6B6B, 0x46D17A, 0xFFC24B, 0xA06BFF, 0x30C6E8], id: \.self) { c in
                    RoundedRectangle(cornerRadius: 7).fill(hex(UInt32(c))).frame(width: 30, height: 30)
                }
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 12).fill(dark ? .white.opacity(0.14) : .white.opacity(0.5)))
            .offset(y: 46)
        }
    }
}

@MainActor
func renderPreviews(to dir: String) {
    gRenderingPreviews = true
    func demoParticles(_ s: PetState) {
        let cx = kWinW / 2
        let seeds: [(Particle.Kind, CGFloat, CGFloat, CGFloat, UInt32, Bool)] = [
            (.mote, cx - 70, 60, 3.5, 0xB8F04A, false), (.mote, cx + 64, 90, 4, 0xE6F55A, true),
            (.mote, cx - 40, 140, 3, 0x7FE36B, true), (.mote, cx + 90, 40, 2.6, 0xF76AA3, true),
            (.bubble, cx - 92, 110, 4.5, 0x9BE04A, true), (.bubble, cx + 30, 160, 3.5, 0x9BE04A, false),
            (.spark, cx - 20, 125, 5, 0xFFF3A0, true), (.drool, cx + 34, 30, 3.5, 0x9BE04A, true),
            (.dust, cx - 50, 6, 6, 0xB5C98A, true), (.dust, cx + 46, 8, 7, 0xB5C98A, true)]
        for (k, x, y, sz, c, f) in seeds {
            var q = Particle(kind: k, p: pt(x, y), v: CGVector(dx: 40, dy: -60), life: 2, size: sz, color: c)
            q.age = 0.6
            q.front = f
            s.particles.append(q)
        }
    }
    /// ragdoll önizlemesi: karakter SVG noktasından (sx, sy) tutulmuş, `hang` derece dönmüş, kollar `limb`'de
    func hanging(_ k: CharKind, _ sx: CGFloat, _ sy: CGFloat, _ hang: CGFloat, _ limb: CGFloat) -> (PetState) -> Void {
        { s in
            gChar = k
            let w = winSize()
            s.dragging = true; s.airborne = true; s.mouth = 1.12; s.brainDY = -18
            s.grab = pt(w.width / 2 + (sx - kSvgFootX) * kScale, w.height - kFootPad - svgHeight(sy))
            s.grabAt = pt(w.width / 2, w.height * 0.4)
            s.hang = hang; s.hangLimb = limb
        }
    }
    var cases: [(String, (PetState) -> Void)] = [
        ("idle", { demoParticles($0) }),
        ("look", { $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("drag", { $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("land", { $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
        ("chomp", { $0.mouth = 0.4 }),
        ("walk", { $0.walking = true; $0.walkPhase = 1.2 }),
        ("menu", { $0.menuT = 1; $0.menuHover = 0; $0.look = CGPoint(x: 0, y: -0.8) }),
        ("menu_opening", { $0.menuT = 0.4 }),
        ("size_small", { _ in gSize = 0.4 }),
        ("brain_hover", { $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("remind_water", { $0.hint = "Su içme vakti 💧"; $0.hintColor = 0x5EC8FF }),
        ("remind_stand", { $0.stretching = true; $0.hint = "Biraz kalk, esne 🙆"; $0.hintColor = 0xFFB547 }),
        ("remind_eyes", { $0.eyesRest = true; $0.hint = "Uzağa bak · 14 sn 👀"; $0.hintColor = 0xB49CFF }),
        ("waving", { $0.waving = true; $0.hint = "Claude izin bekliyor · char1"; $0.hintColor = 0xFFB547 }),
        ("drop_hover", { $0.dropHover = true; $0.mouth = 1.16; $0.look = CGPoint(x: 0, y: -0.9); $0.hint = "Bırak, yiyeyim!"; $0.hintColor = 0x9BE04A }),
        ("size_big", { $0.menuT = 1; gSize = 2 }),
        ("blob_idle", { gChar = .blob; demoParticles($0) }),
        ("blob_look", { gChar = .blob; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("blob_drag", { gChar = .blob; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("blob_land", { gChar = .blob; $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
        ("blob_wave", { gChar = .blob; $0.waving = true }),
        ("blob_hover", { gChar = .blob; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("blob_bored", { gChar = .blob; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("blob_yawn", { gChar = .blob; $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
        ("blob_sleep", { s in
            gChar = .blob; s.sleep = 1; s.mouth = 0.4
            for (i, (x, y)) in [(150.0, 150.0), (166.0, 172.0), (182.0, 196.0)].enumerated() {
                var q = Particle(kind: .zzz, p: pt(CGFloat(x), CGFloat(y)), v: .zero, life: 3, size: 13, color: 0xDCCBFF)
                q.age = 0.6 + CGFloat(i) * 0.8; q.seed = i == 1 ? 0.2 : 0.8
                s.particles.append(q)
            }
        }),
        ("fox_idle", { _ in gChar = .fox }),
        ("fox_look", { gChar = .fox; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("fox_drag", { gChar = .fox; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("fox_wave", { gChar = .fox; $0.waving = true; $0.mouth = 1.12 }),
        ("fox_hover", { gChar = .fox; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("fox_bored", { gChar = .fox; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("fox_sleep", { gChar = .fox; $0.sleep = 1; $0.mouth = 0.4 }),
        ("fox_angry", { s in gChar = .fox; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("fox_nah", { s in gChar = .fox; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("fox_rage", { s in gChar = .fox; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("fox_chase", { gChar = .fox; $0.act = .tailChase; $0.actP = 0.3; $0.mouth = 1.12; $0.look = CGPoint(x: 1, y: 0.7) }),
        ("fox_crouch", { gChar = .fox; $0.act = .pounce; $0.actP = 0.2; $0.look = CGPoint(x: 0.2, y: 1) }),
        ("fox_jump", { gChar = .fox; $0.act = .pounce; $0.actP = 0.38; $0.mouth = 1.2 }),
        ("fox_dive", { gChar = .fox; $0.act = .pounce; $0.actP = 0.62 }),
        ("fox_howl", { gChar = .fox; $0.act = .howl; $0.actP = 0.5; $0.look = CGPoint(x: 0, y: -1) }),
        ("chibi_idle", { _ in gChar = .chibi }),
        ("chibi_look", { gChar = .chibi; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("chibi_drag", { gChar = .chibi; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("chibi_wave", { gChar = .chibi; $0.waving = true; $0.mouth = 1.12 }),
        ("chibi_hover", { gChar = .chibi; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("chibi_bored", { gChar = .chibi; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("chibi_sleep", { gChar = .chibi; $0.sleep = 1; $0.mouth = 0.4 }),
        ("chibi_angry", { s in gChar = .chibi; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("chibi_nah", { s in gChar = .chibi; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15; s.look = CGPoint(x: 0.8, y: 0.2) }),
        ("chibi_rage", { s in gChar = .chibi; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("chibi_ribbon", { gChar = .chibi; $0.act = .ribbonTidy; $0.actP = 0.47 }),
        ("chibi_bow", { gChar = .chibi; $0.act = .shyBow; $0.actP = 0.5; $0.squint = 0.9 }),
        ("chibi_star", { gChar = .chibi; $0.act = .starPolish; $0.actP = 0.67 }),
        ("aira_idle", { _ in gChar = .aira }),
        ("aira_twirl", { gChar = .aira; $0.act = .twirl; $0.actP = 0.27 }),
        ("aira_gum", { gChar = .aira; $0.act = .bubbleGum; $0.actP = 0.55; $0.mouth = 0.5; $0.look = CGPoint(x: 0, y: 0.7) }),
        ("aira_heart", { gChar = .aira; $0.act = .heartCatch; $0.actP = 0.4; $0.look = CGPoint(x: 0.9, y: -0.3) }),
        ("aira_catch", { gChar = .aira; $0.act = .heartCatch; $0.actP = 0.63; $0.look = CGPoint(x: 0, y: -0.6); $0.mouth = 1.15 }),
        ("komiser_siren", { gChar = .komiser; $0.act = .sirenTest; $0.actP = 0.4; $0.mouth = 1.1 }),
        ("komiser_scan", { gChar = .komiser; $0.act = .scan; $0.actP = 0.3 }),
        ("komiser_salute", { gChar = .komiser; $0.act = .salute; $0.actP = 0.5 }),
        ("pati_groom", { gChar = .pati; $0.act = .groom; $0.actP = 0.3; $0.squint = 0.6 }),
        ("pati_purr", { gChar = .pati; $0.act = .purr; $0.actP = 0.5; $0.squint = 0.92 }),
        ("pati_stretch", { gChar = .pati; $0.act = .catStretch; $0.actP = 0.47; $0.mouth = 1.3; $0.squint = 0.95 }),
        ("komiser_idle", { _ in gChar = .komiser }),
        ("komiser_look", { gChar = .komiser; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("komiser_land", { gChar = .komiser; $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
        ("komiser_walk", { gChar = .komiser; $0.walking = true; $0.walkPhase = 1.3; $0.look = CGPoint(x: 1, y: 0.1) }),
        ("komiser_wave", { gChar = .komiser; $0.waving = true; $0.mouth = 1.12 }),
        ("komiser_bored", { gChar = .komiser; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("komiser_yawn", { gChar = .komiser; $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
        ("komiser_stretch", { gChar = .komiser; $0.stretching = true }),
        ("komiser_typing", { gChar = .komiser; $0.typing = 1 }),
        ("komiser_finger", { s in gChar = .komiser; s.anger = 0.75; s.gesture = .finger; s.gestureP = 0.5; s.gestureSide = -1; s.mouth = 1.15 }),
        ("komiser_rage", { s in gChar = .komiser; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("komiser_dizzy", { gChar = .komiser; $0.dizzy = 1 }),
        ("komiser_drag", { gChar = .komiser; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("komiser_pose", { gChar = .komiser; $0.posing = true; $0.mouth = 1.15 }),
        ("komiser_sleep", { gChar = .komiser; $0.sleep = 1; $0.mouth = 0.4 }),
        ("komiser_hover", { gChar = .komiser; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("komiser_angry", { s in gChar = .komiser; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("komiser_nah", { s in gChar = .komiser; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("pati_idle", { _ in gChar = .pati }),
        ("pati_look", { gChar = .pati; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("pati_land", { gChar = .pati; $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
        ("pati_walk", { gChar = .pati; $0.walking = true; $0.walkPhase = 1.3; $0.look = CGPoint(x: 1, y: 0.1) }),
        ("pati_wave", { gChar = .pati; $0.waving = true; $0.mouth = 1.12 }),
        ("pati_bored", { gChar = .pati; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("pati_yawn", { gChar = .pati; $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
        ("pati_stretch", { gChar = .pati; $0.stretching = true }),
        ("pati_typing", { gChar = .pati; $0.typing = 1 }),
        ("pati_finger", { s in gChar = .pati; s.anger = 0.75; s.gesture = .finger; s.gestureP = 0.5; s.gestureSide = -1; s.mouth = 1.15 }),
        ("pati_rage", { s in gChar = .pati; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("pati_dizzy", { gChar = .pati; $0.dizzy = 1 }),
        ("pati_drag", { gChar = .pati; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("pati_pose", { gChar = .pati; $0.posing = true; $0.mouth = 1.15 }),
        ("pati_sleep", { gChar = .pati; $0.sleep = 1; $0.mouth = 0.4 }),
        ("pati_hover", { gChar = .pati; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("pati_angry", { s in gChar = .pati; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("pati_nah", { s in gChar = .pati; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("foster_idle", { _ in gChar = .foster }),
        ("foster_look", { gChar = .foster; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("foster_wave", { gChar = .foster; $0.waving = true; $0.mouth = 1.12 }),
        ("foster_bored", { gChar = .foster; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("foster_rage", { s in gChar = .foster; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("foster_drag", { gChar = .foster; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("foster_sleep", { gChar = .foster; $0.sleep = 1; $0.mouth = 0.4 }),
        ("foster_hover", { gChar = .foster; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("foster_angry", { s in gChar = .foster; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("foster_nah", { s in gChar = .foster; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("foster_cane_windup", { gChar = .foster; $0.act = .caneSwing; $0.actP = 0.34 }),
        ("foster_cane", { gChar = .foster; $0.act = .caneSwing; $0.actP = 0.48 }),
        ("foster_kick", { gChar = .foster; $0.act = .fosterKick; $0.actP = 0.50 }),
        ("foster_specs", { gChar = .foster; $0.act = .adjustSpecs; $0.actP = 0.50 }),
        ("foster_mouth_04", { gChar = .foster; $0.mouth = 0.4 }),
        ("foster_mouth_13", { gChar = .foster; $0.mouth = 1.3 }),
        ("eduardo_polish", { gChar = .eduardo; $0.act = .hornPolish; $0.actP = 0.55 }),
        ("eduardo_snuffle", { gChar = .eduardo; $0.act = .snuffle; $0.actP = 0.34 }),
        ("eduardo_tuck", { gChar = .eduardo; $0.act = .tailTuck; $0.actP = 0.5 }),
        ("eduardo_idle", { _ in gChar = .eduardo }),
        ("eduardo_look", { gChar = .eduardo; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("eduardo_land", { gChar = .eduardo; $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
        ("eduardo_walk", { gChar = .eduardo; $0.walking = true; $0.walkPhase = 1.3; $0.look = CGPoint(x: 1, y: 0.1) }),
        ("eduardo_wave", { gChar = .eduardo; $0.waving = true; $0.mouth = 1.12 }),
        ("eduardo_bored", { gChar = .eduardo; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("eduardo_yawn", { gChar = .eduardo; $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
        ("eduardo_stretch", { gChar = .eduardo; $0.stretching = true }),
        ("eduardo_typing", { gChar = .eduardo; $0.typing = 1 }),
        ("eduardo_finger", { s in gChar = .eduardo; s.anger = 0.75; s.gesture = .finger; s.gestureP = 0.5; s.gestureSide = -1; s.mouth = 1.15 }),
        ("eduardo_rage", { s in gChar = .eduardo; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("eduardo_dizzy", { gChar = .eduardo; $0.dizzy = 1 }),
        ("eduardo_drag", { gChar = .eduardo; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("eduardo_pose", { gChar = .eduardo; $0.posing = true; $0.mouth = 1.15 }),
        ("eduardo_sleep", { gChar = .eduardo; $0.sleep = 1; $0.mouth = 0.4 }),
        ("eduardo_hover", { gChar = .eduardo; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("eduardo_angry", { s in gChar = .eduardo; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("eduardo_nah", { s in gChar = .eduardo; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("haydo_idle", { _ in gChar = .haydo }),
        ("haydo_hattip", { gChar = .haydo; $0.act = .hatTip; $0.actP = 0.5; $0.squint = 0.6; $0.mouth = 1.1 }),
        ("haydo_draw", { gChar = .haydo; $0.act = .quickDraw; $0.actP = 0.6 }),
        ("haydo_yeehaw", { gChar = .haydo; $0.act = .yeehaw; $0.actP = 0.27; $0.mouth = 1.2 }),
        ("haydo_look", { gChar = .haydo; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("haydo_land", { gChar = .haydo; $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
        ("haydo_walk", { gChar = .haydo; $0.walking = true; $0.walkPhase = 1.3; $0.look = CGPoint(x: 1, y: 0.1) }),
        ("haydo_wave", { gChar = .haydo; $0.waving = true; $0.mouth = 1.12 }),
        ("haydo_bored", { gChar = .haydo; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("haydo_yawn", { gChar = .haydo; $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
        ("haydo_stretch", { gChar = .haydo; $0.stretching = true }),
        ("haydo_typing", { gChar = .haydo; $0.typing = 1 }),
        ("haydo_finger", { s in gChar = .haydo; s.anger = 0.75; s.gesture = .finger; s.gestureP = 0.5; s.gestureSide = -1; s.mouth = 1.15 }),
        ("haydo_rage", { s in gChar = .haydo; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("haydo_dizzy", { gChar = .haydo; $0.dizzy = 1 }),
        ("haydo_drag", { gChar = .haydo; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18 }),
        ("haydo_pose", { gChar = .haydo; $0.posing = true; $0.mouth = 1.15 }),
        ("haydo_sleep", { gChar = .haydo; $0.sleep = 1; $0.mouth = 0.4 }),
        ("haydo_hover", { gChar = .haydo; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("haydo_angry", { s in gChar = .haydo; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("bidik_idle", { _ in gChar = .bidik }),
        ("bidik_look", { gChar = .bidik; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("bidik_drag", { gChar = .bidik; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.3; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("bidik_wave", { gChar = .bidik; $0.waving = true; $0.mouth = 1.12 }),
        ("bidik_hover", { gChar = .bidik; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("bidik_bored", { gChar = .bidik; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("bidik_sleep", { gChar = .bidik; $0.sleep = 1; $0.mouth = 0.4 }),
        ("bidik_angry", { s in gChar = .bidik; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("bidik_nah", { s in gChar = .bidik; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("bidik_rage", { s in gChar = .bidik; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("bidik_egg", { gChar = .bidik; $0.act = .layEgg; $0.actP = 0.75; $0.mouth = 1.15; $0.look = CGPoint(x: 0, y: 1) }),
        ("bidik_squat", { gChar = .bidik; $0.act = .layEgg; $0.actP = 0.35; $0.squint = 0.85; $0.mouth = 0.5 }),
        ("bidik_flap", { gChar = .bidik; $0.act = .flapPanic; $0.actP = 0.4; $0.mouth = 1.3 }),
        ("bidik_pushup", { gChar = .bidik; $0.act = .pushUps; $0.actP = 0.219; $0.squint = 0.5; $0.mouth = 0.6; $0.look = CGPoint(x: 0, y: 0.3) }),
        ("bidik_pushup_up", { gChar = .bidik; $0.act = .pushUps; $0.actP = 0.15; $0.look = CGPoint(x: 0, y: 0.3) }),
        ("bidik_pushup_drop", { gChar = .bidik; $0.act = .pushUps; $0.actP = 0.1 }),
        ("bidik_gun", { gChar = .bidik; $0.act = .eggGun; $0.actP = 0.5; $0.aimSide = 1; $0.anger = 0.4; $0.mouth = 1.2; $0.squint = 0.4 }),
        ("bidik_throw", { gChar = .bidik; $0.act = .eggGun; $0.actP = 0.399; $0.aimSide = 1; $0.anger = 0.4; $0.mouth = 1.2; $0.squint = 0.4 }),   // yumurtayı bırakma anı: kanat en açıkta
        ("bidik_kick", { gChar = .bidik; $0.act = .flyKick; $0.actP = 0.52; $0.aimSide = 1; $0.anger = 0.6; $0.mouth = 1.3 }),
        ("bidik_peck", { gChar = .bidik; $0.act = .groundPeck; $0.actP = 0.47; $0.look = CGPoint(x: 0, y: 1) }),
        ("coco_idle", { _ in gChar = .coco }),
        ("coco_look", { gChar = .coco; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("coco_drag", { gChar = .coco; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.3; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("coco_wave", { gChar = .coco; $0.waving = true; $0.mouth = 1.12 }),
        ("coco_hover", { gChar = .coco; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("coco_bored", { gChar = .coco; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("coco_sleep", { gChar = .coco; $0.sleep = 1; $0.mouth = 0.4 }),
        ("coco_angry", { s in gChar = .coco; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("coco_nah", { s in gChar = .coco; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("coco_rage", { s in gChar = .coco; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("coco_bonk_up", { gChar = .coco; $0.act = .cocoCoconutBonk; $0.actP = 0.2; $0.look = CGPoint(x: 0, y: -1) }),
        ("coco_bonk", { gChar = .coco; $0.act = .cocoCoconutBonk; $0.actP = 0.45; $0.mouth = 1.3 }),
        ("coco_bonk_roll", { gChar = .coco; $0.act = .cocoCoconutBonk; $0.actP = 0.9 }),
        ("coco_ruffle", { gChar = .coco; $0.act = .cocoRuffle; $0.actP = 0.45 }),
        ("coco_flamingo", { gChar = .coco; $0.act = .cocoFlamingo; $0.actP = 0.5; $0.look = CGPoint(x: 0, y: 0.6) }),
        ("coco_flamingo_fall", { gChar = .coco; $0.act = .cocoFlamingo; $0.actP = 0.83; $0.mouth = 1.3 }),
        ("coco_mouth_04", { gChar = .coco; $0.mouth = 0.4 }),
        ("coco_mouth_13", { gChar = .coco; $0.mouth = 1.3 }),
        ("panter_idle", { _ in gChar = .panter }),
        ("panter_look", { gChar = .panter; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("panter_drag", { gChar = .panter; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.3; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("panter_wave", { gChar = .panter; $0.waving = true; $0.mouth = 1.12 }),
        ("panter_hover", { gChar = .panter; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("panter_bored", { gChar = .panter; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("panter_sleep", { gChar = .panter; $0.sleep = 1; $0.mouth = 0.4 }),
        ("panter_angry", { s in gChar = .panter; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("panter_nah", { s in gChar = .panter; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("panter_rage", { s in gChar = .panter; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("panter_lick", { gChar = .panter; $0.act = .panterTongueLick; $0.actP = 0.5; $0.squint = 0.4; $0.mouth = 1.1 }),
        ("panter_lick_cheek", { gChar = .panter; $0.act = .panterTongueLick; $0.actP = 0.62; $0.squint = 0.55; $0.mouth = 0.9 }),
        ("panter_polish", { gChar = .panter; $0.act = .panterHatPolish; $0.actP = 0.42; $0.mouth = 1.05 }),
        ("panter_polish_back", { gChar = .panter; $0.act = .panterHatPolish; $0.actP = 0.88; $0.mouth = 1.1 }),
        ("panter_swish", { gChar = .panter; $0.act = .panterSmugSwish; $0.actP = 0.45; $0.mouth = 1.05 }),
        ("panter_swish_pose", { gChar = .panter; $0.act = .panterSmugSwish; $0.actP = 0.9; $0.squint = 0.3 }),
        ("haydo_nah", { s in gChar = .haydo; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15 }),
        ("aira_look", { gChar = .aira; $0.look = CGPoint(x: 0.9, y: 0.4) }),
        ("aira_drag", { gChar = .aira; $0.dragging = true; $0.airborne = true; $0.tilt = 12; $0.mouth = 1.12; $0.brainDY = -18; $0.brainTilt = -8 }),
        ("aira_land", { gChar = .aira; $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
        ("aira_walk", { gChar = .aira; $0.walking = true; $0.walkPhase = 1.3; $0.look = CGPoint(x: 1, y: 0.1) }),
        ("aira_wave", { gChar = .aira; $0.waving = true; $0.mouth = 1.12 }),
        ("aira_hover", { gChar = .aira; $0.brainHover = true; $0.clipCount = 7; $0.hint = "Pano geçmişi · 7" }),
        ("aira_bored", { gChar = .aira; $0.bored = 1; $0.mouth = 0.78; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("aira_yawn", { gChar = .aira; $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
        ("aira_pose", { gChar = .aira; $0.posing = true; $0.mouth = 1.15 }),
        ("aira_sleep", { gChar = .aira; $0.sleep = 1; $0.mouth = 0.4 }),
        ("blob_angry", { s in gChar = .blob; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("blob_nah", { s in gChar = .blob; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15; s.look = CGPoint(x: 0.8, y: 0.2) }),
        ("blob_finger", { s in gChar = .blob; s.anger = 0.75; s.gesture = .finger; s.gestureP = 0.5; s.gestureSide = -1; s.mouth = 1.15; s.look = CGPoint(x: -0.8, y: 0.2) }),
        ("blob_rage", { s in gChar = .blob; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("aira_angry", { s in gChar = .aira; s.anger = 0.8; s.stomping = true; s.mouth = 0.5; s.look = CGPoint(x: 0.3, y: 0.3) }),
        ("aira_nah", { s in gChar = .aira; s.anger = 0.75; s.gesture = .nah; s.gestureP = 0.5; s.gestureSide = 1; s.mouth = 1.15; s.look = CGPoint(x: 0.8, y: 0.2) }),
        ("aira_finger", { s in gChar = .aira; s.anger = 0.75; s.gesture = .finger; s.gestureP = 0.5; s.gestureSide = -1; s.mouth = 1.15; s.look = CGPoint(x: -0.8, y: 0.2) }),
        ("aira_rage", { s in gChar = .aira; s.anger = 1; s.rage = 1; s.mouth = 1.3; s.brainDY = -40 }),
        ("act_ear_fall", { $0.act = .earDrop; $0.actP = 0.35; $0.look = CGPoint(x: -0.9, y: 0.9); $0.mouth = 1.15 }),
        ("act_ear_carry", { $0.act = .earDrop; $0.actP = 0.66; $0.look = CGPoint(x: -0.8, y: -0.6) }),
        ("act_sneeze_build", { $0.act = .sneeze; $0.actP = 0.42; $0.squint = 0.9; $0.mouth = 1.2 }),
        ("act_sneeze", { $0.act = .sneeze; $0.actP = 0.7; $0.mouth = 0.6 }),
        ("act_fly", { $0.act = .flyCatch; $0.actP = 0.43; $0.look = CGPoint(x: 1, y: 0) }),
        ("act_split", { $0.charOverride = .blob; $0.act = .split; $0.actP = 0.5 }),
        ("act_split_start", { $0.charOverride = .blob; $0.act = .split; $0.actP = 0.16 }),
        ("act_bubble", { $0.charOverride = .blob; $0.act = .bubbleSneeze; $0.actP = 0.4; $0.squint = 0.9; $0.squash = -0.1 }),
        ("act_butterfly", { $0.charOverride = .blob; $0.act = .butterfly; $0.actP = 0.55; $0.look = CGPoint(x: 0, y: -1); $0.mouth = 1.1 }),
        ("act_butterfly_in", { $0.charOverride = .blob; $0.act = .butterfly; $0.actP = 0.25; $0.look = CGPoint(x: -0.6, y: -0.8) }),
        ("angry1_gicik", { $0.anger = 0.35; $0.mouth = 0.55; $0.look = CGPoint(x: 0.5, y: 0.2) }),
        ("angry2_sinirli", { $0.anger = 0.8; $0.stomping = true; $0.mouth = 0.5; $0.look = CGPoint(x: 0.3, y: 0.3) }),
        ("gesture_nah", { $0.anger = 0.75; $0.gesture = .nah; $0.gestureP = 0.5; $0.gestureSide = 1; $0.mouth = 1.15; $0.look = CGPoint(x: 0.8, y: 0.2) }),
        ("gesture_finger", { $0.anger = 0.75; $0.gesture = .finger; $0.gestureP = 0.5; $0.gestureSide = 1; $0.mouth = 1.15; $0.look = CGPoint(x: 0.8, y: 0.2) }),
        ("gesture_finger_left", { $0.anger = 0.75; $0.stomping = true; $0.gesture = .finger; $0.gestureP = 0.5; $0.gestureSide = -1; $0.mouth = 1.15; $0.look = CGPoint(x: -0.8, y: 0.2) }),
        ("gesture_fist", { $0.anger = 0.75; $0.gesture = .fist; $0.gestureP = 0.5; $0.gestureSide = 1; $0.mouth = 1.15; $0.look = CGPoint(x: 0.8, y: 0.2) }),
        ("angry3_patlama", { $0.anger = 1; $0.rage = 1; $0.mouth = 1.3; $0.brainDY = -40; $0.look = CGPoint(x: 0, y: 0) }),
        ("bored", { $0.bored = 1; $0.mouth = 0.78; $0.tapping = true; $0.look = CGPoint(x: -0.6, y: 0.5) }),
        ("yawn", { $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
        ("sleep", { s in
            s.sleep = 1; s.mouth = 0.4
            for (i, (x, y)) in [(150.0, 150.0), (166.0, 172.0), (182.0, 196.0)].enumerated() {
                var q = Particle(kind: .zzz, p: pt(CGFloat(x), CGFloat(y)), v: .zero, life: 3, size: 13, color: 0xDCCBFF)
                q.age = 0.6 + CGFloat(i) * 0.8; q.seed = i == 1 ? 0.2 : 0.8
                s.particles.append(q)
            }
        }),
    ]
    cases += [("hang_head", hanging(.zombie, 455, 130, 22, 40)), ("hang_foot", hanging(.zombie, 500, 780, -172, -160)),
              ("hang_hand", hanging(.zombie, 652, 696, -139, -120))]
    cases += [("blob_hang_head", hanging(.blob, 455, 130, 22, 40)), ("blob_hang_foot", hanging(.blob, 500, 780, -172, -160)),
              ("blob_hang_hand", hanging(.blob, 652, 696, -139, -120))]
    cases += [("pati_hang_head", hanging(.pati, 455, 260, 22, 40)), ("pati_hang_foot", hanging(.pati, 517, 770, -172, -160)),
              ("pati_hang_hand", hanging(.pati, 571, 722, -139, -120))]
    cases += [("haydo_hang_head", hanging(.haydo, 455, 200, 22, 40)), ("haydo_hang_foot", hanging(.haydo, 513, 772, -172, -160)),
              ("haydo_hang_hand", hanging(.haydo, 635, 560, -139, -120))]
    cases += [("komiser_hang_head", hanging(.komiser, 455, 200, 22, 40)), ("komiser_hang_foot", hanging(.komiser, 500, 780, -172, -160)),
              ("komiser_hang_hand", hanging(.komiser, 640, 720, -139, -120))]
    cases += [("foster_hang_head", hanging(.foster, 455, 176, 22, 40)), ("foster_hang_foot", hanging(.foster, 554, 781, -172, -160)),
              ("foster_hang_hand", hanging(.foster, 479, 647, -139, -120))]
    cases += [("chibi_hang_head", hanging(.chibi, 455, 156, 22, 40)), ("chibi_hang_foot", hanging(.chibi, 522, 780, -172, -160)),
              ("chibi_hang_hand", hanging(.chibi, 601, 723, -139, -120))]
    cases += [("aira_hang_head", hanging(.aira, 455, 130, 22, 40)), ("aira_hang_foot", hanging(.aira, 500, 780, -172, -160)),
              ("aira_hang_hand", hanging(.aira, 652, 696, -139, -120))]

    // 11. bölüm: her karakterin zorunlu poz önizlemeleri; elle yazılmamış olanları tamamla
    for k in CharKind.allCases where k != .zombie {
        let x = k.rawValue
        let std: [(String, (PetState) -> Void)] = [
            ("walk", { $0.walking = true; $0.walkPhase = 1.3; $0.look = CGPoint(x: 1, y: 0.1) }),
            ("land", { $0.squash = 0.18; $0.headDY = 16; $0.brainDY = -32; $0.brainTilt = 4 }),
            ("yawn", { $0.bored = 1; $0.yawn = 1; $0.mouth = 1.3 }),
            ("stretch", { $0.stretching = true }),
            ("typing", { $0.typing = 1 }),
            ("pose", { $0.posing = true; $0.mouth = 1.15 }),
            ("dizzy", { $0.dizzy = 1 }),
            ("finger", { $0.anger = 0.75; $0.gesture = .finger; $0.gestureP = 0.5; $0.gestureSide = -1; $0.mouth = 1.15 }),
        ]
        for (n, f) in std where !cases.contains(where: { $0.0 == "\(x)_\(n)" }) {
            cases.append(("\(x)_\(n)", { gChar = k; f($0) }))
        }
        if !cases.contains(where: { $0.0 == "\(x)_hang_head" }) {
            cases += [("\(x)_hang_head", hanging(k, 455, 130, 22, 40)), ("\(x)_hang_foot", hanging(k, 500, 780, -172, -160)),
                      ("\(x)_hang_hand", hanging(k, 652, 696, -139, -120))]
        }
    }

    // pencere oyunları (art bible 11): yaslanma, kenardan el sallama, itme, sürüklenen pencereyle devrilme
    for k in CharKind.allCases {
        let x = k == .zombie ? "" : k.rawValue + "_"
        cases += [
            ("\(x)win_lean", { gChar = k; $0.tilt = 9; $0.look = CGPoint(x: -0.6, y: 0.15); $0.mouth = 0.85 }),
            ("\(x)win_peek", { gChar = k; $0.waving = true; $0.mouth = 1.12; $0.look = CGPoint(x: 0.8, y: 0) }),
            ("\(x)win_push", { gChar = k; $0.tilt = 6; $0.pushing = true; $0.gesture = .open; $0.gestureP = 0.5; $0.gestureSide = 1; $0.look = CGPoint(x: 1, y: 0.1) }),
            ("\(x)win_knocked", { gChar = k; $0.airborne = true; $0.spin = 70; $0.mouth = 1.25; $0.brainDY = -18 }),
        ]
    }
    let half = kWinW / 2
    let walls: [String: (minX: CGFloat, maxX: CGFloat, front: Bool)] = [
        "win_lean": (half + 46, kWinW + 20, false), "win_push": (half + 76, kWinW + 20, false), "win_peek": (-20, half - 19, true)]

    for (name, setup) in cases {
        let s = PetState()
        gSize = 1
        gChar = .zombie
        setup(s)
        var wall = walls.first { name.hasSuffix($0.key) }?.value
        if name.hasSuffix("win_lean") { wall?.minX = half + gChar.def.bodyHalf * 0.85 }
        if name.hasSuffix("win_peek") { wall?.maxX = half - gChar.def.bodyHalf * 0.35 }
        if name.hasSuffix("win_push") {                                  // avuç kenara değsin: önce bir kez çizip avucun yerini bul
            gOpenHands = []
            _ = ImageRenderer(content: PetStill(state: s, t: 1.0)).cgImage
            if let r = openPalmReach(dir: 1, center: half) { wall?.minX = half + r - 2 }
        }
        let r = ImageRenderer(content: PetStill(state: s, t: 1.0, backdrop: CharKind.allCases.contains { $0 != .zombie && name.hasPrefix($0.rawValue + "_") }, wall: wall))
        r.scale = 3
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
    gSize = 1; gChar = .zombie
    do {
        // tam ekran katmanı: öfke nöbeti anı (sahte 900×360 ekran, zombi ortada)
        let s = PetState()
        let w: CGFloat = 900, h: CGFloat = 360
        s.wideOrigin = .zero
        s.anger = 1; s.rage = 1; s.mouth = 1.3
        s.origin = pt(w / 2 - kWinW / 2, 0)
        s.fx = [ScreenFx(kind: .vignette, p: .zero, age: 0.6, life: 2.4, size: 1, color: 0xFF2A1F)]
        for i in 0..<40 {
            let a = CGFloat(i) / 40 * .pi
            var q = Particle(kind: .spark, p: pt(w / 2 + cos(a) * .random(in: 120...420), 30 + sin(a) * .random(in: 60...300)),
                             v: .zero, life: 1, size: .random(in: 4...7), color: [0xFF3B2F, 0xFF8A3D, 0xFFE36B].randomElement()!)
            q.age = 0.5; q.wide = true
            s.particles.append(q)
        }
        let r = ImageRenderer(content: ZStack(alignment: .bottomLeading) {
            Canvas { g, size in drawScreenFx(&g, size: size, t: 1, s: s) }.frame(width: w, height: h)
            Canvas { g, size in renderScene(&g, size: size, t: 1, s: s) }.frame(width: kWinW, height: kWinH).offset(x: w / 2 - kWinW / 2)
        }.frame(width: w, height: h).background(Color(white: 0.82)))
        r.scale = 2
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("screen_rage.png"))
        }
    }
    do {   // GIF seçici: anahtar yokken sorulan form
        let gp = GifPicker()
        gp.hasKey = false
        let r = ImageRenderer(content: GifPickerView(p: gp, onPick: { _ in }, onBack: {})
            .padding(16).frame(width: 296).background(Color(white: 0.12)).environment(\.colorScheme, .dark))
        r.scale = 2
        if let img = r.nsImage, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("gif_key_form.png"))
        }
    }
    gChar = .zombie
    // ziyaret: misafir zombi (isim etiketi + mesaj balonu) ev sahibinin yanında
    for (name, act, kind) in [("visit_guest_nah", VisitAction.nah, CharKind.zombie), ("visit_guest_heart", .heart, .zombie),
                              ("visit_guest_aira_nah", .nah, .aira), ("visit_guest_blob_heart", .heart, .blob),
                              ("visit_punch_zombie", .fist, .zombie), ("visit_punch_blob", .fist, .blob),
                              ("visit_punch_aira", .fist, .aira), ("visit_punch_chibi", .fist, .chibi), ("visit_punch_komiser", .fist, .komiser),
                              ("visit_punch_pati", .fist, .pati), ("visit_punch_fox", .fist, .fox),
                              ("visit_punch_foster", .fist, .foster), ("visit_punch_eduardo", .fist, .eduardo), ("visit_punch_haydo", .fist, .haydo), ("visit_punch_bidik", .fist, .bidik), ("visit_punch_coco", .fist, .coco), ("visit_punch_panter", .fist, .panter)] {
        gSize = 1
        let w: CGFloat = 900, h: CGFloat = 380
        let host = PetState()
        host.origin = pt(w * 0.55, 0)
        host.wideOrigin = .zero
        host.look = CGPoint(x: -0.9, y: 0.1)
        host.mouth = 0.7
        let gs = PetState()
        gs.charOverride = kind
        gs.origin = pt(w * 0.55 - (act == .fist ? kind.def.punchReach : kWinW * 0.62), 0)   // yumruk: vuruş anı
        if act == .fist {
            gs.anger = 0.75; gs.gesture = .fist; gs.gestureP = 0.257; gs.gestureSide = 1; gs.mouth = 1.15
        } else if act == .nah {
            gs.anger = 0.75; gs.gesture = .nah; gs.gestureP = 0.5; gs.gestureSide = 1; gs.mouth = 1.15
        } else {
            gs.mouth = 1.15
            for i in 0..<6 {
                var q = Particle(kind: .zzz, p: pt(gs.origin.x + kWinW / 2 + 30 + CGFloat(i) * 22, 90 + CGFloat(i % 3) * 18), v: .zero, life: 2, size: 16, color: 0xFF7CC0)
                q.glyph = "♥"; q.age = 0.5; q.wide = true
                host.particles.append(q)
            }
        }
        gs.look = CGPoint(x: 0.9, y: 0.1)
        host.guest = GuestDraw(s: gs, name: "Mustafa", text: act == .nah ? "Toplantıya gel!" : "Kolay gelsin 💕", showText: act != .fist)
        let ox = host.origin.x
        let r = ImageRenderer(content: ZStack(alignment: .bottomLeading) {
            Canvas { g, size in drawScreenFx(&g, size: size, t: 1, s: host) }.frame(width: w, height: h)
            Canvas { g, size in renderScene(&g, size: size, t: 1, s: host) }.frame(width: kWinW, height: kWinH).offset(x: ox)
        }.frame(width: w, height: h).background(Color(white: 0.82)))
        r.scale = 2
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
    // ortak ziyaret hareketleri: kilit an (misafir solda, ev sahibine bakar); izler her ev sahibi karakterinde
    typealias MoveSetup = (PetState, PetState) -> (CGFloat, VisitProp?)          // misafirle merkezler arası, nesne
    func hand(_ s: PetState, _ k: PetGesture) { s.gesture = k; s.gestureP = 0.16 }
    let hugBoth: MoveSetup = { h, g in g.hug = 1; g.hugSide = 1; h.hug = 1; h.hugSide = -1; g.tilt = 6; h.tilt = -6; return (kHugReach, nil) }
    // Erpiliç'in yumurtaları elinden çıkar: misafirin ortası ve elindeki nokta (guestEggToss / guestEggBarrage ile aynı)
    let eggX = 900 * 0.55 - kWinW * 0.62 + kWinW / 2
    let eggToss: MoveSetup = { h, g in
        g.waving = true; h.markKind = .yolk; h.mark = 1; h.squint = 0.6
        return (kWinW * 0.62, VisitProp(kind: .egg, p: pt(eggX + (770 - kSvgFootX) * kScale, kFootPad + svgHeight(310)), rot: 8)) }
    let coconutThrow: MoveSetup = { h, g in
        g.stretching = true; g.look = CGPoint(x: 0.6, y: 0); g.mouth = 1.3; h.markKind = .coconut; h.mark = 1; h.squint = 0.6; h.dizzy = 1; h.squash = 0.12
        return (kWinW * 0.62, nil) }
    let fanCool: MoveSetup = { h, g in
        g.act = .cocoRuffle; g.actP = 0.45; g.squint = 0.5; h.tilt = 11; h.squint = 0.7; h.mouth = 1.15
        return (120, nil) }
    let eggBarrage: MoveSetup = { h, g in
        g.act = .eggGun; g.actP = 0.5; g.aimSide = 1; g.anger = 0.4; g.mouth = 1.2; g.squint = 0.4; h.markKind = .yolk; h.mark = 1; h.squint = 0.7
        let hand = BidikEggs.hand(side: 1), from = pt(eggX + (hand.x - kSvgFootX) * kScale, kFootPad + svgHeight(hand.y))
        let to = pt(900 * 0.55 + kWinW / 2 - 30, kFootPad + svgHeight(charFX(h.charOverride ?? .blob).eyes[0].y))
        for (i, u) in ([0.3, 0.55, 0.8] as [CGFloat]).enumerated() {                // uçuştaki yumurtalar (tam ekran katmanı)
            var q = Particle(kind: .shot, p: pt(from.x + (to.x - from.x) * u, from.y + (to.y - from.y) * u), v: .zero, life: 1, size: 1, color: 0)
            q.wide = true; q.age = 0.1 * CGFloat(i)
            h.particles.append(q)
        }
        return (kWinW * 0.62, nil) }
    var moves: [(String, CharKind, CharKind, MoveSetup)] = [
        ("visit_highfive_foster", .foster, .fox, { h, g in g.highFivePalmY = CharKind.fox.def.highFivePalm.y; hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(.foster, .fox), nil) }),
        ("visit_poke_foster", .foster, .aira, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 9; return (CharKind.foster.def.punchReach, nil) }),
        ("visit_highfive_chibi", .chibi, .fox, { h, g in g.highFivePalmY = CharKind.fox.def.highFivePalm.y; hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(.chibi, .fox), nil) }),
        ("visit_poke_chibi", .chibi, .zombie, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 9; return (CharKind.chibi.def.punchReach, nil) }),
        ("visit_highfive_zombie_aira", .zombie, .aira, { h, g in hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(g.charOverride!, h.charOverride!), nil) }),
        ("visit_highfive_blob_komiser", .blob, .komiser, { h, g in hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(g.charOverride!, h.charOverride!), nil) }),
        ("visit_highfive_pati_fox", .pati, .fox, { h, g in hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(g.charOverride!, h.charOverride!), nil) }),
        ("visit_highfive_haydo_aira", .haydo, .aira, { h, g in hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(g.charOverride!, h.charOverride!), nil) }),
        ("visit_poke_zombie", .zombie, .blob, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 10; return (CharKind.zombie.def.punchReach, nil) }),
        ("visit_poke_aira", .aira, .zombie, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 10; return (CharKind.aira.def.punchReach, nil) }),
        ("visit_poke_fox", .fox, .komiser, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 10; return (CharKind.fox.def.punchReach, nil) }),
        ("visit_poke_haydo", .haydo, .blob, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 10; return (CharKind.haydo.def.punchReach, nil) }),
        // sarılma: her karakterin Pati, Komiser ve Mochi'ye sarılması aşağıdaki döngüde; bunlar diğer ev sahipleri
        ("visit_hug_zombie_aira", .zombie, .aira, hugBoth),
        ("visit_hug_pati_fox", .pati, .fox, hugBoth),
        ("visit_hug_komiser_zombie", .komiser, .zombie, hugBoth),
        ("visit_bite", .zombie, .aira, { h, g in g.stretching = true; g.mouth = 1.3; h.tint = 0.9; h.tintColor = 0x7FD13B; h.markKind = .bite; h.mark = 1; return (84, nil) }),
        ("visit_flies", .zombie, .komiser, { h, _ in h.swarm = 1; return (kWinW * 0.62, nil) }),
        ("visit_jelly", .blob, .zombie, { h, _ in h.markKind = .jelly; h.mark = 1; return (0, nil) }),
        ("visit_sprinkle", .aira, .fox, { h, g in g.waving = true; h.markKind = .sprinkles; h.mark = 1; h.look = CGPoint(x: 0, y: -0.8); return (kWinW * 0.62, nil) }),
        ("visit_pinkify", .aira, .zombie, { h, g in hand(g, .open); g.gestureSide = 1; h.tint = 0.9; h.tintColor = 0xFF8CC6; return (kWinW * 0.62, nil) }),
        ("visit_ticket", .komiser, .blob, { h, _ in h.markKind = .ticket; h.mark = 1; return (kWinW * 0.62, nil) }),
        ("visit_freeze", .komiser, .pati, { h, g in g.act = .sirenTest; g.actP = 0.4; h.frozen = 1; return (kWinW * 0.62, nil) }),
        ("visit_yarn", .pati, .aira, { h, _ in h.markKind = .yarn; h.mark = 1; return (kWinW * 0.62, nil) }),
        ("visit_rub", .pati, .komiser, { h, g in g.tilt = 10; g.squint = 0.8; h.markKind = .fur; h.mark = 1; return (kHugReach, nil) }),
        ("visit_snow", .fox, .zombie, { h, g in g.act = .pounce; g.actP = 0.75; h.markKind = .snow; h.mark = 1; return (120, nil) }),
        ("visit_tickle", .fox, .blob, { h, _ in
            h.squint = 0.6
            let f = pt(900 * 0.55 + kWinW / 2, kFootPad + svgHeight((charFX(.blob).eyes[0].y * 2 + charFX(.blob).mouth.y) / 3))
            return (110, VisitProp(kind: .tail, p: pt(f.x - 26, f.y - 6), rot: 180)) }),
        ("visit_tantrum", .haydo, .blob, { h, g in g.tantrumTime = 1.02; g.anger = 1; h.walking = true; h.walkPhase = 1.6; h.mouth = 1.3; return (220, nil) }),
        ("visit_tantrum_komiser", .haydo, .komiser, { h, g in g.tantrumTime = 1.72; g.anger = 1; h.walking = true; h.walkPhase = 3.8; h.mouth = 1.3; return (245, nil) }),
        ("visit_highfive_eduardo", .eduardo, .fox, { h, g in hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(.eduardo, .fox), nil) }),
        ("visit_poke_eduardo", .eduardo, .aira, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 9; return (CharKind.eduardo.def.punchReach, nil) }),
        ("visit_hug_eduardo", .pati, .eduardo, hugBoth),
        ("visit_hug_blob_eduardo", .blob, .eduardo, hugBoth),
        ("visit_bearhug_mochi", .eduardo, .blob, { h, g in h.tilt = -4; g.embrace = 1; g.hug = 1; g.hugSide = 1; g.squint = 0.65; g.tilt = 10; return (59, nil) }),
        ("visit_bearhug_komiser", .eduardo, .komiser, { h, g in h.tilt = -4; g.embrace = 1; g.hug = 1; g.hugSide = 1; g.squint = 0.65; g.tilt = 10; return (59, nil) }),
        ("visit_hornbump_mochi", .eduardo, .blob, { h, g in g.tilt = 50; g.squint = 0.7; h.mouth = 1.3; h.headDY = -16; return (58, nil) }),
        ("visit_hornbump_komiser", .eduardo, .komiser, { h, g in g.tilt = 50; g.squint = 0.7; h.mouth = 1.3; h.headDY = -16; return (58, nil) }),
        ("visit_lasso", .haydo, .blob, { h, g in g.waving = true; h.markKind = .rope; h.mark = 1; return (kWinW * 0.62, nil) }),
        ("visit_lasso_komiser", .haydo, .komiser, { h, g in g.waving = true; h.markKind = .rope; h.mark = 1; return (kWinW * 0.62, nil) }),
        ("visit_egg", .bidik, .blob, eggToss),
        ("visit_egg_haydo", .bidik, .haydo, eggToss),
        ("visit_egg_komiser", .bidik, .komiser, eggToss),
        ("visit_eggbarrage", .bidik, .blob, eggBarrage),
        ("visit_eggbarrage_komiser", .bidik, .komiser, eggBarrage),
        ("visit_flykick", .bidik, .komiser, { h, g in g.act = .flyKick; g.actP = 0.52; g.aimSide = 1; g.anger = 0.6; h.tilt = 14; h.mouth = 1.3; return (95, nil) }),
        ("visit_peck", .bidik, .komiser, { h, g in g.act = .groundPeck; g.actP = 0.47; g.anger = 0.5; h.markKind = .feathers; h.mark = 1; h.tilt = 6; return (78, nil) }),
        ("visit_peck_blob", .bidik, .blob, { h, g in g.act = .groundPeck; g.actP = 0.47; g.anger = 0.5; h.markKind = .feathers; h.mark = 1; return (78, nil) }),
        ("visit_highfive_bidik_haydo", .bidik, .haydo, { h, g in hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(g.charOverride!, h.charOverride!), nil) }),
        ("visit_poke_bidik", .bidik, .aira, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 10; return (CharKind.bidik.def.punchReach, nil) }),
        ("visit_coconut", .coco, .blob, coconutThrow),
        ("visit_coconut_komiser", .coco, .komiser, coconutThrow),
        ("visit_fan", .coco, .blob, fanCool),
        ("visit_fan_komiser", .coco, .komiser, fanCool),
        ("visit_highfive_coco_fox", .coco, .fox, { h, g in hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(.coco, .fox), nil) }),
        ("visit_highfive_chibi_coco", .chibi, .coco, { h, g in hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(.chibi, .coco), nil) }),
        ("visit_poke_coco", .coco, .aira, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 10; return (CharKind.coco.def.punchReach, nil) }),
        ("visit_tonguelick", .panter, .blob, { h, g in g.act = .panterTongueLick; g.actP = 0.65; g.aimSide = 1; g.anger = 0.3; h.markKind = .tongue; h.mark = 1; h.squint = 0.6; return (90, nil) }),
        ("visit_tonguelick_komiser", .panter, .komiser, { h, g in g.act = .panterTongueLick; g.actP = 0.65; g.aimSide = 1; g.anger = 0.3; h.markKind = .tongue; h.mark = 1; h.squint = 0.6; return (90, nil) }),
        ("visit_highfive_panter_komiser", .panter, .komiser, { h, g in hand(g, .open); g.gestureSide = 1; hand(h, .open); h.gestureSide = -1; return (highFiveReach(g.charOverride!, h.charOverride!), nil) }),
        ("visit_poke_panter", .panter, .aira, { h, g in hand(g, .point); g.gestureSide = 1; h.tilt = 10; return (CharKind.panter.def.punchReach, nil) }),
        ("visit_panterhat", .panter, .blob, { h, g in g.act = .panterHatPolish; g.actP = 0.42; h.markKind = .hat; h.mark = 1; h.tilt = -6; return (100, nil) }),
        ("visit_panterhat_komiser", .panter, .komiser, { h, g in g.act = .panterHatPolish; g.actP = 0.42; h.markKind = .hat; h.mark = 1; h.tilt = -6; return (100, nil) }),
        ("visit_gift", .komiser, .pati, { h, g in
            h.look = CGPoint(x: -0.4, y: 0.8); g.look = CGPoint(x: 0.5, y: 0.8)
            let mid = 900 * 0.55 + kWinW / 2 - kWinW * 0.31
            var pr = VisitProp(kind: .gift, p: pt(mid, kFootPad)); pr.open = 0.5
            return (kWinW * 0.62, pr) }),
    ]
    moves.append(("visit_bomb_throw", .zombie, .blob, { _, g in
        hand(g, .open); g.gestureSide = 1; g.mouth = 1.2
        return (kWinW * 0.62, VisitProp(kind: .bomb, p: pt(eggX + 230 * kScale, kFootPad + svgHeight(300)))) }))
    moves.append(("visit_bomb_boom", .zombie, .blob, { h, _ in
        h.fx = [ScreenFx(kind: .boom, p: petWorld(h, 455 - 230, 300), age: 0.3, life: 1.4, size: 120, color: 0)]
        h.markKind = .soot; h.mark = 1; h.tintColor = 0x4A4652; h.tint = 0.8
        return (kWinW * 0.62, nil) }))
    for hk in CharKind.allCases {
        moves.append(("visit_bomb_hold_\(hk.rawValue)", .zombie, hk, { h, g in
            h.bomb = (lift: 10, fuse: 0.3, side: -1); hand(h, .open); h.gestureSide = -1; h.mouth = 1.3; h.look = CGPoint(x: -0.7, y: -0.5)
            g.mouth = 1.2; return (kWinW * 0.62, nil) }))
        moves.append(("visit_bomb_soot_\(hk.rawValue)", .zombie, hk, { h, _ in h.markKind = .soot; h.mark = 1; return (kWinW * 0.62, nil) }))
        moves.append(("visit_pie_\(hk.rawValue)", .zombie, hk, { h, g in h.pie = 0.55; g.mouth = 1.2; return (kWinW * 0.62, nil) }))
        moves.append(("visit_slap_\(hk.rawValue)", .aira, hk, { h, g in
            hand(g, .open); g.gestureSide = 1; h.slapMark = 1; h.slapSide = -1; return (CharKind.aira.def.punchReach, nil) }))
    }
    for hk in [CharKind.blob, .komiser] {
        for act in [PetAct.caneSwing, .fosterKick] {
            moves.append(("visit_\(act.rawValue)_\(hk.rawValue)", .foster, hk, { h, g in
                let contact = FosterArt.contact(act, host: charFX(hk))
                g.act = act; g.actP = 0.48; g.aimSide = 1; g.fosterCheekY = contact.y
                if act == .fosterKick {
                    g.origin.y = FosterArt.kickHeight(g.actP, cheekY: contact.y) * kScale
                    g.airborne = true
                }
                h.slapSide = -1; h.markKind = .impactStars; h.mark = 1; h.mouth = 1.3
                return (contact.reach, nil)
            }))
        }
        moves.append(("visit_giantHeart_\(hk.rawValue)", .chibi, hk, { h, g in
            g.gesture = .open; g.gestureSide = 1; g.gestureP = 0.5
            let face = petWorld(h, 455, charFX(hk).eyes[0].y)
            return (kWinW * 0.62, VisitProp(kind: .giantHeart, p: pt(face.x - 72, face.y + 82), radius: 54))
        }))
        moves.append(("visit_giantHeart_burst_\(hk.rawValue)", .chibi, hk, { h, _ in
            h.markKind = .heartCheeks; h.mark = 1
            h.fx = [ScreenFx(kind: .hearts, p: petWorld(h, 455, charFX(hk).mouth.y), age: 1.32, life: 1.95, size: 1, color: 0xFF518C)]
            return (kWinW * 0.62, nil)
        }))
        moves.append(("visit_bakaBaka_\(hk.rawValue)", .chibi, hk, { h, g in
            let at = chibiTapBeats[1], top = charFX(hk).top
            g.origin.y = chibiTapLift(at, top: top)
            g.airborne = true; g.mouth = 1.3; g.gesture = .open; g.gestureSide = 1
            let crown = petWorld(h, 395, top + 35)
            g.chibiTapTarget = chibiTapWrist(at, crown: crown, x: h.origin.x + kWinW / 2 - 55, floor: g.origin.y)
            h.headDY = 6; h.mouth = 1.2
            return (55, nil)
        }))
    }
    for gk in CharKind.allCases {                                              // her karakter en kısaya, en uzuna ve en genişe sarılır
        for hk in [CharKind.pati, .komiser, .blob] where hk != gk { moves.append(("visit_hug_\(gk.rawValue)_\(hk.rawValue)", gk, hk, hugBoth)) }
    }
    for (name, gk, hk, setup) in moves {
        gSize = 1
        let w: CGFloat = 900, h: CGFloat = 380
        let host = PetState()
        host.charOverride = hk
        host.origin = pt(w * 0.55, 0)
        host.wideOrigin = .zero
        host.look = CGPoint(x: -0.9, y: 0.1)
        let gs = PetState()
        gs.charOverride = gk
        gs.look = CGPoint(x: 0.9, y: 0.1)
        gs.mouth = 1.12
        let (dist, prop) = setup(host, gs)
        if gs.hug > 0 && gs.embrace == 0 { gs.hugPartner = hk }           // guestHug gibi (sıkıca sarılmada yandaki verilmez)
        if host.hug > 0 { host.hugPartner = gk }
        gs.origin.x = w * 0.55 - dist
        var spect: [PetState] = []
        if gk == .haydo, let tt = gs.tantrumTime {
            let face: CGFloat = 1, hostX = w * 0.55, gx = w * 0.55 - dist
            for (i, kind) in [CharKind.fox, .pati, .aira].filter { $0 != hk }.prefix(2).enumerated() {
                var pet = PetState(); pet.charOverride = kind
                let side: CGFloat = i == 0 ? -1 : 1
                let anchor = side == face ? hostX : gx
                let start = max(45 * gSize, min(w - 45 * gSize, anchor + side * 110 * gSize))
                let end = side < 0 ? -w : w * 2
                let progress = seg(tt, 0.62 + CGFloat(i) * 0.14, 3.38 + CGFloat(i) * 0.14)
                pet.origin = pt(start + (end - start) * progress, 0)
                pet.walking = progress > 0
                pet.walkPhase = tt * 23 + CGFloat(i) * 2
                pet.look = pt(pet.walking ? side : -side, -0.25)
                pet.tilt = pet.walking ? side * 10 : 0
                pet.mouth = 1.3
                spect.append(pet)
            }
        }
        host.guest = GuestDraw(s: gs, name: "Mustafa", text: gs.chibiTapTarget == nil ? "" : "ばか、ばか、ばか！",
                               showText: gs.chibiTapTarget != nil, prop: prop, spectators: spect)
        let ox = host.origin.x
        let r = ImageRenderer(content: ZStack(alignment: .bottomLeading) {
            Canvas { g, size in drawScreenFx(&g, size: size, t: 1, s: host) }.frame(width: w, height: h)
            Canvas { g, size in renderScene(&g, size: size, t: 1, s: host) }.frame(width: kWinW, height: kWinH).offset(x: ox)
        }.frame(width: w, height: h).background(Color(white: 0.82)))
        r.scale = 2
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
    do {
        let vm = VisitModel()
        vm.shown = true
        let port = NWEndpoint.Port(rawValue: kVisitPort)!
        vm.peers = [VisitPeer(id: "a", name: "Ali'nin MacBook Pro'su", endpoint: .hostPort(host: "10.0.0.2", port: port), isSelf: false, manual: false),
                    VisitPeer(id: "b", name: "Zeynep MacBook Air", endpoint: .hostPort(host: "10.0.0.3", port: port), isSelf: false, manual: false),
                    VisitPeer(id: "ip:10.0.0.9", name: "10.0.0.9", endpoint: .hostPort(host: "10.0.0.9", port: port), isSelf: false, manual: true),
                    VisitPeer(id: "self", name: "Bu Mac (test)", endpoint: .hostPort(host: "127.0.0.1", port: port), isSelf: true, manual: false)]
        vm.selected = "a"
        vm.text = "Toplantıya gel!"
        vm.status = ("Yola çıktı: Ali'nin MacBook Pro'su 🏃", false)
        vm.recent = ["Ali", "Zeynep"]
        vm.blocked = ["Zeynep"]
        let r = ImageRenderer(content: VisitView(m: vm).frame(height: visitWindowSize().height).background(Color(white: 0.82)))
        r.scale = 2
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("visit_panel.png"))
        }
    }
    do {
        // ekli resimli ziyaret paneli + misafirin bıraktığı polaroid
        let pic = NSImage(size: NSSize(width: 320, height: 220), flipped: false) { r in
            NSGradient(colors: [NSColor(hex(0xFFB25C)), NSColor(hex(0x6B5CE7))])?.draw(in: r, angle: 35)
            NSColor.white.withAlphaComponent(0.85).setFill()
            NSBezierPath(ovalIn: NSRect(x: 110, y: 60, width: 100, height: 100)).fill()
            return true
        }
        guard let tiff = pic.tiffRepresentation, let im = try? VisitImage.prepare(tiff, name: "kedi-fotografi.png") else { return }
        let vm = VisitModel()
        vm.shown = true
        let port = NWEndpoint.Port(rawValue: kVisitPort)!
        vm.peers = [VisitPeer(id: "a", name: "Ali'nin MacBook Pro'su", endpoint: .hostPort(host: "10.0.0.2", port: port), isSelf: false, manual: false)]
        vm.selected = "a"
        vm.image = im
        for (name, v) in [("visit_image", AnyView(VisitView(m: vm).frame(height: visitWindowSize().height))),
                          ("visit_image_empty", AnyView(VisitView(m: { let e = VisitModel(); e.shown = true; e.dropTarget = true; return e }()).frame(height: visitWindowSize().height))),
                          ("visit_gift", AnyView(GiftView(gift: .image(im), from: "Ali", dl: GiftDownload(), onOpen: {}, onSave: {}, onClose: {}))),
                          ("visit_file", AnyView(VisitView(m: { let e = VisitModel(); e.shown = true; e.peers = vm.peers; e.selected = "a"
                              e.file = VisitFile(name: "rapor.pdf", size: 48_000); return e }()).frame(height: visitWindowSize().height))),
                          ("visit_gift_file", AnyView(GiftView(gift: .file(VisitFile(name: "rapor.pdf", size: 48_000)), from: "Ali", dl: GiftDownload(),
                                                               onOpen: {}, onSave: {}, onClose: {}))),
                          ("visit_gift_txt", AnyView(GiftView(gift: .file(VisitFile(name: "notlar.txt", size: 1_200,
                              peek: "Toplantı notları\n- Yeni sürüm cuma çıkıyor\n- Ziyaret paneline dosya ve YouTube eklendi\n- Testler: 50 MB, 100 MB, txt önizleme")),
                              from: "Ali", dl: { let d = GiftDownload(); d.progress = 0.42; return d }(), onOpen: {}, onSave: {}, onClose: {})))] {
            let savedChar = gChar
            if name == "visit_image_empty" { gChar = .bidik }          // Mac seçilmemiş (sönük butonlar) + uzun özel hareket adları
            let r = ImageRenderer(content: v.background(Color(white: 0.82)))
            r.scale = 2
            if let img = r.nsImage, let tiff = img.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
            }
            gChar = savedChar
        }
    }
    do {
        // kalabalık ağ: liste kaydırılır, kart pencereye sığar
        let vm = VisitModel()
        vm.shown = true
        vm.previewNoScroll = true
        let port = NWEndpoint.Port(rawValue: kVisitPort)!
        vm.peers = ["Ali", "Zeynep", "Mert", "Elif", "Can", "Deniz", "Ece", "Burak", "Selin"].enumerated().map { i, n in
            VisitPeer(id: "p\(i)", name: "\(n)'in MacBook'u", endpoint: .hostPort(host: NWEndpoint.Host("10.0.0.\(i + 2)"), port: port), isSelf: false, manual: false)
        }
        vm.selected = "p0"
        vm.status = ("Yola çıktı: Ali'nin MacBook'u 🏃", false)
        vm.recent = ["Ali", "Zeynep", "Mert", "Elif", "Can"]
        vm.blocked = ["Mert", "Burak", "Selin", "Kaan", "Oğuz", "Ümit"]
        vm.showRecent = true
        vm.showBlocked = true
        vm.showIP = true
        let r = ImageRenderer(content: VisitView(m: vm).background(Color(white: 0.82)))
        r.scale = 2
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("visit_panel_many.png"))
        }
    }
    gSize = 1
    for kind in CharKind.allCases where kind != .zombie {
        let r = ImageRenderer(content: BlobSheet(kind: kind))
        r.scale = 2
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(kind.rawValue)_designs.png"))
        }
    }
    // sohbet paneli
    for (name, st) in [("chat_login", ClaudeStatus.loggedOut), ("chat_empty", .ready)] {
        let cm = ChatModel()
        cm.shown = true
        cm.status = st
        let r = ImageRenderer(content: ChatView(m: cm).background(Color(white: 0.82)))
        r.scale = 3
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
    // dosya paneli
    func renderDrop(_ name: String, _ dm: DropModel) {
        let r = ImageRenderer(content: DropView(m: dm).background(Color(white: 0.82)))
        r.scale = 3
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
    let d1 = DropModel()
    d1.reset([URL(fileURLWithPath: "/tmp/Rapor 2026.pdf")])
    d1.shown = true
    d1.resultTitle = "Özet"
    d1.resultText = "• Şirketin üçüncü çeyrek geliri %18 arttı.\n• Mobil oyunlar toplam gelirin yarısını oluşturuyor.\n• Yeni pazarlara açılma 2027'nin ilk yarısında planlanıyor.\n• Maliyetler sabit kalırken kâr marjı yükseldi."
    renderDrop("drop_pdf", d1)
    let d2 = DropModel()
    d2.reset([URL(fileURLWithPath: "/tmp/tatil.heic"), URL(fileURLWithPath: "/tmp/plaj.heic")])
    d2.shown = true
    d2.outputs = [DropOutput(url: URL(fileURLWithPath: "/tmp/tatil-kucuk.jpg"), size: 412_000, before: 3_800_000)]
    renderDrop("drop_image", d2)
    let dy = DropModel()
    dy.reset([URL(string: "https://www.youtube.com/watch?v=jNQXAC9IVRw")!])
    dy.shown = true
    dy.title = "Me at the zoo"
    dy.resultTitle = "Video özeti"
    dy.resultText = "YouTube'a yüklenen ilk video: Jawed Karim, San Diego Hayvanat Bahçesi'nde fillerin önünde konuşuyor.\n\n• **Tarihi önemi:** 23 Nisan 2005'te yüklenen ilk video.\n• **İçerik:** Fillerin çok uzun hortumları olduğundan bahsediyor.\n• **Süre:** 19 saniyelik, kurgusuz bir çekim."
    dy.note = "Gemini (Antigravity) · altyazı alınamadı; özet videonun sayfası ve web bilgisine dayanıyor. Gerçek içerikten özet için yt-dlp kur: brew install yt-dlp"
    renderDrop("drop_youtube", dy)
    let d3 = DropModel()
    d3.reset([URL(fileURLWithPath: "/tmp/demo.mov")])
    d3.shown = true
    d3.busy = "Videoyu küçültüyorum…"
    d3.progress = 0.42
    renderDrop("drop_video", d3)
    let d4 = DropModel()                                   // "Gönder": kime gideceği seçiliyor (kalabalık ağ: arama + kaydırma)
    d4.reset([URL(fileURLWithPath: "/tmp/sunum.key")])
    d4.shown = true
    d4.previewNoScroll = true
    d4.picking = true
    let port4 = NWEndpoint.Port(rawValue: kVisitPort)!
    d4.peers = ["Ali", "Zeynep", "Mert", "Elif", "Can", "Deniz"].enumerated().map { i, n in
        VisitPeer(id: "p\(i)", name: "\(n)'in MacBook'u", endpoint: .hostPort(host: NWEndpoint.Host("10.0.0.\(i + 2)"), port: port4), isSelf: false, manual: false)
    }
    renderDrop("drop_send", d4)
    let d5 = DropModel()                                   // bilinmeyen dosya: yalnız Gönder
    d5.reset([URL(fileURLWithPath: "/tmp/arsiv.zip")])
    d5.shown = true
    renderDrop("drop_other", d5)
    // pano paneli
    let cm = ClipModel()
    cm.shown = true
    cm.tailX = -20
    let now = Date()
    cm.items = [
        ClipItem(text: "https://www.youtube.com/watch?v=arj7oStGLkU", date: now.addingTimeInterval(-5),
                 title: "Inside the Mind of a Master Procrastinator | Tim Urban | TED", author: "TED"),
        ClipItem(text: "https://youtu.be/4PO0x-myitw", date: now.addingTimeInterval(-30)),
        ClipItem(text: "https://github.com/anthropics/claude-code/pull/1234", date: now.addingTimeInterval(-60)),
        ClipItem(text: "func brainHit(_ p: CGPoint, size: CGSize) -> Bool {\n    let k = kScale * gSize\n}", date: now.addingTimeInterval(-180)),
        ClipItem(text: "Toplantı yarın 10:30'da, Zoom linkini takvime ekledim.", date: now.addingTimeInterval(-3600)),
    ]
    cm.copiedID = cm.items[2].id
    let cr = ImageRenderer(content: ClipboardView(m: cm).background(Color(white: 0.82)))
    cr.scale = 3
    if let img = cr.nsImage, let tiff = img.tiffRepresentation,
       let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("clipboard.png"))
    }
    let ce = ClipModel()
    ce.shown = true
    let er = ImageRenderer(content: ClipboardView(m: ce).background(Color(white: 0.82)))
    er.scale = 2
    if let img = er.nsImage, let tiff = img.tiffRepresentation,
       let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("clipboard_empty.png"))
    }
    // ayarlar paneli
    let m = SettingsModel()
    m.ytStatus = "Gemini · altyazıdan özet"
    m.size = 1.25
    m.claude = true
    m.claudeStatus = .ready
    m.remOn = [.water: true, .stand: true, .eyes: false]
    m.remMin = [.water: 60, .stand: 45, .eyes: 20]
    m.walk = true; m.effects = true; m.autostart = false; m.shown = true; m.tailX = 30
    m.waterToday = 3
    m.hotkeys = HotkeyAction.allCases.filter(\.active).map { HotkeyRowData(action: $0, label: $0.defaultCombo?.label, on: $0 != .fist, failed: $0 == .finger) }
    m.recording = .rage
    m.previewNoScroll = true
    m.hotkeyNote = ("“Öfke nöbeti” için tuşlara bas · Esc vazgeç · ⌫ sil", false)
    let savedTab = m.tab
    for t in SettingsTab.allCases {
        m.tab = t
        let r = ImageRenderer(content: SettingsView(m: m).background(Color(white: 0.82)))
        r.scale = 3
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("settings_\(t.rawValue).png"))
        }
    }
    m.tab = savedTab
    m.picking = true
    m.character = .foster
    let rc = ImageRenderer(content: SettingsView(m: m).background(Color(white: 0.82)))
    rc.scale = 3
    if let img = rc.nsImage, let tiff = img.tiffRepresentation,
       let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("settings_characters.png"))
    }
    m.picking = false
    m.character = gChar
}
