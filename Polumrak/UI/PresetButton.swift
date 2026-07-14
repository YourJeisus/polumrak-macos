import SwiftUI

struct PresetButton: View {
    let title: String
    let subtitle: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isSelected ? NightTheme.textPrimary : NightTheme.textSecondary)
                Text(subtitle)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(isSelected ? NightTheme.amber : NightTheme.textTertiary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, NightTheme.unit * 1.5)
            .background(isSelected ? NightTheme.raisedSurface : NightTheme.inset)
            .clipShape(RoundedRectangle(cornerRadius: NightTheme.smallRadius))
            .overlay {
                RoundedRectangle(cornerRadius: NightTheme.smallRadius)
                    .stroke(isSelected ? NightTheme.focusBorder : NightTheme.softBorder, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Режим \(title), \(subtitle)")
    }
}
