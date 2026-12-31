import BandAnalytics
import BandCore
import BandDashboard
import BandSync
import SwiftUI

struct SleepView: View {
    @Environment(AppModel.self) private var model
    @Environment(DataSource.self) private var source

    /// Noites na faixa de seleção.
    private static let stripDays = 30

    @State private var strip: [DayPoint]?
    @State private var selectedDay: LocalDay?
    @State private var night: NightDetail?
    @State private var hasFailed = false
    @State private var attempt = 0

    private struct LoadKey: Hashable {
        let day: LocalDay
        let revision: Int
        let attempt: Int
    }

    private struct NightKey: Hashable {
        let day: LocalDay?
        let revision: Int
    }

    var body: some View {
        NavigationStack {
            Page {
                if hasFailed {
                    LoadFailure { attempt += 1 }
                } else if let strip {
                    if strip.isEmpty {
                        NoNights()
                    } else {
                        content(strip)
                    }
                }
            }
            .refreshable { await source.provider.refresh() }
            .navigationTitle("Sono")
        }
        .task(id: LoadKey(day: model.today, revision: source.provider.dataRevision, attempt: attempt)) {
            await loadStrip()
        }
        .task(id: NightKey(day: selectedDay, revision: source.provider.dataRevision)) { await loadNight() }
    }

    @ViewBuilder private func content(_ strip: [DayPoint]) -> some View {
        NightStrip(
            points: strip, range: DayRange(endingAt: model.today, count: Self.stripDays),
            selection: $selectedDay)
        if let night {
            NightSummary(night: night, today: model.today)
        } else {
            Color.clear.frame(height: 360)
        }
        SleepEvolution()
    }

    private func loadStrip() async {
        do {
            let range = DayRange(endingAt: model.today, count: Self.stripDays)
            let points = try await source.builder.sleepMinutes(in: range)
            guard !Task.isCancelled else { return }
            hasFailed = false
            strip = points
            // Mantém a noite escolhida; sem escolha (ou se ela saiu da faixa), vai para a mais recente.
            if selectedDay.map({ day in points.contains { $0.day == day } }) != true {
                selectedDay = points.last?.day
            }
        } catch {
            if !Task.isCancelled { hasFailed = strip == nil }
        }
    }

    private func loadNight() async {
        guard let selectedDay else { return }
        let detail = try? await source.builder.night(on: selectedDay)
        guard !Task.isCancelled else { return }
        withAnimation(Motion.gentle) { night = detail }
    }
}

private struct NoNights: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        EmptyMessage(
            symbol: "moon.zzz", title: "Nenhuma noite registrada",
            detail:
                "Durma com a pulseira ajustada ao pulso. Pela manhã, sincronize para ver os estágios do sono aqui."
        ) {
            Button("Abrir pulseira") { model.tab = .profile }
                .buttonStyle(.secondaryAction)
        }
    }
}

// MARK: - Faixa de noites

/// Uma barra por noite. Tocar escolhe a noite detalhada abaixo.
private struct NightStrip: View {
    let points: [DayPoint]
    let range: DayRange
    @Binding var selection: LocalDay?

    private static let barHeight: CGFloat = 46

    var body: some View {
        let minutes = Dictionary(points.map { ($0.day, $0.average) }, uniquingKeysWith: { first, _ in first })
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 2) {
                    ForEach(range.days, id: \.self) { day in
                        cell(day, minutes: minutes[day]).id(day)
                    }
                }
                .padding(.horizontal, Spacing.page)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -Spacing.page)
            .onAppear { reader.scrollTo(selection ?? range.last, anchor: .trailing) }
        }
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityIdentifier("faixa-noites")
    }

    private func cell(_ day: LocalDay, minutes: Double?) -> some View {
        let isSelected = day == selection
        return Button {
            selection = day
        } label: {
            VStack(spacing: 5) {
                ZStack(alignment: .bottom) {
                    Color.clear.frame(width: 14, height: Self.barHeight)
                    if let minutes {
                        // 10 horas ocupam a altura toda.
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Palette.sleep.opacity(isSelected ? 1 : 0.42))
                            .frame(
                                width: 14, height: max(6, Self.barHeight * CGFloat(min(1, minutes / 600))))
                    } else {
                        Circle().fill(Palette.raised).frame(width: 5, height: 5)
                    }
                }
                Text(DateText.weekdayInitial(day))
                    .font(.caption2)
                    .foregroundStyle(Palette.tertiaryText)
                Text("\(day.day)")
                    .font(.footnote.weight(isSelected ? .bold : .regular).monospacedDigit())
                    .foregroundStyle(isSelected ? Palette.text : Palette.secondaryText)
            }
            .frame(width: 38)
            .padding(.vertical, Spacing.small)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: Radius.inner, style: .continuous).fill(Palette.surface)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(minutes == nil)
        .accessibilityLabel(DateText.full(day))
        .accessibilityValue(minutes.map { DurationText.minutes($0) } ?? "sem registro")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Noite escolhida

