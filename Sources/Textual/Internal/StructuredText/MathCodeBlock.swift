import SwiftUI

extension StructuredText {
  struct MathCodeBlock: View {
    private let content: AttributedString
    private let indentationLevel: Int

    init(_ content: AttributedSubstring) {
      let latex = String(content.characters[...])
        .trimmingCharacters(in: .whitespacesAndNewlines)
      let attachment = MathAttachment(latex: latex, style: .block)
      self.content = AttributedString(
        "\u{FFFC}",
        attributes: AttributeContainer().attachment(.init(attachment))
      )
      self.indentationLevel = content.presentationIntent?.indentationLevel ?? 0
    }

    var body: some View {
      MathBlock(content, indentationLevel: indentationLevel)
    }
  }
}
