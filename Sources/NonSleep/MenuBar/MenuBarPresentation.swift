/// How the menu bar item shows its content. The raw values are what `menuStyle` holds in UserDefaults.
enum MenuBarPresentation: String, CaseIterable, Identifiable {
    case popover
    case menu

    static let storageKey = "menuStyle"

    var id: Self { self }

    var title: String {
        switch self {
        case .popover: "팝오버"
        case .menu: "메뉴"
        }
    }
}
