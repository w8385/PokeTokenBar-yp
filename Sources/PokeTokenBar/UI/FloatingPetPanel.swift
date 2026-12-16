import AppKit
import QuartzCore
import SwiftUI

/// 데스크톱 위에 떠 있는 컴패니언 포켓몬 오버레이(옵트인, 설정 → 플로팅 펫).
/// - 드래그: 커스텀 `mouseDragged` (클릭과 충돌하지 않음).
/// - 클릭 → 알 기도 / 포켓몬 팝오버, 우클릭 → 메뉴, 호버 → 오늘 사용량 콜아웃.
/// - Limit-alert speech bubbles grow the panel; persisted origin is the *pet*, not the panel.
/// - Agent activity (`poketokenbar://agent`): bob while working, bubble while waiting,
///   run to the cursor when done. The run never moves the saved home.
/// - 에너지: 숨김·슬립 시 호스팅 트리 해제.
@MainActor
final class FloatingPetController: NSObject, NSWindowDelegate {
    private let store: UsageStore
    private let companion: CompanionStore
    private let defaults: UserDefaults
    private var panel: NSPanel?
    private var hoverPanel: NSPanel?
    private var displayAwake = true
    private var builtAnimated: Bool?
    private var powerObserver: NSObjectProtocol?
    private var reduceMotionObserver: NSObjectProtocol?
    private var screenObserver: NSObjectProtocol?
    /// The preset and each party member's floating settings; shared with Settings.
    let layoutStore: FloatingPetLayoutStore
    /// The arrangement last placed on screen, read by the view, hit tests and moves.
    let arrangementModel = FloatingPetArrangementModel()
    /// Where the main pet stands now: the home (or run spot) after keeping every pet on screen.
    private var placedHome: NSPoint?
    /// A friend drag in progress: its party id and its box origin when the drag began.
    private var friendDragStart: (id: String, origin: CGPoint)?
    /// The dragged friend's live position (pet sizes from the main pet), written to the prefs when the drag ends.
    private var friendDragPosition: (id: String, position: CGPoint)?
    private(set) var tracker = AgentActivityTracker()
    private var agentTimer: Timer?
    /// Reactions between the main pet and its friends; display only.
    let crowd: PetCrowd
    private var lastSeenCheerSeq = 0
    private let agentModel = FloatingPetAgentModel()
    private(set) var runPhase: RunPhase = .home
    /// Pet origin next to the cursor; read only while `runPhase == .away`.
    private var awayPetOrigin: NSPoint?
    /// Bumped on every run/return animation so a stale completion handler does nothing.
    private var runGeneration = 0

    private static let originXKey = "floatingPetOriginX"
    private static let originYKey = "floatingPetOriginY"

    /// Squared movement (pt²) below which a mouse-up counts as a click, not a drag.
    static let clickThresholdSquared: CGFloat = 16  // ~4pt

    /// Vertical space above the sprite for the bubble + `bubbleGap` (pt).
    /// Sized for two wrapped body lines + title + padding + tail (ja strings).
    nonisolated static let bubbleHeadroom: CGFloat = 72
    /// Space between the speech bubble's tail tip and the sprite box top.
    nonisolated static let bubbleGap: CGFloat = 8
    /// Minimum panel width while a bubble is showing.
    nonisolated static let bubbleMinWidth: CGFloat = 180
    /// Horizontal padding inside the bubble chrome (each side). Content + 2× this = `bubbleMinWidth`.
    static let bubbleHorizontalPadding: CGFloat = 8
    /// Fixed text column — wraps instead of growing past the panel (`bubbleMinWidth` − 16).
    static let bubbleContentWidth: CGFloat = bubbleMinWidth - (bubbleHorizontalPadding * 2)
    /// `SpeechBubbleView` body `.lineLimit`. Measure and view must share this — a
    /// headroom-only guard stays green for 3-line copy that still fits 70pt (#167).
    static let bubbleBodyLineLimit = 2

    /// Run to the cursor / back home.
    static let agentRunDuration: TimeInterval = 0.6
    /// Distance between the cursor and the panel after a run, so the pet never sits under the pointer.
    static let agentRunCursorGap: CGFloat = 16
    /// Half a bob cycle while an agent works. Must stay > 0: it is the frame cap of this loop.
    static let agentBobInterval: TimeInterval = 0.5

    /// Where the pet stands relative to its saved home during an agent "done" run.
    enum RunPhase: Equatable {
        case home
        case away
        case returning
    }

    /// A window move persists the origin only at home. A user drag during a run cancels the
    /// return and becomes the new home; the run's own animation frames never overwrite it.
    static func resolveMove(phase: RunPhase, userDragging: Bool) -> (phase: RunPhase, persist: Bool) {
        if userDragging { return (.home, true) }
        return (phase, phase == .home)
    }

    /// Panel origin next to the cursor: below-right by default, flipped left/up at screen
    /// edges so the panel does not cover the pointer, then clamped to `visibleFrame`.
    /// When the panel is larger than the screen, the bottom-left (the pet) stays visible.
    static func runPanelOrigin(cursor: NSPoint, panelSize: NSSize, visibleFrame: NSRect,
                               gap: CGFloat = agentRunCursorGap) -> NSPoint {
        let fitsRight = cursor.x + gap + panelSize.width <= visibleFrame.maxX
        let fitsBelow = cursor.y - gap - panelSize.height >= visibleFrame.minY
        let x = fitsRight ? cursor.x + gap : cursor.x - gap - panelSize.width
        let y = fitsBelow ? cursor.y - gap - panelSize.height : cursor.y + gap
        return NSPoint(x: max(min(x, visibleFrame.maxX - panelSize.width), visibleFrame.minX),
                       y: max(min(y, visibleFrame.maxY - panelSize.height), visibleFrame.minY))
    }

    /// Motion (bob, run) needs an animated host and no Reduce Motion.
    static func allowsMotion(animated: Bool, reduceMotion: Bool) -> Bool { animated && !reduceMotion }

    /// A done runs to the cursor unless the pet is already there for another agent's done.
    static func runsToCursor(phase: RunPhase, motionAllowed: Bool, panelVisible: Bool) -> Bool {
        phase != .away && motionAllowed && panelVisible
    }

    static func shouldBob(working: Bool, motionAllowed: Bool) -> Bool {
        motionAllowed && working
    }

    /// The one bubble the pet shows. A limit alert outranks agent messages.
    enum Bubble: Equatable {
        case limit(UsageStore.LimitAlert)
        case agentWaiting(label: String?, message: String?, others: Int)
        case agentDone(label: String?, message: String?)
    }

    /// A limit alert outranks agents; among agents a fresh `done` outranks waiting.
    static func bubble(limitAlert: UsageStore.LimitAlert?, agent: AgentActivitySummary) -> Bubble? {
        if let limitAlert { return .limit(limitAlert) }
        if let done = agent.done { return .agentDone(label: done.label, message: done.message) }
        if let waiting = agent.waiting {
            return .agentWaiting(label: waiting.label, message: waiting.message, others: agent.otherWaitingCount)
        }
        return nil
    }

    struct SpeechBubbleContent: Equatable {
        var title: String
        var body: String
        var isCritical: Bool
    }

    static func bubbleContent(_ bubble: Bubble, l: L) -> SpeechBubbleContent {
        switch bubble {
        case .limit(let alert):
            let title = alert.isCritical ? l.notifCritical : l.notifWarning
            return SpeechBubbleContent(title: title, body: bubbleBody(for: alert, title: title, l: l),
                                       isCritical: alert.isCritical)
        case .agentWaiting(let label, let message, let others):
            let title = agentTitle(label: label, unlabeled: l.agentWaitingTitle, status: l.agentWaitingStatus,
                                   count: others > 0 ? "+\(others)" : nil)
            return agentContent(title: title, body: message ?? l.agentWaitingDefaultBody)
        case .agentDone(let label, let message):
            let title = agentTitle(label: label, unlabeled: l.agentDoneTitle, status: l.agentDoneStatus, count: nil)
            return agentContent(title: title, body: message ?? l.agentDoneDefaultBody)
        }
    }

