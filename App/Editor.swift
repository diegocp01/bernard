import SwiftUI
import BernardCore

struct Passage: Equatable {
    let document: String
    let range: NSRange
    init?(_ document: String, _ range: NSRange) {
        guard range.location >= 0, range.length > 0,
              range.location <= document.utf16.count, range.length <= document.utf16.count - range.location,
              (document as NSString).rangeOfComposedCharacterSequences(for: range) == range else { return nil }
        self.document = document
        self.range = range
    }
    var text: String { (document as NSString).substring(with: range) }
    func applying(_ suggestion: String, to current: String) -> String? {
        guard document.utf8.elementsEqual(current.utf8),
              !suggestion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return (document as NSString).replacingCharacters(in: range, with: suggestion)
    }
}

struct DraftEditor: UIViewRepresentable {
    @Binding var draft: String
    let edit: (Passage, AssistantAction) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.font = .preferredFont(forTextStyle: .body)
        view.adjustsFontForContentSizeCategory = true
        view.backgroundColor = .clear
        view.textContainerInset = UIEdgeInsets(top: 9, left: 0, bottom: 9, right: 0)
        view.textContainer.lineFragmentPadding = 0
        view.delegate = context.coordinator
        view.accessibilityIdentifier = "draft"
        return view
    }
    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.editor = self
        if view.text != draft { view.text = draft }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width else { return nil }
        let h = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        return CGSize(width: width, height: min(170, max(40, h)))
    }
    @MainActor final class Coordinator: NSObject, UITextViewDelegate {
        var editor: DraftEditor
        init(_ editor: DraftEditor) { self.editor = editor }
        func textViewDidChange(_ view: UITextView) { editor.draft = view.text }
        @available(iOS 26, *)
        func textView(_ view: UITextView, editMenuForTextInRanges ranges: [NSValue],
                      suggestedActions: [UIMenuElement]) -> UIMenu? {
            guard ranges.count == 1, let range = ranges.first?.rangeValue else { return nil }
            return menu(view, range, suggestedActions)
        }
        func textView(_ view: UITextView, editMenuForTextIn range: NSRange,
                      suggestedActions: [UIMenuElement]) -> UIMenu? {
            menu(view, range, suggestedActions)
        }
        private func menu(_ view: UITextView, _ range: NSRange, _ actions: [UIMenuElement]) -> UIMenu? {
            guard let selection = Passage(view.text, range) else { return nil }
            let tools: [AssistantAction] = [.proofread, .rewrite, .shorten, .style, .casual, .professional, .translate]
            let items = tools.map { action in
                UIAction(title: action.title, image: UIImage(systemName: action.symbol)) { [weak self, weak view] _ in
                    guard let view, selection.document.utf8.elementsEqual(view.text.utf8) else { return }
                    self?.editor.edit(selection, action)
                }
            }
            let menu = UIMenu(title: "Bernard", image: UIImage(systemName: "waveform"), children: items)
            return UIMenu(children: [menu] + actions)
        }
    }
}
