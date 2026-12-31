/// Separa, em um quadro recebido, a estrutura das medições de saúde.
///
/// Comando, número do pacote, data e tamanho não são medições e podem ir para o resumo técnico. Sem
/// eles seria impossível entender, a distância, uma pulseira que responda em outro formato.
public enum QCRedaction {
    /// Quanto mostrar de um quadro que não passou na verificação. Ali nem o primeiro byte garante o
    /// que vem depois, então só aparece o começo.
    public static let unverifiedPrefix = 2

    /// Posição do primeiro byte que pode ser uma medição; `nil` quando não há nenhuma.
    public static func firstHealthByte(in bytes: [UInt8], channel: QCChannel) -> Int? {
        guard bytes.count > 1 else { return nil }
        switch channel {
        case .bulk:
            // [BC][tipo][tamanho u16]… A verificação é calculada sobre as medições, então fica de fora.
            return bytes[0] == QCBulkFrame.magic && [0x4A, 0x30].contains(bytes[1]) ? nil : min(4, bytes.count)
        case .command:
            return firstHealthByte(inCommandFrame: bytes).map { min($0, bytes.count) }
        }
    }

    private static func firstHealthByte(inCommandFrame bytes: [UInt8]) -> Int? {
        let part = bytes[1]
        switch bytes[0] {
        case 0x01, 0x03, 0x16, 0x2C, 0x36, 0x38: return nil
        // Comando com o bit de erro e o motivo.
        case let code where code & QCFrame.errorFlag != 0: return 3
        // Cabeçalho (quantidade e intervalo) e "sem dados".
        case 0x15 where part == 0 || part == 0xFF, 0x37 where part == 0 || part == 0xFF,
            0x39 where part == 0 || part == 0xFF, 0x43 where part == 0xF0 || part == 0xFF:
            return nil
        // O primeiro pacote da FC traz a data antes dos valores.
        case 0x15 where part == 1: return 6
        // Data em BCD; o horário já conta algo sobre a rotina da pessoa.
        case 0x43: return 4
        case 0x48: return 1
        // Tipo e situação do sensor.
        case 0x69: return 3
        case 0x73 where part == 0x0C: return nil
        default: return 2
        }
    }
}
