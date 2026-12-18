import Foundation
import PTBControl

/// Application Support state directory for PokeTokenBar files.
/// `PTB_STATE_DIR` overrides the default for development/QA isolation; `ptb` reads the same rule.
enum AppStatePaths {
    static func directory() -> URL {
        let dir = ControlProtocol.stateDirectory()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
