import SwiftUI

struct ExerciseImage: View {
    let url: URL?

    // Media files are flattened into the bundle root, for example "0025-EIeI8Vf.jpg".
    static func mediaURL(_ fileName: String) -> URL? {
        let file = fileName as NSString
        return Bundle.main.url(forResource: file.deletingPathExtension, withExtension: file.pathExtension)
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
        url = ExerciseLibrary.shared.find(id: exerciseID).flatMap { ExerciseImage.mediaURL($0.imageFile) }
    }

    var body: some View {
        ExerciseImage(url: url)
            .frame(width: size, height: size)
            .background(Color(.secondarySystemGroupedBackground))
    }
}
