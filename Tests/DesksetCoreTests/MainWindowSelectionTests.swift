import XCTest
@testable import DesksetCore

final class SettingsSectionTests: XCTestCase {
    func testSidebarOrder() {
        XCTAssertEqual(SettingsSection.allCases, [.general, .displays, .data, .permissions, .updates, .about])
    }

    func testEverySectionHasADistinctSymbol() {
        let symbols = SettingsSection.allCases.map(\.symbolName)
        XCTAssertFalse(symbols.contains(""))
        XCTAssertEqual(Set(symbols).count, symbols.count)
    }

    func testEverySectionHasKeywordsIncludingItsOwnName() {
        for section in SettingsSection.allCases {
            XCTAssertFalse(section.searchKeywords.isEmpty, "\(section)")
            XCTAssertTrue(
                SidebarSearch.matches(section.rawValue, fields: section.searchKeywords),
                "\(section) can't be found by its own name"
            )
        }
    }
}

final class SidebarDestinationTests: XCTestCase {
    private let id = UUID(uuidString: "E621E1F8-C36C-495A-93FC-0C247A3E6E5F")!

    func testStorageValueRoundTrips() {
        let all: [SidebarDestination] = [.layout(id)] + SettingsSection.allCases.map(SidebarDestination.settings)
        for destination in all {
            XCTAssertEqual(SidebarDestination(storageValue: destination.storageValue), destination)
        }
        XCTAssertEqual(SidebarDestination.layout(id).storageValue, "layout:E621E1F8-C36C-495A-93FC-0C247A3E6E5F")
        XCTAssertEqual(SidebarDestination.settings(.data).storageValue, "settings:data")
    }

    func testInvalidStorageValuesAreIgnored() {
        XCTAssertNil(SidebarDestination(storageValue: nil))
        XCTAssertNil(SidebarDestination(storageValue: ""))
        XCTAssertNil(SidebarDestination(storageValue: "general"))
        XCTAssertNil(SidebarDestination(storageValue: "settings:advanced"))
        XCTAssertNil(SidebarDestination(storageValue: "layout:not-a-uuid"))
        XCTAssertNil(SidebarDestination(storageValue: "window:general"))
    }

    func testAccessors() {
        XCTAssertEqual(SidebarDestination.layout(id).layoutID, id)
        XCTAssertNil(SidebarDestination.layout(id).settingsSection)
        XCTAssertEqual(SidebarDestination.settings(.updates).settingsSection, .updates)
        XCTAssertNil(SidebarDestination.settings(.updates).layoutID)
    }
}

final class MainWindowRouteTests: XCTestCase {
    func testURLHosts() {
        XCTAssertEqual(MainWindowRoute(urlHost: nil), .layouts)
        XCTAssertEqual(MainWindowRoute(urlHost: "open"), .layouts)
        XCTAssertEqual(MainWindowRoute(urlHost: "settings"), .settings)
        XCTAssertEqual(MainWindowRoute(urlHost: "about"), .section(.about))
        for host in ["apply", "apply-matching", "undo", "save", "onboarding", "unknown"] {
            XCTAssertNil(MainWindowRoute(urlHost: host), host)
        }
    }

    func testDebugArgument() {
        for section in SettingsSection.allCases {
            XCTAssertEqual(MainWindowRoute(debugArgument: section.rawValue), .section(section))
        }
        XCTAssertEqual(MainWindowRoute(debugArgument: " Permissions "), .section(.permissions))
        XCTAssertEqual(MainWindowRoute(debugArgument: "layout:0"), .layoutAt(0))
        XCTAssertEqual(MainWindowRoute(debugArgument: "layout:3"), .layoutAt(3))
        XCTAssertNil(MainWindowRoute(debugArgument: nil))
        XCTAssertNil(MainWindowRoute(debugArgument: ""))
        XCTAssertNil(MainWindowRoute(debugArgument: "advanced"))
        XCTAssertNil(MainWindowRoute(debugArgument: "layout:"))
        XCTAssertNil(MainWindowRoute(debugArgument: "layout:-1"))
        XCTAssertNil(MainWindowRoute(debugArgument: "layout:x"))
    }
}

final class SidebarSelectionTests: XCTestCase {
    private let a = UUID()
    private let b = UUID()
    private let c = UUID()
    private let deleted = UUID()

    private var ids: [UUID] { [a, b, c] }

    private func resolve(
        _ route: MainWindowRoute,
        current: SidebarDestination? = nil,
        selected: UUID? = nil,
        layouts: [UUID]? = nil
    ) -> SidebarDestination {
        SidebarSelection.resolve(route, current: current, selectedLayoutID: selected, layoutIDs: layouts ?? ids)
    }

