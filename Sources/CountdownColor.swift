import SwiftUI

enum CountdownColor: String, CaseIterable, Codable {
    case cobalt, sky, cyan, teal, emerald, leaf, olive, indigo, violet, lavender
    case amber, marigold, burntOrange, coral, crimson, rose, plum, bronze, slate, graphite

    private var palette: (english: String, persian: String, rgb: UInt32) {
        switch self {
        case .cobalt: ("Cobalt blue","آبی کبالت",0x007AFF)
        case .sky: ("Sky blue","آبی آسمانی",0x339CFF)
        case .cyan: ("Cyan","فیروزه‌ای روشن",0x00A7D1)
        case .teal: ("Teal","سبزآبی",0x008577)
        case .emerald: ("Emerald","زمردی",0x008F5D)
        case .leaf: ("Leaf green","سبز برگی",0x54852C)
        case .olive: ("Lime olive","زیتونی روشن",0x788400)
        case .indigo: ("Indigo","نیلی",0x4A55D4)
        case .violet: ("Violet","بنفش",0x7846D0)
        case .lavender: ("Lavender","اسطوخودوسی",0x9C65D5)
        case .amber: ("Amber","کهربایی",0xBC7C00)
        case .marigold: ("Marigold","زرد طلایی",0xAF8C00)
        case .burntOrange: ("Burnt orange","نارنجی سوخته",0xCA5900)
        case .coral: ("Coral","مرجانی",0xCF5149)
        case .crimson: ("Crimson","قرمز سیر",0xC33452)
        case .rose: ("Rose","صورتی گل‌رز",0xB84578)
        case .plum: ("Plum","آلویی",0x8B438E)
        case .bronze: ("Bronze","برنزی",0x99613A)
        case .slate: ("Slate","خاکستری آبی",0x516880)
        case .graphite: ("Graphite","گرافیتی",0x40454C)
        }
    }

    func title(persian: Bool) -> String { persian ? palette.persian : palette.english }

    func color(in scheme: ColorScheme, forText: Bool = false) -> Color {
        if self == .cobalt { return .blue }
        let rgb = palette.rgb
        let lift = scheme == .dark ? 0.40 : 0.0
        let scale = scheme == .light && forText ? 0.68 : (1 - lift)
        func channel(_ shift: UInt32) -> Double {
            Double((rgb >> shift) & 0xFF) / 255 * scale + lift
        }
        return Color(.sRGB,red:channel(16),green:channel(8),blue:channel(0))
    }
}
