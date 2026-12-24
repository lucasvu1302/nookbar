import Foundation
import NookBarCore
import Testing

/// Hidden's divider, filler and extension out of place after macOS reordered NookBar's items (SPEC-FURL-2026-12-24-001):
/// what the collapsed bar's frames say, and what a reading with every zone shown says. The numbers are the owner's LG on
/// 2026-12-24: an 874/700 pair, the icon's window at x 2023, and windows 16 pt wider than their items.
@Suite("Hidden pair misplaced")
struct HiddenPairMisplacedTests {
    static let lengths: [ControlItem: Double] = [.hiddenDivider: 874, .hiddenFiller: 0, .hiddenExtension: 700]

    static func frame(_ x: Double, _ width: Double, drawn: Bool = true, visible: Bool = true) -> ControlFrame {
        ControlFrame(frame: ScreenRect(x: x, y: 1408, width: width, height: 33), drawn: drawn, visible: visible)
    }

    /// The frames of 14:44:07: the divider against the icon, the filler and the extension out of view with old frames.
    static let reordered: [ControlItem: ControlFrame] = [
        .alwaysHiddenDivider: frame(303, 17, drawn: false), .alwaysHiddenExtension: frame(304, 16, drawn: false),
        .hiddenDivider: frame(1133, 890), .hiddenFiller: frame(287, 16, drawn: false),
        .hiddenExtension: frame(385, 716, drawn: false), .icon: frame(2023, 38),
    ]

    /// The same bar in order, the filler 369 pt long: only the divider does not fit.
    static let healthy: [ControlItem: ControlFrame] = [
        .hiddenDivider: frame(1133, 890, drawn: false), .hiddenFiller: frame(922, 385),
        .hiddenExtension: frame(1307, 716), .icon: frame(2023, 38),
    ]
    static let healthyLengths: [ControlItem: Double] = [
        .hiddenDivider: 874, .hiddenFiller: 369, .hiddenExtension: 700,
    ]

    // MARK: - R1: the collapsed bar

    @Test("R1.a: the divider against the icon with the extension out of view is out of place")
    func dividerAgainstTheIcon() {
        #expect(ControlCheck.hiddenPairMisplaced(Self.reordered, lengths: Self.lengths) == true)
    }

    @Test("R1.a: so is a drawn extension left of the divider, or a filler left of a drawn divider")
    func drawnOutOfOrder() {
        var both = Self.reordered
        both[.hiddenExtension] = Self.frame(417, 716)
        #expect(ControlCheck.hiddenPairMisplaced(both, lengths: Self.lengths) == true)
        let fillerFirst: [ControlItem: ControlFrame] = [
            .hiddenFiller: Self.frame(401, 16), .hiddenDivider: Self.frame(417, 890),
            .hiddenExtension: Self.frame(1307, 716), .icon: Self.frame(2023, 38),
        ]
        #expect(ControlCheck.hiddenPairMisplaced(fillerFirst, lengths: Self.lengths) == true)
    }

    @Test("R1.e: the filler between the extension and the icon is out of place")
    func fillerRightOfTheExtension() {
        let frames: [ControlItem: ControlFrame] = [
            .hiddenDivider: Self.frame(300, 890, drawn: false), .hiddenExtension: Self.frame(1291, 716),
            .hiddenFiller: Self.frame(2007, 16), .icon: Self.frame(2023, 38),
        ]
        #expect(ControlCheck.hiddenPairMisplaced(frames, lengths: Self.lengths) == true)
        var alone = frames
        alone[.hiddenExtension] = Self.frame(385, 716, drawn: false)
        #expect(ControlCheck.hiddenPairMisplaced(alone, lengths: Self.lengths) == true)
    }

    @Test("R1.b: the three in order are in place, also with the filler covered by another window", .tags(.negative))
    func inOrder() {
        #expect(ControlCheck.hiddenPairMisplaced(Self.healthy, lengths: Self.healthyLengths) == false)
        var covered = Self.healthy
        covered[.hiddenFiller] = Self.frame(922, 385, drawn: false)
        #expect(ControlCheck.hiddenPairMisplaced(covered, lengths: Self.healthyLengths) == false)
        var dividerDrawn = Self.healthy
        dividerDrawn[.hiddenDivider] = Self.frame(32, 890)
        #expect(ControlCheck.hiddenPairMisplaced(dividerDrawn, lengths: Self.healthyLengths) == false)
    }

    @Test("R1.c: a stale divider frame, not as wide as its item, says nothing about the order", .tags(.negative))
    func staleDividerFrame() {
        var stale = Self.healthy
        stale[.hiddenDivider] = Self.frame(1670, 386)
        #expect(ControlCheck.hiddenPairMisplaced(stale, lengths: Self.healthyLengths) == false)
    }

    @Test("R1.f: with the icon covered, or the extension's frame a stale one, nothing can be told", .tags(.negative))
    func cannotTell() {
        var covered = Self.reordered.mapValues { ControlFrame(frame: $0.frame, drawn: false, visible: $0.visible) }
        #expect(ControlCheck.hiddenPairMisplaced(covered, lengths: Self.lengths) == nil)
        // The icon back first, as macOS draws the windows one after another.
        covered[.icon] = Self.frame(2023, 38)
        #expect(ControlCheck.hiddenPairMisplaced(covered, lengths: Self.lengths) == nil)
        var staleExtension = Self.healthy
        staleExtension[.hiddenExtension] = Self.frame(1670, 353)
        #expect(ControlCheck.hiddenPairMisplaced(staleExtension, lengths: Self.healthyLengths) == nil)
        #expect(ControlCheck.hiddenPairMisplaced([:], lengths: Self.lengths) == nil)
    }

