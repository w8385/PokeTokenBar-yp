import AppKit
import SwiftUI

/// Where the bundled `ptb` lives and the line that links it onto the PATH. The app never writes that link itself.
struct TerminalControlCommand: Equatable {
    let helper: URL

    static func bundled(in bundle: Bundle = .main) -> TerminalControlCommand? {
        let helper = bundle.bundleURL.appendingPathComponent("Contents/Helpers/ptb")
        return FileManager.default.isExecutableFile(atPath: helper.path) ? TerminalControlCommand(helper: helper) : nil
    }

    var linkLine: String { "ln -s \"\(helper.path)\" /usr/local/bin/ptb" }
}

@MainActor
struct TerminalControlSection: View {
    let l: L
    var command: TerminalControlCommand? = .bundled()
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(l.terminalControlTitle)
                .font(.caption).fontWeight(.semibold).foregroundStyle(.secondary)
                .textCase(.uppercase).padding(.leading, Spacing.xs)
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text(l.terminalControlHint)
                    .font(.caption2).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let command {
                    LabeledContent(l.terminalControlPathLabel) {
                        Text(command.helper.path)
                            .font(.caption.monospaced()).textSelection(.enabled)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    HStack(spacing: Spacing.md) {
                        Text(command.linkLine)
                            .font(.caption.monospaced()).textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button(copied ? l.copiedButton : l.copyButton) { copy(command.linkLine) }
                            .accessibilityIdentifier("copyPTBLink")
                    }
                    Text(l.terminalControlLinkHint)
                        .font(.caption2).foregroundStyle(.tertiary)
                } else {
                    Text(l.terminalControlMissing)
                        .font(.caption2).foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, Spacing.lg).padding(.vertical, Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .ptbCard()
        }
    }

    private func copy(_ line: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(line, forType: .string)
        copied = true
    }
}