    // MARK: First launch

    func testFirstLaunchSelectsFirstLayout() {
        XCTAssertEqual(resolve(.restore), .layout(a))
    }

    func testFirstLaunchPrefersTheStoresSelectedLayout() {
        XCTAssertEqual(resolve(.restore, selected: b), .layout(b))
    }

    func testFirstLaunchWithoutLayoutsSelectsGeneral() {
        XCTAssertEqual(resolve(.restore, layouts: []), .settings(.general))
        XCTAssertEqual(resolve(.layouts, layouts: []), .settings(.general))
    }

    // MARK: Restoring

    func testRestoresRememberedLayout() {
        XCTAssertEqual(resolve(.restore, current: .layout(c), selected: a), .layout(c))
    }

    func testRestoresRememberedSection() {
        for section in SettingsSection.allCases {
            XCTAssertEqual(resolve(.restore, current: .settings(section)), .settings(section))
            XCTAssertEqual(resolve(.restore, current: .settings(section), layouts: []), .settings(section))
        }
    }

    func testRememberedLayoutDeletedFallsBackToSelectedLayout() {
        XCTAssertEqual(resolve(.restore, current: .layout(deleted), selected: b), .layout(b))
    }

    func testRememberedLayoutDeletedFallsBackToFirstLayout() {
        XCTAssertEqual(resolve(.restore, current: .layout(deleted)), .layout(a))
        XCTAssertEqual(resolve(.restore, current: .layout(deleted), selected: deleted), .layout(a))
    }

    func testRememberedLayoutDeletedWithNoLayoutsLeftFallsBackToGeneral() {
        XCTAssertEqual(resolve(.restore, current: .layout(deleted), layouts: []), .settings(.general))
    }

    // MARK: Routes

    func testManageLayoutsSelectsTheSelectedLayoutEvenFromSettings() {
        XCTAssertEqual(resolve(.layouts, current: .settings(.data), selected: c), .layout(c))
        XCTAssertEqual(resolve(.layouts, current: .layout(b), selected: c), .layout(c))
        XCTAssertEqual(resolve(.layouts, current: .settings(.data)), .layout(a))
    }

    func testSpecificLayout() {
        XCTAssertEqual(resolve(.layout(b), current: .settings(.general)), .layout(b))
        XCTAssertEqual(resolve(.layout(deleted), selected: c), .layout(c))
    }

    func testLayoutAtIndex() {
        XCTAssertEqual(resolve(.layoutAt(0)), .layout(a))
        XCTAssertEqual(resolve(.layoutAt(2)), .layout(c))
        XCTAssertEqual(resolve(.layoutAt(3), selected: b), .layout(b))
        XCTAssertEqual(resolve(.layoutAt(0), layouts: []), .settings(.general))
    }

    func testSettingsOpensGeneralWhateverWasShown() {
        XCTAssertEqual(resolve(.settings), .settings(.general))
        XCTAssertEqual(resolve(.settings, current: .settings(.data)), .settings(.general))
        XCTAssertEqual(resolve(.settings, current: .layout(b)), .settings(.general))
    }

    func testSectionRoutes() {
        for section in SettingsSection.allCases {
            XCTAssertEqual(resolve(.section(section), current: .layout(a)), .settings(section))
            XCTAssertEqual(resolve(.section(section), layouts: []), .settings(section))
        }
    }

    func testAboutURLOpensAboutPane() {
        XCTAssertEqual(resolve(MainWindowRoute(urlHost: "about")!), .settings(.about))
        XCTAssertEqual(resolve(MainWindowRoute(urlHost: "settings")!, current: .layout(a)), .settings(.general))
        XCTAssertEqual(resolve(MainWindowRoute(urlHost: "open")!, current: .settings(.about), selected: b), .layout(b))
    }

    func testValidatedKeepsExistingAndReplacesDeleted() {
        XCTAssertEqual(SidebarSelection.validated(.layout(b), selectedLayoutID: a, layoutIDs: ids), .layout(b))
        XCTAssertEqual(SidebarSelection.validated(.layout(deleted), selectedLayoutID: a, layoutIDs: ids), .layout(a))
        XCTAssertEqual(SidebarSelection.validated(nil, selectedLayoutID: nil, layoutIDs: []), .settings(.general))
        XCTAssertEqual(SidebarSelection.validated(.settings(.about), selectedLayoutID: nil, layoutIDs: []), .settings(.about))
    }
}

