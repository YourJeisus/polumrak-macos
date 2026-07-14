import SwiftUI

struct MenuBarView: View {
    @ObservedObject var controller: DimmingController
    @State private var showAutomation = false

    var body: some View {
        ZStack {
            NightTheme.canvas.ignoresSafeArea()

            ScrollView {
                VStack(spacing: NightTheme.unit * 3) {
                    header

                    NightApertureView(
                        remainingLightPercent: controller.remainingLightPercent,
                        transmission: DimmingCurve.transmission(for: controller.dimmingLevel),
                        isActive: controller.isActuallyDimming
                    )

                    primaryControls
                    seamlessControls
                    whitePointControls
                    automationControls
                    safetyControls
                }
                .padding(NightTheme.unit * 4)
            }
            .scrollIndicators(.hidden)
        }
        .frame(width: 352, height: 610)
        .preferredColorScheme(.dark)
        .onAppear {
            controller.setControlsPresented(true)
            controller.launchAtLogin.refresh()
        }
        .onDisappear {
            controller.setControlsPresented(false)
        }
    }

    private var seamlessControls: some View {
        NightSection {
            VStack(alignment: .leading, spacing: NightTheme.unit * 2.5) {
                HStack(spacing: NightTheme.unit * 2) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Сглаживать переходы")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(NightTheme.textPrimary)
                        Text(seamlessModeSubtitle)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(
                                controller.seamlessModeStatus == .fallback
                                    ? NightTheme.ember
                                    : NightTheme.textTertiary
                            )
                    }

                    Spacer()

                    Toggle("", isOn: $controller.seamlessModeEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .tint(NightTheme.amber)
                        .accessibilityLabel("Плавное затемнение в полноэкранном режиме")
                        .accessibilityValue(seamlessModeAccessibilityValue)
                        .accessibilityHint(
                            "Экспериментально переносит часть затемнения в цветовую кривую дисплея"
                        )
                }

                if controller.seamlessModeEnabled {
                    Text(
                        "Делит затемнение между защитным слоем и кривой дисплея: вспышка при переходе в полный экран становится слабее, а курсор может стать темнее. macOS иногда принимает кривую без видимого эффекта. Экспериментально — возможно влияние на HDR, True Tone и цветопередачу."
                    )
                    .font(.system(size: 9.5, weight: .regular))
                    .foregroundStyle(
                        controller.seamlessModeStatus == .fallback
                            ? NightTheme.ember
                            : NightTheme.textTertiary
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: NightTheme.unit * 2.5) {
            ZStack {
                RoundedRectangle(cornerRadius: NightTheme.smallRadius)
                    .fill(NightTheme.raisedSurface)
                Image(systemName: "moon.haze.fill")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(NightTheme.amber)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 1) {
                Text("Полумрак")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(NightTheme.textPrimary)
                Text("ночная диафрагма экрана")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(NightTheme.textTertiary)
            }

            Spacer()

            Toggle(
                "",
                isOn: Binding(
                    get: { controller.isEnabled },
                    set: { controller.setEnabledByUser($0) }
                )
            )
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(NightTheme.amber)
                .accessibilityLabel("Включить затемнение")
        }
    }

    private var primaryControls: some View {
        NightSection {
            VStack(alignment: .leading, spacing: NightTheme.unit * 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Дополнительное затемнение")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(NightTheme.textPrimary)

                    Spacer()

                    Text("−\(controller.exposureStops, specifier: "%.1f") ступ.")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(NightTheme.amber)
                }

                HStack(spacing: NightTheme.unit * 2) {
                    Image(systemName: "sun.min")
                        .foregroundStyle(NightTheme.textTertiary)

                    Slider(value: $controller.dimmingLevel, in: 0...1)
                        .tint(NightTheme.amber)
                        .accessibilityLabel("Уровень дополнительного затемнения")
                        .accessibilityValue("Остаётся \(controller.remainingLightPercent) процентов света")

                    Image(systemName: "moon.fill")
                        .foregroundStyle(NightTheme.amber)
                }

                HStack(spacing: NightTheme.unit * 2) {
                    PresetButton(
                        title: "Чтение",
                        subtitle: "35%",
                        isSelected: isPresetSelected(0.30)
                    ) {
                        controller.selectPreset(0.30)
                    }

                    PresetButton(
                        title: "Ночь",
                        subtitle: "13%",
                        isSelected: isPresetSelected(0.58)
                    ) {
                        controller.selectPreset(0.58)
                    }

                    PresetButton(
                        title: "Глубоко",
                        subtitle: "5%",
                        isSelected: isPresetSelected(0.85)
                    ) {
                        controller.selectPreset(0.85)
                    }
                }
            }
        }
    }

    private var whitePointControls: some View {
        NightSection {
            VStack(alignment: .leading, spacing: NightTheme.unit * 2.5) {
                HStack(spacing: NightTheme.unit * 2) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Приглушить белое")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(NightTheme.textPrimary)
                        Text(whitePointSubtitle)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(
                                controller.whitePointStatus == .unavailable
                                    || controller.whitePointStatus == .restoreFailed
                                    ? NightTheme.ember
                                    : NightTheme.textTertiary
                            )
                    }

                    Spacer()

                    Toggle(
                        "",
                        isOn: Binding(
                            get: { controller.isWhitePointEnabled },
                            set: { controller.setWhitePointEnabledByUser($0) }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(NightTheme.amber)
                    .accessibilityLabel("Приглушить белые области")
                    .accessibilityValue(
                        controller.isWhitePointEnabled ? "Включено" : "Выключено"
                    )
                }

                if controller.isWhitePointEnabled
                    || controller.whitePointStatus == .restoreFailed {
                    Divider().overlay(NightTheme.softBorder)

                    if controller.isWhitePointEnabled {
                        HStack(spacing: NightTheme.unit * 2) {
                            Image(systemName: "circle.lefthalf.filled")
                                .foregroundStyle(NightTheme.textTertiary)

                            Slider(value: $controller.whitePointStrength, in: 0.05...0.55)
                                .tint(NightTheme.amber)
                                .accessibilityLabel("Приглушение белых областей")
                                .accessibilityValue(
                                    "\(Int((controller.whitePointStrength * 100).rounded())) процентов"
                                )

                            Text("\(Int((controller.whitePointStrength * 100).rounded()))%")
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .monospacedDigit()
                                .frame(width: 34, alignment: .trailing)
                                .foregroundStyle(NightTheme.textSecondary)
                        }
                    }

                    Text(whitePointHint)
                        .font(.system(size: 9.5, weight: .regular))
                        .foregroundStyle(
                            controller.whitePointStatus == .unavailable
                                || controller.whitePointStatus == .restoreFailed
                                ? NightTheme.ember
                                : NightTheme.textTertiary
                        )
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var automationControls: some View {
        NightSection {
            DisclosureGroup(isExpanded: $showAutomation) {
                VStack(spacing: NightTheme.unit * 3) {
                    Divider().overlay(NightTheme.softBorder)

                    HStack {
                        Text("С")
                            .foregroundStyle(NightTheme.textTertiary)
                        DatePicker(
                            "Начало",
                            selection: timeBinding(for: \DimmingController.scheduleStartMinutes),
                            displayedComponents: .hourAndMinute
                        )
                        .labelsHidden()
                        .frame(width: 84)

                        Spacer()

                        Text("до")
                            .foregroundStyle(NightTheme.textTertiary)
                        DatePicker(
                            "Окончание",
                            selection: timeBinding(for: \DimmingController.scheduleEndMinutes),
                            displayedComponents: .hourAndMinute
                        )
                        .labelsHidden()
                        .frame(width: 84)
                    }
                    .font(.system(size: 11, weight: .medium))

                    LaunchAtLoginRow(controller: controller.launchAtLogin)
                }
                .padding(.top, NightTheme.unit * 2)
            } label: {
                HStack(spacing: NightTheme.unit * 2) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Автоматически ночью")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(NightTheme.textPrimary)
                        Text(scheduleDescription)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(NightTheme.textTertiary)
                    }

                    Spacer()

                    Toggle("", isOn: $controller.scheduleEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .tint(NightTheme.amber)
                        .accessibilityLabel("Автоматически включать затемнение ночью")
                }
            }
            .tint(NightTheme.textSecondary)
        }
    }

    private var safetyControls: some View {
        VStack(spacing: NightTheme.unit * 2) {
            HStack(spacing: NightTheme.unit * 2) {
                Button {
                    controller.disableImmediately()
                } label: {
                    Label("Убрать затемнение", systemImage: "sun.max.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(NightTheme.ember)
                .keyboardShortcut("0", modifiers: [.control, .option, .command])

                Button("Выйти") {
                    controller.terminateApplication()
                }
                .buttonStyle(.plain)
                .foregroundStyle(NightTheme.textTertiary)
            }

            Text(
                controller.emergencyHotKeyAvailable
                    ? "Аварийное отключение: ⌃⌥⌘0"
                    : "Аварийная клавиша занята другим приложением"
            )
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(
                    controller.emergencyHotKeyAvailable
                        ? NightTheme.textMuted
                        : NightTheme.ember
                )
        }
    }

    private var scheduleDescription: String {
        controller.scheduleEnabled
            ? "\(formatted(minutes: controller.scheduleStartMinutes))–\(formatted(minutes: controller.scheduleEndMinutes))"
            : "по расписанию, без геолокации"
    }

    private var seamlessModeSubtitle: String {
        guard controller.seamlessModeEnabled else {
            return "экспериментально · выключено"
        }
        guard controller.isEnabled else {
            return "готово · включится вместе с Полумраком"
        }

        switch controller.seamlessModeStatus {
        case .inactive:
            return "подготовка кривой дисплея"
        case .applied:
            return "активно · гибридное затемнение"
        case .fallback:
            return "недоступно · используется обычный слой"
        }
    }

    private var seamlessModeAccessibilityValue: String {
        guard controller.seamlessModeEnabled else { return "Выключено" }
        guard controller.isEnabled else {
            return "Включено, ожидает включения Полумрака"
        }

        switch controller.seamlessModeStatus {
        case .inactive:
            return "Включено, подготавливается"
        case .applied:
            return "Включено, активно"
        case .fallback:
            return "Включено, недоступно, используется обычное затемнение"
        }
    }

    private var whitePointHint: String {
        switch controller.whitePointStatus {
        case .off:
            return "Снижает пик ярких областей через цветовую кривую дисплея. Основное затемнение работает независимо."
        case .applied:
            return "Кривая применена. На некоторых новых Mac эффект может быть незаметен из-за ошибки macOS 26."
        case .unavailable:
            return "Этот дисплей не принял цветовую кривую. Используйте основное затемнение — оно работает всегда."
        case .restoreFailed:
            return "Не удалось восстановить цветовую кривую. Нажмите «Убрать затемнение» для безопасного сброса ColorSync."
        }
    }

    private var whitePointSubtitle: String {
        if controller.whitePointStatus == .restoreFailed {
            return "не удалось выключить коррекцию"
        }

        guard controller.isWhitePointEnabled else {
            return "экспериментально · выключено"
        }

        guard controller.isEnabled else {
            return "настроено · Полумрак выключен"
        }

        switch controller.whitePointStatus {
        case .off, .applied:
            return "включено · \(Int((controller.whitePointStrength * 100).rounded()))%"
        case .unavailable:
            return "дисплей не поддержал коррекцию"
        case .restoreFailed:
            return "требуется безопасное восстановление"
        }
    }

    private func isPresetSelected(_ level: Double) -> Bool {
        abs(controller.dimmingLevel - level) < 0.025
    }

    private func formatted(minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    private func timeBinding(
        for keyPath: ReferenceWritableKeyPath<DimmingController, Int>
    ) -> Binding<Date> {
        Binding {
            let minutes = controller[keyPath: keyPath]
            return Calendar.current.date(
                bySettingHour: minutes / 60,
                minute: minutes % 60,
                second: 0,
                of: Date()
            ) ?? Date()
        } set: { date in
            let components = Calendar.current.dateComponents([.hour, .minute], from: date)
            controller[keyPath: keyPath] = (components.hour ?? 0) * 60 + (components.minute ?? 0)
        }
    }
}

private struct LaunchAtLoginRow: View {
    @ObservedObject var controller: LaunchAtLoginController

    var body: some View {
        VStack(alignment: .leading, spacing: NightTheme.unit * 2) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Запускать при входе")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(NightTheme.textSecondary)
                    Text("чтобы расписание не пропускало ночь")
                        .font(.system(size: 9, weight: .regular))
                        .foregroundStyle(NightTheme.textTertiary)
                }

                Spacer()

                Toggle(
                    "",
                    isOn: Binding(
                        get: { controller.isEnabled },
                        set: { controller.setEnabled($0) }
                    )
                )
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(NightTheme.amber)
                .accessibilityLabel("Запускать Полумрак при входе")
            }

            if let message = controller.message {
                HStack(alignment: .firstTextBaseline, spacing: NightTheme.unit * 2) {
                    Text(message)
                        .font(.system(size: 9, weight: .regular))
                        .foregroundStyle(NightTheme.ember)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer()

                    Button("Открыть") {
                        controller.openSystemSettings()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(NightTheme.amber)
                }
            }
        }
    }
}