    private static func agentContent(title: String, body: String) -> SpeechBubbleContent {
        SpeechBubbleContent(title: title, body: fittedBubbleBody(body, title: title), isCritical: false)
    }

    /// "<label> · <status>" (or the plain title without a label), then "+N" more waiting agents.
    /// The count is digits in every language: words would take the room the label needs.
    /// The label — or the plain title — is cut with an ellipsis so the title stays on one line.
    static func agentTitle(label: String?, unlabeled: String, status: String, count: String?) -> String {
        let lead = label ?? unlabeled
        var suffix = label == nil ? "" : " · " + status
        if let count { suffix += " " + count }
        func fits(_ title: String) -> Bool {
            measureSpeechBubbleLayout(title: title, body: "").unclampedTitleWidth <= bubbleContentWidth
        }
        guard !fits(lead + suffix) else { return lead + suffix }
        let characters = Array(lead)
        func cut(_ count: Int) -> String {
            String(characters.prefix(count)).trimmingCharacters(in: .whitespaces) + "…" + suffix
        }
        // Invariant: `low` fits (or is the shortest cut), `high` does not.
        var low = 0, high = characters.count
        while high - low > 1 {
            let mid = (low + high) / 2
            if fits(cut(mid)) { low = mid } else { high = mid }
        }
        // Prefer a word boundary ("needs…", not "needs y…"); folder names and CJK have none.
        if let space = characters[..<low].lastIndex(of: " "), space >= low / 2 { return cut(space) }
        return cut(low)
    }

    /// Cut `text` with an ellipsis until it fits `bubbleBodyLineLimit`, so the view never clips it.
    static func fittedBubbleBody(_ text: String, title: String) -> String {
        guard measureSpeechBubbleLayout(title: title, body: text).wouldTruncate else { return text }
        let characters = Array(text)
        func ellipsized(_ count: Int) -> String {
            String(characters.prefix(count)).trimmingCharacters(in: .whitespaces) + "…"
        }
        // Invariant: `low` fits, `high` does not. Only fitting candidates are ever returned.
        var low = 0, high = characters.count
        while high - low > 1 {
            let mid = (low + high) / 2
            if measureSpeechBubbleLayout(title: title, body: ellipsized(mid)).wouldTruncate {
                high = mid
            } else {
                low = mid
            }
        }
        return ellipsized(low)
    }

    /// Speech reserves headroom, including agent-only speech. Emotes draw inside the sprite's box and reserve none.
    static func isShowingBubble(alertActive: Bool, agent: AgentActivitySummary = .init()) -> Bool {
        alertActive || bubble(limitAlert: nil, agent: agent) != nil
    }

    /// Chrome size plus the signals the view actually fails on: wrap count vs
    /// `bubbleBodyLineLimit`, and single-line width vs the content column.
    struct SpeechBubbleLayout: Equatable {
        var size: NSSize
        var bodyLineCount: Int
        var unclampedTitleWidth: CGFloat
        var unclampedBodyWidth: CGFloat
        var wouldTruncate: Bool
    }

    /// AppKit 호버 콜아웃에 사용할 appearance 해석 완료 색상.
    ///
    /// 이 콜아웃은 SwiftUI가 아니라 `NSTextField`와 레이어 기반 `NSView`로 조립된다.
    /// 텍스트 필드에 semantic `NSColor`를 그대로 지정하면 뷰의 effective appearance로
    /// 해석되지만, `windowBackgroundColor.cgColor`는 현재 그리기 appearance에서 즉시
    /// 색상이 굳어진다. 세 색상을 하나의 appearance에서 함께 해석해야 글자와 외곽선이
    /// 같은 라이트/다크 모드를 유지한다.
    struct HoverCalloutColors {
        var text: NSColor
        var background: NSColor
        var border: NSColor
    }

    static func hoverCalloutColors(for appearance: NSAppearance) -> HoverCalloutColors {
        HoverCalloutColors(
            text: snapshot(NSColor.labelColor, for: appearance),
            background: snapshot(NSColor.windowBackgroundColor, for: appearance),
            border: snapshot(NSColor.separatorColor, for: appearance))
    }

    private static func snapshot(_ color: NSColor, for appearance: NSAppearance) -> NSColor {
        var resolved = color
        appearance.performAsCurrentDrawingAppearance {
            resolved = NSColor(cgColor: color.cgColor) ?? color
        }
        return resolved
    }

    private var onOpenPopover: (() -> Void)?
    private var onHide: (() -> Void)?
    /// Tests pin motion on or off; nil follows Low Power Mode and Reduce Motion.
    private let motionOverride: Bool?
    /// Owned here and handed to the view once, so a click never rebuilds the hosting `rootView`.
    private let wobble = ClickWobble()
    private var isHovering = false
    /// The event text while the self-popped callout is up (nil otherwise, so it never shows on a later hover).
    private var eventPopText: String?
    private var eventPopExpiry: Task<Void, Never>?
    private var lastSeenEventSeq: Int?

    /// What a click on the pet does: an egg is prayed over, a hatched Pokémon is petted. A click never opens the popover.
    enum ClickAction: Equatable { case pray, pet }

    static func clickAction(subjectIsEgg: Bool) -> ClickAction { subjectIsEgg ? .pray : .pet }

    /// Praying refreshes usage every 30 prayers (30, 60, 90...), the same step as the hover quip, so the egg's
    /// progress moves without a request per click.
    static let prayersPerRefresh = L.prayersPerQuip
    /// How long the callout stays up on its own when a hatch / evolution / graduation / Ditto line arrives.
    static let eventPopDuration: Duration = .seconds(6)

    /// Pop the callout only for an event not shown yet, while the pet is on screen and no speech bubble is up. An event that arrives when it cannot pop is dropped, not queued.
    static func shouldPopEvent(eventSeq: Int?, lastSeenSeq: Int?, petVisible: Bool, bubbleShowing: Bool) -> Bool {
        guard let eventSeq, eventSeq != lastSeenSeq else { return false }
        return petVisible && !bubbleShowing
    }

    /// Minimum gap between prayer-triggered refreshes. A refresh also queries the limit endpoints
    /// (Claude, Codex, Cursor, Antigravity), which have their own rate limits.
    static let prayerRefreshInterval: TimeInterval = 30

    /// How many refresh milestones `count` prayers have passed.
    static func prayerRefreshMilestone(for count: Int) -> Int { max(0, count) / prayersPerRefresh }

    /// Refresh once a milestone is passed that was not refreshed yet AND the floor since the last refresh has passed.
    /// A milestone held back by the floor is not lost: the next click after the floor still sees it as new.
    static func shouldRefreshOnPrayer(count: Int, lastRefreshedMilestone: Int, lastRefreshAt: Date?, now: Date) -> Bool {
        guard prayerRefreshMilestone(for: count) > lastRefreshedMilestone else { return false }
        guard let lastRefreshAt else { return true }
        return now.timeIntervalSince(lastRefreshAt) >= prayerRefreshInterval
    }

    private lazy var clickRouter = PetClickRouter(
        pray: { [weak self] in self?.companion.pray() },
        prayerCount: { [weak self] in self?.companion.state.eggPrayers?.count ?? 0 },
        didPray: { [weak self] in self?.refreshHoverAfterPrayer() },
        spawnEmoji: { [weak self] in self?.touched(slot: 0, with: .prayer) },
        refreshUsage: { [weak self] in
            guard let store = self?.store else { return }
            Task { await store.refresh() }
        },
        pet: { [weak self] in self?.touched(slot: 0) },
        clock: clock)

    private let clock: () -> Date

