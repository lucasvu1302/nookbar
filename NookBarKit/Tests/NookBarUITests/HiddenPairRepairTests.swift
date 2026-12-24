import Foundation
import NookBarCore
import Testing

@testable import NookBarUI

/// Hidden's divider, filler and extension put back in order after macOS reordered them (SPEC-FURL-2026-12-24-001): what
/// the collapsed zones notice, and when a repair runs, waits, comes back and gives up.
@Suite("Hidden pair repair")
struct HiddenPairRepairTests {
    private func wait(seconds: Double = 2, until condition: () -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return condition()
    }

    private func pause() async {
        try? await Task.sleep(for: .milliseconds(60))
    }

    // MARK: - R1: the collapsed zones notice

    final class Log {
        var events: [ZoneEvent] = []
        var looks: [Bool] = []
        var lines: [String] {
            events.map(\.logLine).filter { $0.hasPrefix("Hidden's items are out of their order") }
        }
    }

    /// The fake 2560 pt bar with the icon's window at `iconX`, collapsed as saved.
    private func collapsed(
        iconX: Double = 2097, displays: ZoneDisplays? = .both()
    ) async -> (FakeMenuBar, ZonesController, Log) {
        let bar = FakeMenuBar()
        bar.rightEdge = iconX + 40
        let (controller, _) = ZonesController.fake(bar: bar, displays: displays)
        let log = Log()
        controller.onEvent = { log.events.append($0) }
        controller.onHiddenPairLook = { log.looks.append($0) }
        await controller.start()
        controller.noteLaunchScanEnded()
        _ = await wait { controller.visibility == .collapsed && !controller.isChanging }
        return (bar, controller, log)
    }

