import Carbon.HIToolbox
import Foundation

enum BuiltinActionGroup: String, CaseIterable, Sendable {
    case desktop, browser, system, finder
    var titleKey: String { "action.\(rawValue)" }
    var commands: [BuiltinCommand] { BuiltinCommand.allCases.filter { $0.group == self } }
    var categories: [BuiltinCommandCategory] { BuiltinCommandCategory.allCases.filter { $0.group == self } }
}

enum BuiltinCommandCategory: String, CaseIterable, Identifiable, Sendable {
    case desktopSpaces, desktopSurface
    case browserNavigation, browserTabs
    case systemPower, systemSleep, systemAppearance, systemCleanup
    case finderItems, finderLocations, finderSharing, finderPaths

    var id: String { rawValue }
    var displayKey: String { "builtin.category.\(rawValue)" }

    var group: BuiltinActionGroup {
        switch self {
        case .desktopSpaces, .desktopSurface: return .desktop
        case .browserNavigation, .browserTabs: return .browser
        case .systemPower, .systemSleep, .systemAppearance, .systemCleanup: return .system
        case .finderItems, .finderLocations, .finderSharing, .finderPaths: return .finder
        }
    }

    var commands: [BuiltinCommand] {
        switch self {
        case .desktopSpaces:
            return [.missionControl, .applicationWindows, .spaceLeft, .spaceRight]
        case .desktopSurface:
            return [.showDesktop, .toggleDock, .showDesktopFiles, .hideDesktopFiles]
        case .browserNavigation:
            return [.browserBack, .browserForward, .browserTop, .browserBottom]
        case .browserTabs:
            return [.browserNewTab, .browserCloseTab, .browserPreviousTab, .browserNextTab]
        case .systemPower:
            return [.shutDown, .restart, .sleep, .lockScreen, .startScreenSaver]
        case .systemSleep:
            return [.stayAwake, .allowSleep]
        case .systemAppearance:
            return [.darkMode, .lightMode, .randomWallpaper]
        case .systemCleanup:
            return [.emptyTrash]
        case .finderItems:
            return [.finderNewWindow, .finderNewFolder, .finderParent, .finderOpenSelection]
        case .finderLocations:
            return [.finderRoot, .finderDownloads, .finderApplications, .finderRecents,
                    .finderHome, .finderDocuments]
        case .finderSharing:
            return [.finderAirDrop, .finderICloud, .finderNetwork]
        case .finderPaths:
            return [.finderGoToFolder, .finderOpenFolder, .finderConnectToServer,
                    .finderSelectionAsWallpaper]
        }
    }
}

enum BuiltinCommand: String, Codable, CaseIterable, Identifiable, Sendable {
    case missionControl, applicationWindows, spaceLeft, spaceRight
    case showDesktop, toggleDock, showDesktopFiles, hideDesktopFiles
    case browserBack, browserForward, browserTop, browserBottom
    case browserNewTab, browserCloseTab, browserPreviousTab, browserNextTab
    case shutDown, restart, sleep, lockScreen, startScreenSaver
    case darkMode, lightMode, emptyTrash, stayAwake, allowSleep, randomWallpaper
    case finderNewWindow, finderNewFolder, finderParent, finderOpenSelection
    case finderOpenFolder
    case finderAirDrop, finderRoot, finderDownloads, finderApplications, finderRecents
    case finderHome, finderDocuments, finderICloud, finderNetwork
    case finderGoToFolder, finderConnectToServer, finderSelectionAsWallpaper