    init(store: UsageStore, companion: CompanionStore, defaults: UserDefaults = .standard,
         clock: @escaping () -> Date = Date.init,
         onOpenPopover: (() -> Void)? = nil, onHide: (() -> Void)? = nil,
         motionOverride: Bool? = nil, crowd: PetCrowd = PetCrowd(), layoutStore: FloatingPetLayoutStore? = nil) {
        self.clock = clock
        self.crowd = crowd
        self.layoutStore = layoutStore
            ?? (defaults === UserDefaults.standard ? .shared : FloatingPetLayoutStore(defaults: defaults))
        self.store = store
        self.companion = companion
        self.defaults = defaults
        self.motionOverride = motionOverride
        self.onOpenPopover = onOpenPopover
        self.onHide = onHide
        super.init()
        lastSeenEventSeq = companion.latestEvent?.seq   // an event from before the pet existed is not news
        lastSeenCheerSeq = companion.cheerSeq
        observeSettings()
        observePowerState()
        observeReduceMotion()
        observeScreens()
        sync()
    }

    static func isClick(from start: NSPoint, to end: NSPoint,
                        thresholdSquared: CGFloat = clickThresholdSquared) -> Bool {
        let dx = end.x - start.x, dy = end.y - start.y
        return dx * dx + dy * dy < thresholdSquared
    }

    func setDisplayAwake(_ awake: Bool) {
        displayAwake = awake
        sync()
    }