    /// NookBar's items as macOS left them on 2026-12-24: the filler first, the divider against the icon.
    private func reorder(_ bar: FakeMenuBar) throws {
        bar.move(try #require(bar.item(.hiddenDivider)), to: bar.items.count - 2)
        bar.move(try #require(bar.item(.hiddenFiller)), to: 0)
    }

    private func putBack(_ bar: FakeMenuBar) throws {
        bar.move(try #require(bar.item(.hiddenFiller)), to: 2)
        bar.move(try #require(bar.item(.hiddenDivider)), to: 2)
    }

    @Test("R1.a, U2: a divider against the icon is noticed once, logged in names and numbers, and is no problem")
    func noticesTheReorder() async throws {
        let (bar, controller, log) = await collapsed()
        #expect(!controller.hiddenPairMisplaced)
        #expect(log.looks.last == false)
        try reorder(bar)
        #expect(bar.item(.hiddenDivider)?.drawn == true)
        #expect(bar.item(.hiddenExtension)?.drawn == false)
        #expect(await wait { controller.hiddenPairMisplaced })
        #expect(log.looks.last == true)
        #expect(
            log.lines == [
                "Hidden's items are out of their order: hidden-divider at 881, hidden-filler not drawn, "
                    + "hidden-extension not drawn, icon at 2097"
            ])
        #expect(controller.canArrange)
        #expect(!controller.isOutOfOrder)
        #expect(controller.notices.isEmpty)
        #expect(controller.visibility == .collapsed)
    }

    @Test("R1.e: a filler between the extension and the icon is noticed")
    func noticesTheFillerOnTheRight() async throws {
        let (bar, controller, _) = await collapsed()
        bar.move(try #require(bar.item(.hiddenFiller)), to: bar.items.count - 2)
        #expect(await wait { controller.hiddenPairMisplaced })
    }

    @Test("R1.b: items in order are left alone, also with the filler covered by another window", .tags(.negative))
    func inOrder() async throws {
        let (bar, controller, log) = await collapsed()
        let filler = try #require(bar.item(.hiddenFiller))
        filler.drawn = false
        filler.onChange?()
        await pause()
        #expect(!controller.hiddenPairMisplaced)
        #expect(!log.looks.contains(true))
        #expect(log.lines.isEmpty)
    }

    @Test(
        "R1.d: one display, or an icon so far left that the filler needs no length, asks for nothing", .tags(.negative),
        arguments: [true, false])
    func whereTheFillerHasNoRule(oneDisplay: Bool) async throws {
        let (bar, controller, log) = await collapsed(
            iconX: oneDisplay ? 2097 : 1970, displays: oneDisplay ? ZoneDisplays([ZoneDisplays.mainA]) : .both())
        try reorder(bar)
        await pause()
        #expect(!controller.hiddenPairMisplaced)
        #expect(!log.looks.contains(true))
        #expect(log.lines.isEmpty)
    }

    @Test("R1.d: a filler macOS dropped this session asks for nothing", .tags(.negative))
    func afterADroppedFiller() async throws {
        let (bar, controller, log) = await collapsed()
        bar.drops = [.hiddenFiller]
        bar.rightEdge = 2037 + 40
        bar.layout()
        #expect(await wait { log.events.contains(.fillerOff) })
        bar.drops = []
        try reorder(bar)
        await pause()
        #expect(!controller.hiddenPairMisplaced)
        #expect(log.lines.isEmpty)
    }

    @Test("R1.f: Mission Control over the bar changes nothing and logs nothing new", .tags(.negative))
    func missionControlKeepsWhatWasSeen() async throws {
        let (bar, controller, log) = await collapsed()
        try reorder(bar)
        #expect(await wait { controller.hiddenPairMisplaced })
        bar.covered = true
        await pause()
        #expect(bar.item(.icon)?.drawn == false)
        #expect(controller.hiddenPairMisplaced)
        bar.covered = false
        await pause()
        #expect(controller.hiddenPairMisplaced)
        #expect(log.lines.count == 1)
    }

    @Test("R1: showing the zones ends no episode; a look that finds the order right does, and the next one is logged")
    func oneLineAnEpisode() async throws {
        let (bar, controller, log) = await collapsed()
        try reorder(bar)
        #expect(await wait { controller.hiddenPairMisplaced })
        controller.beginArranging()
        #expect(await wait { controller.everyZoneShown })
        #expect(!controller.hiddenPairMisplaced)
        controller.endArranging()
        #expect(await wait { controller.visibility == .collapsed && controller.hiddenPairMisplaced })
        #expect(log.lines.count == 1)
        try putBack(bar)
        #expect(await wait { !controller.hiddenPairMisplaced && log.looks.last == false })
        try reorder(bar)
        #expect(await wait { controller.hiddenPairMisplaced })
        #expect(log.lines.count == 2)
    }

    // MARK: - The arranging side

    static let hiddenItems: [FakeArrangeBar.Slot] = [
        .own(.alwaysHiddenDivider), .own(.alwaysHiddenExtension), .item("h1"), .item("h2"),
    ]
    /// The order of 2026-12-24, 14:44.
    static let reordered: [FakeArrangeBar.Slot] =
        [.own(.hiddenFiller)] + hiddenItems + [.own(.hiddenExtension), .own(.hiddenDivider), .own(.icon), .item("a")]
    static let inOrder: [FakeArrangeBar.Slot] =
        hiddenItems + [.own(.hiddenDivider), .own(.hiddenFiller), .own(.hiddenExtension), .own(.icon), .item("a")]
    static let layout = Arrangement(
        visible: [FakeArrangeBar.key("a")], hidden: [FakeArrangeBar.key("h1"), FakeArrangeBar.key("h2")])
    static let menuOpen = DragConditions(menuOpen: true)

    /// A controller over `slots` with Hidden collapsed. Runs show the zones and let them go; the bar is then looked at
    /// again, as `ZonesController` does after each collapse.
    private func rig(
        _ slots: [FakeArrangeBar.Slot] = HiddenPairRepairTests.reordered, profiles: ProfileSet? = nil,
        settings: NookBarSettings = .defaults, accessibility: Bool = true, recordsDrags: Bool = false
    ) -> LayoutRig {
        let bar = FakeArrangeBar(slots)
        bar.allowsControlDrags = true
        let rig = LayoutRig(
            bar: bar, saved: Self.layout, profiles: profiles, settings: settings, accessibility: accessibility,
            recordsDrags: recordsDrags)
        rig.zones.hiddenPairMisplaced = ControlRepair.hiddenPairMisplaced(in: bar.reading())
        rig.zones.onBeginArranging = { [zones = rig.zones] in
            zones.hiddenPairMisplaced = false
            zones.reflectsBarOrder = true
        }
        rig.zones.onEndArranging = { [zones = rig.zones, controller = rig.controller] in
            Self.look(zones, controller)
        }
        return rig
    }

    /// A look at the collapsed bar: its order as the zones would tell it.
    private static func look(_ zones: FakeZoneHolding, _ controller: LayoutController) {
        zones.reflectsBarOrder = false
        zones.hiddenPairMisplaced = ControlRepair.hiddenPairMisplaced(in: zones.bar.reading())
        controller.noteHiddenPairLook(misplaced: zones.hiddenPairMisplaced)
    }

    private func look(_ rig: LayoutRig) {
        Self.look(rig.zones, rig.controller)
    }

    /// What each repair ended with.
    private func results(_ rig: LayoutRig) -> [ArrangeResult] {
        rig.events.compactMap { if case .finished(.repair, let result) = $0 { result } else { nil } }
    }

    // MARK: - R2: at rest, with Hidden collapsed

    @Test("R2.a: the order of 2026-12-24 is put right in two drags, 2 s after the bar was looked at")
    func repairsAtRest() async {
        let rig = rig()
        look(rig)
        #expect(await rig.settle { results(rig) == [.done(drags: 2)] })
        #expect(rig.bar.slots == Self.inOrder)
        #expect(rig.zones.begins == 1)
        #expect(await rig.settle { rig.zones.ends == 1 })
        #expect(rig.time.sleeps.first == .seconds(2))
        await pause()
        #expect(rig.zones.begins == 1)
    }

    @Test(
        "R2.b, INV3: an open menu or a mouse just moved opens no zone; the looks come 2 to 30 s apart", .tags(.negative)
    )
    func waitsForRest() async {
        let rig = rig()
        rig.conditions.current = Self.menuOpen
        look(rig)
        #expect(await wait { rig.time.sleeps.count >= 7 })
        #expect(rig.zones.begins == 0)
        #expect(
            Array(rig.time.sleeps.prefix(7)) == [
                .seconds(2), .seconds(4), .seconds(8), .seconds(16), .seconds(30), .seconds(30), .seconds(30),
            ])
        rig.conditions.current = DragConditions(sinceMouseMoved: .seconds(1))
        await pause()
        #expect(rig.zones.begins == 0)
        #expect(rig.dragger.drags.isEmpty)
        rig.conditions.current = DragConditions(sinceMouseMoved: .seconds(2))
        #expect(await rig.settle { results(rig) == [.done(drags: 2)] })
        #expect(rig.bar.slots == Self.inOrder)
    }

    @Test(
        "R2.c, U1: without Accessibility, or in a copy that records its drags, nothing opens and nothing waits",
        .tags(.negative), arguments: [true, false])
    func neverWithoutDrags(records: Bool) async {
        let rig = rig(accessibility: records, recordsDrags: records)
        look(rig)
        await pause()
        #expect(rig.zones.begins == 0)
        #expect(rig.dragger.drags.isEmpty)
        #expect(rig.time.sleeps.isEmpty)
        #expect(rig.controller.lastArrangement == nil)
    }

    @Test("R2.d: a look the full reading contradicts opens the zones once, until a look finds the order right")
    func contradictedLook() async {
        let rig = rig(Self.inOrder)
        // The collapsed frames keep saying the order is wrong.
        rig.zones.onEndArranging = { [zones = rig.zones, controller = rig.controller] in
            zones.reflectsBarOrder = false
            zones.hiddenPairMisplaced = true
            controller.noteHiddenPairLook(misplaced: true)
        }
        rig.zones.hiddenPairMisplaced = true
        rig.controller.noteHiddenPairLook(misplaced: true)
        #expect(await rig.settle { results(rig) == [.done(drags: 0)] })
        await pause()
        #expect(rig.zones.begins == 1)
        #expect(rig.dragger.drags.isEmpty)
        rig.zones.onEndArranging = { [zones = rig.zones, controller = rig.controller] in
            Self.look(zones, controller)
        }
        look(rig)
        rig.bar.slots = Self.reordered
        look(rig)
        #expect(await rig.settle { results(rig) == [.done(drags: 0), .done(drags: 2)] })
        #expect(rig.bar.slots == Self.inOrder)
    }

    @Test(
        "R2.e: the wait ends when the order is right again, when the user shows Hidden, or when NookBar quits",
        .tags(.negative))
    func waitEnds() async {
        let righted = rig()
        righted.conditions.current = Self.menuOpen
        look(righted)
        righted.bar.slots = Self.inOrder
        look(righted)
        righted.conditions.current = DragConditions()
        await pause()
        #expect(righted.zones.begins == 0)

        let shown = rig()
        shown.conditions.current = Self.menuOpen
        look(shown)
        shown.zones.hiddenPairMisplaced = false
        shown.conditions.current = DragConditions()
        await pause()
        #expect(shown.zones.begins == 0)

        let quitting = rig()
        quitting.conditions.current = Self.menuOpen
        look(quitting)
        quitting.controller.stop()
        quitting.conditions.current = DragConditions()
        await pause()
        #expect(quitting.zones.begins == 0)
        look(quitting)
        await pause()
        #expect(quitting.zones.begins == 0)
    }

    @Test("R2.f, R4: menus that open once the zones show refuse the run; it comes back by itself, uncounted")
    func comesBackAfterRefusals() async {
        let rig = rig()
        rig.zones.onBeginArranging = { [zones = rig.zones, conditions = rig.conditions] in
            zones.hiddenPairMisplaced = false
            zones.reflectsBarOrder = true
            conditions.current = zones.begins <= 4 ? Self.menuOpen : DragConditions()
        }
        rig.zones.onEndArranging = { [zones = rig.zones, controller = rig.controller, conditions = rig.conditions] in
            conditions.current = DragConditions()
            Self.look(zones, controller)
        }
        look(rig)
        #expect(await rig.settle { results(rig).last == .done(drags: 2) })
        #expect(
            results(rig) == Array(repeating: .refused(.blocked(.menuOpen)), count: 4) + [.done(drags: 2)])
        #expect(rig.bar.slots == Self.inOrder)
    }

    @Test(
        "R2.g, INV4: another app's item left of the icon keeps its zone, also in Focus Mode or a locked profile",
        .tags(.negative), arguments: [true, false])
    func strangerKeepsItsZone(locked: Bool) async {
        var settings = NookBarSettings.defaults
        settings.profiles.mode = locked ? nil : .focusMode
        let rig = rig(
            [.own(.hiddenFiller)] + Self.hiddenItems + [
                .own(.hiddenExtension), .own(.hiddenDivider), .item("s"), .own(.icon), .item("a"),
            ],
            profiles: ProfileSample.set(work: ProfileSample.workLayout, everydayLocked: locked), settings: settings)
        look(rig)
        #expect(await rig.settle { results(rig) == [.done(drags: 2)] })
        #expect(
            rig.bar.slots == Self.hiddenItems + [
                .own(.hiddenDivider), .own(.hiddenFiller), .own(.hiddenExtension), .item("s"), .own(.icon), .item("a"),
            ])
        #expect(rig.controller.mode == (locked ? nil : .focusMode))
    }

    @Test("R2.h, INV4: another app's item between the extension and the divider stays in Hidden", .tags(.negative))
    func strangerInsideThePairStaysHidden() async {
        let rig = rig(
            [.own(.hiddenFiller)] + Self.hiddenItems + [
                .own(.hiddenExtension), .item("x"), .own(.hiddenDivider), .own(.icon), .item("a"),
            ])
        look(rig)
        #expect(await rig.settle { results(rig) == [.done(drags: 2)] })
        #expect(
            rig.bar.slots == Self.hiddenItems + [
                .item("x"), .own(.hiddenDivider), .own(.hiddenFiller), .own(.hiddenExtension), .own(.icon), .item("a"),
            ])
    }

