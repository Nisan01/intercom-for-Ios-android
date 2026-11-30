import AVFoundation
import Combine
import Foundation
import MultipeerConnectivity
import QuartzCore
import UIKit

enum IntercomMode: String, CaseIterable, Identifiable {
    case pushToTalk
    case openMic

    var id: String { rawValue }
    var title: String { self == .pushToTalk ? "Push to talk" : "Open mic" }
    var shortTitle: String { self == .pushToTalk ? "PTT" : "OPEN" }
}

struct PeerInfo: Identifiable {
    let name: String
    let channel: String
    var isTalking: Bool
    /// 0...1 share of recent hello packets that arrived; 1 for Multipeer links.
    var quality: Double = 1

    var id: String { name }

    var initials: String {
        let letters = name
            .split(separator: " ")
            .prefix(2)
            .compactMap { $0.first.map(String.init) }
        return letters.isEmpty ? "?" : letters.joined().uppercased()
    }
}

enum SignalLevel {
    case searching, strong, fair, weak, poor
}

/// What the big signal indicator shows, derived from the weakest link.
struct SignalInfo: Equatable {
    let level: SignalLevel

    static let searching = SignalInfo(level: .searching)

    static func level(for quality: Double) -> SignalLevel {
        if quality >= 0.8 { return .strong }
        if quality >= 0.5 { return .fair }
        if quality >= 0.15 { return .weak }
        return .poor
    }

    var bars: Int {
        switch level {
        case .searching: return 0
        case .strong: return 4
        case .fair: return 3
        case .weak: return 2
        case .poor: return 1
        }
    }

    var title: String {
        switch level {
        case .searching: return "Searching…"
        case .strong: return "Strong signal"
        case .fair: return "Fair signal"
        case .weak: return "Weak signal"
        case .poor: return "No signal"
        }
    }

    var hint: String {
        switch level {
        case .searching: return "Looking for nearby devices"
        case .strong: return "Loud and clear"
        case .fair: return "Stay close to keep it clear"
        case .weak: return "Signal low — move closer"
        case .poor: return "Go closer to the other device"
        }
    }
}

/// High-frequency audio levels live in their own observable object so that meter
/// updates only invalidate the talk button, never the whole screen.
final class LevelMeter: ObservableObject {
    @Published var input: Float = 0
    @Published var output: Float = 0
}

/// Owns the radio: MultipeerConnectivity discovery/session, the audio pipeline,
/// channel routing and the small control protocol.
///
/// Wire protocol (all packets start with the 0xA1 magic byte):
///   0xA1 0x01 <channelHash: UInt16 LE> <sequence: UInt16 LE> <PCM Int16 LE…>
///   0xA1 0x02 <JSON control message>
final class IntercomEngine: NSObject, ObservableObject {

    // MARK: - Published state

    @Published private(set) var peers: [PeerInfo] = []
    @Published private(set) var isTransmitting = false
    @Published private(set) var activeSpeaker: String?
    @Published private(set) var statusText = "Starting…"
    @Published private(set) var signal = SignalInfo.searching

    @Published var mode: IntercomMode = .pushToTalk {
        didSet {
            syncCaptureGate()
            sendControl(["t": "mode", "m": mode.rawValue])
        }
    }

    @Published var channel: String = "General"

    @Published var volume: Double = 0.9 {
        didSet { audio.setOutputVolume(Float(volume)) }
    }

    @Published var isMuted = false {
        didSet {
            syncCaptureGate()
            sendControl(["t": "mute", "on": isMuted])
        }
    }

    @Published var isListening = true {
        didSet { audio.isPlaybackEnabled = isListening }
    }

    /// When true, this device adopts the channel of the earliest device it can see.
    /// Any manual channel choice turns it off (pins the channel).
    @Published private(set) var autoChannel = true

    @Published var beepEnabled = true
    @Published var displayName: String

    // MARK: - Private state

    /// Observed only by the talk button so level updates stay cheap.
    let meter = LevelMeter()

    private let audio = AudioIO()
    private let lan = LanTransport()
    /// Peers heard over the UDP transport (e.g. Android). Main thread only.
    private var lanSeen: [String: CFTimeInterval] = [:]
    /// Arrival times of distinct hello packets per UDP peer, used as a signal gauge.
    private var helloLog: [String: [CFTimeInterval]] = [:]
    private var helloLast: [String: Int] = [:]
    private var helloCounter = 0
    private var everConnected = false
    private let serviceType = "intercom-audio"
    private let defaults = UserDefaults.standard
    private let talkLock = NSLock()
    private let sendQueue = DispatchQueue(label: "intercom.send", qos: .userInteractive)