    // MARK: - R3: a reading with every zone shown

    enum Slot {
        case own(ControlItem)
        case item(String)
    }

    static func reading(_ slots: [Slot]) -> MenuBarReading {
        let items = slots.enumerated().map { index, slot -> ScannedItem in
            let frame = ScreenRect(x: 1700 + 24 * Double(index), y: 3, width: 24, height: 24)
            switch slot {
            case .own(let control):
                return ScannedItem(
                    reading: ItemReading(
                        bundleIdentifier: "com.lucasvu-labs.nookbar", identifier: control.identifier, frame: frame),
                    appName: "NookBar")
            case .item(let name):
                return ScannedItem(
                    reading: ItemReading(bundleIdentifier: "com.example." + name, frame: frame), appName: name)
            }
        }
        let apps = Set(items.map(\.reading.bundleIdentifier)).sorted { ($0 ?? "") < ($1 ?? "") }
        let targets = apps.enumerated().map { index, bundle in
            ScanTarget(processIdentifier: Int32(index + 1), bundleIdentifier: bundle, name: "App")
        }
        let scan = MenuBarScan(
            trusted: true, apps: targets.map { AppScan(target: $0, outcome: .read) }, items: items,
            duration: .milliseconds(20))
        return MenuBarReading(scan: scan, readAt: .now, readDate: Date(timeIntervalSince1970: 1_800_000_000))
    }

    static let alwaysHidden: [Slot] = [.own(.alwaysHiddenDivider), .own(.alwaysHiddenExtension)]

    @Test("R3.a, R3.c: a filler anywhere but against the extension, or a divider right of it, is out of place")
    func misplacedInAReading() {
        let reordered = Self.reading(
            [.own(.hiddenFiller)] + Self.alwaysHidden + [
                .item("h1"), .item("h2"), .own(.hiddenExtension), .own(.hiddenDivider), .own(.icon),
            ])
        #expect(ControlRepair.hiddenPairMisplaced(in: reordered))
        let fillerBeside = Self.reading(
            Self.alwaysHidden + [
                .item("h1"), .own(.hiddenFiller), .own(.hiddenExtension), .own(.hiddenDivider), .own(.icon),
            ])
        #expect(ControlRepair.hiddenPairMisplaced(in: fillerBeside))
        let fillerRight = Self.reading(
            Self.alwaysHidden + [
                .item("h1"), .own(.hiddenDivider), .own(.hiddenExtension), .own(.hiddenFiller), .own(.icon),
            ])
        #expect(ControlRepair.hiddenPairMisplaced(in: fillerRight))
    }

    @Test("R3: the three in order, or a reading without the filler, are left alone", .tags(.negative))
    func inPlaceInAReading() {
        let inOrder = Self.reading(
            Self.alwaysHidden + [
                .item("h1"), .own(.hiddenDivider), .own(.hiddenFiller), .own(.hiddenExtension), .own(.icon),
            ])
        #expect(!ControlRepair.hiddenPairMisplaced(in: inOrder))
        let noFiller = Self.reading(
            Self.alwaysHidden + [.item("h1"), .own(.hiddenExtension), .own(.hiddenDivider), .own(.icon)])
        #expect(!ControlRepair.hiddenPairMisplaced(in: noFiller))
    }

    // MARK: - R2.h: which way a run repairs

    @Test("R2.h: another app's item between the pair, or the pairs crossed, is out of order as HIDE-23 calls it")
    func outOfOrder() {
        let split = Self.reading(
            Self.alwaysHidden + [.own(.hiddenExtension), .item("x"), .own(.hiddenDivider), .own(.icon)])
        #expect(ControlRepair.controlsOutOfOrder(in: split))
        let crossed = Self.reading(
            [.own(.hiddenDivider), .own(.hiddenExtension)] + Self.alwaysHidden + [.own(.icon)])
        #expect(ControlRepair.controlsOutOfOrder(in: crossed))
        let rightOfIcon = Self.reading(
            Self.alwaysHidden + [.own(.icon), .own(.hiddenDivider), .own(.hiddenExtension)])
        #expect(ControlRepair.controlsOutOfOrder(in: rightOfIcon))
    }

    @Test("U2: a pair the other way round, and a filler anywhere, are not out of order", .tags(.negative))
    func notOutOfOrder() {
        let reordered = Self.reading(
            [.own(.hiddenFiller)] + Self.alwaysHidden + [
                .item("h1"), .own(.hiddenExtension), .own(.hiddenDivider), .item("v"), .own(.icon),
            ])
        #expect(!ControlRepair.controlsOutOfOrder(in: reordered))
        let fillerInside = Self.reading(
            [.own(.alwaysHiddenDivider), .own(.hiddenFiller), .own(.alwaysHiddenExtension), .item("h1")]
                + [.own(.hiddenDivider), .own(.hiddenExtension), .own(.icon)])
        #expect(!ControlRepair.controlsOutOfOrder(in: fillerInside))
        #expect(!ControlRepair.controlsOutOfOrder(in: Self.reading([.own(.icon)])))
    }
}