    // MARK: - R3: from a reading with every zone shown

    /// A rig whose user keeps every zone shown: a run's end looks at nothing.
    private func shownRig(_ slots: [FakeArrangeBar.Slot] = HiddenPairRepairTests.reordered) -> LayoutRig {
        let rig = rig(slots)
        rig.zones.reflectsBarOrder = true
        rig.zones.hiddenPairMisplaced = false
        rig.zones.onBeginArranging = nil
        rig.zones.onEndArranging = nil
        return rig
    }

    @Test("R3.a: a menu open at the reading, or opened during the run, leaves the repair to the next reading")
    func nextReadingRepairs() async {
        let rig = shownRig()
        rig.conditions.current = Self.menuOpen
        rig.note()
        await pause()
        #expect(rig.zones.begins == 0)
        // The case of 14:43:46: the menu opens once the run has begun.
        rig.conditions.current = DragConditions()
        rig.zones.onBeginArranging = { [conditions = rig.conditions] in conditions.current = Self.menuOpen }
        rig.note()
        #expect(await rig.settle { results(rig) == [.refused(.blocked(.menuOpen))] })
        rig.zones.onBeginArranging = nil
        rig.conditions.current = DragConditions()
        rig.note()
        #expect(await rig.settle { results(rig).last == .done(drags: 2) })
        #expect(rig.bar.slots == Self.inOrder)
    }

