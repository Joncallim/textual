#if os(macOS)
  import SwiftUI
  import Testing
  @_spi(Textual) import SwiftUIMath
  @testable import Textual

  @MainActor
  struct FittedMathAttachmentTests {
    @Test func comparesColdAndWarmAttachmentPaint() throws {
      let body = try equation()
      var attributed = AttributedString("x")
      attributed.textual.attachment = AnyAttachment.math(
        body: body, style: .inline, sourceID: UUID())
      let environment = TextEnvironmentValues(
        font: .system(size: 21), mathProperties: .init(fontScale: 1))
      let baseline = try raster(attributed, width: 37.5, environment: environment)
      var otherDocument = attributed
      otherDocument.textual.attachment = AnyAttachment.math(
        body: body, style: .inline, sourceID: UUID())
      _ = try raster(otherDocument, width: 44, environment: environment)
      let revisited = try raster(attributed, width: 37.5, environment: environment)
      #expect(baseline.contains { $0 != 0 }, "The actual attachment overlay must paint")
      #expect(baseline.count == revisited.count)
      #expect(zip(baseline, revisited).allSatisfy { $0 == $1 })
    }

    @Test(arguments: [44.0, 80.0])
    func mathOverlayUsesTheFittedGeometry(width: CGFloat) throws {
      let body = try equation()
      let environment = TextEnvironmentValues(
        font: .system(size: 21), mathProperties: .init(fontScale: 1))
      var content = AttributedString("x")
      content.textual.attachment = AnyAttachment.math(body: body, style: .inline)
        .withAccessibility(.init(label: "Equation", actionID: UUID(), actionName: "Source"))
      let actual = try raster(content, width: width, environment: environment)

      content.textual.attachment = AnyAttachment(FixedMathReference(body: body, width: width))
      let expected = try raster(content, width: width, environment: environment)
      let differences = zip(actual, expected).filter { $0 != $1 }.count
      #expect(expected.contains { $0 != 0 })
      #expect(actual.count == expected.count)
      #expect(
        differences == 0, "Fitted math differed across \(differences) bytes at \(width) points")
    }

    @Test func reusedTextBuilderRefreshesWidthAndFont() throws {
      let body = try equation()
      var content = AttributedString("x")
      content.textual.attachment = AnyAttachment.math(body: body, style: .inline)
      let initial = TextEnvironmentValues(
        font: .system(size: 21), mathProperties: .init(fontScale: 1))
      let changed = TextEnvironmentValues(
        font: .system(size: 24), mathProperties: .init(fontName: .xits, fontScale: 1))
      let roomy = ProposedViewSize(width: 80, height: nil)
      let narrow = ProposedViewSize(width: 44, height: nil)
      let builder = TextFragment<AttributedString>.TextBuilder(
        content, fitting: roomy, environment: initial)
      let original = try raster(builder.text, width: 100, environment: initial)

      for (proposal, environment) in [(narrow, initial), (narrow, changed), (roomy, initial)] {
        builder.refresh(fitting: proposal, environment: environment)
        let fresh = TextFragment<AttributedString>.TextBuilder(
          content, fitting: proposal, environment: environment)
        let expected = try raster(fresh.text, width: 100, environment: environment)
        let actual = try raster(builder.text, width: 100, environment: environment)
        #expect(actual.count == expected.count)
        #expect(zip(actual, expected).allSatisfy { $0 == $1 })
        if proposal.width == narrow.width {
          #expect(zip(actual, original).contains { $0 != $1 })
        }
      }
    }

    private func equation() throws -> Math.ValidatedBody {
      let limits = Math.BodyLimits(
        maximumUTF16Length: 128, maximumDepth: 32, maximumParserSteps: 4096)
      guard case .valid(let body) = try Math.validateBody("E=mc^2", limits: limits) else {
        throw Math.BodyConfigurationError.invalidLimits
      }
      return body
    }

    private func raster(
      _ content: AttributedString, width: CGFloat, environment: TextEnvironmentValues
    ) throws -> Data {
      let builder = TextFragment<AttributedString>.TextBuilder(
        content, fitting: .init(width: width, height: 120), environment: environment)
      return try raster(builder.text, width: width, environment: environment)
    }

    private func raster(
      _ text: Text, width: CGFloat, environment: TextEnvironmentValues
    ) throws -> Data {
      let view =
        text
        .modifier(AttachmentOverlay())
        .frame(width: width, height: 120, alignment: .topLeading)
        .font(environment.font)
        .environment(\.mathProperties, environment.mathProperties)
        .foregroundStyle(.black)
        .environment(\.colorScheme, .light)
      let renderer = ImageRenderer(content: view)
      renderer.scale = 2
      let image = try #require(renderer.cgImage)
      return try #require(image.dataProvider?.data) as Data
    }
  }

  private struct FixedMathReference: Textual.Attachment {
    let validated: Math.ValidatedBody
    let width: CGFloat
    private let font = Math.Font(name: .latinModern, size: 21)

    init(body: Math.ValidatedBody, width: CGFloat) {
      self.validated = body
      self.width = width
    }

    var description: String { validated.source }

    @MainActor var body: some View {
      Math(validated, fitting: .init(width: width, height: nil))
        .mathFont(font)
        .mathTypesettingStyle(.text)
        .mathRenderingMode(.monochrome)
    }

    private var bounds: Math.TypographicBounds {
      Math.typographicBounds(
        for: validated, fitting: .init(width: width, height: nil), font: font, style: .text)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, in environment: TextEnvironmentValues) -> CGSize
    {
      bounds.size
    }

    func baselineOffset(in environment: TextEnvironmentValues) -> CGFloat { -bounds.descent }
  }
#endif
