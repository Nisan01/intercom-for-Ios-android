import Darwin
import Foundation

/// Cross-platform transport over the local network (Wi-Fi, Personal Hotspot, or an
/// Android hotspot). This is what lets the iOS app talk to the Android app, since
/// MultipeerConnectivity is Apple-only.
///
/// Discovery uses a once-a-second broadcast "hello". Everything else is sent
/// **unicast** straight to each peer's IP, learned from the packets it sends us:
/// Wi-Fi broadcast frames go out at the slowest rate with no retries, which made
/// audio choppy, and `255.255.255.255` on iOS can leave via the wrong interface.
///
/// Datagram layout (shared with the Android app):
///   0xA1, type, nameLen, name(utf8), body
///   type 0x03 = audio   body = hash(2, LE), seq(2, LE), PCM16 16 kHz mono
///   type 0x04 = control body = JSON
final class LanTransport {

    static let port: UInt16 = 47474
    static let typeAudio: UInt8 = 0x03
    static let typeControl: UInt8 = 0x04

    var onAudio: ((_ name: String, _ hash: UInt16, _ pcm: Data) -> Void)?
    var onControl: ((_ name: String, _ object: [String: Any]) -> Void)?

    private var fd: Int32 = -1
    private var header = Data()
    private var ownName = ""
    private var known: [String: (addr: sockaddr_in, seen: TimeInterval)] = [:]
    private var broadcasts: [sockaddr_in] = []
    private let lock = NSLock()

    func start(name: String) {
        stop()

        let descriptor = socket(AF_INET, SOCK_DGRAM, 0)
        guard descriptor >= 0 else { return }

        var on: Int32 = 1
        setsockopt(descriptor, SOL_SOCKET, SO_REUSEADDR, &on, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(descriptor, SOL_SOCKET, SO_REUSEPORT, &on, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(descriptor, SOL_SOCKET, SO_BROADCAST, &on, socklen_t(MemoryLayout<Int32>.size))

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = LanTransport.port.bigEndian
        address.sin_addr.s_addr = INADDR_ANY

        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0 else {
            close(descriptor)
            return
        }

        let nameBytes = Array(name.utf8.prefix(60))
        var head = Data([0xA1, 0x00, UInt8(nameBytes.count)])
        head.append(contentsOf: nameBytes)

        lock.lock()
        fd = descriptor
        header = head
        ownName = String(decoding: nameBytes, as: UTF8.self)
        known.removeAll()
        lock.unlock()

        let thread = Thread { [weak self] in self?.receiveLoop(descriptor) }
        thread.name = "intercom.lan.rx"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    func stop() {
        lock.lock()
        let descriptor = fd
        fd = -1
        lock.unlock()
        if descriptor >= 0 {
            shutdown(descriptor, SHUT_RDWR)
            close(descriptor)
        }
    }

    func sendAudio(hash: UInt16, sequence: UInt16, pcm: Data) {
        var body = Data(capacity: pcm.count + 4)
        body.append(UInt8(hash & 0xFF))
        body.append(UInt8(hash >> 8))
        body.append(UInt8(sequence & 0xFF))
        body.append(UInt8(sequence >> 8))
        body.append(pcm)
        send(type: LanTransport.typeAudio, body: body, discover: false)
    }

    /// `discover` also broadcasts, so devices we have not heard from yet can find us.
    func sendControl(_ payload: [String: Any], discover: Bool = false) {
        guard let json = try? JSONSerialization.data(withJSONObject: payload) else { return }
        send(type: LanTransport.typeControl, body: json, discover: discover)
    }

    private func send(type: UInt8, body: Data, discover: Bool) {
        if discover { refreshBroadcasts() }

        lock.lock()
        let descriptor = fd
        var packet = header
        let now = ProcessInfo.processInfo.systemUptime
        known = known.filter { now - $0.value.seen < 10 }
        var targets = known.values.map { $0.addr }
        if discover || targets.isEmpty { targets += broadcasts }
        lock.unlock()
        guard descriptor >= 0, packet.count > 3 else { return }

        packet[1] = type
        packet.append(body)

        packet.withUnsafeBytes { raw in
            for var target in targets {
                withUnsafePointer(to: &target) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        _ = sendto(descriptor, raw.baseAddress, packet.count, 0, $0,
                                   socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
            }
        }
    }

    /// Directed broadcast address of every active interface (hotspot bridge, Wi-Fi, ...)
    /// plus the limited broadcast as a fallback.
    private func refreshBroadcasts() {
        var found: [sockaddr_in] = []

        var list: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&list) == 0, let first = list {
            var cursor: UnsafeMutablePointer<ifaddrs>? = first
            while let item = cursor {
                let entry = item.pointee
                let flags = Int32(entry.ifa_flags)
                if (flags & IFF_UP) != 0, (flags & IFF_BROADCAST) != 0, (flags & IFF_LOOPBACK) == 0,
                   let addr = entry.ifa_addr, addr.pointee.sa_family == sa_family_t(AF_INET),
                   let dest = entry.ifa_dstaddr {
                    var target = dest.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee }
                    target.sin_port = LanTransport.port.bigEndian
                    found.append(target)
                }
                cursor = entry.ifa_next
            }
            freeifaddrs(first)
        }

        var limited = sockaddr_in()
        limited.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        limited.sin_family = sa_family_t(AF_INET)
        limited.sin_port = LanTransport.port.bigEndian
        limited.sin_addr.s_addr = INADDR_BROADCAST
        found.append(limited)

        lock.lock()
        broadcasts = found
        lock.unlock()
    }

    private func receiveLoop(_ descriptor: Int32) {
        var buffer = [UInt8](repeating: 0, count: 2048)

        while true {
            var from = sockaddr_in()
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let count = withUnsafeMutablePointer(to: &from) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    recvfrom(descriptor, &buffer, buffer.count, 0, $0, &length)
                }
            }
            if count < 0 {
                if errno == EINTR { continue }
                return
            }
            if count == 0 { return }
            handle(Array(buffer[0..<count]), from: from)
        }
    }

    private func handle(_ bytes: [UInt8], from: sockaddr_in) {
        guard bytes.count > 3, bytes[0] == 0xA1 else { return }
        let nameLength = Int(bytes[2])
        let bodyStart = 3 + nameLength
        guard bytes.count >= bodyStart else { return }

        let name = String(decoding: bytes[3..<bodyStart], as: UTF8.self)
        lock.lock()
        let mine = ownName
        lock.unlock()
        guard !name.isEmpty, name != mine else { return }

        // Remember where this peer lives so we can answer it directly.
        var address = from
        address.sin_port = LanTransport.port.bigEndian
        lock.lock()
        known[name] = (address, ProcessInfo.processInfo.systemUptime)
        lock.unlock()

        switch bytes[1] {
        case LanTransport.typeAudio:
            guard bytes.count > bodyStart + 4 else { return }
            let hash = UInt16(bytes[bodyStart]) | (UInt16(bytes[bodyStart + 1]) << 8)
            onAudio?(name, hash, Data(bytes[(bodyStart + 4)...]))
        case LanTransport.typeControl:
            let json = Data(bytes[bodyStart...])
            if let object = (try? JSONSerialization.jsonObject(with: json)) as? [String: Any] {
                onControl?(name, object)
            }
        default:
            break
        }
    }

    deinit { stop() }
}
