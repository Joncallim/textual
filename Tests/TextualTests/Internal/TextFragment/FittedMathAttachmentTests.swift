#if os(macOS)
  import AppKit
  import Observation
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

    @Test(arguments: ["$$ E=mc^2 $$", "```math\nE=mc^2\n```"])
    func standaloneDisplayBlockUsesThePaneWidthWhenItResizes(source: String) async throws {
      let viewport = DisplayProbeViewport()
      let host = NSHostingView(rootView: DisplayProbePane(source: source, viewport: viewport))
      let wide = try await fittedSize(of: host, width: 650) { (12..<50).contains($0) }
      viewport.width = 44
      let narrow = try await fittedSize(of: host, width: 44) { $0 > wide.height + 10 }
      viewport.width = 650
      let revisited = try await fittedSize(of: host, width: 650) { $0 == wide.height }

      #expect(host.window == nil)
      #expect(narrow.height > wide.height)
      #expect(revisited == wide)
    }

    @Test func explicitZeroWidthKeepsMathGeometryEmpty() throws {
      let attachment = MathAttachment(body: try equation(), style: .block)
      let environment = TextEnvironmentValues(font: .system(size: 21))
      let proposal = ProposedViewSize(width: 0, height: nil)
      let fitted = attachment.fitted(proposal, in: environment)
      #expect(fitted.sizeThatFits(proposal, in: environment) == .zero)
    }

    private func fittedSize<Content: View>(
      of host: NSHostingView<Content>, width: CGFloat, isReady: (CGFloat) -> Bool
    ) async throws -> CGSize {
      host.frame = NSRect(x: 0, y: 0, width: width, height: 200)
      let deadline = ContinuousClock.now + .seconds(2)
      var last = CGSize.zero
      repeat {
        host.layoutSubtreeIfNeeded()
        last = host.fittingSize
        if last.width == width && isReady(last.height) { return last }
        try await Task.sleep(for: .milliseconds(10))
      } while ContinuousClock.now < deadline
      try #require(last.width == width && isReady(last.height), "Pane \(width) points fitted at \(last)")
      return last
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

  @MainActor @Observable
  private final class DisplayProbeViewport {
    var width: CGFloat = 650
  }

  private struct DisplayProbePane: View {
    let source: String
    let viewport: DisplayProbeViewport

    var body: some View {
      StructuredText(markdown: source, syntaxExtensions: [.math])
        .font(.system(size: 21))
        .textual.paragraphStyle(DisplayProbeParagraph())
        .textual.mathProperties(.init(textAlignment: .leading))
        .textual.textSelection(.enabled)
        .frame(width: viewport.width, alignment: .leading)
    }
  }

  private struct DisplayProbeParagraph: StructuredText.ParagraphStyle {
    func makeBody(configuration: Configuration) -> some View {
      configuration.label.textual.lineSpacing(.fontScaled(0.5))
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
