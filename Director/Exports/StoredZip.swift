import Foundation

enum StoredZip {
    struct Entry: Sendable {
        let name: String
        let url: URL
    }
    static func crc32(_ data: Data) -> UInt32 {
        var value: UInt32 = 0xffff_ffff
        for byte in data { value = update(value, byte) }
        return value ^ 0xffff_ffff
    }
    private static func update(_ value: UInt32, _ byte: UInt8) -> UInt32 {
        var c = value ^ UInt32(byte)
        for _ in 0..<8 { c = (c >> 1) ^ ((c & 1 != 0) ? 0xedb8_8320 : 0) }
        return c
    }
    static func write(_ entries: [Entry], to url: URL) throws {
        guard entries.count <= 65535 else { throw CocoaError(.fileWriteOutOfSpace) }
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let output = try FileHandle(forWritingTo: url)
        defer { try? output.close() }
        var central = Data()
        var offset: UInt32 = 0
        for entry in entries {
            guard !entry.name.contains("/"), !entry.name.contains(".."), let name = entry.name.data(using: .utf8),
                name.count < 65536
            else { throw CocoaError(.fileReadInvalidFileName) }
            let input = try FileHandle(forReadingFrom: entry.url)
            defer { try? input.close() }
            var crc: UInt32 = 0xffff_ffff
            var size: UInt64 = 0
            while let chunk = try input.read(upToCount: 65536), !chunk.isEmpty {
                size += UInt64(chunk.count)
                for byte in chunk { crc = update(crc, byte) }
            }
            guard size < UInt64(UInt32.max), UInt64(offset) + size + UInt64(name.count) + 30 < UInt64(UInt32.max) else {
                throw CocoaError(.fileWriteOutOfSpace)
            }
            crc ^= 0xffff_ffff
            let count = UInt32(size)
            var header = Data()
            header.le32(0x0403_4b50)
            header.le16(20)
            header.le16(0x0800)
            header.le16(0)
            header.le16(0)
            header.le16(33)
            header.le32(crc)
            header.le32(count)
            header.le32(count)
            header.le16(UInt16(name.count))
            header.le16(0)
            header.append(name)
            try output.write(contentsOf: header)
            try input.seek(toOffset: 0)
            while let chunk = try input.read(upToCount: 65536), !chunk.isEmpty { try output.write(contentsOf: chunk) }
            central.le32(0x0201_4b50)
            central.le16(20)
            central.le16(20)
            central.le16(0x0800)
            central.le16(0)
            central.le16(0)
            central.le16(33)
            central.le32(crc)
            central.le32(count)
            central.le32(count)
            central.le16(UInt16(name.count))
            central.le16(0)
            central.le16(0)
            central.le16(0)
            central.le16(0)
            central.le32(0)
            central.le32(offset)
            central.append(name)
            offset += UInt32(header.count) + count
        }
        try output.write(contentsOf: central)
        var end = Data()
        end.le32(0x0605_4b50)
        end.le16(0)
        end.le16(0)
        end.le16(UInt16(entries.count))
        end.le16(UInt16(entries.count))
        end.le32(UInt32(central.count))
        end.le32(offset)
        end.le16(0)
        try output.write(contentsOf: end)
    }
}
extension Data {
    fileprivate mutating func le16(_ value: UInt16) {
        var n = value.littleEndian
        Swift.withUnsafeBytes(of: &n) { append(contentsOf: $0) }
    }
    fileprivate mutating func le32(_ value: UInt32) {
        var n = value.littleEndian
        Swift.withUnsafeBytes(of: &n) { append(contentsOf: $0) }
    }
}
