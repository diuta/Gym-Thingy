import SwiftUI

struct MainTabView: View {
    var body: some View {
        TabView {
            Tab("Calisthenics", systemImage: "figure.strengthtraining.functional") {
                CategoryView(category: .calisthenics)
            }
            Tab("Gym", systemImage: "dumbbell") {
                CategoryView(category: .gym)
            }
            Tab("Posture", systemImage: "figure.stand") {
                CategoryView(category: .posture)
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
