import SwiftUI
import ImageIO
import UIKit

// Plays a looping GIF. SwiftUI's AsyncImage only shows the first frame.
struct AnimatedGIF: UIViewRepresentable {
    let url: URL?

    func makeUIView(context: Context) -> UIImageView {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return imageView
    }

    func updateUIView(_ imageView: UIImageView, context: Context) {
        guard let url, context.coordinator.loadedURL != url else { return }
        context.coordinator.loadedURL = url
        imageView.image = nil
        Task.detached {
            let image = AnimatedGIF.loadGIF(url)
            DispatchQueue.main.async {
                // Ignore a result that arrives after the view moved on to another file.
                if context.coordinator.loadedURL == url { imageView.image = image }
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    class Coordinator {
        var loadedURL: URL?
    }

    static func loadGIF(_ url: URL) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        var frames: [UIImage] = []
        var totalDelay = 0.0
        for index in 0..<CGImageSourceGetCount(source) {
            guard let frame = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            frames.append(UIImage(cgImage: frame))
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
                ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
            totalDelay += max(delay, 0.02)
        }
        return UIImage.animatedImage(with: frames, duration: totalDelay)
    }
}
