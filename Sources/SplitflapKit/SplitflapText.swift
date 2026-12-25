#if os(iOS)
import SplitflapPlanner
import SwiftUI
import UIKit

/// Plain text that turns when it changes: a `Text` all the time, and a board over it only while the
/// letters move. For screens with many words, any of which may change — a board for each would be
/// there for nothing. The new text takes its room at once, so its neighbours never move. It wraps as
/// any `Text`, within a `lineLimit(_:)`; a board is one line, so a new text that takes several
/// changes without a turn.
///
/// ```swift
/// SplitflapText(word)
///     .splitflapFont(size: 17)
///     .splitflapTiming(duration: 0.45, maxTotalStagger: 0.15)
/// ```
///
/// It takes the same `splitflap…` modifiers as ``Splitflap``, but for the cell width: every letter
/// turns in the room it has in the text. A label of your own replaces the
/// `Text` when plain text is not enough — an underline, a link; give it the font the board has.
public struct SplitflapText<Label: View>: View {
    private let text: String
    private let label: Label?
    /// The text on screen, and the one the board on it opened with.
    @State private var shown: String
    @State private var from: String?
    @Environment(\.splitflap) private var configuration
    @Environment(\.multilineTextAlignment) private var alignment
    @Environment(\.accessibilityReduceMotion) private var systemReducesMotion
    // Read so that the text is laid out again when Dynamic Type changes.
    @Environment(\.sizeCategory) private var sizeCategory

    public init(_ text: String, @ViewBuilder label: () -> Label) {
        self.text = text
        self.label = label()
        _shown = State(initialValue: text)
    }

    public var body: some View {
        // Known in the very pass that brings the new text, or it would show for a frame before the
        // board covers it.
        let start = turns ? from ?? (shown == text ? nil : shown) : nil
        content
            .opacity(start == nil ? 1 : 0)
            .overlay(
                Group {
                    if let start {
                        GeometryReader { room in turn(from: start, in: room.size) }
                    }
                }
                .clipShape(Room())
            )
            .onChange(of: text, perform: changed)
    }

    /// The board, or the text itself when it takes more lines than it has: a board is one line.
    private func turn(from start: String, in room: CGSize) -> some View {
        content.fixedSize().hidden().overlay(
            GeometryReader { unwrapped in
                Group {
                    if room.height > unwrapped.size.height + font.lineHeight / 2 || text.contains(where: \.isNewline) {
                        content.id(text).onAppear { [text] in changedAtOnce(to: text) }
                    } else {
                        Splitflap(text)
                            .fixedSize()
                            .splitflapStartingText(start)
                            .splitflap { $0.standsOnText = true }
                            .onSplitflapTransitionEnd(ended)
                    }
                }
                .frame(width: room.width, height: room.height, alignment: overlayAlignment)
            }
        )
    }

    @ViewBuilder private var content: some View {
        if let label {
            label
        } else {
            Text(text)
                .kerning(configuration.letterSpacing)
                .font(Font(font as CTFont))
                .foregroundColor(Color(configuration.color))
        }
    }

    private var font: UIFont {
        SplitflapView.drawnFont(
            configuration.font, tabularDigits: configuration.usesTabularDigits, scales: configuration.scalesFont,
            for: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(sizeCategory))
        )
    }

    private var overlayAlignment: Alignment {
        switch alignment {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    private var turns: Bool {
        switch configuration.reduceMotion {
        case .system: return !systemReducesMotion
        case .always: return false
        case .never: return true
        }
    }

    private func changed(to new: String) {
        if turns {
            if from == nil { from = shown }
        } else {
            from = nil
            configuration.onTransitionEnd?(new, false)
        }
        shown = new
    }

    private func changedAtOnce(to new: String) {
        // After the pass that brought the text, whose `changed(to:)` may still be to come.
        DispatchQueue.main.async {
            if shown == new { from = nil }
            configuration.onTransitionEnd?(new, false)
        }
    }

    private func ended(_ ended: String, interrupted: Bool) {
        if !interrupted, ended == text { from = nil }
        configuration.onTransitionEnd?(ended, interrupted)
    }
}

/// As wide as the text: a longer word leaving would lie over the neighbours.
private struct Room: Shape {
    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(dx: 0, dy: -rect.height))
    }
}

extension SplitflapText where Label == EmptyView {
    public init(_ text: String) {
        self.text = text
        label = nil
        _shown = State(initialValue: text)
    }
}
#endif