    private func observeSettings() {
        withObservationTracking {
            _ = store.floatingPetEnabled
            _ = store.floatingPetSize
            _ = store.floatingPetAgentActivity
            _ = store.currentBubbleAlert
            _ = store.todayTotalTokens
            _ = store.highestLimitUtilization
            _ = store.limitDisplayMode   // hover 툴팁 %가 파생되는 값 — 수동 관찰 표면은 파생 원천을 직접 추적(defect-log §표시·UI)
            _ = companion.language
            _ = companion.sulkIdle   // hover tooltip suffix
            _ = companion.state.eggPrayers   // hover text shows the prayer count
            _ = companion.latestEvent        // hover text shows the latest hatch / evolution line
            _ = companion.representativeSubject
            _ = companion.partySubjects
            _ = companion.cheerSeq
            _ = layoutStore.prefs
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.sync()
                self.popEventIfNew()
                self.cheerIfNew()
                self.observeSettings()
            }
        }
    }

    private func observePowerState() {
        powerObserver = NotificationCenter.default.addObserver(
            forName: NSNotification.Name.NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.sync() }
        }
    }

    private func observeReduceMotion() {
        reduceMotionObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.sync() }
        }
    }

    /// A display added, removed or resized: place the pets again so every one stays on screen.
    private func observeScreens() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.sync() }
        }
    }

    static func shouldAnimate(lowPower: Bool) -> Bool { !lowPower }

    private var motionAllowed: Bool {
        if let motionOverride { return motionOverride }
        return Self.allowsMotion(
            animated: Self.shouldAnimate(lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled),
            reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    private var agentEnabled: Bool { store.floatingPetEnabled && store.floatingPetAgentActivity }

    var isBobbing: Bool { agentModel.bobs }

    // MARK: Agent activity

    /// Entry point for `poketokenbar://agent` URLs. Dropped while the pet or the setting is off.
    func handleAgentEvent(_ event: AgentActivityEvent) {
        guard agentEnabled else { return }
        tracker.apply(event, now: Date())
        agentDidChange()
    }

    private func agentDidChange() {
        let summary = tracker.summary
        agentModel.summary = summary
        crowd.speechOnMain = showingBubble
        agentModel.bobs = Self.shouldBob(working: summary.working, motionAllowed: motionAllowed)
        scheduleAgentExpiry()
        if summary.done != nil {
            if let p = panel, Self.runsToCursor(phase: runPhase, motionAllowed: motionAllowed, panelVisible: p.isVisible) {
                runToCursor(p)
            } else {
                sync()
            }
        } else {
            returnHome()
        }
    }

    /// One timer at the tracker's deadline — none while idle or waiting.
    private func scheduleAgentExpiry() {
        agentTimer?.invalidate()
        agentTimer = nil
        guard let deadline = tracker.deadline else { return }
        let timer = Timer(fire: deadline, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.expireAgentActivity(now: Date()) }
        }
        RunLoop.main.add(timer, forMode: .common)
        agentTimer = timer
    }

    /// Timer callback. A fire before the deadline re-arms instead of leaving the state stuck.
    func expireAgentActivity(now: Date) {
        agentTimer?.invalidate()   // this call is the fire; a still-early state must arm a new one
        agentTimer = nil
        if tracker.expire(now: now) { agentDidChange() } else { scheduleAgentExpiry() }
    }

    /// When the pending expiry fires; nil while nothing is armed.
    var agentExpiryFireDate: Date? {
        guard let agentTimer, agentTimer.isValid else { return nil }
        return agentTimer.fireDate
    }

    private func resetAgent() {
        tracker.reset()
        agentTimer?.invalidate()
        agentTimer = nil
        agentModel.summary = AgentActivitySummary()
        agentModel.bobs = false
        runPhase = .home
        runGeneration += 1
    }

    private func runToCursor(_ p: NSPanel) {
        let cursor = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(cursor, $0.frame, false) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { sync(); return }
        let frame = beginRun(cursor: cursor, visibleFrame: visible)
        hideHoverCallout()
        animate(p, to: frame) {}
    }

    /// Leaves home for a spot next to the cursor and returns the panel frame to animate to.
    func beginRun(cursor: NSPoint, visibleFrame: NSRect) -> NSRect {
        let arrangement = self.arrangement
        let size = arrangement.bounds(showingBubble: true).size
        let origin = Self.runPanelOrigin(cursor: cursor, panelSize: size, visibleFrame: visibleFrame)
        runPhase = .away
        let inset = arrangement.mainInset(showingBubble: true)
        awayPetOrigin = NSPoint(x: origin.x + inset.x, y: origin.y + inset.y)
        return NSRect(origin: origin, size: size)
    }

    private func returnHome() {
        guard runPhase == .away, let p = panel, p.isVisible else {
            if runPhase == .away { runPhase = .home }
            sync()
            return
        }
        guard motionAllowed else {
            runPhase = .home
            sync()
            return
        }
        runPhase = .returning
        let frame = targetFrame(showingBubble: showingBubble)
        animate(p, to: frame) { [weak self] in
            guard let self, self.runPhase == .returning else { return }
            self.runPhase = .home
            self.sync()
        }
    }

    private func animate(_ p: NSPanel, to frame: NSRect, completion: @escaping @MainActor () -> Void) {
        runGeneration += 1
        let generation = runGeneration
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Self.agentRunDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            p.animator().setFrame(frame, display: true)
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.runGeneration == generation else { return }
                completion()
            }
        })
    }

    /// A click answers waiting/done agents, then prays over an egg or pets a hatched pet.
    func petClicked() {
        if tracker.dismissBubble() { agentDidChange() }
        companion.growByClick()
        let subject = companion.representativeSubject
        CryPlayer.shared.play(speciesID: subject.speciesID, form: subject.form)
        crowd.clicked(slot: 0)
        wobble.wobble()
        clickRouter.handle(subjectIsEgg: subject.speciesID == nil)
    }

    /// Context-menu Open always opens, including when the representative is an egg.
    private func openPopover() {
        if tracker.dismissBubble() { agentDidChange() }
        onOpenPopover?()
    }

    /// Panel size for a given pet size and bubble visibility. Pure — tested without AppKit layout.
    static func panelSize(petSize: CGFloat, showingBubble: Bool, layout: PetRowLayout = .single) -> NSSize {
        let width = layout.panelWidth(petSize: petSize, bubbleWidth: showingBubble ? bubbleMinWidth : nil)
        return NSSize(width: width, height: showingBubble ? petSize + bubbleHeadroom : petSize)
    }

    /// The main pet's distance from the panel's left edge: centered alone, beside its friends otherwise.
    static func mainXInset(petSize: CGFloat, panelSize: NSSize, layout: PetRowLayout, showingBubble: Bool) -> CGFloat {
        guard layout.friendCount > 0 else { return max(0, (panelSize.width - petSize) / 2) }
        return layout.mainXOffset(petSize: petSize, bubbleWidth: showingBubble ? bubbleMinWidth : nil)
    }

    static func panelOrigin(petOrigin: NSPoint, petSize: CGFloat, panelSize: NSSize,
                            layout: PetRowLayout = .single, showingBubble: Bool = false) -> NSPoint {
        let xInset = mainXInset(petSize: petSize, panelSize: panelSize, layout: layout, showingBubble: showingBubble)
        return NSPoint(x: petOrigin.x - xInset, y: petOrigin.y)
    }

    static func petOrigin(panelOrigin: NSPoint, petSize: CGFloat, panelSize: NSSize,
                          layout: PetRowLayout = .single, showingBubble: Bool = false) -> NSPoint {
        let xInset = mainXInset(petSize: petSize, panelSize: panelSize, layout: layout, showingBubble: showingBubble)
        return NSPoint(x: panelOrigin.x + xInset, y: panelOrigin.y)
    }

    /// Friends split around the main pet as evenly as the screen's room on each side allows.
    static func friendsLeftCount(petOrigin: NSPoint, petSize: CGFloat, friendCount: Int, visibleFrame: NSRect) -> Int {
        let slot = PetRowLayout.friendSlotWidth(petSize: petSize)
        let leftRoom = Int(max(0, petOrigin.x - visibleFrame.minX) / slot)
        let rightRoom = Int(max(0, visibleFrame.maxX - petOrigin.x - petSize) / slot)
        return PetRowLayout.leftCount(friendCount: friendCount, leftRoom: leftRoom, rightRoom: rightRoom)
    }

    /// Measure speech-bubble chrome for a title/body at the fixed content width (wrapping).
    /// Pure AppKit typography — keeps the layout test free of SwiftUI hosting.
    /// The alert text, with its Claude account only when it still fits: the percentage matters more.
    static func bubbleBody(for alert: UsageStore.LimitAlert, title: String, l: L) -> String {
        let full = alert.body(l)
        guard alert.account != nil, measureSpeechBubbleLayout(title: title, body: full).wouldTruncate else { return full }
        return alert.body(l, withAccount: false)
    }

    static func measureSpeechBubble(title: String, body: String,
                                    contentWidth: CGFloat = bubbleContentWidth) -> NSSize {
        measureSpeechBubbleLayout(title: title, body: body, contentWidth: contentWidth).size
    }

    /// Layout the view draws: unconstrained chrome (`size`) plus wrap count and
    /// single-line widths. `size.width` is clamped to the column (cannot fail a
    /// `≤ panel.width` assert); `unclamped*Width` is the check that can.
    static func measureSpeechBubbleLayout(title: String, body: String,
                                          contentWidth: CGFloat = bubbleContentWidth) -> SpeechBubbleLayout {
        let titleFont = NSFont.systemFont(ofSize: 11, weight: .bold)
        let bodyFont = NSFont.systemFont(ofSize: 10)
        let wrap = NSSize(width: contentWidth, height: 10_000)
        let unclamped = NSSize(width: CGFloat.greatestFiniteMagnitude, height: 10_000)
        let opts: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        let titleRect = (title as NSString).boundingRect(
            with: wrap, options: opts, attributes: [.font: titleFont])
        let bodyRect = (body as NSString).boundingRect(
            with: wrap, options: opts, attributes: [.font: bodyFont])
        let unclampedTitle = (title as NSString).boundingRect(
            with: unclamped, options: opts, attributes: [.font: titleFont])
        let unclampedBody = (body as NSString).boundingRect(
            with: unclamped, options: opts, attributes: [.font: bodyFont])
        let textWidth = min(contentWidth, max(titleRect.width, bodyRect.width))
        let textHeight = ceil(titleRect.height) + 2 + ceil(bodyRect.height)
        // Match SpeechBubbleView: horizontal padding ×2, vertical 6, bottom pad 6 for the tail.
        let hPad = bubbleHorizontalPadding * 2
        let bodyLineCount = wrappedLineCount(body, font: bodyFont, width: contentWidth)
        return SpeechBubbleLayout(
            size: NSSize(width: textWidth + hPad, height: textHeight + 12 + 6),
            bodyLineCount: bodyLineCount,
            unclampedTitleWidth: unclampedTitle.width,
            unclampedBodyWidth: unclampedBody.width,
            wouldTruncate: bodyLineCount > bubbleBodyLineLimit)
    }

    /// Wrap count at `width` using the same `boundingRect` path as `size`, so a
    /// height-jump fixture and `bodyLineCount` cannot disagree.
    private static func wrappedLineCount(_ string: String, font: NSFont, width: CGFloat) -> Int {
        guard !string.isEmpty else { return 0 }
        let opts: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        let wrapped = (string as NSString).boundingRect(
            with: NSSize(width: width, height: 10_000), options: opts, attributes: [.font: font])
        let single = ("Ay" as NSString).boundingRect(
            with: NSSize(width: 10_000, height: 10_000), options: opts, attributes: [.font: font])
        let unit = max(single.height, 1)
        return max(1, Int((wrapped.height / unit).rounded()))
    }

    private func sync() {
        if !agentEnabled, !tracker.agents.isEmpty || runPhase != .home { resetAgent() }
        crowd.speechOnMain = showingBubble
        if !layoutStore.prefs.members.isEmpty { layoutStore.forget(keeping: Self.layoutIDs(companion.state)) }
        guard store.floatingPetEnabled, displayAwake else { hide(); return }
        updateFriendSide()
        show()
    }

    /// The friends cheer when the active Pokémon hatches, evolves, graduates or reveals as Ditto.
    private func cheerIfNew() {
        guard companion.cheerSeq != lastSeenCheerSeq else { return }
        lastSeenCheerSeq = companion.cheerSeq
        if panel?.isVisible == true { crowd.cheer() }
    }

    private func configureCrowd(active: Bool) {
        crowd.configure(order: arrangement.order, motionAllowed: motionAllowed, active: active)
    }

    /// A click on friend `index`: it reacts, cries and wears a heart. No growth, and the main pet's click interval is untouched.
    func friendClicked(_ index: Int) {
        guard companion.friendSubjects.indices.contains(index) else { return }
        let friend = companion.friendSubjects[index]
        if !friend.isEgg { CryPlayer.shared.play(speciesID: friend.speciesID, form: friend.form) }
        crowd.clicked(slot: index + 1)
    }

    /// The pet at `point`, in panel coordinates with y up.
    func hit(at point: NSPoint) -> PetRowLayout.Hit {
        let arrangement = self.arrangement
        let inset = arrangement.mainInset(showingBubble: showingBubble)
        return arrangement.hit(CGPoint(x: point.x - inset.x, y: point.y - inset.y))
    }

    /// The pets as last placed; before the first placement, as they would be placed now.
    var arrangement: FloatingPetArrangement { arrangementModel.arrangement ?? place().arrangement }

    private var partyIDs: [String] { companion.partySubjects.map(\.id) }

    private var savedHome: NSPoint {
        if let x = defaults.object(forKey: Self.originXKey) as? Double,
           let y = defaults.object(forKey: Self.originYKey) as? Double {
            return NSPoint(x: x, y: y)
        }
        return Self.defaultPetOrigin(petSize: CGFloat(store.floatingPetSize))
    }

    private static func visibleFrame(containing point: NSPoint) -> NSRect? {
        (NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main)?.visibleFrame
    }

    /// The arrangement at the saved home (or the run's spot), with a live friend drag, fitted to that screen.
    private func place() -> (arrangement: FloatingPetArrangement, home: CGPoint) {
        var prefs = layoutStore.prefs
        if let drag = friendDragPosition { prefs.members[drag.id, default: .init()].position = drag.position }
        let home = runPhase == .away ? awayPetOrigin ?? savedHome : savedHome
        let ids = partyIDs
        return FloatingPetArrangement.placed(
            prefs: prefs, mainID: ids.first, friendIDs: ids.dropFirst().map { $0 },
            petSize: CGFloat(store.floatingPetSize), leftCount: crowd.friendsLeftCount, home: home,
            visibleFrame: Self.visibleFrame(containing: home))
    }

    /// Picks the side of the flowing friends at the saved home (never while the pet is running).
    private func updateFriendSide() {
        guard runPhase == .home else { return }
        let home = savedHome
        guard let visible = Self.visibleFrame(containing: home) else { return }
        let prefs = layoutStore.prefs
        let flowing = partyIDs.dropFirst().filter { !prefs.member($0).hidden && prefs.member($0).position == nil }
        crowd.friendsLeftCount = FloatingPetArrangement.leftCount(
            prefs: prefs, flowingCount: flowing.count, home: home, petSize: CGFloat(store.floatingPetSize),
            visibleFrame: visible)
    }

    /// A drag that started on friend `index` moves only that friend, kept on screen. Returns false when the whole pet
    /// should move instead: while it runs, or when the friend is not shown.
    @discardableResult
    func friendDragged(_ index: Int, by translation: CGSize, ended: Bool) -> Bool {
        guard runPhase == .home, companion.friendSubjects.indices.contains(index) else { return false }
        let id = companion.friendSubjects[index].id
        let arrangement = self.arrangement
        if friendDragStart?.id != id {
            guard let frame = arrangement.frame(slot: index + 1) else { return false }
            friendDragStart = (id, frame.origin)
        }
        guard let start = friendDragStart, let frame = arrangement.frame(slot: index + 1) else { return false }
        var origin = CGPoint(x: start.origin.x + translation.width, y: start.origin.y + translation.height)
        if let home = placedHome, let visible = Self.visibleFrame(containing: home) {
            origin = Self.clampedFriendOrigin(origin, size: frame.size, home: home, visibleFrame: visible)
        }
        let position = CGPoint(x: origin.x / arrangement.petSize, y: origin.y / arrangement.petSize)
        if ended {
            friendDragStart = nil
            friendDragPosition = nil
            layoutStore.setPosition(id, position)
        } else {
            friendDragPosition = (id, position)
        }
        sync()
        return true
    }

    /// Every Pokémon or egg that can still come back to the party; layout settings of any other id are dropped.
    static func layoutIDs(_ state: CompanionState) -> (String) -> Bool {
        var ids = state.ownedInstanceIDs.union(state.party).union(state.storedEggs.keys)
        if let egg = state.eggID { ids.insert(egg) }
        return { ids.contains($0) }
    }

    /// A friend's box origin (from the main pet's origin) moved so the whole box stays inside `visibleFrame`.
    static func clampedFriendOrigin(_ origin: CGPoint, size: CGSize, home: CGPoint, visibleFrame: CGRect) -> CGPoint {
        CGPoint(x: min(max(origin.x, visibleFrame.minX - home.x), visibleFrame.maxX - home.x - size.width),
                y: min(max(origin.y, visibleFrame.minY - home.y), visibleFrame.maxY - home.y - size.height))
    }

    /// The layout items of the right-click menu for the pet under the click.
    func layoutMenuItems(for target: PetRowLayout.Hit) -> [NSMenuItem] {
        FloatingPetLayoutMenu.items(l: L(companion.language), store: layoutStore, partyIDs: partyIDs, target: target)
    }

    private var showingBubble: Bool {
        Self.isShowingBubble(alertActive: store.currentBubbleAlert != nil, agent: tracker.summary)
    }

    /// Build once per animation mode; callbacks share the controller's click and bubble routing.
    func makeHostingView(animated: Bool) -> PetHostingView {
        let hosting = PetHostingView(rootView: AnyView(
            FloatingPetView(animated: animated, agent: agentModel, wobble: wobble, crowd: crowd,
                            arrangement: arrangementModel)
                .environment(store).environment(companion)))
        hosting.onOpenPopover = { [weak self] in self?.openPopover() }
        hosting.onClick = { [weak self] in self?.petClicked() }
        hosting.onFriendClick = { [weak self] index in self?.friendClicked(index) }
        hosting.hitAt = { [weak self] point in self?.hit(at: point) ?? .main }
        hosting.onFriendDrag = { [weak self] index, translation, ended in
            self?.friendDragged(index, by: translation, ended: ended) ?? false
        }
        hosting.layoutMenuItems = { [weak self] target in self?.layoutMenuItems(for: target) ?? [] }
        hosting.onDragEnd = { [weak self] in self?.sync() }
        hosting.onStroke = { [weak self] hit in
            switch hit {
            case .main: self?.touched(slot: 0)
            case .friend(let index): self?.touched(slot: index + 1)
            }
        }
        hosting.onHide = onHide
        hosting.onToggleBackView = { [weak self] in self?.store.alwaysFacesBack.toggle() }
        hosting.isBackViewOn = { [weak self] in self?.store.alwaysFacesBack ?? false }
        hosting.languageProvider = { [weak self] in self?.companion.language ?? .systemDefault }
        hosting.onHoverChange = { [weak self] hovering in
            self?.isHovering = hovering
            if hovering { self?.showHoverCallout() } else { self?.hideHoverCallout() }
        }
        return hosting
    }

    private func show() {
        let p = panel ?? makePanel()
        panel = p
        let wantAnimated = Self.shouldAnimate(lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
        if p.contentView == nil || builtAnimated != wantAnimated {
            p.contentView = makeHostingView(animated: wantAnimated)
            builtAnimated = wantAnimated
        }
        if let hosting = p.contentView as? PetHostingView {
            hosting.toolTip = currentHoverText()
            hosting.strokeDistance = max(10, CGFloat(store.floatingPetSize) * 0.15)
        }
        agentModel.bobs = Self.shouldBob(working: tracker.summary.working, motionAllowed: motionAllowed)
        let frame = targetFrame(showingBubble: showingBubble)
        configureCrowd(active: true)
        p.setFrame(frame, display: true)
        p.orderFrontRegardless()
        if hoverPanel?.isVisible == true { showHoverCallout() }
    }

    /// A stroke or click on `slot` (0 = the main pet). Visual only: nothing is saved.
    private func touched(slot: Int, with bubble: PetCrowd.Bubble = .heart) {
        crowd.speechOnMain = showingBubble
        crowd.touched(slot: slot, with: bubble)
    }

    /// Show the callout by itself for `eventPopDuration` when a new event arrived. One-shot task, no standing timer.
    private func popEventIfNew() {
        guard let event = companion.latestEvent, event.seq != lastSeenEventSeq else { return }
        let shouldPop = Self.shouldPopEvent(eventSeq: event.seq, lastSeenSeq: lastSeenEventSeq,
                                            petVisible: panel?.isVisible == true, bubbleShowing: showingBubble)
        lastSeenEventSeq = event.seq   // seen either way: a missed event is not queued
        guard shouldPop else { return }
        popLine(event.text)
    }

    private func popLine(_ text: String) {
        guard panel?.isVisible == true, !showingBubble else { return }
        eventPopText = text
        sync()   // refresh the native tooltip text too
        showHoverCallout()
        eventPopExpiry?.cancel()
        eventPopExpiry = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.eventPopDuration)
            guard !Task.isCancelled, let self else { return }
            self.eventPopText = nil
            self.sync()
            if self.isHovering { self.showHoverCallout() } else { self.hideHoverCallout() }
        }
    }

    private func hide() {
        eventPopExpiry?.cancel()
        eventPopText = nil
        hideHoverCallout()
        crowd.stop()
        // A hidden pet comes back at home, not where it last ran to.
        runPhase = .home
        runGeneration += 1
        guard let p = panel else { return }
        if p.isVisible { companion.flushPendingSave() }
        friendDragStart = nil
        friendDragPosition = nil
        p.orderOut(nil)
        p.contentView = nil
        builtAnimated = nil
    }

    private func currentHoverText() -> String {
        let l = L(companion.language)
        return FloatingPetView.hoverTooltip(
            todayTokens: store.todayTotalTokens,
            limitUtilization: store.highestLimitUtilization,
            mode: store.limitDisplayMode,
            l: l,
            sulkIdle: companion.sulkIdle,
            eventLine: eventPopText,
            prayers: companion.representativeSubject.speciesID == nil ? companion.state.eggPrayers?.count ?? 0 : 0)
            + "\n" + l.floatingPetHoverMenuHint
    }

    /// A prayer changes the count in the hover text. Rebuild it right here instead of waiting for the observation
    /// round trip: re-set the native tooltip and redraw the callout if it is open.
    private func refreshHoverAfterPrayer() {
        if let hosting = panel?.contentView as? PetHostingView {
            hosting.toolTip = nil
            hosting.toolTip = currentHoverText()
        }
        if hoverPanel?.isVisible == true { showHoverCallout() }
    }

    private func showHoverCallout() {
        guard let pet = panel, pet.isVisible else { return }
        // Speech takes priority over the hover/event callout.
        if showingBubble { hideHoverCallout(); return }
        let appearance = NSApp.effectiveAppearance
        let container = Self.hoverCalloutView(text: currentHoverText(), appearance: appearance)
        let size = container.frame.size

        let hp = hoverPanel ?? makeHoverPanel()
        hoverPanel = hp
        hp.appearance = appearance
        hp.contentView = container
        hp.setContentSize(size)
        let petFrame = pet.frame
        hp.setFrameOrigin(NSPoint(x: petFrame.midX - size.width / 2, y: petFrame.maxY + 6))
        hp.orderFrontRegardless()
    }

    static func hoverCalloutView(text: String, appearance: NSAppearance) -> NSView {
        let colors = hoverCalloutColors(for: appearance)
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 11)
        label.textColor = colors.text
        label.backgroundColor = .clear
        label.drawsBackground = false
        label.sizeToFit()

        let pad: CGFloat = 8
        let size = NSSize(width: label.bounds.width + pad * 2,
                          height: label.bounds.height + pad * 2)
        let container = NSView(frame: NSRect(origin: .zero, size: size))
        container.appearance = appearance
        container.wantsLayer = true
        container.layer?.backgroundColor = colors.background.cgColor
        container.layer?.cornerRadius = 8
        container.layer?.borderWidth = 0.5
        container.layer?.borderColor = colors.border.cgColor
        label.frame.origin = NSPoint(x: pad, y: pad)
        container.addSubview(label)
        return container
    }

    private func hideHoverCallout() {
        hoverPanel?.orderOut(nil)
        hoverPanel?.contentView = nil
    }

    private func makeHoverPanel() -> NSPanel {
        let p = NSPanel(contentRect: .zero,
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.ignoresMouseEvents = true
        p.animationBehavior = .none
        return p
    }

    /// Places the pets and returns the panel frame. Every pet lands on the screen holding the home; a home on no
    /// screen falls back to the main screen.
    private func targetFrame(showingBubble: Bool) -> NSRect {
        let placed = place()
        if arrangementModel.arrangement != placed.arrangement { arrangementModel.arrangement = placed.arrangement }
        placedHome = placed.home
        return Self.panelFrame(arrangement: placed.arrangement, home: placed.home, showingBubble: showingBubble)
    }

    static func panelFrame(arrangement: FloatingPetArrangement, home: CGPoint, showingBubble: Bool) -> NSRect {
        let inset = arrangement.mainInset(showingBubble: showingBubble)
        return NSRect(origin: NSPoint(x: home.x - inset.x, y: home.y - inset.y),
                      size: arrangement.bounds(showingBubble: showingBubble).size)
    }

    private static func defaultPetOrigin(petSize: CGFloat) -> NSPoint {
        guard let visible = NSScreen.main?.visibleFrame else { return NSPoint(x: 120, y: 120) }
        return NSPoint(x: visible.maxX - petSize - 24, y: visible.minY + 24)
    }

    private func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 200, height: 200),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isMovableByWindowBackground = false
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.becomesKeyOnlyIfNeeded = true
        p.allowsToolTipsWhenApplicationIsInactive = true
        p.animationBehavior = .none
        p.delegate = self
        return p
    }

    func windowDidMove(_ notification: Notification) {
        guard let p = panel, p.isVisible else { return }
        panelDidMove(panelOrigin: p.frame.origin,
                     userDragging: (p.contentView as? PetHostingView)?.isDragging ?? false)
        if hoverPanel?.isVisible == true { showHoverCallout() }
    }

    func panelDidMove(panelOrigin: NSPoint, userDragging: Bool) {
        let move = Self.resolveMove(phase: runPhase, userDragging: userDragging)
        if move.phase != runPhase {
            runPhase = move.phase
            runGeneration += 1   // the pending return is cancelled
            // Stop the in-flight run/return, or its remaining frames would become home.
            if let p = panel {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0
                    p.animator().setFrame(p.frame, display: false)
                }
            }
        }
        guard move.persist else { return }
        let inset = arrangement.mainInset(showingBubble: showingBubble)
        let pet = NSPoint(x: panelOrigin.x + inset.x, y: panelOrigin.y + inset.y)
        defaults.set(Double(pet.x), forKey: Self.originXKey)
        defaults.set(Double(pet.y), forKey: Self.originYKey)
    }
}

