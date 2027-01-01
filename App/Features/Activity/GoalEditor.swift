import BandAnalytics
import BandDashboard
import SwiftUI

/// Metas de passos e de sono. São escolha da pessoa: o app não recomenda valores.
struct GoalEditor: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $settings.goals.steps, in: 1_000...40_000, step: 500) {
                        goal("Passos por dia", NumberText.grouped(settings.goals.steps))
                    }
                    Stepper(value: $settings.goals.sleepMinutes, in: 240...720, step: 15) {
                        goal("Sono por noite", DurationText.minutes(Double(settings.goals.sleepMinutes)))
                    }
                } footer: {
                    Text("Escolha o que faz sentido para você. As metas ficam só neste iPhone.")
                }
                .listRowBackground(Palette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(Palette.background)
            .navigationTitle("Metas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Pronto") { dismiss() } }
            }
        }
        .presentationDetents([.medium])
        .sensoryFeedback(.selection, trigger: settings.goals)
    }

    private func goal(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.subheadline).foregroundStyle(Palette.secondaryText)
            Text(value)
                .font(.title3.weight(.semibold))
                .contentTransition(.numericText())
                .animation(Motion.standard, value: value)
        }
    }
}