    @Test("R3.b, R4.b: a later reorder is repaired too, three times in 10 minutes and again after them")
    func repairsAgainWithinTheBudget() async throws {
        let rig = shownRig()
        for round in 1...3 {
            rig.bar.slots = Self.reordered
            rig.note()
            #expect(await rig.settle { results(rig).count == round })
            #expect(rig.bar.slots == Self.inOrder)
        }
        rig.bar.slots = Self.reordered
        rig.note()
        await pause()
        #expect(results(rig) == Array(repeating: .done(drags: 2), count: 3))
        try await rig.time.sleep(.seconds(600))
        rig.note()
        #expect(await rig.settle { results(rig).count == 4 })
        #expect(rig.bar.slots == Self.inOrder)
    }

    @Test("R4.b: at rest, a fourth reorder in 10 minutes waits until they have passed")
    func atRestTheBudgetHolds() async {
        let rig = rig()
        let started = rig.time.now()
        for round in 1...3 {
            rig.bar.slots = Self.reordered
            look(rig)
            #expect(await rig.settle { results(rig).count == round })
        }
        #expect(started.duration(to: rig.time.now()) < .seconds(300))
        rig.bar.slots = Self.reordered
        look(rig)
        #expect(await rig.settle { results(rig).count == 4 })
        #expect(started.duration(to: rig.time.now()) >= .seconds(600))
        #expect(rig.bar.slots == Self.inOrder)
    }