    private var peerID: MCPeerID?
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?

    private var started = false
    private var sequence: UInt16 = 0
    private var channelHash: UInt16 = 0

    /// Whole-second wall-clock time this radio session started. The oldest device on a
    /// network owns the channel; everyone else follows it. Truncated to whole seconds so
    /// both sides of a comparison use identical precision (avoids ping-ponging).
    private let radioStartedAt = Date().timeIntervalSince1970.rounded(.down)

    private var peerChannels: [String: String] = [:]
    private var peerSince: [String: Double] = [:]
    private var discovered: [MCPeerID] = []
    private var lastInvite: [String: CFTimeInterval] = [:]
    private var talkingUntil: [String: CFTimeInterval] = [:]
    private var ticker: Timer?
    private var tickCount = 0

    private var lastInputPush: CFTimeInterval = 0
    private var lastOutputPush: CFTimeInterval = 0

    // Prepared once and reused: allocating a feedback generator on every tap costs
    // a few milliseconds on the main thread, which is exactly the delay users feel.
    private let mediumHaptic = UIImpactFeedbackGenerator(style: .medium)
    private let lightHaptic = UIImpactFeedbackGenerator(style: .light)
    private let rigidHaptic = UIImpactFeedbackGenerator(style: .rigid)

    // MARK: - Init

    override init() {
        displayName = defaults.string(forKey: "displayName") ?? UIDevice.current.name
        super.init()

        channel = defaults.string(forKey: "channel") ?? IntercomEngine.randomChannelName()
        channelHash = IntercomEngine.hash(of: channel)
        mode = IntercomMode(rawValue: defaults.string(forKey: "mode") ?? "") ?? .pushToTalk
        beepEnabled = defaults.object(forKey: "beep") as? Bool ?? true
        isListening = defaults.object(forKey: "listen") as? Bool ?? true
        autoChannel = defaults.object(forKey: "autoChannel") as? Bool ?? true
        volume = defaults.object(forKey: "volume") as? Double ?? 0.9

        audio.onFrame = { [weak self] data in
            guard let self else { return }
            self.sendQueue.async {
                self.sendAudio(data)
            }
        }
        audio.onInputLevel = { [weak self] level in
            self?.pushInputLevel(level)
        }
        audio.onOutputLevel = { [weak self] level in
            self?.pushOutputLevel(level)
        }
        audio.isPlaybackEnabled = isListening
        audio.setOutputVolume(Float(volume))
        syncCaptureGate()

        lan.onAudio = { [weak self] name, hash, pcm in
            guard let self, hash == self.channelHash, !self.isMultipeerName(name) else { return }
            self.audio.play(pcm)
            self.markTalking(name)
        }
        lan.onControl = { [weak self] name, object in
            guard let self else { return }
            self.onMain { self.lanSeen[name] = CACurrentMediaTime() }
            self.handleControl(object, from: name)
        }

        mediumHaptic.prepare()
        lightHaptic.prepare()
        rigidHaptic.prepare()
    }

    // MARK: - Lifecycle

    func start() {
        guard !started else { return }
        started = true

        do {
            try audio.start()
        } catch {
            setStatus("Audio error: \(error.localizedDescription)")
        }

        startRadio()
        startTicker()
        UIApplication.shared.isIdleTimerDisabled = true
    }

    func restartRadio() {
        audio.restart()
        startRadio()
    }

    private func startRadio() {
        teardownRadio()

        let name = IntercomEngine.sanitizedPeerName(displayName)
        let peer = MCPeerID(displayName: name)
        let newSession = MCSession(peer: peer,
                                   securityIdentity: nil,
                                   encryptionPreference: .required)
        newSession.delegate = self

        let newAdvertiser = MCNearbyServiceAdvertiser(peer: peer,
                                                      discoveryInfo: discoveryInfo,
                                                      serviceType: serviceType)
        newAdvertiser.delegate = self
        newAdvertiser.startAdvertisingPeer()

        let newBrowser = MCNearbyServiceBrowser(peer: peer, serviceType: serviceType)
        newBrowser.delegate = self
        newBrowser.startBrowsingForPeers()

        lan.start(name: name)
        lanSeen.removeAll()
        helloLog.removeAll()
        helloLast.removeAll()

        peerID = peer
        session = newSession
        advertiser = newAdvertiser
        browser = newBrowser

        peerChannels.removeAll()
        peerSince.removeAll()
        discovered.removeAll()
        lastInvite.removeAll()
        tickCount = 0
        onMain {
            self.peers = []
            self.setStatus("Searching for devices…")
        }
    }

