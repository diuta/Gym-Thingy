import SwiftUI

struct MainTabView: View {
    var body: some View {
        TabView {
            CategoryView(category: .calisthenics)
                .tabItem { Label("Calisthenics", systemImage: "figure.strengthtraining.functional") }
            CategoryView(category: .gym)
                .tabItem { Label("Gym", systemImage: "dumbbell") }
            CategoryView(category: .posture)
                .tabItem { Label("Posture", systemImage: "figure.stand") }
            ChatView()
                .tabItem { Label("Chat", systemImage: "bubble.left.and.bubble.right") }
            LibraryView()
                .tabItem { Label("Library", systemImage: "books.vertical") }
        }
    }
}
