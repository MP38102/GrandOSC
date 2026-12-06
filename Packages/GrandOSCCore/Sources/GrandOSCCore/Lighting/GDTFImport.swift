import Foundation
#if canImport(Compression)
import Compression
#endif

/// Minimaler ZIP-Leser (gespeichert und Deflate) fuer GDTF-Dateien.
public enum ZipReader {
    public enum ZipError: Error, Equatable { case notAZip, unsupported(Int), corrupt, missing(String) }

    public static func entries(_ data: Data) throws -> [String: (method: Int, compressed: Range<Int>, size: Int)] {
        let b = [UInt8](data)
        func u16(_ o: Int) -> Int { Int(b[o]) | Int(b[o + 1]) << 8 }
        func u32(_ o: Int) -> Int { u16(o) | u16(o + 2) << 16 }
        guard b.count >= 22 else { throw ZipError.notAZip }
        var eocd = -1
        var i = b.count - 22
        while i >= max(0, b.count - 22 - 65_535) {
            if u32(i) == 0x0605_4B50 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { throw ZipError.notAZip }
        let count = u16(eocd + 10)
        var p = u32(eocd + 16)
        var out: [String: (Int, Range<Int>, Int)] = [:]
        for _ in 0..<count {
            guard p + 46 <= b.count, u32(p) == 0x0201_4B50 else { throw ZipError.corrupt }
            let method = u16(p + 10), csize = u32(p + 20), usize = u32(p + 24)
            let nl = u16(p + 28), el = u16(p + 30), cl = u16(p + 32), lo = u32(p + 42)
            guard p + 46 + nl <= b.count, lo + 30 <= b.count, u32(lo) == 0x0403_4B50 else { throw ZipError.corrupt }
            let name = String(decoding: b[(p + 46)..<(p + 46 + nl)], as: UTF8.self)
            let start = lo + 30 + u16(lo + 26) + u16(lo + 28)
            guard start + csize <= b.count else { throw ZipError.corrupt }
            out[name] = (method, start..<(start + csize), usize)
            p += 46 + nl + el + cl
        }
        return out
    }

    public static func read(_ data: Data, name: String) throws -> Data {
        let e = try entries(data)
        guard let item = e[name] else { throw ZipError.missing(name) }
        let raw = data.subdata(in: item.compressed)
        switch item.method {
        case 0: return raw
        case 8:
            #if canImport(Compression)
            var dst = [UInt8](repeating: 0, count: max(item.size, 1))
            let n = raw.withUnsafeBytes { src -> Int in
                dst.withUnsafeMutableBytes { d in
                    compression_decode_buffer(d.bindMemory(to: UInt8.self).baseAddress!, d.count, src.bindMemory(to: UInt8.self).baseAddress!, src.count, nil, COMPRESSION_ZLIB)
                }
            }
            guard n == item.size else { throw ZipError.corrupt }
            return Data(dst.prefix(n))
            #else
            throw ZipError.unsupported(8)
            #endif
        default: throw ZipError.unsupported(item.method)
        }
    }
}

/// Import von GDTF (ZIP mit description.xml). Gelesen werden nur Name, Hersteller, Modi und Kanaele mit Attribut und Offset.
/// Nur gegen selbst gebaute Beispiele getestet, nicht gegen echte GDTF-Dateien.
public enum GDTFImport {
    public enum ImportError: Error, Equatable { case noDescription, noModes, invalidXML }

    public static func profiles(fromGDTF data: Data) throws -> [FixtureProfile] {
        let xml: Data
        do { xml = try ZipReader.read(data, name: "description.xml") } catch { throw ImportError.noDescription }
        return try profiles(fromXML: xml)
    }

    public static func profiles(fromXML xml: Data) throws -> [FixtureProfile] {
        let p = Parser()
        let parser = XMLParser(data: xml)
        parser.delegate = p
        guard parser.parse() else { throw ImportError.invalidXML }
        guard !p.modes.isEmpty else { throw ImportError.noModes }
        return p.modes.map { mode in
            var channels: [FixtureChannel] = []
            let size = mode.channels.flatMap(\.offsets).max() ?? 0
            channels = Array(repeating: FixtureChannel(.generic), count: size)
            for c in mode.channels {
                let fn = function(c.attribute)
                for (i, off) in c.offsets.enumerated() where off >= 1 && off <= size {
                    let f: ChannelFunction = i == 0 ? fn : (fn == .pan ? .panFine : fn == .tilt ? .tiltFine : .generic)
                    channels[off - 1] = FixtureChannel(f)
                }
            }
            let id = "gdtf.\(p.manufacturer).\(p.name).\(mode.name)".lowercased().replacingOccurrences(of: " ", with: "-")
            return FixtureProfile(id: id, manufacturer: p.manufacturer, name: "\(p.name) (\(mode.name))", channels: channels)
        }
    }

    static func function(_ a: String) -> ChannelFunction {
        switch a {
        case "Dimmer": return .dimmer
        case "Pan": return .pan
        case "Tilt": return .tilt
        case "ColorAdd_R", "ColorRGB_Red": return .red
        case "ColorAdd_G", "ColorRGB_Green": return .green
        case "ColorAdd_B", "ColorRGB_Blue": return .blue
        case "ColorAdd_W", "ColorRGB_White": return .white
        case "ColorAdd_A", "ColorRGB_Amber": return .amber
        case "ColorAdd_UV", "UV": return .uv
        case "Control": return .control
        default:
            if a.hasPrefix("Shutter") || a.hasPrefix("Strobe") { return .strobe }
            if a.hasPrefix("Gobo") { return .gobo }
            if a.hasPrefix("Color") { return .colorWheel }
            if a.hasPrefix("Zoom") { return .zoom }
            if a.hasPrefix("Focus") { return .focus }
            if a.contains("Speed") || a.hasSuffix("Rotate") { return .speed }
            return .generic
        }
    }

    private struct Chan { var offsets: [Int]; var attribute: String }
    private struct Mode { var name: String; var channels: [Chan] }

    private final class Parser: NSObject, XMLParserDelegate {
        var name = "Fixture", manufacturer = "GDTF"
        var modes: [Mode] = []
        private var current: Mode?
        private var offsets: [Int]?
        private var attribute: String?

        func parser(_ parser: XMLParser, didStartElement el: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
            switch el {
            case "FixtureType":
                name = a["Name"] ?? name
                manufacturer = a["Manufacturer"] ?? manufacturer
            case "DMXMode": current = Mode(name: a["Name"] ?? "Modus", channels: [])
            case "DMXChannel":
                offsets = (a["Offset"] ?? "").split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
                attribute = nil
            case "LogicalChannel": if attribute == nil { attribute = a["Attribute"] }
            default: break
            }
        }

        func parser(_ parser: XMLParser, didEndElement el: String, namespaceURI: String?, qualifiedName: String?) {
            switch el {
            case "DMXChannel":
                if let o = offsets, !o.isEmpty { current?.channels.append(Chan(offsets: o, attribute: attribute ?? "")) }
                offsets = nil
            case "DMXMode":
                if let m = current { modes.append(m) }
                current = nil
            default: break
            }
        }
    }
}
