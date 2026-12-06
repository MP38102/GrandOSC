import Foundation

/// Import eines Fixtures im Format der Open Fixture Library (JSON). Es wird ein Modus gewaehlt.
/// GDTF (ZIP mit XML) ist nicht umgesetzt. Nur gegen selbst geschriebene Beispiele getestet, nicht gegen echte OFL-Dateien.
public enum OFLImport {
    public enum ImportError: Error, Equatable { case invalidJSON, noMode, modeNotFound(String) }

    public static func profile(from data: Data, manufacturer: String = "OFL", mode: String? = nil) throws -> FixtureProfile {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ImportError.invalidJSON }
        let name = root["name"] as? String ?? "Fixture"
        let available = root["availableChannels"] as? [String: [String: Any]] ?? [:]
        guard let modes = root["modes"] as? [[String: Any]], !modes.isEmpty else { throw ImportError.noMode }
        let chosen: [String: Any]
        if let mode {
            guard let m = modes.first(where: { ($0["name"] as? String) == mode }) else { throw ImportError.modeNotFound(mode) }
            chosen = m
        } else { chosen = modes[0] }
        let modeName = chosen["name"] as? String ?? "Modus"
        var fineOf: [String: ChannelFunction] = [:]
        for (key, def) in available {
            let fn = function(key: key, def: def)
            for alias in def["fineChannelAliases"] as? [String] ?? [] {
                fineOf[alias] = fn == .pan ? .panFine : fn == .tilt ? .tiltFine : .generic
            }
        }
        var channels: [FixtureChannel] = []
        for entry in chosen["channels"] as? [Any] ?? [] {
            guard let key = entry as? String else { channels.append(FixtureChannel(.generic)); continue }
            if let f = fineOf[key] { channels.append(FixtureChannel(f)); continue }
            channels.append(FixtureChannel(function(key: key, def: available[key] ?? [:])))
        }
        let id = "ofl.\(manufacturer).\(name).\(modeName)".lowercased().replacingOccurrences(of: " ", with: "-")
        return FixtureProfile(id: id, manufacturer: manufacturer, name: "\(name) (\(modeName))", channels: channels)
    }

    static func function(key: String, def: [String: Any]) -> ChannelFunction {
        let caps = (def["capability"] as? [String: Any]).map { [$0] } ?? (def["capabilities"] as? [[String: Any]] ?? [])
        let type = caps.first?["type"] as? String ?? ""
        let lower = key.lowercased()
        switch type {
        case "Intensity": return .dimmer
        case "ColorIntensity":
            switch caps.first?["color"] as? String ?? "" {
            case "Red": return .red
            case "Green": return .green
            case "Blue": return .blue
            case "White": return .white
            case "Amber": return .amber
            case "UV": return .uv
            default: return .generic
            }
        case "Pan": return .pan
        case "Tilt": return .tilt
        case "ShutterStrobe", "Strobe": return .strobe
        case "WheelSlot", "WheelRotation": return lower.contains("gobo") ? .gobo : .colorWheel
        case "Zoom": return .zoom
        case "Focus": return .focus
        case "Speed", "PanTiltSpeed": return .speed
        case "NoFunction", "Maintenance": return .control
        default: return .generic
        }
    }
}
