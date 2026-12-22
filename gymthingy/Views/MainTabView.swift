import SwiftUI

struct MainTabView: View {
    var body: some View {
        TabView {
            Tab("Train", systemImage: "dumbbell") {
                TrainView()
            }
            Tab("Posture", systemImage: "figure.stand") {
                PostureView()
            }
            Tab("Chat", systemImage: "bubble.left.and.bubble.right") {
                ChatView()
            }
            Tab("Library", systemImage: "books.vertical") {
                LibraryView()
            }
        }
    }
}
