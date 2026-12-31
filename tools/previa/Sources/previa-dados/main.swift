import BandAnalytics
import BandBluetooth
import BandCore
import BandDashboard
import BandDemo
import BandPersistence
import Foundation

// Gera, para cada cenário de demonstração, os números que as telas mostram, usando o mesmo código
// do app (DashboardBuilder e as análises). Só dados fictícios: a pulseira simulada alimenta o banco.
//
// Uso: swift run previa-dados <pasta-de-saída>

let relogio = ISO8601DateFormatter().date(from: "2026-12-30T21:10:00-03:00")!
let fuso = TimeZone(identifier: "America/Sao_Paulo")!
let metas = Goals()

@main
struct PreviaDados {
    static func main() async throws {
        let saida = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "dados"
        try FileManager.default.createDirectory(atPath: saida, withIntermediateDirectories: true)
        for cenario in DemoScenario.allCases {
            let relogioDoTeste = BandClock.fixed(relogio, fuso)
            let fonte = try MockDataProvider(
                scenario: cenario, clock: relogioDoTeste, replyDelay: .milliseconds(1))
            try await fonte.prepare()
            let conteudo = try await montar(cenario, fonte.store, relogioDoTeste)
            let bytes = try JSONSerialization.data(
                withJSONObject: conteudo, options: [.prettyPrinted, .sortedKeys])
            try bytes.write(to: URL(fileURLWithPath: "\(saida)/\(cenario.rawValue).json"))
            print("\(cenario.rawValue): \(bytes.count) bytes")
        }
    }

    static func montar(_ cenario: DemoScenario, _ banco: HealthStore, _ relogio: BandClock) async throws
        -> [String: Any]
    {
        let construtor = DashboardBuilder(store: banco)
        let dia = relogio.today
        let hoje = try await construtor.today(dia, goals: metas)
        // Sete dias e trinta dias: os dois botões de período das telas Sono e Atividade.
        var sono: [String: Any] = [:]
        var atividade: [String: Any] = [:]
        var coracao: [String: Any] = [:]
        for periodo in [HistoryPeriod.week, .month] {
            sono[periodo.rawValue] = sonoJSON(try await construtor.sleep(period: periodo, endingAt: dia))
            atividade[periodo.rawValue] = atividadeJSON(
                try await construtor.activity(period: periodo, endingAt: dia, goals: metas))
            coracao[periodo.rawValue] = coracaoJSON(
                try await construtor.metric(.heartRate, period: periodo, endingAt: dia))
        }
        return [
            "cenario": ["id": cenario.rawValue, "titulo": cenario.title, "resumo": cenario.summary],
            "metas": ["passos": metas.steps, "minutosSono": metas.sleepMinutes],
            "hoje": hojeJSON(hoje),
            "sono": sono,
            "atividade": atividade,
            "coracao": coracao,
        ]
    }

    // MARK: Hoje

    static func hojeJSON(_ hoje: TodaySnapshot) -> [String: Any] {
        var json: [String: Any] = [
            "dia": hoje.day.isoString,
            "vazio": hoje.isEmpty,
            "passosPorHora": hoje.hourlySteps,
            "passosSemana": hoje.stepsWeek.map { ["dia": $0.day.isoString, "valor": arredondado($0.average)] },
            "hrvSemana": hoje.hrvWeek.map { ["dia": $0.day.isoString, "valor": arredondado($0.average)] },
            "recuperacao": recuperacaoJSON(hoje),
            "insights": hoje.insights.map { ["titulo": $0.title, "detalhe": $0.detail] },
        ]
        if let noite = hoje.night { json["noite"] = noiteJSON(noite) }
        if let anterior = hoje.previousNight { json["noiteAnterior"] = noiteJSON(anterior) }
        if let habitual = hoje.usualSleepMinutes { json["minutosHabituais"] = arredondado(habitual) }
        if let fc = hoje.latestHeartRate { json["fcAtual"] = arredondado(fc.value) }
        if let repouso = hoje.restingHeartRate { json["fcRepouso"] = arredondado(repouso.value) }
        if let hrv = hoje.hrv.last { json["hrv"] = arredondado(hrv.value) }
        if let atividade = hoje.activity { json["atividade"] = atividadeDiaJSON(atividade) }
        return json
    }

