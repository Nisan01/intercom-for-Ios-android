import AVFoundation
import Foundation
import QuartzCore

/// Microphone capture + speaker playback for the intercom.
///
/// Wire format: 16 kHz, mono, signed 16-bit little-endian PCM.
/// 20 ms frames (320 samples / 640 bytes) keep latency low and are small
/// enough to fit in a single unreliable MultipeerConnectivity datagram.
final class AudioIO {

    enum AudioError: LocalizedError {
        case noInput
        case converter

        var errorDescription: String? {
            switch self {
            case .noInput:   return "No microphone input available."
            case .converter: return "Could not create the audio converter."
            }
        }
    }

    static let sampleRate: Double = 16000
    static let frameSamples = 320          // 20 ms

    private var engine = AVAudioEngine()
    private var player = AVAudioPlayerNode()

    private let wireFormat: AVAudioFormat       // Int16, 16 kHz, mono, interleaved
    private let playbackFormat: AVAudioFormat   // Float32, 16 kHz, mono

    private var converter: AVAudioConverter?
    private var pending: [Int16] = []
    private var running = false
    private var tapInstalled = false
    private var observers: [NSObjectProtocol] = []
    private var lastRestart: CFTimeInterval = 0

    /// Set from the main thread, read from the audio thread.
    var isCaptureEnabled = true
    var isPlaybackEnabled = true
    private(set) var outputVolume: Float = 0.9

    var onFrame: ((Data) -> Void)?
    var onInputLevel: ((Float) -> Void)?
    var onOutputLevel: ((Float) -> Void)?

