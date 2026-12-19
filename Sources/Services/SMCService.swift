import Foundation
import IOKit

/// 免特权读取 AppleSMC 传感器数值。
/// AppleSMC 用户客户端 selector = 2，请求/响应均为 80 字节结构：
/// key@0x00, keyInfo.dataSize@0x1c, keyInfo.dataType@0x20, keyInfo.attributes@0x24,
/// result@0x28, command@0x2a, payload@0x30。
/// command: 5 = 读字节, 9 = 读键信息。
final class SMCService {
    struct KeyInfo {
        let dataSize: Int
        let dataType: String
        let attributes: UInt8
    }

    private static let structSize = 80
    private static let commandReadBytes: UInt8 = 5
    private static let commandReadKeyInfo: UInt8 = 9
    private static let smcSelector: UInt32 = 2

    private var connection: io_connect_t = 0
    private var isOpen = false
    private let lock = NSLock()

    init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        var conn: io_connect_t = 0
        let result = IOServiceOpen(service, mach_task_self_, 0, &conn)
        guard result == kIOReturnSuccess else { return nil }
        connection = conn
        isOpen = true
    }

    deinit {
        if isOpen {
            IOServiceClose(connection)
        }
    }

    func readNumber(_ key: String) -> Double? {
        lock.lock()
        defer { lock.unlock() }
        guard isOpen, let (info, bytes) = unlockedRead(key) else { return nil }
        return Self.decodeNumber(info: info, bytes: bytes)
    }

    func readUInt8(_ key: String) -> UInt8? {
        guard let value = readNumber(key) else { return nil }
        return UInt8(clamping: Int(value.rounded()))
    }

    private func unlockedKeyInfo(_ key: String) -> KeyInfo? {
        var input = [UInt8](repeating: 0, count: Self.structSize)
        var output = [UInt8](repeating: 0, count: Self.structSize)
        Self.writeUInt32LE(&input, 0, Self.fourCC(key))
        input[42] = Self.commandReadKeyInfo
        var outputSize = Self.structSize
        let result = IOConnectCallStructMethod(connection, Self.smcSelector, &input, Self.structSize, &output, &outputSize)
        guard result == kIOReturnSuccess, output[40] == 0 else { return nil }
        let size = Int(Self.readUInt32LE(output, 28))
        let type = Self.typeString(Self.readUInt32LE(output, 32))
        return KeyInfo(dataSize: size, dataType: type, attributes: output[36])
    }

    private func unlockedRead(_ key: String) -> (KeyInfo, [UInt8])? {
        guard let info = unlockedKeyInfo(key), info.dataSize > 0, info.dataSize <= 32 else { return nil }
        var input = [UInt8](repeating: 0, count: Self.structSize)
        var output = [UInt8](repeating: 0, count: Self.structSize)
        Self.writeUInt32LE(&input, 0, Self.fourCC(key))
        Self.writeUInt32LE(&input, 28, UInt32(info.dataSize))
        Self.writeUInt32LE(&input, 32, Self.fourCC(info.dataType))
        input[36] = info.attributes
        input[42] = Self.commandReadBytes
        var outputSize = Self.structSize
        let result = IOConnectCallStructMethod(connection, Self.smcSelector, &input, Self.structSize, &output, &outputSize)
        guard result == kIOReturnSuccess, output[40] == 0 else { return nil }
        let start = 48
        let end = min(Self.structSize, start + info.dataSize)
        guard end > start else { return nil }
        return (info, Array(output[start..<end]))
    }

    private static func decodeNumber(info: KeyInfo, bytes: [UInt8]) -> Double? {
        switch info.dataType {
        case "flt ":
            guard bytes.count >= 4 else { return nil }
            let bits = readUInt32LE(bytes, 0)
            let value = Float(bitPattern: bits)
            return value.isFinite ? Double(value) : nil
        case "fpe2":
            guard bytes.count >= 2 else { return nil }
            return Double((Int(bytes[0]) << 8) | Int(bytes[1])) / 4.0
        case "sp78":
            guard bytes.count >= 2 else { return nil }
            let raw = Int16(bitPattern: (UInt16(bytes[0]) << 8) | UInt16(bytes[1]))
            return Double(raw) / 256.0
        case "ui8 ":
            return bytes.first.map { Double($0) }
        case "ui16":
            guard bytes.count >= 2 else { return nil }
            return Double((UInt16(bytes[0]) << 8) | UInt16(bytes[1]))
        case "ui32":
            guard bytes.count >= 4 else { return nil }
            return Double((UInt32(bytes[0]) << 24) | (UInt32(bytes[1]) << 16) | (UInt32(bytes[2]) << 8) | UInt32(bytes[3]))
        case "flag":
            return (bytes.first ?? 0) != 0 ? 1.0 : 0.0
        default:
            return nil
        }
    }

    private static func fourCC(_ key: String) -> UInt32 {
        var result: UInt32 = 0
        for byte in key.utf8.prefix(4) {
            result = (result << 8) | UInt32(byte)
        }
        return result
    }

    private static func typeString(_ value: UInt32) -> String {
        let bytes: [UInt8] = [
            UInt8((value >> 24) & 0xff),
            UInt8((value >> 16) & 0xff),
            UInt8((value >> 8) & 0xff),
            UInt8(value & 0xff)
        ]
        return String(bytes: bytes, encoding: .ascii) ?? ""
    }

    private static func readUInt32LE(_ array: [UInt8], _ offset: Int) -> UInt32 {
        guard offset + 4 <= array.count else { return 0 }
        return UInt32(array[offset])
            | (UInt32(array[offset + 1]) << 8)
            | (UInt32(array[offset + 2]) << 16)
            | (UInt32(array[offset + 3]) << 24)
    }

    private static func writeUInt32LE(_ array: inout [UInt8], _ offset: Int, _ value: UInt32) {
        guard offset + 4 <= array.count else { return }
        array[offset] = UInt8(value & 0xff)
        array[offset + 1] = UInt8((value >> 8) & 0xff)
        array[offset + 2] = UInt8((value >> 16) & 0xff)
        array[offset + 3] = UInt8((value >> 24) & 0xff)
    }
}
