import SwiftUI

extension PetController {
    // MARK: Claude Code olayları

    @objc func claudeEvent(_ n: Notification) {
        let info = n.userInfo as? [String: String] ?? [:]
        let event = info["hook_event_name"] ?? ""
        let sid = info["session_id"] ?? "?"
        let cwd = info["cwd"] ?? ""
        let project = cwd.isEmpty ? "Claude" : (cwd as NSString).lastPathComponent
        let now = CACurrentMediaTime()
        switch event {
        case "Notification":
            let type = info["notification_type"] ?? ""
            if type == "auth_success" { return }
            let idle = type == "idle_prompt"
            let isNew = claudeWaiting[sid] == nil
            claudeWaiting[sid] = ClaudeWait(project: project, idle: idle, since: claudeWaiting[sid]?.since ?? now)
            if isNew {
                Analytics.count("claude_wait")
                // dikkat çek: küçük zıplama ve beyin sıçraması
                brainV -= 260
                headV -= 90
                if !state.airborne && !state.dragging { jump() }
            }
        case "UserPromptSubmit", "PostToolUse":
            claudeWaiting[sid] = nil
        case "Stop":
            Analytics.count("claude_done")
            claudeWaiting[sid] = nil
            claudeDone = ("Claude bitti ✓ · " + project, now + 6)
            if !state.airborne && !state.dragging { jump() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.dropDoneFx() }
        default:
            break
        }
    }
}
