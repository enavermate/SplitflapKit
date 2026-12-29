#if os(iOS)
import SplitflapPlanner
import SwiftUI
import UIKit
import XCTest
@testable import SplitflapKit

/// The view through what an app does to it: hidden, moved, resized, starved of room, given nonsense,
/// changed from its own events. Whatever happens, it ends on its text and says so once.
@MainActor
final class ViewLifeTests: XCTestCase {
    private var window: UIWindow!

    override func setUp() async throws {
        let frame = CGRect(x: 0, y: 0, width: 390, height: 800)
        // Inside an app, as on a phone, a window shows only in the app's scene.
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
            window.frame = frame
        } else {
            window = UIWindow(frame: frame)
        }
        window.rootViewController = UIViewController()
        window.isHidden = false
    }

    override func tearDown() async throws {
        window.isHidden = true
        window = nil
    }

    private var root: UIView { window.rootViewController!.view }

    private func wait(_ seconds: TimeInterval) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    private func board(
        _ text: String, in parent: UIView? = nil, _ change: (SplitflapView) -> Void = { _ in }
    ) -> SplitflapView {
        let view = SplitflapView(text: text)
        view.animatesOnAppear = false
        view.reduceMotion = .never
        view.font = .systemFont(ofSize: 30)
        view.duration = 0.2
        view.stagger = 0.01
        change(view)
        (parent ?? root).addSubview(view)
        fit(view)
        return view
    }

    private func fit(_ view: SplitflapView, width: CGFloat? = nil) {
        let size = view.intrinsicContentSize
        view.frame = CGRect(x: 0, y: 0, width: width ?? size.width, height: size.height)
        view.layoutIfNeeded()
    }

    /// The settled layers drawn as they are, in RGBA at 2 pixels a point.
    private func picture(_ view: UIView) -> (width: Int, bytes: [UInt8]) {
        let width = Int(ceil(view.bounds.width * 2)), height = Int(ceil(view.bounds.height * 2))
        guard width > 0, height > 0 else { return (0, []) }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            context.scaleBy(x: 2, y: 2)
            view.layer.render(in: context)
        }
        return (width, bytes)
    }

    /// The mean difference of two pictures, 0 to 255; nil when their sizes differ.
    private func difference(_ view: UIView, _ expected: UIView) -> Double? {
        let a = picture(view), b = picture(expected)
        guard a.width == b.width, a.bytes.count == b.bytes.count else { return nil }
        return Double(zip(a.bytes, b.bytes).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }) / Double(max(1, a.bytes.count))
    }

    /// Both boards look the same, but for the pixel a glyph is rounded to in another atlas.
    private func assertSame(
        _ view: UIView, _ expected: UIView, _ message: String = "", file: StaticString = #filePath, line: UInt = #line
    ) {
        guard let off = difference(view, expected) else {
            return XCTFail("\(view.bounds.size), not \(expected.bounds.size). \(message)", file: file, line: line)
        }
        XCTAssertLessThan(off, 3, message, file: file, line: line)
    }

    func testTheComparisonTellsWordsApart() {
        XCTAssertGreaterThan(difference(board("Ccc"), board("Ooo")) ?? 255, 6)
        XCTAssertGreaterThan(difference(board("Tennis"), board("Temnis")) ?? 255, 3)
    }

    private func looping(_ view: SplitflapView) -> Bool {
        func any(_ layer: CALayer) -> Bool {
            !(layer.animationKeys() ?? []).isEmpty || (layer.sublayers ?? []).contains(where: any)
        }
        return any(view.layer)
    }

    private func cellCount(_ view: SplitflapView) -> Int { view.layer.sublayers?.count ?? 0 }

    private let transitions: [SplitflapViewTransition] = [.reel(), .roll(), .flip(surface: .white), .scramble]

    func testTurnsAndReportsOnce() async {
        for transition in transitions {
            var ends: [String] = []
            let view = board("Wimbledon") { $0.transition = transition }
            view.onTransitionEnd = { ends.append("\($0) \($1)") }
            await wait(0.05)
            ends = []
            view.text = "Tennis"
            fit(view)
            XCTAssertTrue(looping(view), "\(transition) moves")
            await wait(1)
            XCTAssertEqual(ends, ["Tennis false"], "\(transition)")
            let settled = board("Tennis") { $0.transition = transition }
            assertSame(view, settled, "\(transition) ends as a settled board")
            view.removeFromSuperview()
            settled.removeFromSuperview()
        }
    }

    func testLoadingGoesOnAfterLeavingTheWindow() async {
        let view = board("") { $0.isLoading = true }
        XCTAssertTrue(looping(view))
        view.removeFromSuperview()
        await wait(0.2)
        root.addSubview(view)
        view.layoutIfNeeded()
        await wait(0.1)
        XCTAssertTrue(looping(view), "a view back on screen loads on")
        view.isLoading = false
        view.text = "Done"
        fit(view)
        await wait(1)
        assertSame(view, board("Done"))
    }

    func testLoadingInANewFontSaysNothing() async {
        for words in [[], ["ventana", "ciudad"]] {
            var events: [String] = []
            let view = board("")
            view.onTransitionStart = { events.append("start \($0)") }
            view.onTransitionEnd = { events.append("end \($0) \($1)") }
            view.loadingWords = words
            view.loadingWordDuration = 0.1
            view.isLoading = true
            fit(view)
            await wait(0.05)
            XCTAssertEqual(events.filter { !$0.hasPrefix("start") }, [])
            if !words.isEmpty { XCTAssertEqual(events, [], "an app's own words send no events") }
            events = []
            view.font = .systemFont(ofSize: 20)
            fit(view)
            view.textColor = .red
            view.layoutIfNeeded()
            await wait(0.3)
            XCTAssertEqual(events, [])
            view.removeFromSuperview()
        }
    }

    func testLoadingSaysNothing() async {
        var ends = 0
        let view = board("") { $0.isLoading = true }
        await wait(0.05)
        view.onTransitionEnd = { _, _ in ends += 1 }
        view.removeFromSuperview()
        await wait(0.2)
        root.addSubview(view)
        view.layoutIfNeeded()
        view.isHidden = true
        await wait(0.2)
        XCTAssertEqual(ends, 0)
    }

    func testOnlyAChangeOfTextIsATransition() async {
        let view = board("Wimbledon")
        await wait(0.05)
        var ends: [String] = []
        view.onTransitionEnd = { ends.append("\($0) \($1)") }
        view.textColor = .red
        view.layoutIfNeeded()
        view.font = .systemFont(ofSize: 20)
        fit(view)
        fit(view, width: 60)
        fit(view)
        await wait(0.1)
        XCTAssertEqual(ends, [], "new looks and room are no change of text")
        view.text = "Tennis"
        fit(view)
        await wait(0.05)
        view.textColor = .blue
        view.layoutIfNeeded()
        await wait(0.6)
        XCTAssertEqual(ends, ["Tennis false"], "a turn cut short by a new colour has landed")
        assertSame(view, board("Tennis") { $0.font = .systemFont(ofSize: 20); $0.textColor = .blue })
    }

    func testLeavingTheWindowMidTurnEndsOnTheText() async {
        for transition in transitions {
            var ends: [String] = []
            let view = board("Wimbledon") { $0.transition = transition }
            await wait(0.05)
            view.onTransitionEnd = { ends.append("\($0) \($1)") }
            view.text = "Tennis"
            fit(view)
            await wait(0.05)
            view.removeFromSuperview()
            await wait(0.6)
            root.addSubview(view)
            view.layoutIfNeeded()
            await wait(0.6)
            XCTAssertEqual(ends, ["Tennis false"], "\(transition)")
            assertSame(view, board("Tennis") { $0.transition = transition }, "\(transition)")
        }
    }

    func testChangedOutsideTheWindow() async {
        let view = board("Wimbledon")
        view.removeFromSuperview()
        view.text = "Tennis"
        await wait(0.1)
        root.addSubview(view)
        fit(view)
        await wait(1)
        assertSame(view, board("Tennis"))
    }

    func testChangedFromItsOwnEvents() async {
        let view = board("One")
        var queue = ["Two", "Three", "Four"]
        var seen: [String] = []
        view.onTransitionEnd = { [weak view] text, interrupted in
            seen.append("\(text) \(interrupted)")
            guard let view, !queue.isEmpty else { return }
            view.text = queue.removeFirst()
            self.fit(view)
        }
        view.text = "Start"
        fit(view)
        await wait(2.5)
        XCTAssertEqual(seen.last, "Four false")
        assertSame(view, board("Four"))
    }

    func testChangedFromTheInterruptedEvent() async {
        let view = board("Aaa")
        await wait(0.05)
        var once = false
        view.onTransitionEnd = { [weak view] _, interrupted in
            guard interrupted, !once, let view else { return }
            once = true
            view.text = "Ccc"
            self.fit(view)
        }
        view.text = "Bbb"
        fit(view)
        await wait(0.05)
        view.text = "Ddd"
        fit(view)
        await wait(1.2)
        XCTAssertEqual(view.text, "Ccc")
        assertSame(view, board("Ccc"))
    }

    func testHostileNumbers() async {
        let odd: [Double] = [.nan, -.infinity, .infinity, -1, 0, 1e300, 1e-300]
        for transition in transitions {
            for value in odd {
                for setting in 0..<3 {
                    let view = board("Wimbledon") { $0.transition = transition }
                    switch setting {
                    case 0: view.duration = value
                    case 1: view.stagger = value
                    default: view.maxTotalStagger = value
                    }
                    view.text = "Tennis"
                    fit(view)
                    view.text = "Golf"
                    fit(view)
                    view.removeFromSuperview()
                }
            }
        }
        for value in odd {
            for words in [[], ["uno", "dos"]] {
                let view = board("") {
                    $0.loadingWords = words
                    $0.loadingWordDuration = value
                    $0.isLoading = true
                }
                await wait(0.02)
                view.isLoading = false
                view.text = "Done"
                fit(view)
                view.removeFromSuperview()
            }
        }
        for length in [LoadingLength.cells(0), .cells(-4), .range(min: 9, max: 2), .range(min: -3, max: -1)] {
            let view = board("") { $0.loadingLength = length; $0.isLoading = true }
            view.removeFromSuperview()
        }
    }

    func testHostileLooks() async {
        for size in [0, 0.01, 1, 400, 3000] as [CGFloat] {
            let view = board("Wimbledon") { $0.font = .systemFont(ofSize: size); $0.adjustsFontForContentSizeCategory = false }
            view.text = "Tennis"
            fit(view)
            view.removeFromSuperview()
        }
        for height in [0, -5, 1, 500] as [CGFloat] {
            let view = board("Wimbledon") { $0.lineHeight = height }
            view.text = "Tennis"
            fit(view)
            view.removeFromSuperview()
        }
        for spacing in [-40, -5, 60] as [CGFloat] {
            let view = board("Wimbledon") { $0.letterSpacing = spacing }
            view.text = "Tennis"
            fit(view)
            view.removeFromSuperview()
        }
    }

    func testOddTexts() async {
        let texts = ["", " ", "   a", "a\nb", "a\tb", "👨‍👩‍👧‍👦🇺🇦é́", "مرحبا", "漢字かな交じり", "\0x", "\u{200B}", String(repeating: "x", count: 600)]
        for transition in transitions {
            let views = texts.map { _ in board("Start") { $0.transition = transition; $0.duration = 0.05; $0.stagger = 0.001 } }
            for next in [texts, texts.map { _ in "End" }, texts] {
                for (view, text) in zip(views, next) {
                    view.text = text
                    fit(view)
                }
                await wait(0.03)
            }
            await wait(1.5)
            for (view, text) in zip(views, texts) {
                assertSame(view, board(text) { $0.transition = transition }, "\(transition) \(text.prefix(8))")
            }
            root.subviews.forEach { $0.removeFromSuperview() }
        }
    }

    func testALongLineDoesNotHoldTheMainThread() async {
        let view = board("Start")
        let start = CACurrentMediaTime()
        view.text = String(repeating: "Wimbledon ", count: 60)
        fit(view)
        XCTAssertLessThan(CACurrentMediaTime() - start, 10)
    }

    func testRoomComesAndGoes() async {
        let view = board("Buenos Aires")
        for width in [0, 1, 60, 5, 120] as [CGFloat] {
            fit(view, width: width)
            await wait(0.02)
        }
        fit(view)
        assertSame(view, board("Buenos Aires"))
        // Starved in the middle of a turn, given room again after it.
        view.text = "Montevideo"
        fit(view)
        fit(view, width: 50)
        await wait(0.6)
        fit(view)
        assertSame(view, board("Montevideo"))
    }

    func testHiddenMidTurn() async {
        let view = board("Wimbledon")
        await wait(0.05)
        var ends: [String] = []
        view.onTransitionEnd = { ends.append("\($0) \($1)") }
        view.text = "Tennis"
        fit(view)
        view.isHidden = true
        await wait(0.7)
        view.isHidden = false
        XCTAssertEqual(ends, ["Tennis false"])
        assertSame(view, board("Tennis"))
    }

    func testLetGoMidTurn() async {
        weak var gone: SplitflapView?
        do {
            let view = board("Wimbledon") { $0.loadingWords = ["uno", "dos"]; $0.isLoading = true }
            await wait(0.05)
            view.isLoading = false
            view.text = "Tennis"
            fit(view)
            gone = view
            view.removeFromSuperview()
        }
        await wait(1)
        XCTAssertNil(gone, "nothing keeps a removed board")
    }

    func testDarkModeMidLife() async {
        window.overrideUserInterfaceStyle = .light
        let view = board("Tennis")
        await wait(0.05)
        window.overrideUserInterfaceStyle = .dark
        await wait(0.1)
        view.layoutIfNeeded()
        let dark = picture(view).bytes
        assertSame(view, board("Tennis"))
        window.overrideUserInterfaceStyle = .light
        await wait(0.1)
        view.layoutIfNeeded()
        XCTAssertNotEqual(dark, picture(view).bytes)
    }

    func testManyChangesInARow() async {
        for transition in transitions {
            let view = board("Start") { $0.transition = transition; $0.duration = 0.3 }
            await wait(0.05)
            var ends: [String] = []
            view.onTransitionEnd = { ends.append("\($0) \($1)") }
            let words = ["Lisboa", "Madrid", "", "Ñandú", "12:40", "Київ", "Oslo"]
            for word in words {
                view.text = word
                fit(view)
                await wait(0.03)
            }
            await wait(1.2)
            XCTAssertEqual(ends.filter { $0.hasSuffix("false") }.last, "Oslo false", "\(transition)")
            XCTAssertEqual(ends.last, "Oslo false")
            assertSame(view, board("Oslo") { $0.transition = transition }, "\(transition)")
            root.subviews.forEach { $0.removeFromSuperview() }
        }
    }

    func testSwiftUITextLeavesNoBoardBehind() async {
        final class Model: ObservableObject { @Published var word = "Wimbledon" }
        struct Screen: View {
            @ObservedObject var model: Model
            let ended: (String) -> Void
            var body: some View {
                SplitflapText(model.word)
                    .splitflapTiming(duration: 0.1, stagger: 0.01)
                    .splitflapReduceMotion(.never)
                    .onSplitflapTransitionEnd { text, interrupted in ended("\(text) \(interrupted)") }
            }
        }
        let model = Model()
        var ends: [String] = []
        let host = UIHostingController(rootView: Screen(model: model) { ends.append($0) })
        window.rootViewController = host
        await wait(0.2)
        func boards(_ view: UIView) -> Int {
            (view is SplitflapView ? 1 : 0) + view.subviews.reduce(0) { $0 + boards($1) }
        }
        XCTAssertEqual(boards(host.view), 0)
        for word in ["Tennis", "", "Golf"] {
            model.word = word
            await wait(0.8)
            XCTAssertEqual(boards(host.view), 0, "«\(word)» leaves plain text")
        }
        // Off the screen in the middle of a turn, and back.
        model.word = "Badminton"
        await wait(0.04)
        window.rootViewController = UIViewController()
        await wait(0.5)
        window.rootViewController = host
        await wait(0.8)
        XCTAssertEqual(boards(host.view), 0)
        XCTAssertEqual(ends.last, "Badminton false")
    }

    // MARK: - Letter case

    func testTextCaseIsTheCaseOfTheLetters() async {
        let texts = ["Wimbledon", "Straße nach Köln", "їжак 12:40", "ÉÀ jqpg"]
        for text in texts {
            for (textCase, expected) in [(Text.Case.uppercase, text.uppercased()), (.lowercase, text.lowercased())] {
                let view = board(text) { $0.textCase = textCase }
                assertSame(view, board(expected), expected)
                XCTAssertEqual(view.accessibilityLabel, text)
            }
        }
        let turkish = board("istanbul") { $0.textCase = .uppercase; $0.caseLocale = Locale(identifier: "tr") }
        assertSame(turkish, board("İSTANBUL"))
    }

    func testTextCaseTurnsAndReportsTheTextItWasGiven() async {
        for transition in transitions {
            let view = board("Madrid") { $0.transition = transition; $0.textCase = .uppercase }
            await wait(0.05)
            var events: [String] = []
            view.onTransitionStart = { events.append("start \($0)") }
            view.onTransitionEnd = { events.append("\($0) \($1)") }
            view.text = "Oslo"
            fit(view)
            await wait(0.6)
            XCTAssertEqual(events, ["start Oslo", "Oslo false"])
            assertSame(view, board("OSLO") { $0.transition = transition })
            // A new case alone is a new look, and the next turn starts from it.
            events = []
            view.textCase = nil
            fit(view)
            await wait(0.1)
            XCTAssertEqual(events, [])
            assertSame(view, board("Oslo") { $0.transition = transition })
            view.text = "Oslo 2"
            fit(view)
            await wait(0.6)
            XCTAssertEqual(events, ["start Oslo 2", "Oslo 2 false"])
            assertSame(view, board("Oslo 2") { $0.transition = transition })
        }
    }

    func testANewCaseMidTurn() async {
        let view = board("Madrid") { $0.duration = 0.4 }
        await wait(0.05)
        var ends: [String] = []
        view.onTransitionEnd = { ends.append("\($0) \($1)") }
        view.text = "Oslo"
        fit(view)
        await wait(0.1)
        view.textCase = .uppercase
        fit(view)
        await wait(0.7)
        XCTAssertEqual(ends, ["Oslo false"])
        assertSame(view, board("OSLO"))
    }

    func testSwiftUITextCase() async {
        final class Model: ObservableObject { @Published var word = "Madrid"; @Published var textCase: Text.Case? = .uppercase }
        struct Screen: View {
            @ObservedObject var model: Model
            let ended: (String) -> Void
            var body: some View {
                VStack {
                    Splitflap(model.word).onSplitflapTransitionEnd { text, _ in ended(text) }
                    SplitflapText(model.word).onSplitflapTransitionEnd { text, _ in ended(text) }
                }
                .textCase(model.textCase)
                .splitflapTiming(duration: 0.1, stagger: 0.01)
                .splitflapReduceMotion(.never)
            }
        }
        let model = Model()
        var ends: [String] = []
        let host = UIHostingController(rootView: Screen(model: model) { ends.append($0) })
        window.rootViewController = host
        for _ in 0..<100 where ends.isEmpty { await wait(0.05) }
        XCTAssertEqual(ends, ["Madrid"], "the first show")
        func boards(_ view: UIView) -> [SplitflapView] {
            ((view as? SplitflapView).map { [$0] } ?? []) + view.subviews.flatMap(boards)
        }
        XCTAssertEqual(boards(host.view).map(\.textCase), [.uppercase])
        ends = []
        model.word = "Oslo"
        await wait(0.05)
        XCTAssertEqual(boards(host.view).map(\.textCase), [.uppercase, .uppercase], "over the text too")
        for _ in 0..<100 where ends.count < 2 { await wait(0.05) }
        await wait(0.3)
        XCTAssertEqual(ends, ["Oslo", "Oslo"])
        XCTAssertEqual(boards(host.view).count, 1, "the text is plain again")
        model.textCase = nil
        await wait(0.2)
        XCTAssertEqual(boards(host.view).map(\.textCase), [nil])
        XCTAssertEqual(ends.count, 2)
    }

    /// How far above the bottom the letter in each half of a view stands, in points.
    private func feet(_ view: UIView) -> [CGFloat] {
        let (width, bytes) = picture(view)
        guard width > 0 else { return [] }
        // A bitmap context counts up from the bottom, so the picture is upside down: feet come first.
        var first: [Int?] = [nil, nil]
        for i in stride(from: 3, to: bytes.count, by: 4) where bytes[i] > 128 {
            let pixel = i / 4, half = pixel % width < width / 2 ? 0 : 1
            if first[half] == nil { first[half] = pixel / width }
        }
        return first.map { CGFloat($0 ?? -2) / 2 }
    }

    func testSwiftUIBaseline() async {
        struct Row: View {
            let size: CGFloat, line: CGFloat?, alignment: VerticalAlignment, width: CGFloat
            var body: some View {
                HStack(alignment: alignment, spacing: 0) {
                    Splitflap("H").splitflapFont(size: size).splitflap { $0.lineHeight = line }
                        .splitflapAnimatesOnAppear(false)
                        .frame(width: width)
                    Text("H").font(.system(size: 17)).frame(width: width)
                }
                .foregroundColor(.black)
            }
        }
        for alignment in [VerticalAlignment.firstTextBaseline, .lastTextBaseline] {
            for size in [12, 17, 40] as [CGFloat] {
                for line in [nil, size * 2] as [CGFloat?] {
                    let host = UIHostingController(rootView: Row(size: size, line: line, alignment: alignment, width: 60))
                    host.view.backgroundColor = .clear
                    window.rootViewController = host
                    host.view.frame.size = CGSize(width: 120, height: 200)
                    host.view.layoutIfNeeded()
                    await wait(0.05)
                    let feet = feet(host.view)
                    XCTAssertGreaterThan(feet.min() ?? -1, 0, "both are drawn")
                    XCTAssertEqual(feet[0], feet[1], accuracy: 0.5, "\(size), line \(line ?? 0)")
                }
            }
        }
    }

    func testAutoLayoutBaseline() async {
        let box = UIView(frame: CGRect(x: 0, y: 0, width: 120, height: 200))
        root.addSubview(box)
        let view = SplitflapView(text: "H")
        view.animatesOnAppear = false
        view.textColor = .black
        view.font = .systemFont(ofSize: 17)
        let label = UILabel()
        label.text = "H"
        label.textColor = .black
        label.font = .systemFont(ofSize: 40)
        for (item, x) in [(view, 0), (label, 60)] as [(UIView, CGFloat)] {
            item.translatesAutoresizingMaskIntoConstraints = false
            box.addSubview(item)
            item.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: x).isActive = true
        }
        label.topAnchor.constraint(equalTo: box.topAnchor, constant: 60).isActive = true
        let first = view.firstBaselineAnchor.constraint(equalTo: label.firstBaselineAnchor)
        first.isActive = true
        func check(_ message: String) {
            box.layoutIfNeeded()
            let feet = feet(box)
            XCTAssertGreaterThan(feet.min() ?? -1, 0, "both are drawn")
            XCTAssertEqual(feet[0], feet[1], accuracy: 0.5, message)
        }
        check("at first")
        view.font = .systemFont(ofSize: 30)
        check("a new font")
        view.lineHeight = 60
        check("a taller line")
        view.adjustsFontForContentSizeCategory = false
        view.lineHeight = nil
        check("and back")
        first.isActive = false
        view.lastBaselineAnchor.constraint(equalTo: label.lastBaselineAnchor).isActive = true
        check("the last baseline")
    }

    /// Longer than the planner counts it, a loop would stand still at every seam, and the text would land
    /// from a word that is not on screen.
    func testALoadingLoopHasNoPause() async {
        func durations(_ layer: CALayer) -> [TimeInterval] {
            (layer.animationKeys() ?? []).compactMap { layer.animation(forKey: $0)?.duration }
                + (layer.sublayers ?? []).flatMap(durations) + (layer.mask.map(durations) ?? [])
        }
        for transition in [.reel(), .roll(), .flip(surface: .white), .scramble] as [SplitflapViewTransition] {
            let view = board("") {
                $0.transition = transition
                $0.loadingLength = .cells(3)
                $0.loadingWordDuration = 0.15
                $0.isLoading = true
            }
            await wait(0.05)
            let all = durations(view.layer)
            XCTAssertFalse(all.isEmpty)
            for duration in all { XCTAssertEqual(duration, 8 * 0.15, accuracy: 0.001, "\(transition)") }
        }
    }
}
#endif
