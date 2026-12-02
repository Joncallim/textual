import SwiftUI

extension StructuredText {
  struct MathBlock: View {
    @Environment(\.paragraphStyle) private var paragraphStyle
    @Environment(\.mathProperties) private var mathProperties

    private let content: AttributedString
    private let indentationLevel: Int

    init(_ content: AttributedSubstring) {
      self.init(AttributedString(content), indentationLevel: content.presentationIntent?.indentationLevel ?? 0)
    }

    init(_ content: AttributedString, indentationLevel: Int) {
      self.content = content
      self.indentationLevel = indentationLevel
    }

    var body: some View {
      let configuration = BlockStyleConfiguration(
        label: .init(label),
        indentationLevel: indentationLevel
      )
      let resolvedStyle = paragraphStyle.resolve(configuration: configuration)

      // For a standalone display block the Textual container consists only
      // of this view. Observe the available width, not the equation's ink.
      AnyView(resolvedStyle)
        .frame(maxWidth: .infinity, alignment: blockAlignment)
        .layoutValue(key: BlockAlignmentKey.self, value: mathProperties.textAlignment)
    }

    private var blockAlignment: Alignment {
      switch mathProperties.textAlignment {
      case .leading: .leading
      case .center: .center
      case .trailing: .trailing
      }
    }

    private var label: some View {
      WithInlineStyle(content) {
        TextFragment($0)
      }
    }
  }
}
