import Foundation

/// Ficha técnica de cada indicador, exibida em Perfil › Qualidade das medições
/// e em "Sobre esta medição". A mesma informação está em docs/DATA_MODELS.md.
public struct MetricDescriptor: Identifiable, Hashable, Sendable {
    public enum Topic: String, CaseIterable, Sendable {
        case cardiovascular = "Cardiovascular"
        case sleep = "Sono"
        case activity = "Atividade"
        case device = "Dispositivo"
    }

    public let id: String
    public let topic: Topic
    public let name: String
    public let unit: String
    /// Como o dado nasce: medido pela pulseira ou calculado pelo app.
    public let origin: DataOrigin
    public let collectionInterval: String
    public let availability: String
    public let decoding: String
    public let limitations: String
    public let stage: ValidationStage

    public init(
        id: String, topic: Topic, name: String, unit: String, origin: DataOrigin,
        collectionInterval: String, availability: String, decoding: String,
        limitations: String, stage: ValidationStage
    ) {
        self.id = id
        self.topic = topic
        self.name = name
        self.unit = unit
        self.origin = origin
        self.collectionInterval = collectionInterval
        self.availability = availability
        self.decoding = decoding
        self.limitations = limitations
        self.stage = stage
    }
}

public enum MetricCatalog {
    public static let all: [MetricDescriptor] = cardiovascular + sleep + activity + device

    public static func descriptor(_ id: String) -> MetricDescriptor? {
        all.first { $0.id == id }
    }

    public static let cardiovascular: [MetricDescriptor] = [
        MetricDescriptor(
            id: "heart_rate", topic: .cardiovascular, name: "Frequência cardíaca",
            unit: "bpm", origin: .deviceHistory,
            collectionInterval: "Grade de 5 min; a pulseira mede no intervalo configurado nela (visto: 10 a 30 min).",
            availability: "Últimos dias guardados na pulseira (cerca de 7).",
            decoding: "Comando 0x15: intervalo no cabeçalho e um byte por posição do dia; zero significa sem medição.",
            limitations: "Sensor óptico: movimento, pulseira frouxa e pele fria reduzem a precisão.",
            stage: .testedWithSyntheticData),
        MetricDescriptor(
            id: "heart_rate_live", topic: .cardiovascular, name: "Frequência cardíaca ao vivo",
            unit: "bpm", origin: .deviceLive,
            collectionInterval: "Contínua enquanto a medição está aberta (limite de 2 min).",
            availability: "Somente com a pulseira conectada e no pulso.",
            decoding: "Comando 0x69 tipo 1: bpm no byte 3 ou, se zerado, mediana dos intervalos entre batimentos (bytes 6 e 7).",
            limitations: "Leva alguns segundos para estabilizar e exige o braço parado.",
            stage: .testedWithSyntheticData),
        MetricDescriptor(
            id: "resting_heart_rate", topic: .cardiovascular, name: "Frequência cardíaca de repouso",
            unit: "bpm", origin: .derived,
            collectionInterval: "Uma por dia.",
            availability: "Exige ao menos 6 medições durante o sono ou, sem sono registrado, entre 0h e 6h.",
            decoding: "Percentil 10 das medições do período de sono. Não é um valor enviado pela pulseira.",
            limitations: "Depende de quantas medições a pulseira fez à noite. Não equivale a um exame clínico.",
            stage: .testedWithSyntheticData),
        MetricDescriptor(
            id: "hrv", topic: .cardiovascular, name: "Variabilidade da frequência cardíaca (HRV)",
            unit: "ms", origin: .deviceHistory,
            collectionInterval: "Grade de 30 min (em captura real: uma medição por hora).",
            availability: "Últimos dias guardados na pulseira.",
            decoding: "Comando 0x39: um byte por posição de 30 min.",
            limitations: "O fabricante não informa se o cálculo é RMSSD ou SDNN; compare apenas com o seu próprio histórico.",
            stage: .testedWithSyntheticData),
        MetricDescriptor(
            id: "spo2", topic: .cardiovascular, name: "Oxigenação do sangue (SpO₂)",
            unit: "%", origin: .deviceHistory,
            collectionInterval: "Mínima e máxima por hora.",
            availability: "Últimos dias guardados na pulseira, pelo segundo canal Bluetooth.",
            decoding: "Quadro 0xBC tipo 0x2A: 24 pares (mínimo, máximo) por dia; 0,0 significa sem medição.",
            limitations: "Estimativa de bem-estar. Não serve para diagnosticar apneia ou hipóxia.",
            stage: .testedWithSyntheticData),
        MetricDescriptor(
            id: "stress", topic: .cardiovascular, name: "Estresse",
            unit: "0–100", origin: .deviceHistory,
            collectionInterval: "Grade de 30 min.",
            availability: "Últimos dias guardados na pulseira.",
            decoding: "Comando 0x37: um byte por posição de 30 min.",
            limitations: "Índice proprietário do fabricante, sem fórmula publicada. Não mede estado emocional.",
            stage: .testedWithSyntheticData),
    ]

