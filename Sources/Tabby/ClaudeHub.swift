import AppKit
import Combine

struct ClaudeSession: Identifiable, Equatable {
    enum Status: String { case working, waiting, idle, failed }
    let id: String
    var cwd: String
    var status: Status
    var updated = Date()

    var project: String { (cwd as NSString).lastPathComponent }

    /// Phiên "đang làm" mà 10 phút không có sự kiện nào (vd. mất sự kiện Stop) → coi như đã xong
    var effectiveStatus: Status {
        status == .working && Date().timeIntervalSince(updated) > 600 ? .idle : status
    }
}

struct ClaudeQuestion: Identifiable {
    struct Option: Hashable { let label: String; let description: String? }
    var id: String { question }
    let question: String
    let header: String?
    let options: [Option]
    let multiSelect: Bool
}

final class PendingRequest: Identifiable, ObservableObject {
    enum Kind {
        case permission(tool: String, summary: String, detail: String?, suggestions: [Any])
        case question([ClaudeQuestion])
    }
    let id = UUID()
    let sessionId: String
    let cwd: String
    let kind: Kind
    let toolInput: [String: Any]
    let created = Date()
    /// Câu trả lời đang chọn cho từng câu hỏi (AskUserQuestion)
    @Published var answers: [String: Set<String>] = [:]
    fileprivate var reply: ((String) -> Void)?
    fileprivate var timeout: DispatchWorkItem?

    init(sessionId: String, cwd: String, kind: Kind, toolInput: [String: Any], reply: @escaping (String) -> Void) {
        self.sessionId = sessionId; self.cwd = cwd; self.kind = kind; self.toolInput = toolInput; self.reply = reply
    }

    var project: String { (cwd as NSString).lastPathComponent }
}

/// Trung tâm theo dõi các phiên Claude Code: trạng thái, yêu cầu cấp quyền, câu hỏi và usage.
final class ClaudeHub: ObservableObject {
    static let shared = ClaudeHub()

    @Published private(set) var sessions: [String: ClaudeSession] = [:]
    @Published private(set) var pending: [PendingRequest] = []
    @Published private(set) var usage: ClaudeUsage?
    /// Tăng mỗi khi một phiên vừa xong việc, để notch "nháy" báo hiệu.
    @Published private(set) var finishedPulse = 0

    private var server: AgentSocketServer?
    private var usageTimer: Timer?

