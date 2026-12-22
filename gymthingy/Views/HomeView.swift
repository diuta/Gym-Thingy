import SwiftUI
import SwiftData

struct HomeView: View {
    @Query private var entries: [PlanEntry]
    @Environment(\.scenePhase) private var scenePhase
    @State private var today = Weekday.on(.now)

    var body: some View {
        NavigationStack {
            // One section per card: the list draws each as its own card.
            List {
                Section {
                    NavigationLink { TrainView() } label: {
                        card("Train", today.planLine(moves: entries.count { $0.weekday == today.rawValue }))
                    }
                }
                Section {
                    card("Posture", "Will be updated later")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Home")
        }
        // The app may have been left open overnight.
        .onChange(of: scenePhase) { today = Weekday.on(.now) }
    }

    private func card(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title2.weight(.semibold))
            Text(detail).font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}
