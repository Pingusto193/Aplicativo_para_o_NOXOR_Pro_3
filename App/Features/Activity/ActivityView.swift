import BandAnalytics
import BandCore
import BandDashboard
import BandPersistence
import BandSync
import SwiftUI

struct ActivityView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(DataSource.self) private var source

    @State private var today: ActivityHistory?
    @State private var hasFailed = false
    @State private var attempt = 0
    @State private var selectedHour: Int?
    @State private var editsGoal = false
    /// Festeja uma vez por abertura do app, não a cada visita à aba.
    @State private var hasCelebrated = false
    @State private var isCelebrating = false
    @ScaledMetric(relativeTo: .largeTitle) private var stepsFontSize = 42.0

    private struct LoadKey: Hashable {
        let day: LocalDay
        let revision: Int
        let goals: Goals
        let attempt: Int
    }

    var body: some View {
        NavigationStack {
            Page {
                if hasFailed {
                    LoadFailure { attempt += 1 }
                } else if let today {
                    goalCard(today.latest)
                    hourlyCard(today)
                    ActivityEvolution()
                } else {
                    SkeletonCards(150, 150)
                }
            }
            .refreshable { await source.provider.refresh() }
            .navigationTitle("Atividade")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Meta", systemImage: "target") { editsGoal = true }
                        .accessibilityIdentifier("editar-meta")
                }
            }
            .sheet(isPresented: $editsGoal) { GoalEditor() }
        }
        .overlay {
            if isCelebrating { Confetti { isCelebrating = false } }
        }
        .sensoryFeedback(.success, trigger: isCelebrating) { _, new in new }
        .task(
            id: LoadKey(
                day: model.today, revision: source.provider.dataRevision, goals: settings.goals,
                attempt: attempt)
        ) { await load() }
    }

    private func load() async {
        let start = ContinuousClock.now
        do {
            let loaded = try await source.builder.activity(
                period: .today, endingAt: model.today, goals: settings.goals)
            if today == nil { await Motion.finishWait(since: start) }
            guard !Task.isCancelled else { return }
            withAnimation(Motion.standard) {
                hasFailed = false
                today = loaded
            }
        } catch {
            if !Task.isCancelled { hasFailed = today == nil }
        }
    }

    private func celebrate() {
        guard !hasCelebrated else { return }
        hasCelebrated = true
        // Com Reduzir Movimento fica só a vibração.
        isCelebrating = true
    }

    // MARK: Hoje

    private func goalCard(_ summary: DailyActivitySummary?) -> some View {
        let steps = summary?.steps ?? 0
        let goal = settings.goals.steps
        let fraction = goal > 0 ? Double(steps) / Double(goal) : 0
        return Card {
            VStack(spacing: Spacing.large) {
                HStack(spacing: Spacing.large) {
                    ZStack {
                        GoalRing(fraction: fraction, color: Palette.activity, lineWidth: 12)
                        VStack(spacing: 0) {
                            Image(systemName: fraction >= 1 ? "checkmark" : "figure.walk")
                                .contentTransition(.symbolEffect(.replace))
                                .bouncesOnReveal()
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(Palette.activity)
                            RollingText("\(Int(fraction * 100))%")
                                .font(.footnote.weight(.semibold).monospacedDigit())
                        }
                        // O anel tem tamanho fixo; o número repete o que está ao lado.
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    }
                    .frame(width: 112, height: 112)
                    .background { Ripple(isActive: isCelebrating, color: Palette.activity) }
                    .afterReveal(when: fraction >= 1, celebrate)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Passos hoje").font(Typography.cardTitle).foregroundStyle(Palette.secondaryText)
                        RollingText(NumberText.grouped(steps))
                            .font(.system(size: stepsFontSize, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text(goalText(steps, goal))
                            .font(.footnote)
                            .foregroundStyle(Palette.secondaryText)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                Divided()
                FactRow {
                    Fact(
                        label: "Distância",
                        value: summary.map {
                            NumberText.distance($0.distanceMeters, unit: settings.distanceUnit)
                        } ?? "–", unit: summary == nil ? nil : settings.distanceUnit.symbol)
                    Fact(
                        label: "Calorias ativas",
                        value: summary.map { NumberText.grouped(Int($0.activeEnergy.rounded())) } ?? "–",
                        unit: summary == nil ? nil : "kcal")
                    Fact(
                        label: "Em movimento", value: summary.map { "\($0.activeHours)" } ?? "–",
                        unit: summary == nil ? nil : "h")
                }
                if summary == nil {
                    Text("Nenhum passo registrado hoje. Sincronize a pulseira para atualizar.")
                        .font(.footnote)
                        .foregroundStyle(Palette.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func goalText(_ steps: Int, _ goal: Int) -> String {
        guard goal > 0 else { return "Sem meta definida" }
        if steps >= goal { return "Meta de \(NumberText.grouped(goal)) cumprida" }
        return "Faltam \(NumberText.grouped(goal - steps)) para a meta de \(NumberText.grouped(goal))"
    }

    private func hourlyCard(_ today: ActivityHistory) -> some View {
        let total = today.hourlySteps.reduce(0, +)
        return Card {
            VStack(alignment: .leading, spacing: Spacing.regular) {
                if let selectedHour {
                    let steps = today.hourlySteps[selectedHour]
                    // Zero e "a pulseira ainda não enviou" são indistinguíveis aqui.
                    ChartReadout(
                        label: "Entre \(selectedHour)h e \(selectedHour + 1)h",
                        value: steps == 0 ? "–" : NumberText.grouped(steps),
                        unit: steps == 0 ? nil : steps == 1 ? "passo" : "passos",
                        detail: steps == 0 ? "nenhum passo registrado" : nil)
                } else {
                    ChartReadout(
                        label: "Hora mais ativa",
                        value: total == 0 ? "–" : busiestHour(today.hourlySteps),
                        detail: total == 0
                            ? nil : "\(NumberText.grouped(today.hourlySteps.max() ?? 0)) passos")
                }
                HourlyStepsChart(
                    hourly: today.hourlySteps, lastHour: source.clock.currentMinute(of: model.today) / 60,
                    selection: $selectedHour)
                Text("Hora em movimento: ao menos \(DailyActivitySummary.stepsForActiveHour) passos.")
                    .font(.caption)
                    .foregroundStyle(Palette.tertiaryText)
                ShowValuesButton(table: hourlyTable(today.hourlySteps))
            }
        }
    }

    private func busiestHour(_ hourly: [Int]) -> String {
        guard let peak = hourly.max(), let hour = hourly.firstIndex(of: peak) else { return "–" }
        return "\(hour)h às \(hour + 1)h"
    }

    private func hourlyTable(_ hourly: [Int]) -> ValueTable {
        ValueTable(
            title: "Passos por hora", subtitle: "Hoje",
            rows: hourly.enumerated().filter { $0.element > 0 }.map {
                .init(
                    label: "\($0.offset)h às \($0.offset + 1)h",
                    value: "\(NumberText.grouped($0.element)) passos")
            })
    }
}
