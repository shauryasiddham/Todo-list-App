import AppKit
import SwiftUI
import TidalCore

/// A single-line text field that colours recognised quick-add tokens as you type,
/// e.g. **tomorrow 5pm** in green, **#Work** in the project colour, **p1** in red.
struct TokenHighlightField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var fontSize: CGFloat = 15
    var weight: NSFont.Weight = .medium
    var focusTick: Int = 0
    var tokenColor: (TokenKind) -> NSColor
    var onSubmit: () -> Void
    var onEscape: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.isBezeled = false
        field.lineBreakMode = .byTruncatingTail
        field.usesSingleLineMode = true
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.font = .systemFont(ofSize: fontSize, weight: weight)
        field.placeholderString = placeholder
        field.delegate = context.coordinator
        field.stringValue = text
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text {
            field.stringValue = text
            context.coordinator.highlight(field)
        }
        field.placeholderString = placeholder
        field.font = .systemFont(ofSize: fontSize, weight: weight)
        if context.coordinator.lastFocusTick != focusTick {
            context.coordinator.lastFocusTick = focusTick
            DispatchQueue.main.async { field.window?.makeFirstResponder(field) }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: TokenHighlightField
        var lastFocusTick: Int

        init(_ parent: TokenHighlightField) {
            self.parent = parent
            self.lastFocusTick = parent.focusTick - 1   // focus on first appearance
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.text = field.stringValue
            highlight(field)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            if selector == #selector(NSResponder.insertNewline(_:)) {
                parent.onSubmit()
                return true
            }
            if selector == #selector(NSResponder.cancelOperation(_:)) {
                parent.onEscape()
                return true
            }
            return false
        }

        func highlight(_ field: NSTextField) {
            guard let editor = field.currentEditor() as? NSTextView, let storage = editor.textStorage else { return }
            let string = storage.string
            let full = NSRange(location: 0, length: storage.length)
            storage.beginEditing()
            storage.removeAttribute(.backgroundColor, range: full)
            storage.addAttribute(.foregroundColor, value: NSColor.labelColor, range: full)
            for token in QuickAddParser().parse(string).tokens {
                let range = NSRange(token.range, in: string)
                guard range.location != NSNotFound, NSMaxRange(range) <= storage.length else { continue }
                let color = parent.tokenColor(token.kind)
                storage.addAttribute(.foregroundColor, value: color, range: range)
                storage.addAttribute(.backgroundColor, value: color.withAlphaComponent(0.14), range: range)
            }
            storage.endEditing()
        }
    }
}
