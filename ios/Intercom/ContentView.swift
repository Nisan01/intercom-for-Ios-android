import SwiftUI

enum Theme {
    static let bg = Color(red: 0.035, green: 0.043, blue: 0.060)
    static let panel = Color(red: 0.085, green: 0.098, blue: 0.125)
    static let panelHi = Color(red: 0.130, green: 0.145, blue: 0.180)
    static let accent = Color(red: 1.000, green: 0.690, blue: 0.130)
    static let text = Color(red: 0.930, green: 0.940, blue: 0.960)
    static let sub = Color(red: 0.520, green: 0.560, blue: 0.630)
    static let live = Color(red: 0.220, green: 0.880, blue: 0.520)
    static let danger = Color(red: 0.980, green: 0.350, blue: 0.330)
}

struct ContentView: View {

    @EnvironmentObject private var engine: IntercomEngine
    @State private var showSettings = false
    @State private var pressing = false

    var body: some View {
        GeometryReader { proxy in
            let buttonSize = min(min(proxy.size.width * 0.62, proxy.size.height * 0.40), 268)

            ZStack {
                background
                VStack(spacing: 14) {
                    header
                    signalCard
                    peerStrip
                    Spacer(minLength: 4)
                    talkButton(size: buttonSize)
                    Spacer(minLength: 4)
                    bottomControls
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showSettings) {
            SettingsView().environmentObject(engine)
        }
    }

    // MARK: - Background

    private var background: some View {
        ZStack {
            Theme.bg
            RadialGradient(colors: [Theme.accent.opacity(engine.isTransmitting ? 0.20 : 0.07), .clear],
                           center: .center,
                           startRadius: 10,
                           endRadius: 420)
                .blur(radius: 40)
            LinearGradient(colors: [.clear, Color.black.opacity(0.45)],
                           startPoint: .top,
                           endPoint: .bottom)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.35), value: engine.isTransmitting)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("INTERCOM")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .tracking(3.5)
                    .foregroundStyle(Theme.text)

                HStack(spacing: 6) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 6, height: 6)
                    Text(engine.statusText)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.sub)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            Button {
                showSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .frame(width: 42, height: 42)
                    .background(Theme.panel, in: Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.06), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private var statusColor: Color {
        if engine.peers.isEmpty { return Theme.sub }
        return engine.activeSpeaker == nil ? Theme.live : Theme.accent
    }

    // MARK: - Signal

    private func signalColor(_ level: SignalLevel) -> Color {
        switch level {
        case .searching: return Theme.sub
        case .strong: return Theme.live
        case .fair: return Color(red: 0.98, green: 0.82, blue: 0.20)
        case .weak: return Color(red: 1.00, green: 0.55, blue: 0.15)
        case .poor: return Theme.danger
        }
    }

    private var signalCard: some View {
        let info = engine.signal
        let color = signalColor(info.level)

        return HStack(spacing: 16) {
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(0..<4, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(index < info.bars ? color : Theme.panelHi)
                        .frame(width: 13, height: CGFloat(16 + index * 11))
                }
            }
            .frame(height: 49, alignment: .bottom)

            VStack(alignment: .leading, spacing: 3) {
                Text(info.title)
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(color)
                Text(info.hint)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.text.opacity(0.85))
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .stroke(color.opacity(0.45), lineWidth: 1.5))
        .animation(.easeOut(duration: 0.25), value: info)
    }

    // MARK: - Peers

