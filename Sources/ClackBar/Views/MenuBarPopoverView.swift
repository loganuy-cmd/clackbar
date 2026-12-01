import AppKit
import SwiftUI

public struct MenuBarPopoverView: View {
    @ObservedObject var coordinator: TypingCoordinator
    @ObservedObject var settings: SettingsStore
    var onOpenStudio: () -> Void

    public init(coordinator: TypingCoordinator, onOpenStudio: @escaping () -> Void) {
        self.coordinator = coordinator
        self.settings = coordinator.settings
        self.onOpenStudio = onOpenStudio
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerSection

            if !coordinator.keyMonitor.isAccessibilityTrusted {
                permissionBanner
            } else if coordinator.isPausedForExcludedApp {
                excludedBanner
            }

            Divider()

            volumeAndToneSection

            Divider()

            quickSwitchList

            Divider()

            footerSection
        }
        .padding(14)
        .frame(width: 330)
    }

    private var headerSection: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill((coordinator.activeSwitch?.accentColor ?? .accentColor).opacity(0.2))
                    .frame(width: 34, height: 34)
                Image(systemName: settings.isEnabled ? "keyboard.fill" : "speaker.slash.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(settings.isEnabled ? (coordinator.activeSwitch?.accentColor ?? .accentColor) : .secondary)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("ClackBar")
                    .font(.system(size: 14, weight: .bold))
                Text(coordinator.activeSwitch?.name ?? "Select a Switch")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Toggle("", isOn: $settings.isEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .help(settings.isEnabled ? "Disable switch sounds" : "Enable switch sounds")
        }
    }

    private var permissionBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "hand.raised.fill")
                .foregroundStyle(.orange)
                .font(.system(size: 13))
            VStack(alignment: .leading, spacing: 2) {
                Text("Enable System-Wide Typing")
                    .font(.system(size: 11, weight: .semibold))
                Text("Allow Accessibility so clicks play in all apps.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Allow") {
                coordinator.keyMonitor.requestAccessibilityPermission()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.mini)
            .tint(.orange)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.orange.opacity(0.12))
        )
    }

    private var excludedBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "pause.circle.fill")
                .foregroundStyle(.secondary)
            Text("Auto-muted in \(coordinator.appMonitor.frontmostAppName ?? "current app")")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.secondary.opacity(0.10))
        )
    }

    private var volumeAndToneSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .frame(width: 16)
                Slider(value: $settings.masterVolume, in: 0.0...1.25)
                Text("\(Int(round(settings.masterVolume * 100)))%")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: 38, alignment: .trailing)
            }

            HStack {
                Image(systemName: "tuningfork")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .frame(width: 16)
                Text("Thock")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Slider(value: $settings.toneShift, in: 0.80...1.20)
                Text("Clack")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var quickSwitchList: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("SWITCHES")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(coordinator.packManager.packs.count) loaded")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }

            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(coordinator.packManager.packs) { pack in
                        let isSelected = pack.id == settings.selectedSwitchID
                        HStack(spacing: 8) {
                            Circle()
                                .fill(pack.accentColor)
                                .frame(width: 9, height: 9)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(pack.name)
                                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                                    .foregroundStyle(.primary)
                                Text(pack.category.rawValue)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Button {
                                coordinator.previewSwitch(pack)
                            } label: {
                                Image(systemName: "play.circle")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Preview \(pack.name)")

                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color.accentColor)
                                    .font(.system(size: 13))
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            coordinator.selectSwitch(pack, playSample: true)
                        }
                    }
                }
            }
            .frame(height: 210)
        }
    }

    private var footerSection: some View {
        HStack {
            Button {
                onOpenStudio()
            } label: {
                Label("Switch Studio & Settings…", systemImage: "slider.horizontal.3")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Spacer()

            Button(role: .destructive) {
                NSApplication.shared.terminate(nil)
            } label: {
                Text("Quit")
                    .font(.system(size: 12))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
    }
}