    public static let sleep: [MetricDescriptor] = [
        MetricDescriptor(
            id: "sleep_stages", topic: .sleep, name: "Estágios do sono",
            unit: "min", origin: .deviceHistory,
            collectionInterval: "Uma sessão por noite, em blocos de minutos.",
            availability: "Últimas noites guardadas na pulseira, pelo segundo canal Bluetooth.",
            decoding: "Quadro 0xBC tipo 0x27: início e fim em minutos do dia, seguidos de pares (estágio, minutos).",
            limitations: "Estágios estimados por movimento e pulso; diferem de uma polissonografia.",
            stage: .testedWithSyntheticData),
        MetricDescriptor(
            id: "sleep_regularity", topic: .sleep, name: "Regularidade do sono",
            unit: "± min", origin: .derived,
            collectionInterval: "Recalculada a cada noite.",
            availability: "Exige ao menos 5 noites nos últimos 14 dias.",
            decoding: "Desvio-padrão dos horários de dormir e de acordar.",
            limitations: "Considera apenas noites registradas com a pulseira no pulso.",
            stage: .testedWithSyntheticData),
    ]

    public static let activity: [MetricDescriptor] = [
        MetricDescriptor(
            id: "steps", topic: .activity, name: "Passos",
            unit: "passos", origin: .deviceHistory,
            collectionInterval: "Intervalos de 15 min (em captura real de H59: 1 h).",
            availability: "Últimos dias guardados na pulseira.",
            decoding: "Comando 0x43: data em BCD, posição de 15 min e contagem de 16 bits.",
            limitations: "Contagem pelo movimento do pulso: empurrar carrinho ou gesticular altera o número.",
            stage: .testedWithSyntheticData),
        MetricDescriptor(
            id: "distance", topic: .activity, name: "Distância",
            unit: "m", origin: .deviceHistory,
            collectionInterval: "Mesmo intervalo dos passos.",
            availability: "Junto com os passos.",
            decoding: "Comando 0x43, bytes 11 e 12.",
            limitations: "Estimada pela pulseira a partir dos passos; não usa GPS.",
            stage: .testedWithSyntheticData),
        MetricDescriptor(
            id: "active_energy", topic: .activity, name: "Calorias ativas",
            unit: "kcal", origin: .deviceHistory,
            collectionInterval: "Mesmo intervalo dos passos.",
            availability: "Junto com os passos.",
            decoding: "Comando 0x43, bytes 7 e 8, em centésimos de kcal.",
            limitations: "Fórmula do fabricante, não publicada; depende do perfil gravado na pulseira.",
            stage: .testedWithSyntheticData),
        MetricDescriptor(
            id: "active_hours", topic: .activity, name: "Horas em movimento",
            unit: "h", origin: .derived,
            collectionInterval: "Uma por dia.",
            availability: "Junto com os passos.",
            decoding: "Quantidade de horas do dia com pelo menos 250 passos.",
            limitations: "Não reconhece exercícios sem passos, como musculação ou bicicleta.",
            stage: .testedWithSyntheticData),
    ]

    public static let device: [MetricDescriptor] = [
        MetricDescriptor(
            id: "battery", topic: .device, name: "Bateria da pulseira",
            unit: "%", origin: .deviceHistory,
            collectionInterval: "Lida a cada conexão e quando a pulseira avisa mudança.",
            availability: "Com a pulseira conectada; o app guarda a última leitura.",
            decoding: "Comando 0x03: nível no byte 1 e carregamento no byte 2.",
            limitations: "Valor inteiro informado pela pulseira, sem estimativa de autonomia.",
            stage: .testedWithSyntheticData),
        MetricDescriptor(
            id: "firmware", topic: .device, name: "Firmware e hardware",
            unit: "texto", origin: .deviceHistory,
            collectionInterval: "Lido a cada conexão.",
            availability: "Com a pulseira conectada.",
            decoding: "Serviço padrão 180A, características 2A26, 2A27 e 2A28.",
            limitations: "O app apenas lê; nunca atualiza o firmware.",
            stage: .testedWithSyntheticData),
    ]
}
