import AppKit
import SwiftUI

public struct SettingsWindowView: View {
    @ObservedObject var coordinator: TypingCoordinator
    @ObservedObject var settings: SettingsStore

    public init(coordinator: TypingCoordinator) {
        self.coordinator = coordinator
        self.settings = coordinator.settings
    }

    private var filteredPacks: [SwitchPack] {
        coordinator.packManager.packs.filter { pack in
            if let cat = coordinator.categoryFilter, pack.category != cat {
                return false
            }
            let q = coordinator.switchSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !q.isEmpty {
                let haystack = ([pack.name, pack.brand, pack.category.rawValue, pack.description] + pack.feelTags)
                    .joined(separator: " ")
                return haystack.localizedCaseInsensitiveContains(q)
            }
            return true
        }
    }

    private var filteredApps: [RunningAppCandidate] {
        let q = coordinator.appSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return coordinator.appCandidates }
        return coordinator.appCandidates.filter {
            $0.displayName.localizedCaseInsensitiveContains(q)
                || $0.bundleIdentifier.localizedCaseInsensitiveContains(q)
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()

            if !coordinator.keyMonitor.isAccessibilityTrusted {
                accessibilityCalloutBar
                Divider()
            }

            Group {
                switch coordinator.selectedSection {
                case .switches:
                    switchesLibraryView
                case .soundFeel:
                    soundAndFeelView
                case .systemApps:
                    systemAndAppsView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()
            typingPlaygroundFooter
        }
        .frame(minWidth: 780, idealWidth: 840, minHeight: 610, idealHeight: 670)
        .onAppear {
            _ = coordinator.keyMonitor.refreshTrustStatus(prompt: false)
            if coordinator.appCandidates.isEmpty {
                coordinator.refreshAppCandidates()
            }
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(spacing: 16) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill((coordinator.activeSwitch?.accentColor ?? .accentColor).opacity(0.22))
                        .frame(width: 38, height: 38)
                    Image(systemName: "keyboard.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(coordinator.activeSwitch?.accentColor ?? .accentColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text("ClackBar")
                            .font(.system(size: 15, weight: .bold))
                        statusBadge
                    }
                    if let active = coordinator.activeSwitch {
                        Text("Active: \(active.name) · \(active.category.rawValue)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            Picker("Section", selection: $coordinator.selectedSection) {
                ForEach(StudioSection.allCases) { section in
                    Label(section.rawValue, systemImage: section.icon)
                        .tag(section)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 340)

            Spacer()

            HStack(spacing: 8) {
                Text(settings.isEnabled ? "On" : "Muted")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(settings.isEnabled ? .primary : .secondary)
                Toggle("", isOn: $settings.isEnabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private var statusBadge: some View {
        Group {
            if !settings.isEnabled {
                Text("MUTED")
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.secondary.opacity(0.2)))
                    .foregroundStyle(.secondary)
            } else if coordinator.keyMonitor.isGlobalTapActive {
                Text("SYSTEM-WIDE")
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.green.opacity(0.2)))
                    .foregroundStyle(.green)
            } else {
                Text("PREVIEW MODE")
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.orange.opacity(0.2)))
                    .foregroundStyle(.orange)
            }
        }
    }

    private var accessibilityCalloutBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 18))
                .foregroundStyle(.orange)

            VStack(alignment: .leading, spacing: 2) {
                Text("Grant Accessibility Access to Hear Your Switches Across All macOS Apps")
                    .font(.system(size: 12, weight: .semibold))
                Text("You can preview switches and type in the Playground below right now. Enable ClackBar in System Settings > Privacy & Security > Accessibility for global keystrokes.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Enable System-Wide…") {
                coordinator.keyMonitor.requestAccessibilityPermission()
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(Color.orange.opacity(0.09))
    }

    // MARK: - Section 1: Switches Library

    private var switchesLibraryView: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                filterChip(title: "All (\(coordinator.packManager.packs.count))", isSelected: coordinator.categoryFilter == nil) {
                    coordinator.categoryFilter = nil
                }
                ForEach(SwitchCategory.allCases) { category in
                    let count = coordinator.packManager.packs(in: category).count
                    filterChip(
                        title: "\(category.rawValue) (\(count))",
                        isSelected: coordinator.categoryFilter == category
                    ) {
                        coordinator.categoryFilter = category
                    }
                }

                Spacer()

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                        .font(.system(size: 12))
                    TextField("Search switches or feel (e.g. thocky, creamy)…", text: $coordinator.switchSearchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                    if !coordinator.switchSearchText.isEmpty {
                        Button {
                            coordinator.switchSearchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(width: 260)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
                )
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)

            ScrollView {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 12),
                        GridItem(.flexible(), spacing: 12)
                    ],
                    spacing: 12
                ) {
                    ForEach(filteredPacks) { pack in
                        switchCard(for: pack)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
        }
    }

    private func filterChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(isSelected ? Color.accentColor : Color.secondary.opacity(0.12))
                )
                .foregroundStyle(isSelected ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }

    private func switchCard(for pack: SwitchPack) -> some View {
        let isSelected = pack.id == settings.selectedSwitchID

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(pack.accentColor.opacity(0.18))
                        .frame(width: 38, height: 38)
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(pack.accentColor, lineWidth: 2)
                        .frame(width: 20, height: 20)
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .black))
                        .foregroundStyle(pack.accentColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(pack.name)
                            .font(.system(size: 13, weight: .bold))
                            .lineLimit(1)
                        if isSelected {
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundStyle(Color.accentColor)
                                .font(.system(size: 12))
                        }
                    }
                    Text("\(pack.brand) · \(pack.category.rawValue)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    coordinator.previewSwitch(pack)
                } label: {
                    Label("Preview", systemImage: "speaker.wave.2.fill")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Play a 9-keystroke sample burst of \(pack.name)")
            }

            Text(pack.description)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 5) {
                ForEach(pack.feelTags, id: \.self) { tag in
                    Text(tag)
                        .font(.system(size: 10, weight: .medium))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(pack.accentColor.opacity(0.14))
                        )
                        .foregroundStyle(.primary.opacity(0.85))
                }
                Spacer()
                Text(isSelected ? "Selected" : "Click to Use")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
            }
        }
        .padding(13)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    isSelected ? Color.accentColor : Color.primary.opacity(0.09),
                    lineWidth: isSelected ? 2.0 : 1.0
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture {
            coordinator.selectSwitch(pack, playSample: true)
        }
    }

    // MARK: - Section 2: Sound & Feel

    private var soundAndFeelView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                settingsCard(title: "Volume & Keystroke Dynamics", icon: "speaker.wave.3.fill") {
                    VStack(spacing: 14) {
                        sliderRow(
                            title: "Master Volume",
                            subtitle: "Overall loudness of your active mechanical switch",
                            valueText: "\(Int(round(settings.masterVolume * 100)))%"
                        ) {
                            Slider(value: $settings.masterVolume, in: 0.0...1.25)
                        }

                        Divider()

                        Toggle(isOn: $settings.playKeyRelease) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Play Key Release (Upstroke) Sound")
                                    .font(.system(size: 13, weight: .medium))
                                Text("Plays the authentic stem return sound when your finger lifts off a key")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if settings.playKeyRelease {
                            sliderRow(
                                title: "Key Release Relative Volume",
                                subtitle: "Balance the upstroke return snap against the bottom-out press",
                                valueText: "\(Int(round(settings.releaseVolumeMultiplier * 100)))%"
                            ) {
                                Slider(value: $settings.releaseVolumeMultiplier, in: 0.15...1.0)
                            }
                        }
                    }
                }

                settingsCard(title: "Acoustic Tone & Realism", icon: "tuningfork") {
                    VStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Switch Tone Profile (Thock ↔ Clack)")
                                        .font(.system(size: 13, weight: .medium))
                                    Text("Lower pitch deepens case resonance (thock); higher pitch sharpens transient snap (clack)")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(String(format: "%.2f×", settings.toneShift))
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }

                            HStack(spacing: 10) {
                                Text("Deep Thock")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                Slider(value: $settings.toneShift, in: 0.80...1.20)
                                Text("Crisp Clack")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }

                            HStack(spacing: 8) {
                                Text("Quick Presets:")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                Button("Deep Thock (0.88×)") {
                                    settings.toneShift = 0.88
                                    if let active = coordinator.activeSwitch {
                                        coordinator.selectSwitch(active, playSample: true)
                                    }
                                }
                                .controlSize(.small)

                                Button("Natural Recorded (1.00×)") {
                                    settings.toneShift = 1.00
                                    if let active = coordinator.activeSwitch {
                                        coordinator.selectSwitch(active, playSample: true)
                                    }
                                }
                                .controlSize(.small)

                                Button("Bright Clack (1.12×)") {
                                    settings.toneShift = 1.12
                                    if let active = coordinator.activeSwitch {
                                        coordinator.selectSwitch(active, playSample: true)
                                    }
                                }
                                .controlSize(.small)
                            }
                        }

                        Divider()

                        sliderRow(
                            title: "Human Micro-Pitch Variation",
                            subtitle: "Subtle per-press organic variation so rapid typing never sounds robotic",
                            valueText: "±\(String(format: "%.1f", settings.pitchVariation * 100))%"
                        ) {
                            Slider(value: $settings.pitchVariation, in: 0.0...0.08)
                        }

                        Divider()

                        sliderRow(
                            title: "Spatial Keyboard Stereo Width",
                            subtitle: "Pans left-hand keys gently left, Spacebar center, and Enter/Backspace right",
                            valueText: "\(Int(round(settings.spatialPanning * 100)))%"
                        ) {
                            Slider(value: $settings.spatialPanning, in: 0.0...1.0)
                        }
                    }
                }

                settingsCard(title: "Key Filtering", icon: "command") {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle(isOn: $settings.playModifierKeys) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Play Sounds for Modifier Keys")
                                    .font(.system(size: 13, weight: .medium))
                                Text("Include Shift, Command (⌘), Option (⌥), Control (⌃), and Caps Lock")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Divider()

                        Toggle(isOn: $settings.playKeyRepeat) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Play Sounds While Holding a Key (Auto-Repeat)")
                                    .font(.system(size: 13, weight: .medium))
                                Text("Off by default so holding Backspace or arrows only clicks once like a physical switch")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                HStack {
                    Spacer()
                    Button("Reset Sound & Feel to Recommended Defaults") {
                        settings.resetSoundTuningToDefaults()
                    }
                    .controlSize(.small)
                }
            }
            .padding(20)
        }
    }

    // MARK: - Section 3: System & Apps

    private var systemAndAppsView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                settingsCard(title: "macOS System-Wide Keyboard Access", icon: "checkmark.shield.fill") {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(coordinator.keyMonitor.isAccessibilityTrusted ? Color.green : Color.orange)
                            .frame(width: 11, height: 11)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(
                                coordinator.keyMonitor.isAccessibilityTrusted
                                    ? "Accessibility Access Granted — Active Across All Apps"
                                    : "Accessibility Permission Needed for Background Typing"
                            )
                            .font(.system(size: 13, weight: .semibold))

                            Text(
                                coordinator.keyMonitor.isAccessibilityTrusted
                                    ? "ClackBar uses a listen-only event tap and never records, stores, or alters your keystrokes."
                                    : "Click Open Accessibility Settings and toggle ClackBar on. ClackBar connects automatically as soon as enabled."
                            )
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button("Refresh") {
                            _ = coordinator.keyMonitor.refreshTrustStatus(prompt: false)
                        }
                        .controlSize(.small)

                        Button("Open Accessibility Settings…") {
                            coordinator.keyMonitor.requestAccessibilityPermission()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }

                settingsCard(title: "Global Mute Shortcut & Startup", icon: "bolt.badge.clock.fill") {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Toggle(isOn: $settings.muteShortcutEnabled) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Global Mute / Unmute Shortcut")
                                        .font(.system(size: 13, weight: .medium))
                                    Text("Instantly toggle switch sounds from anywhere on your Mac")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                            }

                            Spacer()

                            Button {
                                coordinator.isRecordingShortcut.toggle()
                            } label: {
                                Text(
                                    coordinator.isRecordingShortcut
                                        ? "Press ⌘/⌃/⌥ + Key…"
                                        : settings.muteShortcut.displayString
                                )
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .frame(minWidth: 110)
                            }
                            .buttonStyle(.bordered)
                            .tint(coordinator.isRecordingShortcut ? .orange : .accentColor)

                            if settings.muteShortcut != .defaultShortcut {
                                Button("Reset") {
                                    settings.muteShortcut = .defaultShortcut
                                    coordinator.isRecordingShortcut = false
                                }
                                .controlSize(.small)
                            }
                        }

                        Divider()

                        Toggle(isOn: $settings.launchAtLogin) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Launch ClackBar Automatically at Login")
                                    .font(.system(size: 13, weight: .medium))
                                Text("Keep your chosen mechanical switch ready in the menu bar whenever you sign in")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                settingsCard(title: "Per-App Auto-Mute Exclusions", icon: "app.badge.checkmark") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Silence ClackBar Automatically When Specific Apps Are Focused")
                                    .font(.system(size: 13, weight: .medium))
                                Text("Ideal for video calls (Zoom, FaceTime), DAWs, or games (\(settings.excludedApps.count) excluded)")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Refresh Apps") {
                                coordinator.refreshAppCandidates()
                            }
                            .controlSize(.small)
                        }

                        TextField("Filter installed or running applications…", text: $coordinator.appSearchText)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12))

                        ScrollView {
                            LazyVStack(spacing: 4) {
                                ForEach(filteredApps) { app in
                                    let excluded = settings.isAppExcluded(bundleIdentifier: app.bundleIdentifier)
                                    HStack(spacing: 10) {
                                        if let icon = app.icon {
                                            Image(nsImage: icon)
                                                .resizable()
                                                .frame(width: 22, height: 22)
                                        } else {
                                            Image(systemName: "app.fill")
                                                .frame(width: 22, height: 22)
                                        }

                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(app.displayName)
                                                .font(.system(size: 12, weight: .medium))
                                            Text(app.bundleIdentifier)
                                                .font(.system(size: 10))
                                                .foregroundStyle(.tertiary)
                                        }

                                        Spacer()

                                        Button(excluded ? "Muted in App" : "Allow Sound") {
                                            settings.toggleExcludedApp(
                                                bundleIdentifier: app.bundleIdentifier,
                                                displayName: app.displayName
                                            )
                                        }
                                        .buttonStyle(.bordered)
                                        .tint(excluded ? .orange : nil)
                                        .controlSize(.mini)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(excluded ? Color.orange.opacity(0.10) : Color.clear)
                                    )
                                }
                            }
                        }
                        .frame(height: 190)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(nsColor: .textBackgroundColor).opacity(0.6))
                        )
                    }
                }
            }
            .padding(20)
        }
    }

    // MARK: - Live Typing Playground Footer

    private var typingPlaygroundFooter: some View {
        HStack(spacing: 12) {
            Image(systemName: "character.cursor.ibeam")
                .foregroundStyle(.secondary)

            TextField(
                "Type here anytime to test \(coordinator.activeSwitch?.name ?? "your switch") (Space, Enter, Backspace, letters)…",
                text: $coordinator.playgroundText
            )
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 12))

            if !coordinator.playgroundText.isEmpty {
                Button("Clear") {
                    coordinator.playgroundText = ""
                }
                .controlSize(.small)
            }

            Divider()
                .frame(height: 18)

            HStack(spacing: 8) {
                Text("Last Key:")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Text(coordinator.lastPressedKeyLabel)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.secondary.opacity(0.15))
                    )

                Text("\(coordinator.sessionKeystrokes) clicks")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(.bar)
    }

    // MARK: - Reusable Helpers

    private func settingsCard<Content: View>(
        title: String,
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.primary)

            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private func sliderRow<SliderContent: View>(
        title: String,
        subtitle: String,
        valueText: String,
        @ViewBuilder slider: () -> SliderContent
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .medium))
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(valueText)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            slider()
        }
    }
}
