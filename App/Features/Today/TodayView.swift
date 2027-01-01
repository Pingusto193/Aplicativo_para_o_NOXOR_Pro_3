import BandAnalytics
import BandCore
import BandDashboard
import BandPersistence
import BandSync
import SwiftUI

struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(DataSource.self) private var source

    @State private var state: LoadState<TodaySnapshot> = .loading
    @State private var attempt = 0
    /// Liga cada cartão à tela que cresce a partir dele.
    @Namespace private var cards

    private struct LoadKey: Hashable {
        let day: LocalDay
        let revision: Int
        let goals: Goals
        let attempt: Int
    }

    var body: some View {
        NavigationStack {
            Page(spacing: Spacing.regular) {
                TodayHeader(cards: cards)
                switch state {
                case .loading:
                    SkeletonDial()
                    SkeletonCards(120)
                case .failed:
                    LoadFailure { attempt += 1 }
                case .loaded(let snapshot) where snapshot.isEmpty:
                    NoDataYet()
                case .loaded(let snapshot):
                    TodayContent(snapshot: snapshot, cards: cards)
                }
            }
            .refreshable { await source.provider.refresh() }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: MetricKind.self) { metric in
                MetricDetailView(metric: metric).zoomDestination(metric, in: cards)
            }
        }
        .task(
            id: LoadKey(
                day: model.today, revision: source.provider.dataRevision, goals: settings.goals,
                attempt: attempt)
        ) { await load() }
    }

    private func load() async {
        let start = ContinuousClock.now
        do {
            let snapshot = try await source.builder.today(model.today, goals: settings.goals)
            if state.value == nil { await Motion.finishWait(since: start) }
            guard !Task.isCancelled else { return }
            withAnimation(Motion.standard) { state = .loaded(snapshot) }
        } catch {
            if !Task.isCancelled, state.value == nil { state = .failed }
        }
    }
}

// MARK: - Cabeçalho

private struct TodayHeader: View {
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(DataSource.self) private var source
    let cards: Namespace.ID

    private var greeting: String {
        let text = DateText.greeting(at: source.clock.now(), in: source.clock.timeZone())
        let name = settings.profileName.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? text : "\(text), \(name)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            VStack(alignment: .leading, spacing: 2) {
                Text(DateText.full(model.today))
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondaryText)
                Text(greeting)
                    .font(Typography.display)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
            }
            BandStatusPill(cards: cards)
                .cascade(1)
        }
        .padding(.top, Spacing.small)
        .reveal()
    }
}

// MARK: - Conteúdo

private struct TodayContent: View {
    @Environment(AppModel.self) private var model
    @Environment(DataSource.self) private var source
    let snapshot: TodaySnapshot
    let cards: Namespace.ID

    var body: some View {
        DialSection(snapshot: snapshot, nowMinute: source.clock.currentMinute(of: model.today))

        SectionTitle("Recuperação")
        RecoveryCard(snapshot: snapshot)

        SectionTitle("Seu dia")
        sleepCard
        Grid(horizontalSpacing: Spacing.medium, verticalSpacing: Spacing.medium) {
            GridRow {
                heartCard
                variabilityCard
            }
            GridRow {
                activityCard
                stressCard
            }
        }
        oxygenCard

        if !snapshot.insights.isEmpty {
            SectionTitle("Destaques")
            InsightList(insights: snapshot.insights)
        }
    }

    // MARK: Cartões

