import SwiftUI

enum NightTheme {
    static let canvas = Color(red: 0.055, green: 0.051, blue: 0.047)
    static let surface = Color(red: 0.082, green: 0.075, blue: 0.066)
    static let raisedSurface = Color(red: 0.105, green: 0.094, blue: 0.080)
    static let inset = Color(red: 0.040, green: 0.037, blue: 0.034)

    static let textPrimary = Color(red: 0.91, green: 0.86, blue: 0.78)
    static let textSecondary = Color(red: 0.67, green: 0.62, blue: 0.55)
    static let textTertiary = Color(red: 0.58, green: 0.54, blue: 0.49)
    static let textMuted = Color(red: 0.54, green: 0.50, blue: 0.45)

    static let amber = Color(red: 0.85, green: 0.56, blue: 0.29)
    static let ember = Color(red: 0.80, green: 0.46, blue: 0.35)
    static let border = Color.white.opacity(0.075)
    static let softBorder = Color.white.opacity(0.045)
    static let focusBorder = amber.opacity(0.65)

    static let smallRadius = 6.0
    static let mediumRadius = 10.0
    static let largeRadius = 14.0
    static let unit = 4.0
}

struct NightSection<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(NightTheme.unit * 3)
            .background(NightTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: NightTheme.mediumRadius))
            .overlay {
                RoundedRectangle(cornerRadius: NightTheme.mediumRadius)
                    .stroke(NightTheme.border, lineWidth: 1)
            }
    }
}