    @Test("R3.c: a divider right of the extension is repaired with the filler already in place")
    func dividerOnTheRight() async {
        let rig = shownRig(
            Self.hiddenItems + [
                .own(.hiddenFiller), .own(.hiddenExtension), .own(.hiddenDivider), .own(.icon), .item("a"),
            ])
        rig.note()
        #expect(await rig.settle { results(rig) == [.done(drags: 1)] })
        #expect(rig.bar.slots == Self.inOrder)
    }

    // MARK: - R4: no fight

    @Test(
        "R4.a: drags macOS ignores are tried in one run only, until a reading shows the order right", .tags(.negative))
    func ignoredDrags() async {
        let rig = shownRig()
        rig.bar.ignoresDrags = true
        rig.note()
        #expect(await rig.settle { results(rig) == [.failed(.notReached, drags: 8)] })
        rig.note()
        rig.zones.hiddenPairMisplaced = true
        rig.controller.noteHiddenPairLook(misplaced: true)
        await pause()
        #expect(results(rig).count == 1)
        #expect(rig.zones.begins == 1)
        #expect(!rig.controller.isUnsettled)
        // The user put it right; macOS reorders it later.
        rig.bar.ignoresDrags = false
        rig.bar.slots = Self.inOrder
        rig.note()
        rig.bar.slots = Self.reordered
        rig.note()
        #expect(await rig.settle { results(rig).last == .done(drags: 2) })
    }

    @Test("R4.c: a menu that opens after the first drag ends the run; the next one finishes it, and both count")
    func blockedHalfway() async {
        let rig = shownRig()
        rig.dragger.afterDrop = { [conditions = rig.conditions] in
            await MainActor.run { conditions.current = Self.menuOpen }
        }
        rig.note()
        #expect(await rig.settle { results(rig) == [.failed(.blocked(.menuOpen), drags: 1)] })
        rig.dragger.afterDrop = nil
        rig.conditions.current = DragConditions()
        rig.note()
        #expect(await rig.settle { results(rig).last == .done(drags: 1) })
        #expect(rig.bar.slots == Self.inOrder)
        rig.bar.slots = Self.reordered
        rig.note()
        #expect(await rig.settle { results(rig).count == 3 })
        rig.bar.slots = Self.reordered
        rig.note()
        await pause()
        #expect(results(rig).count == 3)
    }

    // MARK: - R5: a locked screen, and Stop