    func start() {
        server = AgentSocketServer(path: Paths.socket) { [weak self] data, reply in
            guard let self else { return reply("") }
            self.handle(data, reply: reply)
        }
        server?.start()
        refreshUsage()
        usageTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refreshUsage() }
    }

    func stop() { server?.stop(); usageTimer?.invalidate() }

    var activeSessions: [ClaudeSession] {
        sessions.values.sorted { $0.updated > $1.updated }
    }

    var isWorking: Bool { sessions.values.contains { $0.effectiveStatus == .working } }

    /// Phiên đang làm việc: có hoạt động (hook) gần nhất và có số liệu hạn mức.
    /// Không lấy theo "phiên ghi sau cùng": phiên đang để không (có thể là tài khoản khác) vẫn ghi định kỳ.
    var activeSessionStat: ClaudeUsage.SessionStat? {
        guard let u = usage else { return nil }
        for s in sessions.values.sorted(by: { $0.updated > $1.updated }) {
            if let st = u.sessions[s.id], st.fiveHour != nil || st.sevenDay != nil { return st }
        }
        return nil
    }

    var fiveHour: ClaudeUsage.Window? { activeSessionStat?.fiveHour ?? usage?.fiveHour }
    var sevenDay: ClaudeUsage.Window? { activeSessionStat?.sevenDay ?? usage?.sevenDay }

    private var lastExpired: [Bool] = []

    private func refreshUsage() {
        let u = ClaudeUsage.load()
        if u != usage { usage = u }
        // Vừa qua mốc làm mới 5h / tuần → vẽ lại để hiện 0% ngay
        let expired = [u?.fiveHour?.isExpired ?? false, u?.sevenDay?.isExpired ?? false]
        if expired != lastExpired { lastExpired = expired; objectWillChange.send() }
    }

    // MARK: - Xử lý sự kiện hook

    private func handle(_ data: Data, reply: @escaping (String) -> Void) {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let event = json["hook_event_name"] as? String else { return reply("") }
        let sid = json["session_id"] as? String ?? "?"
        let cwd = json["cwd"] as? String ?? ""
        var session = sessions[sid] ?? ClaudeSession(id: sid, cwd: cwd, status: .idle)
        session.cwd = cwd.isEmpty ? session.cwd : cwd
        session.updated = Date()

        switch event {
        case "SessionStart":
            session.status = .idle
        case "UserPromptSubmit":
            session.status = .working
            resolveAll(for: sid)
        case "PostToolUse":
            session.status = .working
        case "Notification":
            switch json["notification_type"] as? String {
            case "permission_prompt", "elicitation_dialog", "agent_needs_input": session.status = .waiting
            case "idle_prompt": session.status = .idle
            default: break
            }
        case "Stop":
            session.status = .idle
            resolveAll(for: sid)
            finishedPulse += 1
        case "StopFailure":
            session.status = .failed
            resolveAll(for: sid)
        case "SessionEnd":
            resolveAll(for: sid)
            sessions[sid] = nil
            return reply("")
        case "PermissionRequest":
            session.status = .waiting
            sessions[sid] = session
            return addPermission(json, sid: sid, cwd: cwd, reply: reply)
        case "PreToolUse" where (json["tool_name"] as? String) == "AskUserQuestion":
            session.status = .waiting
            sessions[sid] = session
            return addQuestion(json, sid: sid, cwd: cwd, reply: reply)
        default:
            break
        }
        sessions[sid] = session
        reply("")
    }

    private func addPermission(_ json: [String: Any], sid: String, cwd: String, reply: @escaping (String) -> Void) {
        let tool = json["tool_name"] as? String ?? "Tool"
        let input = json["tool_input"] as? [String: Any] ?? [:]
        let (summary, detail) = Self.describe(tool: tool, input: input)
        let suggestions = json["permission_suggestions"] as? [Any] ?? []
        enqueue(PendingRequest(sessionId: sid, cwd: cwd, kind: .permission(tool: tool, summary: summary, detail: detail, suggestions: suggestions),
                               toolInput: input, reply: reply))
    }

    private func addQuestion(_ json: [String: Any], sid: String, cwd: String, reply: @escaping (String) -> Void) {
        let input = json["tool_input"] as? [String: Any] ?? [:]
        let qs: [ClaudeQuestion] = (input["questions"] as? [[String: Any]] ?? []).compactMap { q in
            guard let text = q["question"] as? String else { return nil }
            let opts = (q["options"] as? [[String: Any]] ?? []).compactMap { o -> ClaudeQuestion.Option? in
                guard let l = o["label"] as? String else { return nil }
                return .init(label: l, description: o["description"] as? String)
            }
            return ClaudeQuestion(question: text, header: q["header"] as? String, options: opts, multiSelect: q["multiSelect"] as? Bool ?? false)
        }
        guard !qs.isEmpty else { return reply("") }
        enqueue(PendingRequest(sessionId: sid, cwd: cwd, kind: .question(qs), toolInput: input, reply: reply))
    }

    private func enqueue(_ req: PendingRequest) {
        pending.append(req)
        NSSound(named: "Funk")?.play()
        // Hết thời gian chờ: trả rỗng để Claude Code hỏi lại trong terminal như bình thường
        let work = DispatchWorkItem { [weak self, weak req] in
            guard let self, let req else { return }
            self.finish(req, output: "")
        }
        req.timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(max(10, Settings.shared.approvalWaitSeconds)), execute: work)
    }

    private func finish(_ req: PendingRequest, output: String) {
        req.timeout?.cancel()
        req.reply?(output)
        req.reply = nil
        pending.removeAll { $0.id == req.id }
        if var s = sessions[req.sessionId], !pending.contains(where: { $0.sessionId == req.sessionId }) {
            s.status = .working
            sessions[req.sessionId] = s
        }
    }

    /// Phiên đã đi tiếp (người dùng trả lời trong terminal, hoặc Claude dừng) → huỷ các yêu cầu còn treo.
    private func resolveAll(for sid: String) {
        pending.filter { $0.sessionId == sid }.forEach { finish($0, output: "") }
    }

    // MARK: - Trả lời từ notch

    func allow(_ req: PendingRequest, always: Bool = false) {
        var decision: [String: Any] = ["behavior": "allow"]
        if always, case let .permission(_, _, _, suggestions) = req.kind, !suggestions.isEmpty {
            decision["updatedPermissions"] = suggestions
        }
        finish(req, output: Self.json(["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": decision]]))
    }

    func deny(_ req: PendingRequest) {
        finish(req, output: Self.json(["hookSpecificOutput": ["hookEventName": "PermissionRequest",
                                                              "decision": ["behavior": "deny", "message": "Người dùng đã từ chối từ Tabby."]]]))
    }

    func submitAnswers(_ req: PendingRequest) {
        guard case let .question(qs) = req.kind else { return }
        var answers: [String: String] = [:]
        for q in qs {
            let picked = q.options.map(\.label).filter { req.answers[q.question]?.contains($0) == true }
            if !picked.isEmpty { answers[q.question] = picked.joined(separator: ", ") }
        }
        var input = req.toolInput
        input["answers"] = answers
        finish(req, output: Self.json(["hookSpecificOutput": ["hookEventName": "PreToolUse", "permissionDecision": "allow", "updatedInput": input]]))
    }

    /// Bỏ qua: trả lời trong terminal thay vì notch.
    func defer_(_ req: PendingRequest) { finish(req, output: "") }

    func toggle(_ req: PendingRequest, question: ClaudeQuestion, option: String) {
        var set = req.answers[question.question] ?? []
        if question.multiSelect {
            if set.contains(option) { set.remove(option) } else { set.insert(option) }
        } else {
            set = [option]
        }
        req.answers[question.question] = set
        objectWillChange.send()
        // Chỉ 1 câu hỏi chọn 1 đáp án → gửi luôn
        if qsCount(req) == 1 && !question.multiSelect { submitAnswers(req) }
    }

    private func qsCount(_ req: PendingRequest) -> Int {
        if case let .question(qs) = req.kind { return qs.count }
        return 0
    }

    // MARK: - Helpers

    static func describe(tool: String, input: [String: Any]) -> (String, String?) {
        func s(_ k: String) -> String? { input[k] as? String }
        switch tool {
        case "Bash": return ("Chạy lệnh", s("command"))
        case "Edit", "MultiEdit": return ("Sửa file", s("file_path"))
        case "Write": return ("Ghi file", s("file_path"))
        case "Read": return ("Đọc file", s("file_path"))
        case "WebFetch": return ("Mở trang web", s("url"))
        case "WebSearch": return ("Tìm kiếm web", s("query"))
        case "NotebookEdit": return ("Sửa notebook", s("notebook_path"))
        default:
            let detail = (try? JSONSerialization.data(withJSONObject: input, options: [.sortedKeys, .withoutEscapingSlashes]))
                .flatMap { String(data: $0, encoding: .utf8) }
            return ("Dùng \(tool)", detail)
        }
    }

    private static func json(_ obj: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.withoutEscapingSlashes]) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }
}