    private func teardownRadio() {
        lan.stop()
        advertiser?.stopAdvertisingPeer()
        advertiser?.delegate = nil
        browser?.stopBrowsingForPeers()
        browser?.delegate = nil
        session?.disconnect()
        session?.delegate = nil
        advertiser = nil
        browser = nil
        session = nil
        peerID = nil
    }

    // MARK: - Transmit

    func beginTransmit() {
        guard mode == .pushToTalk, !isMuted else { return }
        guard !isTransmitting else { return }

        isTransmitting = true
        syncCaptureGate()
        sendControl(["t": "ptt", "on": true])
        if beepEnabled { audio.beep(frequency: 1150, duration: 0.05) }
        mediumHaptic.impactOccurred()
        mediumHaptic.prepare()
    }

    func endTransmit() {
        guard isTransmitting else { return }

        isTransmitting = false
        syncCaptureGate()
        sendControl(["t": "ptt", "on": false])
        if beepEnabled { audio.beep(frequency: 820, duration: 0.05) }
        lightHaptic.impactOccurred()
        lightHaptic.prepare()
    }

    func toggleMute() {
        isMuted.toggle()
        rigidHaptic.impactOccurred()
        rigidHaptic.prepare()
    }

    private func syncCaptureGate() {
        let ptt = mode == .pushToTalk && isTransmitting
        let open = mode == .openMic
        audio.isCaptureEnabled = (ptt || open) && !isMuted

        // Drop the meter to zero as soon as the mic closes so the ring does not
        // keep animating after the user lets go.
        if !audio.isCaptureEnabled && meter.input > 0.001 {
            meter.input = 0
        }
    }

    // MARK: - Settings

    func applyName(_ raw: String) {
        let name = IntercomEngine.sanitizedPeerName(raw)
        guard name != displayName else { return }

        displayName = name
        defaults.set(name, forKey: "displayName")
        startRadio()
    }

    func applyChannel(_ raw: String, userInitiated: Bool = true) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var value = trimmed.isEmpty ? "General" : trimmed
        if value.count > 24 { value = String(value.prefix(24)) }

        // Picking a channel by hand means "stay here", so stop auto-following.
        if userInitiated && autoChannel {
            autoChannel = false
            defaults.set(false, forKey: "autoChannel")
        }

        guard value.caseInsensitiveCompare(channel) != .orderedSame else { return }

        channel = value
        channelHash = IntercomEngine.hash(of: value)
        defaults.set(value, forKey: "channel")

        // The advertiser bakes the channel into its discovery info, so recreate it.
        advertiser?.stopAdvertisingPeer()
        advertiser?.delegate = nil
        if let peer = peerID {
            let newAdvertiser = MCNearbyServiceAdvertiser(peer: peer,
                                                          discoveryInfo: discoveryInfo,
                                                          serviceType: serviceType)
            newAdvertiser.delegate = self
            newAdvertiser.startAdvertisingPeer()
            advertiser = newAdvertiser
        }