/// Routes a click on the pet. Praying always counts and spawns its emoji at once;
/// only the usage refresh it triggers is throttled (at growing prayer milestones, at most once per interval).
@MainActor
final class PetClickRouter {
    private let pray: () -> Void
    private let prayerCount: () -> Int
    private let didPray: () -> Void
    private let spawnEmoji: () -> Void
    private let refreshUsage: () -> Void
    private let pet: () -> Void
    private let clock: () -> Date
    private var lastPrayerRefreshAt: Date?
    /// In memory only: after a restart the first click past a milestone may refresh once more, which is harmless.
    private var lastRefreshedMilestone = 0

    init(pray: @escaping () -> Void, prayerCount: @escaping () -> Int, didPray: @escaping () -> Void = {}, spawnEmoji: @escaping () -> Void, refreshUsage: @escaping () -> Void,
         pet: @escaping () -> Void, clock: @escaping () -> Date) {
        self.pray = pray
        self.prayerCount = prayerCount
        self.didPray = didPray
        self.spawnEmoji = spawnEmoji
        self.refreshUsage = refreshUsage
        self.pet = pet
        self.clock = clock
    }

    func handle(subjectIsEgg: Bool) {
        switch FloatingPetController.clickAction(subjectIsEgg: subjectIsEgg) {
        case .pray:
            pray()
            spawnEmoji()
            didPray()
            let count = prayerCount()
            let milestone = FloatingPetController.prayerRefreshMilestone(for: count)
            if milestone < lastRefreshedMilestone { lastRefreshedMilestone = milestone }   // a new egg started over
            let now = clock()
            if FloatingPetController.shouldRefreshOnPrayer(count: count, lastRefreshedMilestone: lastRefreshedMilestone,
                                                           lastRefreshAt: lastPrayerRefreshAt, now: now) {
                lastRefreshedMilestone = milestone
                lastPrayerRefreshAt = now
                refreshUsage()
            }
        case .pet:
            pet()
        }
    }
}

