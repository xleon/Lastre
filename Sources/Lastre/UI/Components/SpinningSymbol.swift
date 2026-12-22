import AppKit
import QuartzCore
import SwiftUI

/// A secondary, caption-sized SF Symbol that turns while `isSpinning`.
///
/// Core Animation turns it. A SwiftUI `repeatForever` animation updates the whole popover on the main
/// thread for every frame (about 30% of a core), and it was seen running with no scan and the popover closed.
/// The turning view only exists while spinning, so nothing is left to animate afterwards.
struct SpinningSymbol: View {
    let systemName: String
    let isSpinning: Bool

    var body: some View {
        Image(systemName: systemName)
            .font(.caption.weight(.semibold))
            .opacity(isSpinning ? 0 : 1)
            .overlay {
                if isSpinning {
                    RotatingSymbol(systemName: systemName).allowsHitTesting(false)
                }
            }
    }
}

private struct RotatingSymbol: NSViewRepresentable {
    let systemName: String

    func makeNSView(context: Context) -> RotatingSymbolView { RotatingSymbolView(systemName: systemName) }

    func updateNSView(_ view: RotatingSymbolView, context: Context) {}
}

private final class RotatingSymbolView: NSView {
    private static let animationKey = "rotation"
    private let systemName: String
    private let symbolLayer = CALayer()

    init(systemName: String) {
        self.systemName = systemName
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(symbolLayer)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var wantsUpdateLayer: Bool { true }

    /// Runs with the view's appearance current, and again when it changes, so the color follows it.
    override func updateLayer() {
        let font = NSFont.preferredFont(forTextStyle: .caption1)
        let configuration = NSImage.SymbolConfiguration(pointSize: font.pointSize, weight: .semibold)
            .applying(.init(paletteColors: [.secondaryLabelColor]))
        guard let image = NSImage(systemSymbolName: systemName, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return }
        let scale = window?.backingScaleFactor ?? 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        symbolLayer.contentsScale = scale
        symbolLayer.contents = image.layerContents(forContentsScale: scale)
        symbolLayer.bounds = CGRect(origin: .zero, size: image.size)
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        symbolLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsDisplay = true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil, symbolLayer.animation(forKey: Self.animationKey) == nil else { return }
        let animation = CABasicAnimation(keyPath: "transform.rotation.z")
        animation.fromValue = 0
        animation.toValue = -2 * Double.pi  // clockwise
        animation.duration = 1
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false  // survives the popover closing and reopening
        symbolLayer.add(animation, forKey: Self.animationKey)
    }
}
