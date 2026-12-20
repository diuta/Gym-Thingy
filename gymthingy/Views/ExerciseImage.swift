import SwiftUI

struct ExerciseImage: View {
    let exerciseID: String
    let pose: String // "start" or "peak"

    static func imageURL(exerciseID: String, pose: String) -> URL? {
        // Some moves only have a "main" image.
        for name in ["\(exerciseID)-\(pose)", "\(exerciseID)-main"] {
            if let url = Bundle.main.url(forResource: name, withExtension: "webp") {
                return url
            }
            if let url = Bundle.main.url(forResource: name, withExtension: "webp", subdirectory: "images") {
                return url
            }
        }
        return nil
    }

    var body: some View {
        if let url = Self.imageURL(exerciseID: exerciseID, pose: pose),
           let data = try? Data(contentsOf: url),
           let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: "figure.strengthtraining.traditional")
                .font(.title2)
                .foregroundStyle(.secondary)
        }
    }
}