    private var sleepCard: some View {
        Button {
            model.tab = .sleep
        } label: {
            Card {
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    CardHeader(
                        style: .sleep, title: snapshot.night == nil ? "Sono" : "Sono desta noite",
                        showsDisclosure: true)
                    if let night = snapshot.night {
                        HStack(alignment: .firstTextBaseline) {
                            Figure(value: DurationText.minutes(Double(night.asleepMinutes)))
                            Spacer()
                            Text("\(DateText.clock(night.startMinute)) às \(DateText.clock(night.endMinute))")
                                .font(.footnote)
                                .foregroundStyle(Palette.secondaryText)
                        }
                        StageBar(session: night)
                        if let usual = snapshot.usualSleepMinutes {
                            Text(difference(from: usual, to: Double(night.asleepMinutes)))
                                .font(.footnote)
                                .foregroundStyle(Palette.secondaryText)
                        }
                    } else {
                        Text(missingNight)
                            .font(.subheadline)
                            .foregroundStyle(Palette.secondaryText)
                    }
                }
            }
        }
        .buttonStyle(.cardPress)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Abre a aba Sono")
    }

    private var missingNight: String {
        guard let previous = snapshot.previousNight else { return "Nenhuma noite registrada nesta semana." }
        return
            "A noite de hoje ainda não chegou. Última registrada: \(DateText.relative(previous.day, today: snapshot.day)), \(DurationText.minutes(Double(previous.asleepMinutes)))."
    }

    private func difference(from usual: Double, to value: Double) -> String {
        let minutes = value - usual
        if abs(minutes) < 10 { return "Igual à sua noite típica" }
        return "\(DurationText.minutes(abs(minutes))) \(minutes > 0 ? "acima" : "abaixo") da sua noite típica"
    }

    private var heartCard: some View {
        metricCard(
            .heartRate, value: snapshot.latestHeartRate.map { MetricKind.heartRate.text($0.value) },
            caption: snapshot.restingHeartRate.map { "Repouso \(Int($0.value.rounded())) bpm" }
                ?? snapshot.latestHeartRate.map { "Às \(DateText.clock($0.minuteOfDay))" }
        ) {
            Sparkline(day: snapshot.heartRate, color: Palette.heart, minimumSpan: 40)
        }
    }

    private var variabilityCard: some View {
        let today = snapshot.hrvWeek.last { $0.day == snapshot.day }
        return metricCard(
            .heartRateVariability, value: today.map { MetricKind.heartRateVariability.text($0.average) },
            caption: "Média de hoje · 7 dias"
        ) {
            Sparkline(
                week: snapshot.hrvWeek, endingAt: snapshot.day, color: Palette.variability, minimumSpan: 20)
        }
    }

    private var stressCard: some View {
        metricCard(
            .stress, value: Statistics.mean(snapshot.stress.map(\.value)).map { MetricKind.stress.text($0) }, caption: "Média de hoje"
        ) { MiniBars.stress(snapshot.stress) }
    }

    private var oxygenCard: some View {
        let lowest = snapshot.oxygen.compactMap { $0.minimum ?? $0.value }.min()
        let highest = snapshot.oxygen.compactMap { $0.maximum ?? $0.value }.max()
        return NavigationLink(value: MetricKind.oxygenSaturation) {
            Card {
                HStack(spacing: Spacing.regular) {
                    VStack(alignment: .leading, spacing: 6) {
                        CardHeader(style: .oxygen)
                        if let lowest, let highest {
                            Figure(value: "\(Int(lowest)) a \(Int(highest))", unit: "%")
                            Text("Mínima e máxima de hoje")
                                .font(.caption)
                                .foregroundStyle(Palette.secondaryText)
                        } else {
                            NoReading()
                        }
                    }
                    MiniBars.oxygen(snapshot.oxygen)
                        .frame(maxWidth: 150)
                        .frame(height: 52)
                }
            }
            .zoomSource(MetricKind.oxygenSaturation, in: cards)
        }
        .buttonStyle(.cardPress)
        .accessibilityElement(children: .combine)
    }

    private var activityCard: some View {
        Button {
            model.tab = .activity
        } label: {
            ActivityMiniCard(summary: snapshot.activity, hourly: snapshot.hourlySteps)
        }
        .buttonStyle(.cardPress)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Abre a aba Atividade")
    }

    private func metricCard<Chart: View>(
        _ metric: MetricKind, value: String?, caption: String?, @ViewBuilder chart: () -> Chart
    ) -> some View {
        NavigationLink(value: metric) {
            MetricMiniCard(metric: metric, value: value, caption: caption, chart: chart())
                .zoomSource(metric, in: cards)
        }
        .buttonStyle(.cardPress)
        .accessibilityElement(children: .combine)
    }
}

/// Aviso honesto quando a pulseira não mediu.
struct NoReading: View {
    var body: some View {
        Text("Sem registro hoje")
            .font(.subheadline)
            .foregroundStyle(Palette.tertiaryText)
    }
}

private struct MetricMiniCard<Chart: View>: View {
    let metric: MetricKind
    let value: String?
    let caption: String?
    let chart: Chart

    var body: some View {
        Card(padding: Spacing.regular) {
            VStack(alignment: .leading, spacing: 6) {
                CardHeader(style: metric.style, title: metric == .heartRate ? "Coração" : nil)
                if let value {
                    Figure(value: value, unit: metric.unit)
                    Text(caption ?? " ")
                        .font(.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                } else {
                    NoReading()
                }
                Spacer(minLength: 0)
                chart.frame(height: 38)
            }
            .frame(minHeight: 128, maxHeight: .infinity)
        }
    }
}

private struct ActivityMiniCard: View {
    @Environment(AppSettings.self) private var settings
    let summary: DailyActivitySummary?
    let hourly: [Int]

    var body: some View {
        Card(padding: Spacing.regular) {
            VStack(alignment: .leading, spacing: 6) {
                CardHeader(style: .activity)
                if let summary {
                    Figure(value: NumberText.grouped(summary.steps), unit: "passos")
                    Text("Meta \(NumberText.grouped(settings.goals.steps))")
                        .font(.caption)
                        .foregroundStyle(Palette.secondaryText)
                } else {
                    NoReading()
                }
                Spacer(minLength: 0)
                progress.frame(height: 38)
            }
            .frame(minHeight: 128, maxHeight: .infinity)
        }
    }

    private var fraction: Double {
        guard settings.goals.steps > 0 else { return 0 }
        return Double(summary?.steps ?? 0) / Double(settings.goals.steps)
    }

    private var progress: some View {
        HStack(spacing: Spacing.small) {
            GoalRing(fraction: fraction, color: Palette.activity, lineWidth: 6)
                .frame(width: 38, height: 38)
            Text(fraction >= 1 ? "Meta cumprida" : "\(Int(fraction * 100))% da meta")
                .font(.caption)
                .foregroundStyle(Palette.secondaryText)
        }
    }
}
