import SwiftUI

struct SettingsView: View {

    @EnvironmentObject private var engine: IntercomEngine
    @Environment(\.dismiss) private var dismiss

    @State private var nameDraft = ""
    @State private var channelDraft = ""

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.bg.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        card(title: "YOUR NAME",
                             subtitle: "Other devices see this name on the peer list.") {
                            HStack(spacing: 8) {
                                field(text: $nameDraft, placeholder: "Name")
                                actionButton("Save") {
                                    engine.applyName(nameDraft)
                                    nameDraft = engine.displayName
                                }
                            }
                        }

                        card(title: "CHANNEL",
                             subtitle: "Only devices on the same channel hear each other.") {
                            VStack(spacing: 12) {
                                HStack(spacing: 8) {
                                    field(text: $channelDraft, placeholder: "Channel name")
                                    iconButton("dice") {
                                        engine.shuffleChannel()
                                        channelDraft = engine.channel
                                    }
                                    actionButton("Join") {
                                        engine.applyChannel(channelDraft)
                                        channelDraft = engine.channel
                                    }
                                }

                                Toggle(isOn: Binding(
                                    get: { engine.autoChannel },
                                    set: { engine.setAutoChannel($0) }
                                )) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Follow the room's channel")
                                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                                            .foregroundStyle(Theme.text)
                                        Text("The first device sets it; this one joins automatically.")
                                            .font(.system(size: 10, weight: .medium, design: .rounded))
                                            .foregroundStyle(Theme.sub)
                                    }
                                }
                                .tint(Theme.accent)

                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 8)],
                                          spacing: 8) {
                                    ForEach(IntercomEngine.channelNames, id: \.self) { name in
                                        channelChip(name)
                                    }
                                }
                            }
                        }

                        card(title: "AUDIO", subtitle: nil) {
                            VStack(spacing: 12) {
                                toggleRow("Roger beep", isOn: $engine.beepEnabled)
                                Divider().overlay(Color.white.opacity(0.06))
                                toggleRow("Listen to others", isOn: $engine.isListening)
                                Divider().overlay(Color.white.opacity(0.06))

                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text("Volume")
                                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                                            .foregroundStyle(Theme.text)
                                        Spacer()
                                        Text("\(Int(engine.volume * 100))%")
                                            .font(.system(size: 12, weight: .bold, design: .rounded))
                                            .foregroundStyle(Theme.sub)
                                    }
                                    Slider(value: $engine.volume, in: 0...1, onEditingChanged: { _ in
                                        engine.persistVolume()
                                    })
                                    .tint(Theme.accent)
                                }
                            }
                        }

                        card(title: "RADIO", subtitle: nil) {
                            VStack(spacing: 10) {
                                infoRow("Status", engine.statusText)
                                infoRow("Devices", "\(engine.peers.count + 1)")
                                infoRow("Channel", engine.channel)
                                infoRow("Transport", "Multipeer / Wi-Fi")
                            }
                        }

                        Button {
                            engine.restartRadio()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 13, weight: .bold))
                                Text("Reconnect radio")
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                            }
                            .foregroundStyle(Theme.accent)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(Theme.accent.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Text("Intercom 1.0 — works over Personal Hotspot, the same Wi-Fi, or directly between iPhones. No internet connection or server required.")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.sub)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                            .padding(.top, 4)
                    }
                    .padding(18)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            nameDraft = engine.displayName
            channelDraft = engine.channel
        }
        .onChange(of: engine.beepEnabled) { _ in engine.persistBeep() }
        .onChange(of: engine.isListening) { _ in engine.persistListen() }
        .onChange(of: engine.channel) { value in channelDraft = value }
    }

    // MARK: - Components

    private func card<Content: View>(title: String,
                                     subtitle: String?,
                                     @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(Theme.sub)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.sub.opacity(0.7))
                }
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.05), lineWidth: 1)
        )
    }

    private func field(text: Binding<String>, placeholder: String) -> some View {
        TextField(placeholder, text: text)
            .textInputAutocapitalization(.words)
            .autocorrectionDisabled()
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 12)
            .frame(height: 42)
            .background(Theme.panelHi, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func actionButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.bg)
                .padding(.horizontal, 16)
                .frame(height: 42)
                .background(Theme.accent, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func iconButton(_ systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.text)
                .frame(width: 42, height: 42)
                .background(Theme.panelHi, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func channelChip(_ name: String) -> some View {
        let selected = engine.channel.caseInsensitiveCompare(name) == .orderedSame
        return Button {
            channelDraft = name
            engine.applyChannel(name)
        } label: {
            Text(name)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(selected ? Theme.bg : Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background(selected ? Theme.accent : Theme.panelHi, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.text)
        }
        .tint(Theme.accent)
    }

    private func infoRow(_ key: String, _ value: String) -> some View {
        HStack {
            Text(key)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.sub)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
        }
    }
}

struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        SettingsView().environmentObject(IntercomEngine())
    }
}