        sendControl(["t": "channel", "c": value, "s": radioStartedAt])
        refreshPeers()
    }

    /// Turns auto-follow on or off. Turning it on immediately snaps to the room channel.
    func setAutoChannel(_ on: Bool) {
        guard autoChannel != on else { return }
        autoChannel = on
        defaults.set(on, forKey: "autoChannel")
        if on { adoptChannelIfNeeded() }
    }

    /// The oldest device on the network owns the channel; newer devices adopt it.
    /// This is stable because the owner never adopts from a newer peer.
    private func adoptChannelIfNeeded() {
        guard autoChannel else { return }

        let myName = IntercomEngine.sanitizedPeerName(displayName)
        var bestName = myName
        var bestSince = radioStartedAt
        var bestChannel = channel

        for name in allPeerNames() {
            guard let peerChannel = peerChannels[name], !peerChannel.isEmpty else { continue }

            let since = peerSince[name] ?? Double.greatestFiniteMagnitude
            let isEarlier = since < bestSince
                || (since == bestSince && name.lowercased() < bestName.lowercased())

            if isEarlier {
                bestName = name
                bestSince = since
                bestChannel = peerChannel
            }
        }

        guard bestName.lowercased() != myName.lowercased(),
              bestChannel.caseInsensitiveCompare(channel) != .orderedSame else { return }

        applyChannel(bestChannel, userInitiated: false)
    }

    private var discoveryInfo: [String: String] {
        ["ch": channel, "s": String(Int(radioStartedAt))]
    }

    /// Picks a random preset channel (different from the current one when possible).
    func shuffleChannel() {
        guard IntercomEngine.channelNames.count > 1 else { return }
        var next = IntercomEngine.randomChannelName()
        var attempts = 0
        while next == channel && attempts < 8 {
            next = IntercomEngine.randomChannelName()
            attempts += 1
        }
        applyChannel(next)
    }

    func persistMode() {
        defaults.set(mode.rawValue, forKey: "mode")
    }

    func persistBeep() {
        defaults.set(beepEnabled, forKey: "beep")
    }

    func persistListen() {
        defaults.set(isListening, forKey: "listen")
    }

    func persistVolume() {
        defaults.set(volume, forKey: "volume")
    }

    // MARK: - Audio plumbing

    /// Meter updates are throttled to ~10 Hz and land in `meter`, an object that only
    /// the talk button observes. Nothing else on screen is invalidated by audio levels.
    private func pushInputLevel(_ level: Float) {
        let now = CACurrentMediaTime()
        guard now - lastInputPush > 0.09 else { return }
        lastInputPush = now
        onMain { self.meter.input = level }
    }

    private func pushOutputLevel(_ level: Float) {
        let now = CACurrentMediaTime()
        guard now - lastOutputPush > 0.09 else { return }
        lastOutputPush = now
        onMain { self.meter.output = level }
    }

    private func sendAudio(_ pcm: Data) {
        let hash = channelHash
        let seq = sequence
        sequence = sequence &+ 1

        lan.sendAudio(hash: hash, sequence: seq, pcm: pcm)

        guard let session, !session.connectedPeers.isEmpty else { return }

        var packet = Data(capacity: pcm.count + 6)
        packet.append(0xA1)
        packet.append(0x01)
        packet.append(UInt8(hash & 0xFF))
        packet.append(UInt8((hash >> 8) & 0xFF))
        packet.append(UInt8(seq & 0xFF))
        packet.append(UInt8((seq >> 8) & 0xFF))
        packet.append(pcm)

        try? session.send(packet, toPeers: session.connectedPeers, with: .unreliable)
    }

    /// Encodes on the caller's thread (cheap) and sends off the main thread.
    /// `MCSession.send` can block for tens of milliseconds while it encrypts and
    /// queues; doing that inside a touch handler is what made taps feel delayed.
    private func sendControl(_ payload: [String: Any]) {
        sendQueue.async { [weak self] in self?.lan.sendControl(payload) }
        guard let session, !session.connectedPeers.isEmpty else { return }
        guard let json = try? JSONSerialization.data(withJSONObject: payload) else { return }

        var packet = Data(capacity: json.count + 2)
        packet.append(0xA1)
        packet.append(0x02)
        packet.append(json)

        sendQueue.async { [weak self] in
            guard let self, let current = self.session, current === session else { return }
            guard !current.connectedPeers.isEmpty else { return }
            try? current.send(packet, toPeers: current.connectedPeers, with: .reliable)
        }
    }

    private func handleControl(_ object: [String: Any], from name: String) {
        guard let type = object["t"] as? String else { return }

        switch type {
        case "ptt":
            if object["on"] as? Bool == true { markTalking(name) }
        case "mute":
            let muted = object["on"] as? Bool ?? false
            if !muted { markTalking(name) }
        case "channel":
            guard let value = object["c"] as? String else { return }
            let since = object["s"] as? Double
            let helloNumber = object["n"] as? Int
            // `peerChannels`/`peerSince` are read on the main thread, so mutate them there.
            onMain {
                if let helloNumber, self.helloLast[name] != helloNumber {
                    self.helloLast[name] = helloNumber
                    self.helloLog[name, default: []].append(CACurrentMediaTime())
                }
                self.peerChannels[name] = value
                if let since { self.peerSince[name] = since }
                self.refreshPeers()
                self.adoptChannelIfNeeded()
            }
        default:
            break
        }
    }

    private func markTalking(_ name: String) {
        talkLock.lock()
        talkingUntil[name] = CACurrentMediaTime() + 0.7
        talkLock.unlock()
    }

    // MARK: - Peer bookkeeping

    /// Multipeer links are either connected or not. UDP peers are scored by how many
    /// of their once-a-second hellos arrived in the last 6 s.
    private func quality(of name: String, now: CFTimeInterval) -> Double {
        if isMultipeerName(name) { return 1 }
        let recent = (helloLog[name] ?? []).filter { now - $0 < 6 }
        helloLog[name] = recent
        return min(1, Double(recent.count) / 5.0)
    }

    private func isMultipeerName(_ name: String) -> Bool {
        session?.connectedPeers.contains(where: { $0.displayName == name }) ?? false
    }

    /// Everyone we can currently hear: Multipeer peers plus UDP-only peers.
    private func allPeerNames() -> [String] {
        let mc = session?.connectedPeers.map { $0.displayName } ?? []
        let extra = lanSeen.keys.filter { !mc.contains($0) }
        return mc + extra
    }

    private func refreshPeers() {
        let active = activeTalkingNames()
        let now = CACurrentMediaTime()
        let list = allPeerNames().map { name -> PeerInfo in
            PeerInfo(name: name,
                     channel: peerChannels[name] ?? channel,
                     isTalking: active.contains(name),
                     quality: quality(of: name, now: now))
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        peers = list

        if let worst = list.map({ $0.quality }).min() {
            everConnected = true
            signal = SignalInfo(level: SignalInfo.level(for: worst))
        } else {
            signal = everConnected ? SignalInfo(level: .poor) : .searching
        }

        if list.isEmpty {
            setStatus("Searching for devices…")
        } else {
            let others = list.count
            setStatus("\(others + 1) devices · channel \(channel)")
        }
    }

    private func activeTalkingNames() -> Set<String> {
        talkLock.lock()
        let now = CACurrentMediaTime()
        let names = Set(talkingUntil.filter { $0.value > now }.keys)
        talkLock.unlock()
        return names
    }

    private func startTicker() {
        ticker?.invalidate()
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func tick() {
        let active = activeTalkingNames()
        let speaker = active.sorted().first

        if speaker != activeSpeaker {
            activeSpeaker = speaker
        }
        if !active.isEmpty || peers.contains(where: { $0.isTalking }) {
            peers = peers.map { peer in
                var copy = peer
                copy.isTalking = active.contains(peer.name)
                return copy
            }
        }

        let now = CACurrentMediaTime()
        if now - lastInputPush > 0.3 && meter.input > 0.01 { meter.input *= 0.6 }
        if now - lastOutputPush > 0.3 && meter.output > 0.01 { meter.output *= 0.6 }

        // Discovery only fires "found" once per peer; retry the invite every ~3 s
        // so a device that was busy (or had its radio off) still gets connected.
        tickCount &+= 1

        // UDP has no connection state: announce ourselves every second and drop
        // peers that have gone quiet for 5 s.
        if tickCount % 4 == 0 {
            helloCounter &+= 1
            lan.sendControl(["t": "channel", "c": channel, "s": radioStartedAt, "n": helloCounter],
                            discover: true)
            for name in lanSeen.filter({ now - $0.value > 8 }).keys {
                lanSeen[name] = nil
                peerChannels[name] = nil
                peerSince[name] = nil
                helloLog[name] = nil
                helloLast[name] = nil
            }
            refreshPeers()
        }
        if tickCount % 12 == 0 {
            for peer in discovered {
                inviteIfNeeded(peer)
            }
            adoptChannelIfNeeded()
        }
    }

    private func inviteIfNeeded(_ peer: MCPeerID) {
        guard let session, let browser else { return }
        guard session.connectedPeers.count < 8 else { return }
        guard !session.connectedPeers.contains(where: { $0.displayName == peer.displayName }) else { return }
        guard shouldInvite(peer) else { return }

        let now = CACurrentMediaTime()
        if let last = lastInvite[peer.displayName], now - last < 4 { return }
        lastInvite[peer.displayName] = now

        browser.invitePeer(peer, to: session, withContext: nil, timeout: 20)
    }

    // MARK: - Thread helpers

    private func onMain(_ block: @escaping () -> Void) {
        if Thread.isMainThread {
            block()
        } else {
            DispatchQueue.main.async(execute: block)
        }
    }

    private func setStatus(_ text: String) {
        onMain { self.statusText = text }
    }

    private func shouldInvite(_ other: MCPeerID) -> Bool {
        let mine = IntercomEngine.sanitizedPeerName(displayName).lowercased()
        let theirs = other.displayName.lowercased()
        if mine == theirs { return true }
        return mine < theirs
    }

    // MARK: - Utilities

    /// Preset channels. A random one is used on first launch; any of them can be
    /// joined from Settings, and custom names are still allowed.
    static let channelNames: [String] = [
        "Alpha", "Bravo", "Charlie", "Delta", "Echo", "Foxtrot", "Golf", "Hotel",
        "India", "Juliet", "Kilo", "Lima", "Mike", "November", "Oscar", "Papa",
        "Quebec", "Romeo", "Sierra", "Tango", "Uniform", "Victor", "Whiskey",
        "X-Ray", "Yankee", "Zulu"
    ]

    static func randomChannelName() -> String {
        channelNames.randomElement() ?? "Alpha"
    }

    static func sanitizedPeerName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var value = trimmed.isEmpty ? UIDevice.current.name : trimmed
        if value.isEmpty { value = "iPhone" }
        while value.utf8.count > 63 { value.removeLast() }
        return value
    }

    static func hash(of value: String) -> UInt16 {
        var hash: UInt32 = 2166136261
        for byte in value.lowercased().utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 16777619
        }
        return UInt16(truncatingIfNeeded: hash ^ (hash >> 16))
    }
}

