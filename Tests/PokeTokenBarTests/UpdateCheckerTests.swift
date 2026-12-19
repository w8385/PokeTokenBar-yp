import XCTest
@testable import PokeTokenBar

final class UpdateCheckerTests: XCTestCase {
    func testNewerPatch() {
        XCTAssertTrue(UpdateChecker.isNewer("2.0.2", than: "2.0.1"))
    }
    func testSameIsNotNewer() {
        XCTAssertFalse(UpdateChecker.isNewer("2.0.1", than: "2.0.1"))
    }
    func testOlderIsNotNewer() {
        XCTAssertFalse(UpdateChecker.isNewer("2.0.0", than: "2.0.1"))
        XCTAssertFalse(UpdateChecker.isNewer("2.0.9", than: "2.1.0"))
    }
    func testNumericNotLexical() {
        // "2.0.10" 은 "2.0.9" 보다 높다 (문자열 비교면 반대로 틀림)
        XCTAssertTrue(UpdateChecker.isNewer("2.0.10", than: "2.0.9"))
    }
    func testMinorAndMajor() {
        XCTAssertTrue(UpdateChecker.isNewer("2.1.0", than: "2.0.9"))
        XCTAssertTrue(UpdateChecker.isNewer("3.0.0", than: "2.9.9"))
    }
    func testHigherForkNumberIsNewer() {
        XCTAssertTrue(UpdateChecker.isNewer("2.5.7-yp4", than: "2.5.7-yp3"))
        XCTAssertTrue(UpdateChecker.isNewer("2.5.7-yp10", than: "2.5.7-yp9"))
        XCTAssertTrue(UpdateChecker.isNewer("2.5.7-yp1", than: "2.5.7"))
        XCTAssertFalse(UpdateChecker.isNewer("2.5.7-yp3", than: "2.5.7-yp3"))
        XCTAssertFalse(UpdateChecker.isNewer("2.5.7-yp3", than: "2.5.7-yp4"))
        XCTAssertFalse(UpdateChecker.isNewer("2.5.7", than: "2.5.7-yp3"))
    }
    func testBaseVersionOutranksForkNumber() {
        XCTAssertTrue(UpdateChecker.isNewer("2.5.8-yp1", than: "2.5.7-yp9"))
        XCTAssertFalse(UpdateChecker.isNewer("2.5.7-yp9", than: "2.5.8-yp1"))
    }
    func testReleasesComeFromTheFork() {
        XCTAssertEqual(UpdateChecker.releaseRepo, "w8385/PokeTokenBar-yp")
    }
    func testSemverReleasesOutrankEveryForkSuffixRelease() {
        XCTAssertTrue(UpdateChecker.isNewer("3.0.0", than: "2.5.7-yp41"))
        XCTAssertTrue(UpdateChecker.isNewer("3.0.0", than: "2.5.7-yp999999999"))
        XCTAssertFalse(UpdateChecker.isNewer("2.5.7-yp41", than: "3.0.0"))
        XCTAssertFalse(UpdateChecker.isNewer("2.5.7-yp999999999", than: "3.0.0"))
        XCTAssertFalse(UpdateChecker.isNewer("3.0.0", than: "3.0.0"))
        XCTAssertTrue(UpdateChecker.isNewer("3.1.0", than: "3.0.0"))
        XCTAssertTrue(UpdateChecker.isNewer("3.0.1", than: "3.0.0"))
        XCTAssertTrue(UpdateChecker.isNewer("3.1.0", than: "3.0.9"))
        XCTAssertTrue(UpdateChecker.isNewer("4.0.0", than: "3.9.9"))
        XCTAssertEqual(UpdateChecker.normalizedReleaseVersion("v3.0.0"), "3.0.0")
        XCTAssertEqual(UpdateChecker.normalizedReleaseVersion("v3.10.2"), "3.10.2")
    }
    @MainActor
    func testForkSuffixInstallIsOfferedTheFirstSemverRelease() async {
        let checker = UpdateChecker(currentVersion: "2.5.7-yp41", defaults: isolatedDefaults()) {
            UpdateChecker.LatestRelease(tag: "v3.0.0", url: "https://github.com/w8385/PokeTokenBar-yp/releases/tag/v3.0.0")
        }
        await checker.check(minInterval: 0)
        XCTAssertEqual(checker.available?.version, "3.0.0")
    }
    @MainActor
    func testSemverInstallIsNotOfferedAnOldForkSuffixRelease() async {
        let checker = UpdateChecker(currentVersion: "3.0.0", defaults: isolatedDefaults()) {
            UpdateChecker.LatestRelease(tag: "v2.5.7-yp41", url: "https://github.com/w8385/PokeTokenBar-yp/releases/tag/v2.5.7-yp41")
        }
        await checker.check(minInterval: 0)
        XCTAssertNil(checker.available)
    }
    func testDifferentComponentCounts() {
        XCTAssertTrue(UpdateChecker.isNewer("2.0.1", than: "2.0"))   // 2.0.1 > 2.0.0
        XCTAssertFalse(UpdateChecker.isNewer("2.0", than: "2.0.0"))  // 동일
    }

