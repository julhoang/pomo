import AppKit

/// Edit the real duration field and observe native window geometry between frames.
@MainActor
enum PanelResizeValidation {
    static func run(panel: TimerPanel) {
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        let top = panel.frame.maxY
        let left = panel.frame.minX
        func editor() -> NSTextView {
            guard let editor = panel.firstResponder as? NSTextView else {
                let responder = panel.firstResponder.map { String(describing: type(of: $0)) } ?? "nil"
                preconditionFailure("Duration field must retain keyboard focus while resizing; got \(responder)")
            }
            return editor
        }
        func inputTop() -> CGFloat {
            let input = editor()
            return panel.convertToScreen(input.convert(input.bounds, to: nil)).maxY
        }
        let fieldTop = inputTop()
        func sample(for duration: TimeInterval) {
            let end = Date().addingTimeInterval(duration)
            repeat {
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
                precondition(abs(panel.frame.maxY - top) <= 0.5,
                             "Panel top moved from \(top) to \(panel.frame.maxY) while editing")
                precondition(abs(panel.frame.minX - left) <= 0.5)
                precondition(panel.contentView?.layer?.cornerRadius == TimerLayout.panelCornerRadius)
                precondition(panel.contentView?.layer?.masksToBounds == true)
                if let radius = panel.contentView?.layer?.presentation()?.cornerRadius {
                    precondition(radius == TimerLayout.panelCornerRadius, "Corner radius must not animate during resizing")
                }
                precondition(abs(inputTop() - fieldTop) <= 0.5,
                             "Duration field shifted from \(fieldTop) to \(inputTop()) while editing")
            } while Date() < end
        }
        editor().insertText("25", replacementRange: NSRange(location: NSNotFound, length: 0))
        sample(for: 0.4)
        precondition(panel.frame.size == TimerLayout.panelSize(expanded: true))
        let input = editor()
        input.setSelectedRange(NSRange(location: 0, length: input.string.utf16.count))
        input.deleteBackward(nil)
        sample(for: 0.4)
        precondition(panel.frame.size == TimerLayout.panelSize)
        for _ in 0..<3 {
            editor().insertText("1", replacementRange: NSRange(location: NSNotFound, length: 0))
            sample(for: 0.04)
            let input = editor()
            input.setSelectedRange(NSRange(location: 0, length: input.string.utf16.count))
            input.deleteBackward(nil)
            sample(for: 0.04)
        }
        sample(for: 0.4)
        precondition(panel.frame.size == TimerLayout.panelSize)
        print("PASS panel input resizing: fixed top edge, stable field and corners, rapid retargeting and retained focus")
    }
}