    var id: String { rawValue }
    var displayKey: String { "builtin.\(rawValue)" }
    var group: BuiltinActionGroup {
        switch self {
        case .missionControl, .applicationWindows, .spaceLeft, .spaceRight,
             .showDesktop, .toggleDock, .showDesktopFiles, .hideDesktopFiles: return .desktop
        case .browserBack, .browserForward, .browserTop, .browserBottom,
             .browserNewTab, .browserCloseTab, .browserPreviousTab, .browserNextTab: return .browser
        case .shutDown, .restart, .sleep, .lockScreen, .startScreenSaver,
             .darkMode, .lightMode, .emptyTrash, .stayAwake, .allowSleep, .randomWallpaper: return .system
        default: return .finder
        }
    }
    var category: BuiltinCommandCategory {
        switch self {
        case .missionControl, .applicationWindows, .spaceLeft, .spaceRight: return .desktopSpaces
        case .showDesktop, .toggleDock, .showDesktopFiles, .hideDesktopFiles: return .desktopSurface
        case .browserBack, .browserForward, .browserTop, .browserBottom: return .browserNavigation
        case .browserNewTab, .browserCloseTab, .browserPreviousTab, .browserNextTab: return .browserTabs
        case .shutDown, .restart, .sleep, .lockScreen, .startScreenSaver: return .systemPower
        case .stayAwake, .allowSleep: return .systemSleep
        case .darkMode, .lightMode, .randomWallpaper: return .systemAppearance
        case .emptyTrash: return .systemCleanup
        case .finderNewWindow, .finderNewFolder, .finderParent, .finderOpenSelection: return .finderItems
        case .finderRoot, .finderDownloads, .finderApplications, .finderRecents,
             .finderHome, .finderDocuments: return .finderLocations
        case .finderAirDrop, .finderICloud, .finderNetwork: return .finderSharing
        case .finderGoToFolder, .finderOpenFolder, .finderConnectToServer,
             .finderSelectionAsWallpaper: return .finderPaths
        }
    }
    var legacySystemCommand: SystemCommand? {
        switch self {
        case .missionControl: return .missionControl
        case .applicationWindows: return .applicationWindows
        case .spaceLeft: return .spaceLeft
        case .spaceRight: return .spaceRight
        default: return nil
        }
    }
    static func from(_ command: SystemCommand) -> Self {
        // These names intentionally match the persisted, existing system commands.
        Self(rawValue: command.rawValue)!
    }
    var browserChord: ShortcutChord? {
        let key: Int
        let modifiers: [ShortcutModifier]
        switch self {
        case .browserBack: key = kVK_ANSI_LeftBracket; modifiers = [.command]
        case .browserForward: key = kVK_ANSI_RightBracket; modifiers = [.command]
        case .browserTop: key = kVK_UpArrow; modifiers = [.command]
        case .browserBottom: key = kVK_DownArrow; modifiers = [.command]
        case .browserNewTab: key = kVK_ANSI_T; modifiers = [.command]
        case .browserCloseTab: key = kVK_ANSI_W; modifiers = [.command]
        case .browserPreviousTab: key = kVK_Tab; modifiers = [.control, .shift]
        case .browserNextTab: key = kVK_Tab; modifiers = [.control]
        default: return nil
        }
        return ShortcutChord(modifiers: modifiers, keyCode: UInt16(key))
    }
    var requiresConfirmation: Bool { [.shutDown, .restart, .emptyTrash].contains(self) }
}

struct BuiltinAction: Codable, Equatable, Sendable {
    var command: BuiltinCommand
    /// User-selected directory; no arbitrary shell or script source is persisted.
    var wallpaperDirectory: String?
    /// Folder opened in Finder by `.finderOpenFolder`.
    var folderPath: String?

    init(
        command: BuiltinCommand,
        wallpaperDirectory: String? = nil,
        folderPath: String? = nil
    ) {
        self.command = command
        self.wallpaperDirectory = wallpaperDirectory
        self.folderPath = folderPath
    }

    var gestureAction: GestureAction {
        if let command = command.legacySystemCommand {
            return .system(SystemAction(command: command))
        }
        return .builtin(self)
    }

    static let supportedBrowsers: Set<String> = [
        "com.apple.Safari", "com.apple.SafariTechnologyPreview", "com.google.Chrome",
        "com.google.Chrome.beta", "com.google.Chrome.dev", "com.google.Chrome.canary",
        "com.microsoft.edgemac", "org.mozilla.firefox", "org.mozilla.firefoxdeveloperedition",
        "com.brave.Browser", "com.brave.Browser.beta", "company.thebrowser.Browser",
        "com.vivaldi.Vivaldi", "com.operasoftware.Opera", "com.kagi.kagimacOS", "app.zen-browser.zen",
    ]
}