private struct NightSummary: View {
    let night: NightDetail
    let today: LocalDay

    private var session: SleepSession { night.session }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.large) {
                header
                Hypnogram(session: session)
            }
        }
        StageBreakdown(session: session)
        Card { vitals }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(DateText.relative(session.day, today: today))
                .font(.subheadline)
                .foregroundStyle(Palette.secondaryText)
            Text(DurationText.minutes(Double(session.asleepMinutes)))
                .font(.system(.largeTitle, weight: .semibold))
                .contentTransition(.numericText())
            HStack(spacing: Spacing.regular) {
                Label(DateText.clock(session.startMinute), systemImage: "bed.double.fill")
                    .accessibilityLabel("Dormiu às \(DateText.clock(session.startMinute))")
                Label(DateText.clock(session.endMinute), systemImage: "sunrise.fill")
                    .accessibilityLabel("Acordou às \(DateText.clock(session.endMinute))")
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Palette.secondaryText)
            if let usual = night.usualMinutes {
                Text(comparison(usual))
                    .font(.footnote)
                    .foregroundStyle(Palette.secondaryText)
                    .padding(.top, 2)
            }
        }
    }

    private func comparison(_ usual: Double) -> String {
        let difference = Double(session.asleepMinutes) - usual
        if abs(difference) < 10 { return "Igual à sua noite típica (\(DurationText.minutes(usual)))" }
        return
            "\(DurationText.minutes(abs(difference))) \(difference > 0 ? "acima" : "abaixo") da sua noite típica (\(DurationText.minutes(usual)))"
    }

    private var vitals: some View {
        VStack(alignment: .leading, spacing: Spacing.regular) {
            Text("Durante o sono").font(Typography.section)
            Grid(alignment: .leading, horizontalSpacing: Spacing.regular, verticalSpacing: Spacing.regular) {
                GridRow {
                    Fact(
                        label: "FC média", value: night.averageHeartRate.map { "\(Int($0.rounded()))" } ?? "–",
                        unit: night.averageHeartRate == nil ? nil : "bpm")
                    Fact(
                        label: "FC de repouso",
                        value: night.restingHeartRate.map { "\(Int($0.value.rounded()))" } ?? "–",
                        unit: night.restingHeartRate == nil ? nil : "bpm")
                }
                GridRow {
                    Fact(
                        label: "HRV média", value: night.hrv.map { "\(Int($0.rounded()))" } ?? "–",
                        unit: night.hrv == nil ? nil : "ms")
                    Fact(
                        label: "SpO₂ mínima", value: night.minimumOxygen.map { "\(Int($0))" } ?? "–",
                        unit: night.minimumOxygen == nil ? nil : "%")
                }
                GridRow {
                    Fact(
                        label: "Eficiência",
                        value: session.efficiency.map { "\(Int(($0 * 100).rounded()))" } ?? "–", unit: "%")
                    Fact(label: "Despertares", value: "\(session.awakenings)")
                }
            }
            Text("Eficiência é o tempo dormindo dividido pelo tempo na cama.")
                .font(.caption)
                .foregroundStyle(Palette.tertiaryText)
        }
    }
}

/// Divisão da noite entre os estágios, com tempo e participação.
private struct StageBreakdown: View {
    let session: SleepSession

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.regular) {
                Text("Estágios").font(Typography.section)
                StageBar(session: session)
                VStack(spacing: Spacing.medium) {
                    ForEach(SleepStage.displayOrder, id: \.self) { stage in row(stage) }
                }
                Text("A pulseira estima os estágios por movimento e pulso. Não equivale a um exame do sono.")
                    .font(.caption)
                    .foregroundStyle(Palette.tertiaryText)
            }
        }
    }

    private func row(_ stage: SleepStage) -> some View {
        HStack(spacing: Spacing.small) {
            LegendKey(shape: .dot, color: stage.color)
            Text(stage.title).foregroundStyle(Palette.text)
            Spacer()
            if let share = session.share(of: stage) {
                Text("\(Int((share * 100).rounded()))%")
                    .monospacedDigit()
                    .foregroundStyle(Palette.secondaryText)
            }
            Text(DurationText.minutes(Double(session.minutes(in: stage))))
                .monospacedDigit()
                .fontWeight(.semibold)
                .frame(minWidth: 84, alignment: .trailing)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}
