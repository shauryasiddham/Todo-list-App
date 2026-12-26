import AppKit
import SwiftUI
import TidalCore

/// A single-line text field that underlines the words Tidal understands as you type,
/// e.g. "fri 6pm", "#School" or "p1".
struct TokenHighlightField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var font: NSFont
    var textColor: NSColor
    var placeholderColor: NSColor
    var tokenColor: NSColor
    var focusTick: Int
    var onFocus: (Bool) -> Void
    var onSubmit: () -> Void
    var onEscape: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> FocusReportingField {
        let field = FocusReportingField()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.lineBreakMode = .byClipping
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.allowsEditingTextAttributes = true
        field.delegate = context.coordinator
        field.stringValue = text
        field.onFocus = { [weak coordinator = context.coordinator] in coordinator?.parent.onFocus(true) }
        apply(to: field)
        return field
    }

    func updateNSView(_ field: FocusReportingField, context: Context) {
        context.coordinator.parent = self
        apply(to: field)
        if field.stringValue != text { field.stringValue = text }
        context.coordinator.highlight(field)
        if context.coordinator.lastFocusTick != focusTick {
            context.coordinator.lastFocusTick = focusTick
            DispatchQueue.main.async { field.window?.makeFirstResponder(field) }
        }
    }

    private func apply(to field: NSTextField) {
        field.font = font
        field.textColor = textColor
        field.placeholderAttributedString = NSAttributedString(
            string: placeholder, attributes: [.font: font, .foregroundColor: placeholderColor])
        field.setAccessibilityLabel("Add a task")
    }

    final class FocusReportingField: NSTextField {
        var onFocus: () -> Void = {}
        override func becomeFirstResponder() -> Bool {
            let became = super.becomeFirstResponder()
            if became { DispatchQueue.main.async { [weak self] in self?.onFocus() } }
            return became
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: TokenHighlightField
        var lastFocusTick: Int

        init(_ parent: TokenHighlightField) {
            self.parent = parent
            self.lastFocusTick = parent.focusTick
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.text = field.stringValue
            highlight(field)
        }

        func controlTextDidEndEditing(_ notification: Notification) {
            parent.onFocus(false)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertNewline(_:)):
                parent.onSubmit()
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                parent.onEscape()
                return true
            default:
                return false
            }
        }

        func highlight(_ field: NSTextField) {
            guard let editor = field.currentEditor() as? NSTextView, let storage = editor.textStorage,
                  !editor.hasMarkedText() else { return }
            let string = storage.string
            let full = NSRange(location: 0, length: storage.length)
            storage.beginEditing()
            storage.setAttributes([.font: parent.font, .foregroundColor: parent.textColor], range: full)
            for token in QuickAddParser().parse(string).tokens {
                let range = NSRange(token.range, in: string)
                guard range.location != NSNotFound, NSMaxRange(range) <= storage.length else { continue }
                storage.addAttributes([.underlineStyle: NSUnderlineStyle.thick.rawValue, .underlineColor: parent.tokenColor], range: range)
            }
            storage.endEditing()
            editor.insertionPointColor = parent.tokenColor
            editor.typingAttributes = [.font: parent.font, .foregroundColor: parent.textColor]
        }
    }
}