    @Test("R5.a: a locked or sleeping screen is no rest, however long the mouse is still", .tags(.negative))
    func lockedScreen() async {
        let rig = rig()
        rig.conditions.current = DragConditions(screenAway: true)
        look(rig)
        #expect(await wait { rig.time.sleeps.count >= 7 })
        #expect(rig.zones.begins == 0)
        #expect(rig.dragger.drags.isEmpty)
        rig.conditions.current = DragConditions()
        #expect(await rig.settle { results(rig) == [.done(drags: 2)] })
        #expect(rig.bar.slots == Self.inOrder)
    }

    @Test(
        "R5.b: Stop before the queued repair begins drops it for good, and leaves no trace on Fix Order",
        .tags(.negative))
    func stoppedInTheQueue() async {
        let rig = shownRig()
        rig.note()
        rig.controller.cancel()
        await pause()
        #expect(await rig.settle { rig.zones.ends == 1 })
        rig.note()
        await pause()
        #expect(rig.dragger.drags.isEmpty)
        #expect(results(rig).isEmpty)
        // Fix Order is the user's own, and a reading that shows the order right lets NookBar repair again.
        rig.controller.repairControls()
        #expect(await rig.settle { results(rig) == [.done(drags: 2)] })
        #expect(rig.bar.slots == Self.inOrder)
        rig.bar.slots = Self.reordered
        rig.note()
        #expect(await rig.settle { results(rig).last == .done(drags: 2) })
    }

    @Test("R5.b: a repair the user stops is not started again by itself", .tags(.negative))
    func stoppedByTheUser() async {
        let rig = rig()
        rig.dragger.holds = true
        look(rig)
        #expect(await wait { rig.dragger.waiting })
        rig.controller.cancel()
        rig.dragger.holds = false
        rig.dragger.resume()
        #expect(await rig.settle { results(rig) == [.failed(.cancelled, drags: 1)] })
        await pause()
        #expect(rig.zones.begins == 1)
    }

    @Test("R5.b: Stop pressed while the run waits for the moving mouse is final too", .tags(.negative))
    func stoppedWhileWaitingForTheMouse() async {
        let rig = rig()
        rig.zones.onBeginArranging = { [zones = rig.zones, conditions = rig.conditions] in
            zones.hiddenPairMisplaced = false
            zones.reflectsBarOrder = true
            conditions.current = DragConditions(sinceMouseMoved: .zero)
        }
        rig.conditions.onRead = { [conditions = rig.conditions, controller = rig.controller] in
            guard controller.isArranging else { return }
            conditions.onRead = nil
            controller.cancel()
        }
        rig.zones.onEndArranging = { [zones = rig.zones, controller = rig.controller, conditions = rig.conditions] in
            conditions.current = DragConditions()
            Self.look(zones, controller)
        }
        look(rig)
        #expect(await rig.settle { rig.zones.ends == 1 })
        await pause()
        #expect(rig.zones.begins == 1)
        #expect(rig.dragger.drags.isEmpty)
    }

    @Test("R5.a: a reading taken behind a locked screen starts no repair, and the next one does", .tags(.negative))
    func lockedScreenAtAReading() async {
        let rig = shownRig()
        rig.conditions.current = DragConditions(screenAway: true)
        rig.note()
        await pause()
        #expect(rig.zones.begins == 0)
        #expect(rig.dragger.drags.isEmpty)
        rig.conditions.current = DragConditions()
        rig.note()
        #expect(await rig.settle { results(rig) == [.done(drags: 2)] })
    }

    // MARK: - Both halves on one bar

