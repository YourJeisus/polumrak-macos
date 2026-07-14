import SwiftUI

struct NightApertureView: View {
    let remainingLightPercent: Int
    let transmission: Double
    let isActive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: NightTheme.unit * 2) {
            HStack(alignment: .firstTextBaseline) {
                Text("ОСТАЛОСЬ СВЕТА")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(NightTheme.textTertiary)

                Spacer()

                Text(isActive ? "АКТИВНО" : "ПАУЗА")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(isActive ? NightTheme.amber : NightTheme.textMuted)
            }

            HStack(alignment: .lastTextBaseline, spacing: NightTheme.unit) {
                Text("\(isActive ? remainingLightPercent : 100)")
                    .font(.system(size: 36, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(NightTheme.textPrimary)

                Text("%")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(NightTheme.textSecondary)
                    .padding(.bottom, 4)

                Spacer()
            }

            GeometryReader { geometry in
                let activeTransmission = isActive ? transmission : 1.0
                let slitWidth = max(12, geometry.size.width * sqrt(activeTransmission))

                ZStack(alignment: .center) {
                    Capsule()
                        .fill(NightTheme.inset)
                        .overlay {
                            Capsule().stroke(NightTheme.softBorder, lineWidth: 1)
                        }

                    Capsule()
                        .fill(NightTheme.amber.opacity(isActive ? 0.72 : 0.24))
                        .frame(width: slitWidth, height: 4)
                }
            }
            .frame(height: 12)
        }
        .padding(NightTheme.unit * 3)
        .background(NightTheme.raisedSurface)
        .clipShape(RoundedRectangle(cornerRadius: NightTheme.largeRadius))
        .overlay {
            RoundedRectangle(cornerRadius: NightTheme.largeRadius)
                .stroke(NightTheme.border, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Осталось света \(isActive ? remainingLightPercent : 100) процентов")
    }
}
