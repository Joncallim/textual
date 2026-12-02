import SwiftUI

// MARK: - Overview
//
// TextBuilder constructs SwiftUI.Text from attributed content with inline attachments.
// It caches Text values keyed by attachment measurements to avoid unnecessary rebuilds during
// resize. When the container size changes, attachment sizes are recomputed and the cache
// is consulted. If the new sizes hash to the same key, the cached Text is reused.
//
// Wrapped math includes its fitting input even when two proposals yield the same
// dimensions. The cache has a count limit of 10.
//
// Runs with attachments are converted to placeholder images sized by the attachment's
// sizeThatFits(_:in:) result. Placeholders are tagged with AttachmentAttribute so overlays
// can identify and render the actual attachment views at the resolved layout positions.

extension TextFragment {
  @MainActor @Observable final class TextBuilder {
    var text: Text

    @ObservationIgnored private let content: Content
    @ObservationIgnored private let cache:
      NSCache<KeyBox<[AttachmentKey: AttachmentMeasurement]>, Box<Text>>
    init(
      _ content: Content, fitting proposal: ProposedViewSize = .unspecified,
      environment: TextEnvironmentValues
    ) {
      let attachmentSizes = content.attachmentSizes(for: proposal, in: environment)

      self.text = Text(
        attributedString: content,
        attachmentSizes: attachmentSizes,
        in: environment
      )
      self.content = content
      self.cache = NSCache()
      self.cache.countLimit = 10

      self.cache.setObject(Box(self.text), forKey: KeyBox(attachmentSizes))
    }

    func refresh(fitting proposal: ProposedViewSize, environment: TextEnvironmentValues) {
      let attachmentSizes = content.attachmentSizes(for: proposal, in: environment)
      let cacheKey = KeyBox(attachmentSizes)

      if let text = cache.object(forKey: cacheKey) {
        self.text = text.wrappedValue
      } else {
        let text = Text(
          attributedString: content,
          attachmentSizes: attachmentSizes,
          in: environment
        )
        cache.setObject(Box(text), forKey: cacheKey)

        self.text = text
      }
    }
  }
}

extension Text {
  fileprivate init(
    attributedString: some AttributedStringProtocol,
    attachmentSizes: [AttachmentKey: AttachmentMeasurement],
    in environment: TextEnvironmentValues
  ) {
    let textValues = attributedString.runs.map { run in
      var text: Text

      var runEnvironment = environment
      runEnvironment.font = run.font ?? environment.font

      let key = run.textual.attachment.map {
        AttachmentKey(attachment: $0, font: runEnvironment.font)
      }

      if let key, let measurement = attachmentSizes[key] {
        // Create placeholder
        text = Text(placeholderSize: measurement.size)
          .baselineOffset(measurement.baselineOffset)
          .customAttribute(
            AttachmentAttribute(
              key.attachment,
              fittedMath: measurement.fittedMath,
              presentationIntent: run.presentationIntent
            )
          )
      } else {
        text = Text(AttributedString(attributedString[run.range]))
      }

      // Add link attribute for TextLinkInteraction
      if let link = run.link {
        text = text.customAttribute(LinkAttribute(link))
      }

      return text
    }

    self = textValues.reduce(Text(verbatim: "")) { partialResult, text in
      partialResult + text
    }
  }

  private init(placeholderSize size: CGSize) {
    self.init(SwiftUI.Image(size: size) { _ in })
  }
}

extension AttributedStringProtocol {
  fileprivate func attachmentSizes(
    for proposal: ProposedViewSize, in environment: TextEnvironmentValues
  ) -> [AttachmentKey: AttachmentMeasurement] {
    Dictionary(
      self.runs.compactMap { run in
        guard let attachment = run.textual.attachment else {
          return nil
        }
        var environment = environment
        environment.font = run.font ?? environment.font
        let fittedMath = attachment.fittedMath(proposal, in: environment)
        let positioned = fittedMath ?? attachment
        return (
          AttachmentKey(
            attachment: attachment,
            font: environment.font
          ),
          AttachmentMeasurement(
            size: positioned.sizeThatFits(proposal, in: environment),
            baselineOffset: positioned.baselineOffset(in: environment),
            fittedMath: fittedMath
          )
        )
      },
      uniquingKeysWith: { existing, _ in existing }
    )
  }
}

private struct AttachmentMeasurement: Hashable {
  let size: CGSize
  let baselineOffset: CGFloat
  let fittedMath: AnyAttachment?
}

private struct AttachmentKey: Hashable {
  let attachment: AnyAttachment
  let font: Font?
}