// MARK: - MCSessionDelegate

extension IntercomEngine: MCSessionDelegate {

    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        guard session === self.session else { return }

        onMain {
            self.refreshPeers()
            if state == .connected {
                self.markTalking(peerID.displayName)
                self.sendControl(["t": "channel", "c": self.channel, "s": self.radioStartedAt])
                self.adoptChannelIfNeeded()
            }
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard session === self.session, data.count > 2 else { return }

        let start = data.startIndex
        guard data[start] == 0xA1 else { return }

        switch data[start + 1] {
        case 0x01:
            guard data.count > 6 else { return }
            let hash = UInt16(data[start + 2]) | (UInt16(data[start + 3]) << 8)
            guard hash == channelHash else { return }

            let payload = Data(data[(start + 6)...])
            audio.play(payload)
            markTalking(peerID.displayName)

        case 0x02:
            let payload = Data(data[(start + 2)...])
            guard let json = try? JSONSerialization.jsonObject(with: payload),
                  let object = json as? [String: Any] else { return }
            handleControl(object, from: peerID.displayName)

        default:
            break
        }
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}

    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}

    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

// MARK: - MCNearbyServiceAdvertiserDelegate

extension IntercomEngine: MCNearbyServiceAdvertiserDelegate {

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser,
                    didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?,
                    invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        guard let session else {
            invitationHandler(false, nil)
            return
        }
        guard session.connectedPeers.count < 8 else {
            invitationHandler(false, nil)
            return
        }
        invitationHandler(true, session)
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        setStatus("Could not advertise: \(error.localizedDescription)")
    }
}

// MARK: - MCNearbyServiceBrowserDelegate

extension IntercomEngine: MCNearbyServiceBrowserDelegate {

    func browser(_ browser: MCNearbyServiceBrowser,
                 foundPeer peerID: MCPeerID,
                 withDiscoveryInfo info: [String: String]?) {
        guard peerID.displayName != self.peerID?.displayName else { return }
        let remoteChannel = info?["ch"]
        let remoteSince: Double? = info?["s"].flatMap { Double($0) }

        onMain {
            if let remoteChannel {
                self.peerChannels[peerID.displayName] = remoteChannel
            }
            if let remoteSince {
                self.peerSince[peerID.displayName] = remoteSince
            }
            if !self.discovered.contains(where: { $0.displayName == peerID.displayName }) {
                self.discovered.append(peerID)
            }
            self.inviteIfNeeded(peerID)
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        onMain {
            self.discovered.removeAll { $0.displayName == peerID.displayName }
            self.peerChannels[peerID.displayName] = nil
            self.refreshPeers()
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        setStatus("Could not browse: \(error.localizedDescription)")
    }
}
