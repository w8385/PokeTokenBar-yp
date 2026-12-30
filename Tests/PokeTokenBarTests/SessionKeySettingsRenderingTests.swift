import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

@MainActor
final class SessionKeySettingsRenderingTests: XCTestCase {
    func testSessionKeyEntryOpensTheAdvancedTabInsideTheViewport() async throws {
        let suite = TestScratch.suiteName("SessionKeySettingsRendering")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let file = URL(fileURLWithPath: suite + ".json")
        defer { try? FileManager.default.removeItem(at: file) }
        let usage = UsageStore(providers: [], statusProvider: NoProviderStatus(), autoRefresh: false, defaults: defaults)
        let companion = CompanionStore(fileURL: file, defaults: defaults)
        companion.setLanguage(.en)
        let navigation = PopoverNavigation(defaults: defaults)
        navigation.openSessionKeySettings()
        let host = renderedSettings(usage, companion, navigation, startExpanded: navigation.expandAdvancedOnOpen)
        let window = OffscreenRender.windowHosting(host.view, appearance: .aqua)
        defer { window.close() }
        func secureFieldIsVisible() -> Bool {
            guard let secure = descendants(of: host.view).compactMap({ $0 as? NSSecureTextField }).first else { return false }
            return host.view.bounds.contains(secure.convert(secure.bounds, to: host.view))
        }
        try await OffscreenRender.settle(host.view, until: secureFieldIsVisible)
        XCTAssertTrue(secureFieldIsVisible(), "session key entry must be visible after scrolling")
        XCTAssertEqual(navigation.settingsTab, .advanced)
        XCTAssertTrue(navigation.showSettings)
        navigation.reset()
        XCTAssertFalse(navigation.expandAdvancedOnOpen)
    }

    func testWarningSlidersSurviveOnTheirTab() async throws {
        let suite = TestScratch.suiteName("SettingsTabSliders")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let file = URL(fileURLWithPath: suite + ".json")
        defer { try? FileManager.default.removeItem(at: file) }
        let usage = UsageStore(providers: [], statusProvider: NoProviderStatus(), autoRefresh: false, defaults: defaults)
        let companion = CompanionStore(fileURL: file, defaults: defaults)
        companion.setLanguage(.en)
        let navigation = PopoverNavigation(defaults: defaults)
        navigation.settingsTab = .notifications

        let settings = SettingsView(
            onClose: {}, onChooseRepresentative: {}, startExpanded: false,
            tab: Binding(get: { navigation.settingsTab }, set: { navigation.settingsTab = $0 }))
            .environment(usage).environment(companion).environment(UpdateChecker())
        let screen = try await AccessibilityTree.screen(of: settings, width: PopoverMetrics.width, height: 460,
                                                        until: { $0.has(companion.l.notificationsSection) })

        XCTAssertEqual(screen.nodes(.slider).count, 2, "the warning and critical sliders: \(screen.nodes)")
        for (label, threshold) in [(companion.l.warning, usage.warnThreshold), (companion.l.critical, usage.critThreshold)] {
            XCTAssertTrue(screen.nodes(.slider).contains { $0.texts.contains(label) && $0.texts.contains("\(Int(threshold))") },
                          "\(label) at \(threshold): \(screen.nodes(.slider))")
        }
    }

    private func renderedSettings(_ usage: UsageStore, _ companion: CompanionStore,
                                  _ navigation: PopoverNavigation, startExpanded: Bool) -> NSHostingController<AnyView> {
        let host = OffscreenRender.controller(SettingsView(
            onClose: {}, onChooseRepresentative: {}, startExpanded: startExpanded,
            tab: Binding(get: { navigation.settingsTab }, set: { navigation.settingsTab = $0 }))
            .environment(usage).environment(companion).environment(UpdateChecker())
            .frame(width: PopoverMetrics.width)
            .environment(\.colorScheme, .light))
        host.view.frame = NSRect(x: 0, y: 0, width: PopoverMetrics.width, height: 460)
        return host
    }

    private func descendants(of view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap { descendants(of: $0) }
    }
}
