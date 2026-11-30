import Darwin
import Foundation

/// Cross-platform transport: plain UDP broadcast on the local network
/// (Wi-Fi, Personal Hotspot, or an Android hotspot). This is what lets the iOS app
/// talk to the Android app, since MultipeerConnectivity is Apple-only.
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
        send(type: LanTransport.typeAudio, body: body)
    }

    func sendControl(_ payload: [String: Any]) {
        guard let json = try? JSONSerialization.data(withJSONObject: payload) else { return }
        send(type: LanTransport.typeControl, body: json)
    }

    private func send(type: UInt8, body: Data) {
        lock.lock()
        let descriptor = fd
        var packet = header
        lock.unlock()
        guard descriptor >= 0, packet.count > 3 else { return }

        packet[1] = type
        packet.append(body)

        var target = sockaddr_in()
        target.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        target.sin_family = sa_family_t(AF_INET)
        target.sin_port = LanTransport.port.bigEndian
        target.sin_addr.s_addr = INADDR_BROADCAST

        packet.withUnsafeBytes { raw in
            withUnsafePointer(to: &target) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    _ = sendto(descriptor, raw.baseAddress, packet.count, 0, $0,
                               socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
    }

    private func receiveLoop(_ descriptor: Int32) {
        var buffer = [UInt8](repeating: 0, count: 2048)

        while true {
            let count = recv(descriptor, &buffer, buffer.count, 0)
            if count < 0 {
                if errno == EINTR { continue }
                return
            }
            if count == 0 { return }
            handle(Array(buffer[0..<count]))
        }
    }

    private func handle(_ bytes: [UInt8]) {
        guard bytes.count > 3, bytes[0] == 0xA1 else { return }
        let nameLength = Int(bytes[2])
        let bodyStart = 3 + nameLength
        guard bytes.count >= bodyStart else { return }

        let name = String(decoding: bytes[3..<bodyStart], as: UTF8.self)
        lock.lock()
        let mine = ownName
        lock.unlock()
        guard !name.isEmpty, name != mine else { return }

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
