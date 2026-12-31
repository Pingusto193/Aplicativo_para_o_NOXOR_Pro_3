import BandProtocol

/// Quadros gravados de uma pulseira H59 real (H59_BA06, 24/11/2026), publicados sob licença MIT.
///
/// Fonte: https://github.com/krishnakrsingh/h59-band-application (test/hardware_golden_test.dart)
/// Copyright (c) 2026 Krishna Kumar Singh. Ver THIRD_PARTY_NOTICES.md.
///
/// São de uma H59, não de uma NOXOR Pro 3: provam que o decodificador entende a família,
/// não que a NOXOR seja compatível.
enum H59Capture {
    static let activity: [[UInt8]] = [
        [67, 240, 8, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 60],
        [67, 38, 17, 36, 4, 0, 8, 84, 0, 29, 0, 20, 0, 0, 0, 47],
        [67, 38, 17, 36, 28, 1, 8, 229, 0, 83, 0, 55, 0, 0, 0, 50],
        [67, 38, 17, 36, 32, 2, 8, 174, 2, 212, 0, 163, 0, 0, 0, 239],
        [67, 38, 17, 36, 36, 3, 8, 90, 5, 163, 1, 70, 1, 0, 0, 23],
        [67, 38, 17, 36, 40, 4, 8, 54, 10, 106, 3, 113, 2, 0, 0, 242],
        [67, 38, 17, 36, 44, 5, 8, 22, 5, 191, 1, 55, 1, 0, 0, 234],
        [67, 38, 17, 36, 48, 6, 8, 168, 1, 149, 0, 102, 0, 0, 0, 128],
        [67, 38, 17, 36, 52, 7, 8, 128, 0, 39, 0, 30, 0, 0, 0, 166],
    ]

    /// Pacotes 1 a 5; o cabeçalho e os demais pacotes não foram publicados.
    static let heartRate: [[UInt8]] = [
        [21, 1, 128, 211, 4, 107, 0, 0, 0, 0, 0, 0, 75, 0, 0, 35],
        [21, 2, 0, 0, 0, 81, 0, 0, 0, 0, 0, 86, 0, 0, 0, 190],
        [21, 3, 0, 0, 64, 0, 0, 0, 0, 0, 51, 0, 0, 0, 0, 139],
        [21, 4, 0, 64, 0, 0, 0, 0, 0, 69, 0, 0, 0, 0, 0, 158],
        [21, 5, 62, 0, 0, 0, 0, 0, 65, 0, 0, 0, 0, 0, 57, 210],
    ]

    static let stress: [[UInt8]] = [
        [55, 0, 5, 30, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 90],
        [55, 1, 0, 0, 25, 39, 44, 34, 43, 43, 34, 33, 31, 38, 35, 199],
        [55, 2, 36, 39, 65, 34, 44, 36, 21, 45, 32, 31, 64, 42, 47, 81],
        [55, 3, 40, 39, 49, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 186],
    ]

    static let hrv: [[UInt8]] = [
        [57, 0, 5, 30, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 92],
        [57, 1, 0, 0, 0, 47, 0, 31, 0, 47, 0, 37, 0, 39, 0, 3],
        [57, 2, 43, 0, 42, 0, 47, 0, 49, 0, 49, 0, 41, 0, 50, 124],
        [57, 3, 0, 33, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 93],
    ]

    /// Firmware que manda o valor zerado e só o intervalo entre batimentos (952 ms).
    static let liveHeartRate: [UInt8] = [105, 1, 0, 0, 0, 0, 184, 3, 0, 0, 0, 0, 0, 0, 0, 37]
}

/// Quadros descritos na documentação do OpenHK50 (MIT, Copyright (c) 2026 OpenHK50 contributors),
/// obtidos de uma HK50 real por Core Bluetooth.
enum HK50Capture {
    static let capabilities = "01 00 00 01 12 00 00 00 00 01 00 20 00 00 30 65"
    static let heartRateSchedule = "16 01 01 0A 05 00 00 00 00 00 00 00 00 00 00 27"
}

func command(_ bytes: [UInt8]) throws -> QCMessage { .command(try QCFrame(validating: bytes)) }

func commands(_ list: [[UInt8]]) throws -> [QCMessage] { try list.map(command) }