final class PetHostingView: NSHostingView<AnyView> {
    var onOpenPopover: (() -> Void)?
    /// A click on the pet, however rapid. The controller decides between praying and petting; it never opens the popover.
    var onClick: (() -> Void)?
    /// A stroke over the main pet or a friend.
    var onStroke: ((PetRowLayout.Hit) -> Void)?
    /// A click that lands on friend `index` (0-based) instead of the main pet.
    var onFriendClick: ((Int) -> Void)?
    /// Which pet sits at a panel point (y up); the main pet when unset.
    var hitAt: (NSPoint) -> PetRowLayout.Hit = { _ in .main }
    /// A drag that began on friend `index`, by the pointer's travel; `true` on the last call. Returns false to move
    /// the whole pet instead.
    var onFriendDrag: ((Int, CGSize, Bool) -> Bool)?
    /// Layout items appended to the right-click menu for the pet under the click.
    var layoutMenuItems: (PetRowLayout.Hit) -> [NSMenuItem] = { _ in [] }
    var onDragEnd: (() -> Void)?
    /// Minimum horizontal travel (pt) for one stroke; scales with the pet size.
    var strokeDistance: CGFloat = 14
    private var petting = PettingDetector()
    private var strokeTarget: PetRowLayout.Hit = .main
    var onHide: (() -> Void)?
    var onToggleBackView: (() -> Void)?
    var isBackViewOn: () -> Bool = { false }
    var onHoverChange: ((Bool) -> Void)?
    var languageProvider: () -> AppLanguage = { .systemDefault }

