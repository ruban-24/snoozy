import SwiftUI

struct AgentLogo: View {
    let toolID: String

    var body: some View {
        Group {
            if let asset {
                Image(asset)
                    .renderingMode(.original)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .environment(\.colorScheme, .light)
            } else {
                Image(systemName: "terminal")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(SnoozyColors.logoFallback)
                    .padding(3)
            }
        }
        .accessibilityHidden(true)
    }

    private var asset: String? {
        switch toolID.lowercased() {
        case "claude": "ClaudeAgent"
        case "codex": "CodexAgent"
        case "opencode": "OpenCodeAgent"
        case "pi": "PiAgent"
        case "copilot": "CopilotAgent"
        case "cursor": "GrokBuildAgent"
        case "antigravity": "AntigravityAgent"
        case "qwen": "QwenAgent"
        case "kimi": "KimiAgent"
        default: nil
        }
    }

    static func wellFill(toolID: String, light: Color) -> Color {
        toolID.lowercased() == "pi" ? SnoozyColors.piWell : light
    }
}