    init() {
        wireFormat = AVAudioFormat(commonFormat: .pcmFormatInt16,
                                   sampleRate: AudioIO.sampleRate,
                                   channels: 1,
                                   interleaved: true)!
        playbackFormat = AVAudioFormat(standardFormatWithSampleRate: AudioIO.sampleRate,
                                       channels: 1)!
        pending.reserveCapacity(AudioIO.frameSamples * 4)
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    // MARK: - Lifecycle

    func start() throws {
        guard !running else { return }

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord,
                                mode: .voiceChat,
                                options: [.defaultToSpeaker, .allowBluetooth])
        try session.setPreferredSampleRate(48000)
        try session.setPreferredIOBufferDuration(0.02)
        try session.setActive(true, options: [])

        try buildGraph()
        running = true
        lastRestart = CACurrentMediaTime()

        let token = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main) { [weak self] _ in
                self?.restartSoon()
            }
        observers.append(token)
    }

    func stop() {
        guard running else { return }
        running = false
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        player.stop()
        engine.stop()
        converter = nil
        pending.removeAll(keepingCapacity: true)
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    func restart() {
        guard running else { return }
        stop()
        try? start()
    }

    private func restartSoon() {
        // Route changes arrive in bursts (especially when a call starts or AirPods
        // connect). Rebuilding the audio graph several times in a row stalls the
        // main thread, so only honour one restart per couple of seconds.
        let now = CACurrentMediaTime()
        guard now - lastRestart > 2.0 else { return }
        lastRestart = now

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.restart()
        }
    }

    // MARK: - Graph

    private func buildGraph() throws {
        // A fresh engine/node pair keeps restart-after-route-change safe:
        // an AVAudioNode cannot be attached to two engines.
        engine = AVAudioEngine()
        player = AVAudioPlayerNode()

        let input = engine.inputNode
        let hardwareFormat = input.inputFormat(forBus: 0)

        guard hardwareFormat.channelCount > 0, hardwareFormat.sampleRate > 0 else {
            throw AudioError.noInput
        }
        guard let conv = AVAudioConverter(from: hardwareFormat, to: wireFormat) else {
            throw AudioError.converter
        }
        conv.sampleRateConverterQuality = AVAudioQuality.medium.rawValue
        converter = conv

        input.installTap(onBus: 0, bufferSize: 1024, format: hardwareFormat) { [weak self] buffer, _ in
            self?.processInput(buffer)
        }
        tapInstalled = true

        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: playbackFormat)
        engine.mainMixerNode.outputVolume = outputVolume
        engine.prepare()
        try engine.start()
        player.play()
    }

    // MARK: - Capture

    private func processInput(_ buffer: AVAudioPCMBuffer) {
        guard let converter, buffer.frameLength > 0 else { return }

        let ratio = wireFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let converted = AVAudioPCMBuffer(pcmFormat: wireFormat,
                                               frameCapacity: capacity) else { return }

        var supplied = false
        var error: NSError?
        let status = converter.convert(to: converted, error: &error) { _, outStatus in
            if supplied {
                outStatus.pointee = .noDataNow
                return nil
            }
            supplied = true
            outStatus.pointee = .haveData
            return buffer
        }
        guard status != .error,
              converted.frameLength > 0,
              let samples = converted.int16ChannelData?[0] else { return }

        let count = Int(converted.frameLength)
        onInputLevel?(AudioIO.rms(samples, count))

        guard isCaptureEnabled else {
            pending.removeAll(keepingCapacity: true)
            return
        }

        pending.append(contentsOf: UnsafeBufferPointer(start: samples, count: count))

        while pending.count >= AudioIO.frameSamples {
            let frame = Array(pending[0..<AudioIO.frameSamples])
            pending.removeFirst(AudioIO.frameSamples)
            frame.withUnsafeBufferPointer { pointer in
                onFrame?(Data(buffer: pointer))
            }
        }
    }

    // MARK: - Playback

    func play(_ pcm: Data) {
        guard running, isPlaybackEnabled else { return }

        let count = pcm.count / MemoryLayout<Int16>.size
        guard count > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: playbackFormat,
                                            frameCapacity: AVAudioFrameCount(count)),
              let channel = buffer.floatChannelData?[0] else { return }

        buffer.frameLength = AVAudioFrameCount(count)
        var peak: Float = 0

        pcm.withUnsafeBytes { raw in
            let source = raw.bindMemory(to: Int16.self)
            for index in 0..<count {
                let value = Float(source[index]) / 32768.0
                channel[index] = value
                let magnitude = abs(value)
                if magnitude > peak { peak = magnitude }
            }
        }

        player.scheduleBuffer(buffer, completionHandler: nil)
        if !player.isPlaying { player.play() }
        onOutputLevel?(min(1, peak * 3))
    }

    /// Short roger beep, scheduled on the same player as the incoming audio.
    func beep(frequency: Double = 1000, duration: Double = 0.06, gain: Float = 0.22) {
        guard running else { return }
        let frames = AVAudioFrameCount(duration * AudioIO.sampleRate)
        guard frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: playbackFormat, frameCapacity: frames),
              let channel = buffer.floatChannelData?[0] else { return }

        buffer.frameLength = frames
        let increment = 2.0 * Double.pi * frequency / AudioIO.sampleRate
        let total = Int(frames)
        for index in 0..<total {
            let attack = min(1.0, Double(index) / 80.0)
            let release = min(1.0, Double(total - index) / 80.0)
            let envelope = attack * release
            channel[index] = Float(sin(Double(index) * increment) * envelope) * gain
        }

        player.scheduleBuffer(buffer, completionHandler: nil)
        if !player.isPlaying { player.play() }
    }

    func setOutputVolume(_ value: Float) {
        outputVolume = value
        if running { engine.mainMixerNode.outputVolume = value }
    }

    // MARK: - Helpers

    private static func rms(_ samples: UnsafePointer<Int16>, _ count: Int) -> Float {
        guard count > 0 else { return 0 }
        var sum: Double = 0
        for index in 0..<count {
            let value = Double(samples[index]) / 32768.0
            sum += value * value
        }
        let level = sqrt(sum / Double(count))
        return Float(min(1.0, level * 4.0))
    }
}