    private var mouseDownScreen: NSPoint?
    private var originAtDown: NSPoint?
    private var didDrag = false
    private var downTarget: PetRowLayout.Hit = .main
    private enum DragMode { case group, friend(Int) }
    /// Picked once, when the pointer first passes the click threshold.
    private var dragMode: DragMode?

    /// True once the pointer moved the whole pet past the click threshold with the button held.
    var isDragging: Bool {
        if case .group = dragMode { return true }
        return false
    }

    /// An event's location in this view with y up, whichever way the view is flipped.
    func panelPoint(_ event: NSEvent) -> NSPoint {
        let local = convert(event.locationInWindow, from: nil)
        return NSPoint(x: local.x, y: isFlipped ? bounds.height - local.y : local.y)
    }

    override var mouseDownCanMoveWindow: Bool { false }

    static func isClick(from start: NSPoint, to end: NSPoint,
                        thresholdSquared: CGFloat = FloatingPetController.clickThresholdSquared) -> Bool {
        FloatingPetController.isClick(from: start, to: end, thresholdSquared: thresholdSquared)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseEnteredAndExited, .mouseMoved, .inVisibleRect],
            owner: self,
            userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { onHoverChange?(true) }
    override func mouseExited(with event: NSEvent) {
        petting.reset()
        onHoverChange?(false)
    }

    /// Tracking-area `mouseMoved` only arrives with no button pressed, so drags never count as strokes.
    override func mouseMoved(with event: NSEvent) {
        // Screen coordinates: the panel widens and re-centres when the bubble appears, which would
        // shift view-local x mid-gesture and fake or break a stroke.
        let target = hitAt(panelPoint(event))
        if target != strokeTarget { petting.reset(); strokeTarget = target }
        if petting.feed(x: NSEvent.mouseLocation.x, at: event.timestamp, minStroke: strokeDistance) {
            onStroke?(target)
        }
    }

    override func mouseDown(with event: NSEvent) {
        petting.reset()
        if event.modifierFlags.contains(.control) {
            showContextMenu(event)
            return
        }
        mouseDownScreen = NSEvent.mouseLocation
        originAtDown = window?.frame.origin
        didDrag = false
        dragMode = nil
        downTarget = hitAt(panelPoint(event))
    }

    override func mouseDragged(with event: NSEvent) {
        petting.reset()
        guard let start = mouseDownScreen else { return }
        let now = NSEvent.mouseLocation
        if !Self.isClick(from: start, to: now) { didDrag = true }
        guard didDrag else { return }
        let travel = CGSize(width: now.x - start.x, height: now.y - start.y)
        if dragMode == nil {
            if case .friend(let index) = downTarget, onFriendDrag?(index, travel, false) == true {
                dragMode = .friend(index)
                return
            }
            dragMode = .group
        }
        switch dragMode {
        case .friend(let index):
            _ = onFriendDrag?(index, travel, false)
        case .group, nil:
            guard let window, let origin = originAtDown else { return }
            window.setFrameOrigin(NSPoint(x: origin.x + travel.width, y: origin.y + travel.height))
        }
    }