    private var peerStrip: some View {
        HStack(spacing: 8) {
            Button {
                showSettings = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 10, weight: .bold))
                    Text(engine.channel)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .lineLimit(1)
                }
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Theme.accent.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.plain)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(engine.peers) { peer in
                        peerChip(peer)
                    }
                    if engine.peers.isEmpty {
                        Text("No devices yet")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.sub)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Theme.panel, in: Capsule())
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func peerChip(_ peer: PeerInfo) -> some View {
        let sameChannel = peer.channel.caseInsensitiveCompare(engine.channel) == .orderedSame

        return Button {
            guard !sameChannel else { return }
            engine.applyChannel(peer.channel)
        } label: {
            HStack(spacing: 6) {
                ZStack {
                    Circle().fill(peer.isTalking ? Theme.live : Theme.panelHi)
                    Text(peer.initials)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(peer.isTalking ? Theme.bg : Theme.text)
                }
                .frame(width: 22, height: 22)
                .overlay(alignment: .bottomTrailing) {
                    Circle()
                        .fill(signalColor(SignalInfo.level(for: peer.quality)))
                        .frame(width: 8, height: 8)
                        .overlay(Circle().stroke(Theme.bg, lineWidth: 1.5))
                        .offset(x: 2, y: 2)
                }

                VStack(alignment: .leading, spacing: 0) {
                    Text(peer.name)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    if !sameChannel {
                        Text(peer.channel)
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.accent)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: 92, alignment: .leading)
            }
            .frame(height: 30)
            .padding(.leading, 3)
            .padding(.trailing, 10)
            .background(Theme.panel, in: Capsule())
            .overlay(Capsule().stroke(peer.isTalking ? Theme.live.opacity(0.6) : Color.clear, lineWidth: 1))
            .opacity(sameChannel ? 1 : 0.75)
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.15), value: peer.isTalking)
    }

    // MARK: - Talk button

    private var isLive: Bool {
        engine.mode == .pushToTalk ? engine.isTransmitting : !engine.isMuted
    }

    private var buttonIcon: String {
        if engine.mode == .openMic { return engine.isMuted ? "mic.slash.fill" : "mic.fill" }
        return "mic.fill"
    }

    private var buttonLabel: String {
        if engine.mode == .openMic { return engine.isMuted ? "MUTED" : "LIVE" }
        return engine.isTransmitting ? "TALKING" : "HOLD TO TALK"
    }

    private func talkButton(size: CGFloat) -> some View {
        let live = isLive
        return ZStack {
            Circle()
                .stroke(Theme.accent.opacity(live ? 0.22 : 0.07), lineWidth: 1)
                .frame(width: size * 1.20, height: size * 1.20)

            Circle()
                .stroke(Theme.accent.opacity(0.12), lineWidth: 1)
                .frame(width: size * 1.06, height: size * 1.06)

            LevelRing(meter: engine.meter, live: live, size: size)

            Circle()
                .fill(live ? Theme.accent : Theme.panel)
                .frame(width: size * 0.80, height: size * 0.80)
                .overlay(Circle().stroke(Color.white.opacity(live ? 0.0 : 0.07), lineWidth: 1))
                .shadow(color: Theme.accent.opacity(live ? 0.45 : 0.0), radius: 34)
                .scaleEffect(pressing ? 0.955 : 1.0)
                .animation(.spring(response: 0.22, dampingFraction: 0.6), value: pressing)

            VStack(spacing: 7) {
                Image(systemName: buttonIcon)
                    .font(.system(size: size * 0.13, weight: .bold))
                Text(buttonLabel)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .tracking(1.4)
            }
            .foregroundStyle(live ? Theme.bg : Theme.text)
        }
        .frame(width: size * 1.22, height: size * 1.22)
        .contentShape(Circle())
        .gesture(pressGesture)
        .animation(.easeInOut(duration: 0.2), value: live)
    }

    private var pressGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                guard !pressing else { return }
                pressing = true
                if engine.mode == .pushToTalk {
                    engine.beginTransmit()
                } else {
                    engine.toggleMute()
                }
            }
            .onEnded { _ in
                pressing = false
                if engine.mode == .pushToTalk {
                    engine.endTransmit()
                }
            }
    }

    // MARK: - Controls

    private var bottomControls: some View {
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                modeButton(.pushToTalk)
                modeButton(.openMic)
            }
            .padding(4)
            .background(Theme.panel, in: Capsule())

            HStack(spacing: 10) {
                smallButton(icon: engine.isMuted ? "mic.slash.fill" : "mic.fill",
                            active: engine.isMuted,
                            tint: Theme.danger) {
                    engine.toggleMute()
                }

                HStack(spacing: 8) {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.sub)
                    Slider(value: $engine.volume, in: 0...1, onEditingChanged: { _ in
                        engine.persistVolume()
                    })
                    .tint(Theme.accent)
                }
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(Theme.panel, in: Capsule())

                smallButton(icon: engine.isListening ? "ear" : "speaker.slash.fill",
                            active: !engine.isListening,
                            tint: Theme.danger) {
                    engine.isListening.toggle()
                    engine.persistListen()
                }
            }
        }
    }

    private func modeButton(_ value: IntercomMode) -> some View {
        let selected = engine.mode == value
        return Button {
            withAnimation(.easeOut(duration: 0.15)) {
                engine.mode = value
            }
            engine.persistMode()
            if value == .pushToTalk { engine.endTransmit() }
        } label: {
            Text(value.shortTitle)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(selected ? Theme.bg : Theme.sub)
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background(selected ? Theme.accent : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func smallButton(icon: String,
                             active: Bool,
                             tint: Color,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(active ? tint : Theme.text)
                .frame(width: 42, height: 42)
                .background(active ? tint.opacity(0.15) : Theme.panel, in: Circle())
                .overlay(Circle().stroke(active ? tint.opacity(0.5) : Color.clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView().environmentObject(IntercomEngine())
    }
}

/// Observes the meter on its own so audio levels only redraw this ring.
private struct LevelRing: View {
    @ObservedObject var meter: LevelMeter
    let live: Bool
    let size: CGFloat

    var body: some View {
        let level = CGFloat(live ? max(meter.input, 0.18) : 0.02)
        Circle()
            .trim(from: 0, to: min(1, level))
            .stroke(AngularGradient(gradient: Gradient(colors: [Theme.accent.opacity(0.25),
                                                                Theme.accent,
                                                                Theme.accent.opacity(0.25)]),
                                    center: .center),
                    style: StrokeStyle(lineWidth: 5, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .frame(width: size, height: size)
            .animation(.linear(duration: 0.08), value: level)
    }
}
