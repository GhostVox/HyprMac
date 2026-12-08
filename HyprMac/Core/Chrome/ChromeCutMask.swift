// A mask that leaves out the windows stacked above a floater from its
// chrome (outline, stand-in). Cut shapes can overlap (a tile and a floater
// both above), and a floater's cut is rounded.

import Cocoa

enum ChromeCutMask {
    /// The mask for a view of `size` whose top-left corner sits at
    /// `topLeftCG` on screen, nil when nothing is cut. A mask already on
    /// `layer` for the same cuts is kept as it is.
    ///
    /// A shape layer, not an image: the mask used to be an RGB bitmap the
    /// size of the floater, which Core Animation colour-matched to the
    /// display on the CPU at every commit that set a new one (vImage AnyToAny
    /// over the whole bitmap). That was the largest single cost of a swap or
    /// a scratchpad toggle with a floater on screen. A path costs nothing to
    /// commit and the render server draws it.
    static func apply(to layer: CALayer, size: CGSize, topLeftCG: CGPoint, cuts: [ChromeCut],
                      cornerRadius: CGFloat, scale: CGFloat) {
        let key = cuts.isEmpty ? "" : "\(size)|\(topLeftCG)|\(cornerRadius)|\(scale)|"
            + cuts.map { "\($0.rect)\($0.rounded)" }.joined(separator: ";")
        if (layer.value(forKey: Self.keyName) as? String) == key, (layer.mask != nil) == !cuts.isEmpty { return }
        layer.setValue(key, forKey: Self.keyName)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard !cuts.isEmpty else {
            layer.mask = nil
            return
        }
        let mask = CAShapeLayer()
        mask.frame = CGRect(origin: .zero, size: size)
        mask.contentsScale = scale
        mask.fillColor = NSColor.black.cgColor
        mask.path = path(size: size, topLeftCG: topLeftCG, cuts: cuts, cornerRadius: cornerRadius)
        layer.mask = mask
    }

    private static let keyName = "hyprChromeCutKey"

    /// The view's own rect, y up, less every cut: filled where the chrome
    /// draws, empty where a window above cuts it. Overlapping cuts are
    /// joined first, so an overlap stays cut.
    static func path(size: CGSize, topLeftCG: CGPoint, cuts: [ChromeCut],
                     cornerRadius: CGFloat) -> CGPath {
        let cutPath = CGMutablePath()
        for cut in cuts {
            // CG screen (y down) to the view's own space (y up)
            let local = CGRect(x: cut.rect.minX - topLeftCG.x,
                               y: size.height - (cut.rect.maxY - topLeftCG.y),
                               width: cut.rect.width, height: cut.rect.height)
            let r = cut.rounded ? min(cornerRadius, local.width / 2, local.height / 2) : 0
            cutPath.addPath(CGPath(roundedRect: local, cornerWidth: r, cornerHeight: r, transform: nil))
        }
        let full = CGPath(rect: CGRect(origin: .zero, size: size), transform: nil)
        return full.subtracting(cutPath.normalized())
    }
}