final class SidebarSearchTests: XCTestCase {
    private func layout(_ name: String, apps: [String]) -> SavedWorkspaceLayout {
        SavedWorkspaceLayout(name: name, applications: apps.map { Fixtures.app($0) }, activeSpaces: [])
    }

    private lazy var coding = layout("Coding", apps: ["Terminal", "Safari"])
    private lazy var mail = layout("Mail & Calendar", apps: ["Mail", "Calendar"])
    private lazy var iletisim = layout("İletişim", apps: ["Messages", "FaceTime"])
    private lazy var calisma = layout("Çalışma Düzeni", apps: ["Xcode", "Safari"])
    private lazy var all = [coding, mail, iletisim, calisma]

    private func names(_ query: String) -> [String] {
        SidebarSearch.layouts(all, matching: query).map(\.name)
    }

    func testEmptyQueryMatchesEverythingInOrder() {
        XCTAssertEqual(names(""), ["Coding", "Mail & Calendar", "İletişim", "Çalışma Düzeni"])
        XCTAssertEqual(names("   "), names(""))
    }

    func testMatchesNameCaseInsensitively() {
        XCTAssertEqual(names("codi"), ["Coding"])
        XCTAssertEqual(names("cod"), ["Coding", "Çalışma Düzeni"], "Xcode contains “cod”")
        XCTAssertEqual(names("CODING"), ["Coding"])
        XCTAssertEqual(names("calendar"), ["Mail & Calendar"])
    }

    func testMatchesAppNamesAndKeepsOrder() {
        XCTAssertEqual(names("safari"), ["Coding", "Çalışma Düzeni"])
        XCTAssertEqual(names("facetime"), ["İletişim"])
    }

    func testIgnoresDiacritics() {
        XCTAssertEqual(names("calisma"), ["Çalışma Düzeni"])
        XCTAssertEqual(names("duzeni"), ["Çalışma Düzeni"])
        XCTAssertEqual(names("ÇALIŞMA"), ["Çalışma Düzeni"])
    }

    func testTurkishDottedAndDotlessI() {
        XCTAssertEqual(names("iletisim"), ["İletişim"])
        XCTAssertEqual(names("İLETİŞİM"), ["İletişim"])
        XCTAssertEqual(names("ILETISIM"), ["İletişim"])
        XCTAssertEqual(names("ıletişim"), ["İletişim"])
        XCTAssertEqual(names("çalışma"), ["Çalışma Düzeni"])
        XCTAssertEqual(SidebarSearch.normalize("İı Iİ"), "ii ii")
    }

    func testEveryWordMustMatchSomewhere() {
        XCTAssertEqual(names("coding terminal"), ["Coding"])
        XCTAssertEqual(names("safari xcode"), ["Çalışma Düzeni"])
        XCTAssertEqual(names("coding xcode"), [])
    }

    func testNoMatch() {
        XCTAssertEqual(names("photoshop"), [])
    }

    // MARK: Settings sections

    private func sections(_ query: String) -> [SettingsSection] {
        // Titles that never contain the keywords, so only keywords match.
        SidebarSearch.sections(matching: query) { "Pane \($0.hashValue)" }
    }

    func testEmptyQueryListsEverySection() {
        XCTAssertEqual(sections(""), SettingsSection.allCases)
    }

    func testSectionsMatchTheirLocalizedTitle() {
        let titles: [SettingsSection: String] = [
            .general: "Genel", .displays: "Ekranlar", .data: "Veri ve Yedekler",
            .permissions: "İzinler", .updates: "Güncellemeler", .about: "Hakkında"
        ]
        XCTAssertEqual(SidebarSearch.sections(matching: "yedekler") { titles[$0]! }, [.data])
        XCTAssertEqual(SidebarSearch.sections(matching: "IZIN") { titles[$0]! }, [.permissions])
    }

    func testSectionsMatchKeywordsInEitherLanguage() {
        XCTAssertEqual(sections("backup"), [.data])
        XCTAssertEqual(sections("yedek"), [.data])
        XCTAssertEqual(sections("accessibility"), [.permissions])
        XCTAssertEqual(sections("erisilebilirlik"), [.permissions])
        XCTAssertEqual(sections("monitor"), [.displays])
        XCTAssertEqual(sections("login"), [.general])
        XCTAssertEqual(sections("GIRIS"), [.general])
    }

    func testSectionsMatchingSeveralKeepSidebarOrder() {
        XCTAssertEqual(sections("version"), [.updates, .about])
        XCTAssertEqual(sections("sürüm"), [.updates, .about])
    }

    func testSectionsWithNoMatch() {
        XCTAssertEqual(sections("photoshop"), [])
    }
}
