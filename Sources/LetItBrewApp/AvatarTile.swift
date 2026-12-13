import LetItBrewAppCore
import SwiftUI

struct AvatarTile: View {
    let look: SnoozyLook
    let isSelected: Bool
    var variant = TileVariant.welcome
    let action: () -> Void

    private var isWelcome: Bool { variant == .welcome }
    private var artSide: CGFloat { isWelcome ? 100 : 50 }

    private var artInset: CGFloat {
        switch look {
        case .nightcap: 0
        case .tvHead: isWelcome ? 4 : 2
        case .catBot, .bearBot: isWelcome ? 6 : 4
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: isWelcome ? 6 : 4) {
                SnoozyRenderImage(.chooser(look))
                    .padding(artInset)
                    .frame(width: artSide, height: artSide)
                    .shadow(color: TileStyle.artShadow, radius: 1.5, y: 3)
                Text(look.displayName)
                    .font(.system(size: isWelcome ? 13 : 12, weight: isWelcome ? .semibold : .medium))
                    .foregroundStyle(SnoozyColors.ink)
                    .lineLimit(1)
                    .frame(height: 16)
            }
            .frame(width: isWelcome ? 120 : nil, height: isWelcome ? 144 : 84)
            .frame(maxWidth: isWelcome ? nil : .infinity)
            .tileBackground(isSelected: isSelected, variant: variant)
            .overlay(alignment: .topTrailing) {
                if isSelected, isWelcome {
                    TileCheckBadge().padding(9)
                }
            }
        }
        .buttonStyle(TileButtonStyle(ring: isWelcome ? SnoozyColors.accent : SnoozyColors.menuAccent))
        .accessibilityLabel(look.displayName)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