    /// NookBarScanner and NookBar's drags on the zones' own fake bar, so that one bar answers `ZonesController` and
    /// `LayoutController` alike, as the menu bar does in the app.
    nonisolated final class SharedBar: ScannerConnecting, ItemDragging, @unchecked Sendable {
        let bar: FakeMenuBar
        let canPost = true

        init(_ bar: FakeMenuBar) {
            self.bar = bar
        }

        func version() async throws -> String { "1.0 (1)" }

        func scan(_ targets: [ScanTarget]) async throws -> MenuBarScan {
            MenuBarScan(
                trusted: true, apps: targets.map { AppScan(target: $0, outcome: .read) }, items: await read(),
                duration: .milliseconds(30))
        }

        @MainActor
        private func read() -> [ScannedItem] {
            bar.items.filter { $0.drawn }.map { item in
                ScannedItem(
                    reading: ItemReading(
                        bundleIdentifier: "com.lucasvu-labs.nookbar", identifier: item.control.identifier,
                        frame: ScreenRect(x: item.frame.minX, y: 3.5, width: item.frame.width, height: 24)),
                    appName: "NookBar")
            }
        }

        func drag(from start: ScreenPoint, to end: ScreenPoint, pace: DragPace) async throws {
            await drop(from: start.x, to: end.x)
        }

        @MainActor
        private func drop(from start: Double, to end: Double) {
            func holds(_ item: FakeStatusItem, _ x: Double) -> Bool { item.frame.minX <= x && x < item.frame.maxX }
            guard let dragged = bar.items.first(where: { holds($0, start) }) else { return }
            let others = bar.items.filter { $0 !== dragged }
            guard let index = others.firstIndex(where: { holds($0, end) }) else { return }
            bar.move(dragged, to: end >= others[index].frame.midX ? index + 1 : index)
        }

        func releaseHeld() {}
    }

    @Test("R1, R2: the zones' look reaches the repair, and the zones collapse again with the filler at its length")
    func zonesAndArrangingTogether() async throws {
        let bar = FakeMenuBar()
        bar.rightEdge = 2097 + 40
        let time = FakeTime()
        let (zones, _) = ZonesController.fake(bar: bar, time: time, displays: .both())
        let shared = SharedBar(bar)
        let conditions = FakeDragConditions()
        let layout = LayoutController(
            store: FakeLayoutStore(), settings: FakeSettingsStore(.zones()), scanner: shared,
            apps: FakeRunningApps([
                ScanTarget(processIdentifier: 1, bundleIdentifier: "com.lucasvu-labs.nookbar", name: "NookBar")
            ]),
            zones: zones, dragger: shared, conditions: conditions,
            displays: { [ZoneDisplays.mainA, ZoneDisplays.builtInB] }, accessibilityGranted: { true },
            now: { time.now() }, sleep: { try await time.sleep($0) })
        // As `NookBarRuntime` wires them.
        zones.onHiddenPairLook = { layout.noteHiddenPairLook(misplaced: $0) }
        var results: [ArrangeResult] = []
        layout.onEvent = { if case .finished(.repair, let result) = $0 { results.append(result) } }
        await zones.start()
        zones.noteLaunchScanEnded()
        #expect(await wait { zones.visibility == .collapsed && !zones.isChanging })
        #expect(bar.item(.hiddenFiller)?.lengthValue == 117)
        // Hidden is reordered with the mouse in use, so that the repair waits until the test lets it go.
        conditions.current = DragConditions(sinceMouseMoved: .zero)
        try reorder(bar)
        #expect(await wait { zones.hiddenPairMisplaced })
        #expect(bar.items.map(\.control) != ControlItem.allCases)
        #expect(results.isEmpty)
        conditions.current = DragConditions()
        #expect(await wait { !results.isEmpty })
        #expect(results == [.done(drags: 2)])
        #expect(bar.items.map(\.control) == ControlItem.allCases)
        #expect(await wait { zones.visibility == .collapsed && !zones.isChanging && layout.activity == .idle })
        #expect(!zones.hiddenPairMisplaced)
        #expect(await wait { bar.item(.hiddenFiller)?.lengthValue == 117 })
        #expect(zones.notices.isEmpty)
    }

    @Test("U4: Fix Order still puts the pair against the icon, also once the automatic repairs are spent")
    func fixOrderAsBefore() async {
        let rig = shownRig()
        for round in 1...3 {
            rig.bar.slots = Self.reordered
            rig.note()
            #expect(await rig.settle { results(rig).count == round })
        }
        rig.bar.slots =
            Self.hiddenItems + [
                .own(.hiddenDivider), .own(.hiddenFiller), .own(.hiddenExtension), .item("s"), .own(.icon), .item("a"),
            ]
        rig.controller.repairControls()
        #expect(await rig.settle { results(rig).count == 4 })
        #expect(
            rig.bar.slots == Self.hiddenItems + [
                .item("s"), .own(.hiddenDivider), .own(.hiddenFiller), .own(.hiddenExtension), .own(.icon), .item("a"),
            ])
    }
}
