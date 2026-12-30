import SwiftUI

enum Theme: String, CaseIterable, Identifiable, Codable {
    case pred, pblue, pgreen, porange, pcream, pyellow, plavender, seafoam, rose, mint, teal, cyan, sky, indigo, violet, magenta, peach, lime, amber, slate, sand, cocoa, ocean, berry

    var hex: String {
        switch self {
        case .pred: return "#FF9988"
        case .pblue: return "#CCE7FD"
        case .pgreen: return "#CAFCB3"
        case .porange: return "#FBDE9A"
        case .pcream: return "#FEF6E4"
        case .pyellow: return "#FDEC96"
        case .plavender: return "#D1D1F6"
        case .seafoam: return "#CBEAE5"
        case .rose: return "#F5B5C8"
        case .mint: return "#A8E6CF"
        case .teal: return "#8ED6C7"
        case .cyan: return "#9EDFE8"
        case .sky: return "#ADCFF2"
        case .indigo: return "#BBBDF0"
        case .violet: return "#D4B5F1"
        case .magenta: return "#E5A8D5"
        case .peach: return "#FFD1B3"
        case .lime: return "#D4EB9C"
        case .amber: return "#F6D18B"
        case .slate: return "#BDC9D5"
        case .sand: return "#E2D4B5"
        case .cocoa: return "#CDB3A2"
        case .ocean: return "#82BED2"
        case .berry: return "#C28DA8"
        }
    }
    var mainColor: Color {
        let value = UInt32(hex.dropFirst(), radix: 16)!
        return Color(red: Double((value >> 16) & 255) / 255,
                     green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }
    var name: String {
        switch self {
        case .pred: return "Coral"
        case .pblue: return "Blue"
        case .pgreen: return "Green"
        case .porange: return "Orange"
        case .pcream: return "Cream"
        case .pyellow: return "Yellow"
        case .plavender: return "Lavender"
        case .seafoam: return "Seafoam"
        case .rose: return "Rose"
        case .mint: return "Mint"
        case .teal: return "Teal"
        case .cyan: return "Cyan"
        case .sky: return "Sky"
        case .indigo: return "Indigo"
        case .violet: return "Violet"
        case .magenta: return "Magenta"
        case .peach: return "Peach"
        case .lime: return "Lime"
        case .amber: return "Amber"
        case .slate: return "Slate"
        case .sand: return "Sand"
        case .cocoa: return "Cocoa"
        case .ocean: return "Ocean"
        case .berry: return "Berry"
        }
    }
    var id: String { rawValue }
    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = Theme(rawValue: value) ?? .porange
    }
}

extension Theme {
    static func settingsSurface(dark: Bool) -> Color {
        dark ? Color(white: 0.20) : Theme.seafoam.mainColor
    }
}

extension CategoryAppearance {
    var color: Color {
        let value = UInt32(hex.dropFirst(), radix: 16)!
        return Color(red: Double((value >> 16) & 255) / 255,
                     green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }
    var foregroundColor: Color { prefersLightText ? .white : .black }
}
