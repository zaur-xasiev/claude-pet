import Foundation

struct Session {
    let id: String
    let title: String
    /// working | permission | attention (just finished) | idle
    let state: String
    let tool: String?
    let workStart: Int?
    let edge: Int?
    let url: String?
}

struct Status {
    let sessions: [Session]
    /// Claude Code is running on this Mac (a session process is alive).
    var localOpen = false
}