    override func mouseUp(with event: NSEvent) {
        let dragged = didDrag
        let mode = dragMode
        defer {
            mouseDownScreen = nil
            originAtDown = nil
            didDrag = false
            dragMode = nil
            if dragged { onDragEnd?() }
        }
        guard let start = mouseDownScreen else { return }
        if case .friend(let index) = mode {
            let now = NSEvent.mouseLocation
            _ = onFriendDrag?(index, CGSize(width: now.x - start.x, height: now.y - start.y), true)
            return
        }
        guard !didDrag else { return }
        if Self.isClick(from: start, to: NSEvent.mouseLocation) {
            switch hitAt(panelPoint(event)) {
            case .main: onClick?()
            case .friend(let index): onFriendClick?(index)
            }
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        showContextMenu(event)
    }

    private func showContextMenu(_ event: NSEvent) {
        onHoverChange?(false)
        NSApp.activate(ignoringOtherApps: true)
        let l = L(languageProvider())
        let menu = NSMenu(title: "")
        menu.autoenablesItems = false
        let open = menu.addItem(withTitle: l.floatingPetMenuOpen,
                                action: #selector(handleOpen(_:)), keyEquivalent: "")
        open.target = self
        open.isEnabled = true
        let hide = menu.addItem(withTitle: l.floatingPetMenuHide,
                                action: #selector(handleHide(_:)), keyEquivalent: "")
        hide.target = self
        hide.isEnabled = true
        let backView = menu.addItem(withTitle: l.backViewLabel,
                                    action: #selector(handleToggleBackView(_:)), keyEquivalent: "")
        backView.target = self
        backView.isEnabled = true
        backView.state = isBackViewOn() ? .on : .off
        let layoutItems = layoutMenuItems(hitAt(panelPoint(event)))
        if !layoutItems.isEmpty { menu.addItem(.separator()) }
        layoutItems.forEach(menu.addItem)
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    @objc func handleOpen(_ sender: Any?) { onOpenPopover?() }
    @objc func handleHide(_ sender: Any?) { onHide?() }
    @objc func handleToggleBackView(_ sender: Any?) { onToggleBackView?() }
}

/// Agent state the controller pushes into the SwiftUI pet; already gated by the settings.
@MainActor
@Observable
final class FloatingPetAgentModel {
    var summary = AgentActivitySummary()
    var bobs = false
}

@MainActor
struct FloatingPetView: View {
    var animated: Bool = true
    var agent = FloatingPetAgentModel()
    /// Injectable so render tests stay offline and away from the real sprite cache.
    var spriteStore: SpriteStore = .shared
    var wobble = ClickWobble()
    /// Every emote over the pet and its friends; limit and agent speech take precedence over slot 0.
    var crowd = PetCrowd()
    /// Where the controller placed each pet. Nil lays out the default row from `crowd.friendsLeftCount`.
    var arrangement: FloatingPetArrangementModel?
    @Environment(UsageStore.self) private var store
    @Environment(CompanionStore.self) private var companion

    var body: some View {
        let bubble = FloatingPetController.bubble(limitAlert: store.currentBubbleAlert, agent: agent.summary)
        let friends = companion.friendSubjects
        let placed = arrangement?.arrangement ?? .row(petSize: CGFloat(store.floatingPetSize), friendCount: friends.count,
                                                     leftCount: crowd.friendsLeftCount)
        petStage(placed, bubble: bubble, friends: friends)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .animation(animated ? .spring(response: 0.3, dampingFraction: 0.7) : nil, value: bubble)
    }

    private func speechBubble(_ bubble: FloatingPetController.Bubble) -> some View {
        SpeechBubbleView(content: FloatingPetController.bubbleContent(bubble, l: L(companion.language)))
            .transition(.scale(scale: 0.8, anchor: .bottom).combined(with: .opacity))
    }

    private var minFrameDelay: TimeInterval {
        store.animationQuality.effectiveFrameFloor(lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
    }

    /// Every shown pet at its box in the arrangement, back to front. The bubble floats above the main pet without
    /// moving anyone, so friends stay put when it comes and goes.
    private func petStage(_ placed: FloatingPetArrangement, bubble: FloatingPetController.Bubble?,
                          friends: [FriendSubject]) -> some View {
        let showing = FloatingPetController.isShowingBubble(
            alertActive: store.currentBubbleAlert != nil, agent: agent.summary)
        let bounds = placed.bounds(showingBubble: showing)
        return ZStack(alignment: .topLeading) {
            ForEach(Array(placed.pets.enumerated()), id: \.element.slot) { depth, pet in
                petView(pet, friends: friends, bubble: bubble)
                    .offset(x: pet.frame.minX - bounds.minX, y: bounds.maxY - pet.frame.maxY)
                    .zIndex(pet.slot == 0 && bubble != nil ? Double(placed.pets.count) : Double(depth))
            }
        }
        .frame(width: bounds.width, height: bounds.height, alignment: .topLeading)
    }

    @ViewBuilder
    private func petView(_ pet: FloatingPetArrangement.Pet, friends: [FriendSubject],
                         bubble: FloatingPetController.Bubble?) -> some View {
        let size = pet.frame.width
        if pet.slot == 0 {
            mainSprite(size: size, subject: companion.representativeSubject)
                .overlay(alignment: .top) {
                    HungFromTop(top: { -($0.height + FloatingPetController.bubbleGap) }) {
                        if let bubble {
                            speechBubble(bubble).fixedSize().petStageMark(.speech)
                        }
                    }
                }
        } else if friends.indices.contains(pet.slot - 1) {
            FriendSprite(friend: friends[pet.slot - 1], size: size, animated: animated,
                         minFrameDelay: minFrameDelay, spriteStore: spriteStore,
                         megaEvent: companion.megaEvolveEvent, reportsVisibleTop: true)
                .crowdMember(crowd, slot: pet.slot, size: size)
        }
    }

    private func mainSprite(size: CGFloat, subject: CompanionStore.RepresentativeSubject) -> some View {
        MegaEvolveStage(megaSpriteID: subject.megaSpriteID, size: size, event: companion.megaEvolveEvent,
                        animated: animated) { mega in
            SpriteView(speciesID: mega ?? subject.speciesID, size: size, animated: animated,
                       shiny: subject.isShiny,
                       minFrameDelay: minFrameDelay, spriteStore: spriteStore, form: mega == nil ? subject.heldForm ?? subject.form : nil,
                       back: companion.facesBack, female: mega == nil && subject.isFemale, reportsVisibleTop: true)
        }
            .crowdMember(crowd, slot: 0, size: size)
            // One-shot wobble per click; keyframes run once per trigger change, never in a loop.
            .keyframeAnimator(initialValue: 0.0, trigger: wobble.count) { sprite, angle in
                sprite.rotationEffect(.degrees(angle))
            } keyframes: { _ in
                KeyframeTrack {
                    LinearKeyframe(-9.0, duration: 0.06)
                    LinearKeyframe(9.0, duration: 0.10)
                    LinearKeyframe(-5.0, duration: 0.08)
                    LinearKeyframe(0.0, duration: 0.06)
                }
            }
            .frame(width: size, height: size)
            .modifier(AgentBob(active: agent.bobs))
            .zIndex(0)
    }

    /// `sulkIdle` > 0 appends how long the companion has been sulking: hours below 48 h, days from there.
    static func hoverTooltip(todayTokens: Int, limitUtilization: Double?,
                             mode: UsageStore.LimitDisplayMode, l: L, sulkIdle: TimeInterval = 0,
                             eventLine: String? = nil, prayers: Int = 0) -> String {
        let usage = TokenFormatter.grouped(todayTokens)
        var base = l.floatingPetHoverTokensOnly(usage)
        if let pct = limitUtilization {
            let percent = TokenFormatter.percent(UsageStore.displayPercent(pct, mode: mode))
            base = l.floatingPetHoverWithLimit(usage, mode == .remaining ? l.percentRemaining(percent) : percent)
        }
        if sulkIdle > 0 {
            let hours = Int(sulkIdle / 3600)
            base += " · " + (hours < 48 ? l.floatingPetHoverSulkHours(hours) : l.floatingPetHoverSulkDays(hours / 24))
        }
        if let eventLine { base += "\n" + eventLine }
        return prayers > 0 ? base + "\n" + l.prayerHoverLine(prayers) : base
    }
}

/// Bumped on every click on the pet; the sprite wobbles once per change. Pure presentation state.
@MainActor @Observable
final class ClickWobble {
    private(set) var count = 0

    func wobble() { count += 1 }
}

/// Two-frame squash toward the feet while an agent works, like the menu bar's static bob: no
/// interpolation, so the loop costs two redraws a second. A hop would clip — the panel is
/// sprite-tall. The state lives here so a tick re-runs only this modifier, not the pet's body
/// (sprite lookup, bubble measuring).
@MainActor
private struct AgentBob: ViewModifier {
    let active: Bool
    @State private var squashed = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: squashed ? 1.03 : 1, y: squashed ? 0.94 : 1, anchor: .bottom)
            .task(id: active) {
                squashed = false
                guard active else { return }   // idle leaves no loop behind
                let interval = FloatingPetController.agentBobInterval
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(interval), tolerance: .seconds(interval * 0.1))
                    guard !Task.isCancelled else { return }
                    squashed.toggle()
                }
            }
    }
}

/// Transient limit-alert or agent bubble. Width is capped so copy wraps instead of clipping the panel.
@MainActor
struct SpeechBubbleView: View {
    let content: FloatingPetController.SpeechBubbleContent

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(content.title)
                .font(.ptb(.body, weight: .bold))
                .foregroundColor(content.isCritical ? .red : .primary)
            Text(content.body)
                .font(.ptb(.small))
                .foregroundColor(.secondary)
                .lineLimit(FloatingPetController.bubbleBodyLineLimit)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: FloatingPetController.bubbleContentWidth, alignment: .leading)
        .padding(.horizontal, FloatingPetController.bubbleHorizontalPadding)
        .padding(.vertical, 6)
        .speechBubbleSurface()
    }
}

/// Detects a back-and-forth stroking motion from horizontal mouse samples. Pure, so it is
/// unit-testable without AppKit events (same style as `FloatingPetController.isClick`).
struct PettingDetector {
    /// Direction reversals needed within `window` to count as stroking.
    static let requiredReversals = 3
    static let window: TimeInterval = 1.2

    private var direction: CGFloat = 0      // 0 = not moving far enough yet, else -1 / +1
    private var extremeX: CGFloat = 0       // furthest x reached in the current direction
    private var lastTimestamp: TimeInterval?
    private var reversalTimes: [TimeInterval] = []

    mutating func reset() { self = PettingDetector() }

    /// Feed one mouse sample. Returns true when this sample completes a reversal and the
    /// recent wiggle has at least `requiredReversals` of them. Every stroke must travel
    /// `minStroke` points, so jitter and slow drifting never reverse.
    mutating func feed(x: CGFloat, at time: TimeInterval, minStroke: CGFloat) -> Bool {
        guard let last = lastTimestamp, time - last <= Self.window else {
            reset()
            lastTimestamp = time
            extremeX = x
            return false
        }
        lastTimestamp = time
        reversalTimes.removeAll { time - $0 > Self.window }

        if direction == 0 {
            guard abs(x - extremeX) >= minStroke else { return false }
            direction = x > extremeX ? 1 : -1
            extremeX = x
            return false
        }
        if (x - extremeX) * direction > 0 {     // still travelling the same way
            extremeX = x
            return false
        }
        guard (extremeX - x) * direction >= minStroke else { return false }
        direction = -direction
        extremeX = x
        reversalTimes.append(time)
        return reversalTimes.count >= Self.requiredReversals
    }
}
