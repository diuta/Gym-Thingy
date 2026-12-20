import SwiftUI

struct ExerciseImage: View {
    let url: URL?

    static func imageURL(exerciseID: String, pose: String) -> URL? {
        // Some moves only have a "main" image.
        for name in ["\(exerciseID)-\(pose)", "\(exerciseID)-main"] {
            if let url = Bundle.main.url(forResource: name, withExtension: "webp") {
                return url
            }
        }
        return nil
    }

    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().scaledToFit()
            } else if url != nil, phase.error == nil {
                Color.clear // still loading
            } else {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// Small square picture used in list rows; grows with Dynamic Type.
struct ExerciseThumbnail: View {
    let url: URL?
    @ScaledMetric private var size = 48.0

    init(exerciseID: String) {
        url = ExerciseImage.imageURL(exerciseID: exerciseID, pose: "start")
    }

    var body: some View {
        ExerciseImage(url: url)
            .frame(width: size, height: size)
            .background(Color(.secondarySystemGroupedBackground))
    }
}