    // MARK: - Cooldown stamps only after a successful, validated check

    private static let releaseURL = "https://github.com/chattymin/PokeTokenBar/releases/tag/v2.5.5"

    @MainActor
    private func isolatedDefaults() -> UserDefaults {
        let suite = TestScratch.suiteName("UpdateCheckerTests.check")
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: suite) }
        return UserDefaults(suiteName: suite)!
    }

    /// A failed GitHub lookup must not start the 30-minute cooldown: otherwise opening the
    /// popover again stays silent until the timer expires, even though no release was seen.
    @MainActor
    func testFailedCheckDoesNotStartTheCooldown() async {
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        var fetches = 0
        let checker = UpdateChecker(currentVersion: "2.5.3", clock: { now }, defaults: isolatedDefaults()) {
            fetches += 1
            return nil
        }

        await checker.check(minInterval: 1_800)
        XCTAssertEqual(fetches, 1)
        XCTAssertNil(checker.available)

        now = now.addingTimeInterval(5)
        await checker.check(minInterval: 1_800)
        XCTAssertEqual(fetches, 2, "a failed check must not suppress the next attempt")
    }

    @MainActor
    func testSuccessfulCheckStartsTheCooldownAndAppliesTheRelease() async {
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        var fetches = 0
        let checker = UpdateChecker(currentVersion: "2.5.3", clock: { now }, defaults: isolatedDefaults()) {
            fetches += 1
            return UpdateChecker.LatestRelease(tag: "v2.5.5", url: Self.releaseURL)
        }

        await checker.check(minInterval: 1_800)
        XCTAssertEqual(fetches, 1)
        XCTAssertEqual(checker.available?.version, "2.5.5")
        XCTAssertEqual(checker.available?.url, Self.releaseURL)

        now = now.addingTimeInterval(60)
        await checker.check(minInterval: 1_800)
        XCTAssertEqual(fetches, 1, "a successful check must honour minInterval")

        now = now.addingTimeInterval(1_800)
        await checker.check(minInterval: 1_800)
        XCTAssertEqual(fetches, 2, "after the cooldown the next check must fetch again")
    }

    @MainActor
    func testRejectedReleaseUrlDoesNotStartTheCooldown() async {
        var fetches = 0
        let checker = UpdateChecker(currentVersion: "2.5.3", clock: { Date(timeIntervalSince1970: 1_700_000_000) },
                                    defaults: isolatedDefaults()) {
            fetches += 1
            return UpdateChecker.LatestRelease(tag: "v2.5.5", url: "http://evil.example/x")
        }

        await checker.check(minInterval: 1_800)
        XCTAssertNil(checker.available)
        await checker.check(minInterval: 1_800)
        XCTAssertEqual(fetches, 2, "an unsafe URL is a failed check, not a cooldown start")
    }

    /// Malformed tags and unsupported prerelease tags are failed checks: nothing is applied, and the
    /// very next attempt fetches again and applies a valid release instead of waiting 30 minutes.
    @MainActor
    func testMalformedOrPrereleaseTagIsAFailedCheckAndDoesNotBlockTheNextOne() async {
        let badTags = ["", "latest", "v", "v2.5", "2.5.5.1", "v2..5", "2.5.x", "release-2.5.5", "v 2.5.5",
                       "v2.6.0-beta.1", "2.6.0-rc1", "v2.6.0+build.5", "v2.6.0.beta", "v-2.6.0",
                       "v1234567890.0.0", "v٢.٥.٥", "v2.5.7-yp", "v2.5.7-ypx", "v2.5.7-yp3-1", "v2.5-yp3",
                       "v2.5.7-YP3"]
        for bad in badTags {
            var tag = bad
            var fetches = 0
            let checker = UpdateChecker(currentVersion: "2.5.3", clock: { Date(timeIntervalSince1970: 1_700_000_000) },
                                        defaults: isolatedDefaults()) {
                fetches += 1
                return UpdateChecker.LatestRelease(tag: tag, url: Self.releaseURL)
            }

            await checker.check(minInterval: 1_800)
            XCTAssertNil(checker.available, "\(bad.debugDescription) must not be offered")
            XCTAssertEqual(checker.settingsNotice, .current, "\(bad.debugDescription)")

            tag = "v2.5.5"
            await checker.check(minInterval: 1_800)
            XCTAssertEqual(fetches, 2, "\(bad.debugDescription) must not start the cooldown")
            XCTAssertEqual(checker.available?.version, "2.5.5", "the next valid release applies at once")
        }
    }

    func testNormalizedReleaseVersion() {
        XCTAssertEqual(UpdateChecker.normalizedReleaseVersion("v2.5.5"), "2.5.5")
        XCTAssertEqual(UpdateChecker.normalizedReleaseVersion("2.5.10"), "2.5.10")
        XCTAssertEqual(UpdateChecker.normalizedReleaseVersion(" V2.05.10\n"), "2.5.10", "trimmed, prefix and leading zeros dropped")
        XCTAssertNil(UpdateChecker.normalizedReleaseVersion("v2.6.0-beta.1"))
        XCTAssertNil(UpdateChecker.normalizedReleaseVersion("v2.5"))
        XCTAssertNil(UpdateChecker.normalizedReleaseVersion("v1234567890.0.0"), "component would overflow comparisons")
        XCTAssertEqual(UpdateChecker.normalizedReleaseVersion("v2.5.7-yp3"), "2.5.7-yp3")
        XCTAssertEqual(UpdateChecker.normalizedReleaseVersion("2.5.7-yp04"), "2.5.7-yp4")
    }

    @MainActor
    func testForkReleaseWithHigherNumberIsOffered() async {
        let checker = UpdateChecker(currentVersion: "2.5.7-yp3", defaults: isolatedDefaults()) {
            UpdateChecker.LatestRelease(tag: "v2.5.7-yp4", url: "https://github.com/w8385/PokeTokenBar-yp/releases/tag/v2.5.7-yp4")
        }
        await checker.check(minInterval: 0)
        XCTAssertEqual(checker.available?.version, "2.5.7-yp4")
    }

    @MainActor
    func testSameForkReleaseIsNotOffered() async {
        let checker = UpdateChecker(currentVersion: "2.5.7-yp4", defaults: isolatedDefaults()) {
            UpdateChecker.LatestRelease(tag: "v2.5.7-yp4", url: "https://github.com/w8385/PokeTokenBar-yp/releases/tag/v2.5.7-yp4")
        }
        await checker.check(minInterval: 0)
        XCTAssertNil(checker.available)
    }

    /// With no early stamp, overlapping popover opens would each hit GitHub. One fetch at a time.
    @MainActor
    func testOverlappingChecksShareOneFetch() async {
        var fetches = 0
        var release: CheckedContinuation<Void, Never>?
        let checker = UpdateChecker(currentVersion: "2.5.3", defaults: isolatedDefaults()) {
            fetches += 1
            if fetches == 1 { await withCheckedContinuation { release = $0 } }
            return nil
        }
        let first = Task { await checker.check(minInterval: 1_800) }
        while release == nil { await Task.yield() }
        await checker.check(minInterval: 1_800)
        XCTAssertEqual(fetches, 1, "a check while one is in flight returns without fetching")

        release?.resume()
        await first.value
        await checker.check(minInterval: 1_800)
        XCTAssertEqual(fetches, 2, "once the in-flight check finished (failed), the next one fetches")
    }

    /// "Skip this version" hides the banner, but a later check must still know
    /// the release exists. Settings must not treat that as "already latest".
    @MainActor
    func testSkippedReleaseStaysVisibleAndANewerOneReturnsToTheBanner() {
        let suite = TestScratch.suiteName("UpdateCheckerTests.skip")
        let box = UserDefaults(suiteName: suite)!
        defer { box.removePersistentDomain(forName: suite) }
        let checker = UpdateChecker(currentVersion: "2.5.3", defaults: box)

        checker.consider(latest: "2.5.4", url: "https://github.com/chattymin/PokeTokenBar/releases/tag/v2.5.4")
        XCTAssertEqual(checker.available?.version, "2.5.4")
        XCTAssertNil(checker.skipped)
        XCTAssertEqual(checker.settingsNotice, .offer("2.5.4"))

        checker.skipCurrent()
        XCTAssertNil(checker.available, "the popover banner stays hidden")
        XCTAssertEqual(checker.skipped?.version, "2.5.4")
        XCTAssertEqual(checker.settingsNotice, .skipped("2.5.4"))
        XCTAssertEqual(box.string(forKey: "skippedUpdateVersion"), "2.5.4")

        checker.consider(latest: "v2.5.4", url: "https://github.com/chattymin/PokeTokenBar/releases/tag/v2.5.4")
        XCTAssertNil(checker.available)
        XCTAssertEqual(checker.settingsNotice, .skipped("2.5.4"), "a skipped version is not the latest installed")

        checker.consider(latest: "2.5.5", url: "https://github.com/chattymin/PokeTokenBar/releases/tag/v2.5.5")
        XCTAssertEqual(checker.available?.version, "2.5.5")
        XCTAssertNil(checker.skipped)
        XCTAssertEqual(checker.settingsNotice, .offer("2.5.5"))

        checker.consider(latest: "2.5.3", url: "https://github.com/chattymin/PokeTokenBar/releases/tag/v2.5.3")
        XCTAssertEqual(checker.settingsNotice, .current, "the installed release is the latest")
    }

    @MainActor
    func testShowAgainRestoresTheBannerAndUpdateUsesTheSkippedRelease() {
        let suite = TestScratch.suiteName("UpdateCheckerTests.restore")
        let box = UserDefaults(suiteName: suite)!
        defer { box.removePersistentDomain(forName: suite) }
        let checker = UpdateChecker(currentVersion: "2.5.3", defaults: box)
        let url = "https://github.com/chattymin/PokeTokenBar/releases/tag/v2.5.4"
        checker.consider(latest: "2.5.4", url: url)
        checker.skipCurrent()

        XCTAssertEqual(checker.updateTarget?.url, url, "Settings can still install a skipped release")

        checker.showSkippedAgain()
        XCTAssertEqual(checker.available?.version, "2.5.4")
        XCTAssertNil(checker.skipped)
        XCTAssertNil(box.string(forKey: "skippedUpdateVersion"))
        XCTAssertEqual(checker.settingsNotice, .offer("2.5.4"))
    }

    // MARK: - Automatic install

    @MainActor
    private final class InstallLog {
        var versions: [String] = []
        var succeeds = true
    }

    @MainActor
    private func autoChecker(_ log: InstallLog, defaults: UserDefaults? = nil) -> UpdateChecker {
        UpdateChecker(currentVersion: "2.5.7-yp7", defaults: defaults ?? isolatedDefaults(),
                      install: { release, readyToQuit in
                          log.versions.append(release.version)
                          return log.succeeds && readyToQuit()
                      })
    }

    @MainActor
    func testPopoverOpenedDuringTheDownloadDefersTheInstallToTheNextTick() async {
        let log = InstallLog()
        let checker = autoChecker(log)
        checker.consider(latest: "v2.5.7-yp8", url: Self.releaseURL)
        var calls = 0
        await checker.autoInstall { calls += 1; return calls == 1 }
        XCTAssertFalse(checker.isUpdating)
        await checker.autoInstall { true }
        XCTAssertEqual(log.versions, ["2.5.7-yp8", "2.5.7-yp8"])
        XCTAssertTrue(checker.isUpdating)
    }

    @MainActor
    func testAVersionIsAutoInstalledOnceEvenAcrossRelaunches() async {
        let defaults = isolatedDefaults()
        let first = autoChecker(InstallLog(), defaults: defaults)
        first.consider(latest: "v2.5.7-yp8", url: Self.releaseURL)
        await first.autoInstall { true }

        let log = InstallLog()
        let relaunched = autoChecker(log, defaults: defaults)
        relaunched.consider(latest: "v2.5.7-yp8", url: Self.releaseURL)
        await relaunched.autoInstall { true }
        XCTAssertEqual(log.versions, [])
        XCTAssertEqual(relaunched.available?.version, "2.5.7-yp8", "the banner still offers it")

        relaunched.consider(latest: "v2.5.7-yp9", url: Self.releaseURL)
        await relaunched.autoInstall { true }
        XCTAssertEqual(log.versions, ["2.5.7-yp9"])
    }

    @MainActor
    func testAutoInstallRunsForANewReleaseWhenAllowed() async {
        let log = InstallLog()
        let checker = autoChecker(log)
        checker.consider(latest: "v2.5.7-yp8", url: Self.releaseURL, assets: ["a.zip": "https://x"])
        await checker.autoInstall { true }
        XCTAssertEqual(log.versions, ["2.5.7-yp8"])
        XCTAssertTrue(checker.isUpdating)
    }

    @MainActor
    func testAutoInstallWaitsWhileThePopoverIsOpenOrAnUploadRuns() async {
        let log = InstallLog()
        let checker = autoChecker(log)
        checker.consider(latest: "v2.5.7-yp8", url: Self.releaseURL)
        await checker.autoInstall { false }
        XCTAssertEqual(log.versions, [])
        await checker.autoInstall { true }
        XCTAssertEqual(log.versions, ["2.5.7-yp8"])
    }

    @MainActor
    func testAutoInstallOffOrSkippedLeavesTheReleaseAlone() async {
        let log = InstallLog()
        let defaults = isolatedDefaults()
        let checker = autoChecker(log, defaults: defaults)
        checker.autoUpdateEnabled = false
        checker.consider(latest: "v2.5.7-yp8", url: Self.releaseURL)
        await checker.autoInstall { true }

        checker.autoUpdateEnabled = true
        checker.skipCurrent()
        await checker.autoInstall { true }
        XCTAssertEqual(log.versions, [])
        XCTAssertEqual(checker.skipped?.version, "2.5.7-yp8")
    }

    @MainActor
    func testFailedAutoInstallKeepsTheBannerAndIsNotRetriedUntilANewerRelease() async {
        let log = InstallLog()
        log.succeeds = false
        let checker = autoChecker(log)
        checker.consider(latest: "v2.5.7-yp8", url: Self.releaseURL)
        await checker.autoInstall { true }
        await checker.autoInstall { true }
        XCTAssertEqual(log.versions, ["2.5.7-yp8"])
        XCTAssertFalse(checker.isUpdating)
        XCTAssertEqual(checker.available?.version, "2.5.7-yp8")

        checker.consider(latest: "v2.5.7-yp9", url: Self.releaseURL)
        await checker.autoInstall { true }
        XCTAssertEqual(log.versions, ["2.5.7-yp8", "2.5.7-yp9"])
    }

    @MainActor
    func testAutoUpdateIsOnByDefaultAndTheChoicePersists() {
        let defaults = isolatedDefaults()
        let checker = autoChecker(InstallLog(), defaults: defaults)
        XCTAssertTrue(checker.autoUpdateEnabled)
        checker.autoUpdateEnabled = false
        XCTAssertFalse(autoChecker(InstallLog(), defaults: defaults).autoUpdateEnabled)
    }

    @MainActor
    func testCheckCarriesTheReleaseAssets() async {
        let assets = [SelfUpdater.assetName: "https://github.com/w8385/PokeTokenBar-yp/releases/download/v2.5.7-yp8/x.zip"]
        let checker = UpdateChecker(currentVersion: "2.5.7-yp7", defaults: isolatedDefaults(), fetchLatest: {
            UpdateChecker.LatestRelease(tag: "v2.5.7-yp8", url: Self.releaseURL, assets: assets)
        })
        await checker.check()
        XCTAssertEqual(checker.available?.assets, assets)
    }
}