    static func recuperacaoJSON(_ hoje: TodaySnapshot) -> [String: Any] {
        switch hoje.recovery {
        case .learning(let coletados, let necessarios):
            return ["estado": "aprendendo", "dias": coletados, "necessarios": necessarios, "resumo": hoje.recoverySummary]
        case .missingLastNight:
            return ["estado": "semUltimaNoite", "resumo": hoje.recoverySummary]
        case .standings(let sinais):
            return [
                "estado": "pronto",
                "resumo": hoje.recoverySummary,
                "sinais": sinais.map { ["titulo": $0.signal.title, "valor": $0.value, "posicao": $0.position.label] },
            ]
        }
    }

    // MARK: Sono

    static func sonoJSON(_ sono: SleepHistory) -> [String: Any] {
        var json: [String: Any] = [
            "periodo": sono.period.title,
            "noites": sono.nights.map { noiteJSON($0) },
        ]
        if let media = sono.averageMinutes { json["mediaMinutos"] = arredondado(media) }
        if let regularidade = sono.regularity {
            json["regularidade"] = [
                "classificacao": regularidade.rating.label,
                "noites": regularidade.nightCount,
            ]
        }
        return json
    }

    static func noiteJSON(_ noite: SleepSession) -> [String: Any] {
        var estagios: [String: Int] = [:]
        for etapa in SleepStage.allCases { estagios[etapa.rawValue] = noite.minutes(in: etapa) }
        return [
            "dia": noite.day.isoString,
            "inicio": hora(noite.start, noite.utcOffset),
            "fim": hora(noite.end, noite.utcOffset),
            "minutosDormidos": noite.asleepMinutes,
            "minutosNaCama": noite.inBedMinutes,
            "estagios": estagios,
        ]
    }

    // MARK: Atividade

    static func atividadeJSON(_ atividade: ActivityHistory) -> [String: Any] {
        var json: [String: Any] = [
            "periodo": atividade.period.title,
            "dias": atividade.days.map { atividadeDiaJSON($0) },
            "totalPassos": atividade.totalSteps,
            "diasNaMeta": atividade.goalDays,
        ]
        if let media = atividade.averageSteps { json["mediaPassos"] = arredondado(media) }
        return json
    }

    static func atividadeDiaJSON(_ dia: DailyActivitySummary) -> [String: Any] {
        [
            "dia": dia.day.isoString,
            "passos": dia.steps,
            "distanciaKm": (dia.distanceMeters / 100).rounded() / 10,
            "energiaKcal": arredondado(dia.activeEnergy),
            "horasAtivas": dia.activeHours,
        ]
    }

    // MARK: Frequência cardíaca

    static func coracaoJSON(_ coracao: MetricHistory) -> [String: Any] {
        var json: [String: Any] = [
            "periodo": coracao.period.title,
            "medicoes": coracao.measurementCount,
            "dias": coracao.daysWithData,
            "pontos": coracao.buckets.map {
                ["dia": $0.range.first.isoString, "media": arredondado($0.average),
                 "minimo": arredondado($0.minimum), "maximo": arredondado($0.maximum)]
            },
        ]
        if let media = coracao.average { json["media"] = arredondado(media) }
        if let minimo = coracao.minimum { json["minimo"] = arredondado(minimo) }
        if let maximo = coracao.maximum { json["maximo"] = arredondado(maximo) }
        return json
    }

    // MARK: Auxiliares

    static func arredondado(_ valor: Double) -> Int { Int(valor.rounded()) }

    /// Hora civil no fuso da própria medição, no formato 23:45.
    static func hora(_ data: Date, _ deslocamento: Int) -> String {
        let formatador = DateFormatter()
        formatador.locale = Locale(identifier: "en_US_POSIX")
        formatador.timeZone = TimeZone(secondsFromGMT: deslocamento) ?? fuso
        formatador.dateFormat = "HH:mm"
        return formatador.string(from: data)
    }
}
