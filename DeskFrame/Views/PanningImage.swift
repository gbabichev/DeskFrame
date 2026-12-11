//
//  PanningImage.swift
//  DeskFrame
//

import SwiftUI

/// Shows an image filling its area while it slowly zooms and drifts, "loading screen" style.
/// The motion is chosen at random per image and runs for `duration` seconds.
struct PanningImage: View {
    let image: NSImage
    let size: CGSize
    let duration: Double

    @State private var motion = Motion.random()
    @State private var progress: CGFloat = 0

    /// Start and end of one move. Offsets are fractions (-1...1) of the spare room the zoom creates.
    private struct Motion {
        var startScale: CGFloat
        var endScale: CGFloat
        var startOffset: CGSize
        var endOffset: CGSize

        static func random() -> Motion {
            let zoomIn = Bool.random()
            let low: CGFloat = 1.05, high: CGFloat = 1.18
            let angle = Double.random(in: 0..<(2 * .pi))
            let a = CGFloat.random(in: 0.6...1)
            let b = CGFloat.random(in: 0.4...1)
            // Drift from one side of the image toward the opposite side.
            return Motion(
                startScale: zoomIn ? low : high,
                endScale: zoomIn ? high : low,
                startOffset: CGSize(width: cos(angle) * a, height: sin(angle) * a),
                endOffset: CGSize(width: -cos(angle) * b, height: -sin(angle) * b))
        }
    }

    var body: some View {
        let t = progress
        let scale = motion.startScale + (motion.endScale - motion.startScale) * t
        // Spare room on each side at this scale: the image always covers the whole area.
        let roomX = (scale - 1) / 2 * size.width
        let roomY = (scale - 1) / 2 * size.height
        let fx = motion.startOffset.width + (motion.endOffset.width - motion.startOffset.width) * t
        let fy = motion.startOffset.height + (motion.endOffset.height - motion.startOffset.height) * t

        Image(nsImage: image)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: size.width, height: size.height)
            .scaleEffect(scale)
            .offset(x: fx * roomX, y: fy * roomY)
            .frame(width: size.width, height: size.height)
            .clipped()
            .onAppear {
                withAnimation(.linear(duration: duration)) { progress = 1 }
            }
    }
}
