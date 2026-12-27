import BrisaCore
import SwiftUI

extension Mode {
    var title: String {
        switch self {
        case .smart: "Auto"
        case .quiet: "Silencio"
        case .power: "Potencia"
        case .system: "macOS"
        }
    }
}

extension Reason {
    /// Qué está haciendo el ventilador y por qué, en una línea.
    var text: String {
        switch self {
        case .systemMode: "El ventilador lo controla macOS."
        case .noData: "Sin datos fiables: manda macOS."
        case .emergency: "Calor extremo: máximo aire hasta bajar de 88°."
        case .anticipating: "La temperatura sube: se adelanta."
        case .heavyLoad: "Mucha carga: sube antes de que se note."
        case .call: "Micrófono en uso: menos ruido."
        case .night: "Es de noche: menos ruido."
        case .hotBattery: "Batería templada al cargar: algo más de aire."
        case .comfortable: "No hace falta más aire."
        case .warm: "Ajustando el aire a la temperatura."
        case .learned: "Ajustado a cómo se enfría tu Mac."
        case .saving: "Ahorrando batería: el ventilador justo."
        case .performance: "Trabajo exigente: enfría antes para no perder rendimiento."
        case .idle: "En calma: macOS puede parar el ventilador."
        case .easing: "Bajando el ventilador poco a poco."
        case .away: "No estás delante: enfría con más ganas."
        case .hotSpot: "Un punto del chip está muy caliente: más aire."
        case .sustained: "El calor no baja: añade aire poco a poco."
        case .throttling: "macOS está frenando por calor: más aire."
        }
    }
}

extension Heat {
    var title: String {
        switch self {
        case .good: "Todo bien"
        case .hot: "Caliente"
        case .veryHot: "Muy caliente"
        }
    }
    var color: Color {
        switch self {
        case .good: .green
        case .hot: .orange
        case .veryHot: .red
        }
    }
}

extension FanReading {
    /// La velocidad en palabras; las rpm quedan para «Detalles».
    var word: String {
        if rpm < 100 { return "parado" }
        return switch (rpm - minRPM) / (maxRPM - minRPM) {
        case ..<0.2: "suave"
        case ..<0.5: "medio"
        case ..<0.8: "fuerte"
        default: "a tope"
        }
    }
}

extension Double {
    var degrees: String { "\(Int(rounded()))°" }
    var rpmText: String { Int(rounded()).formatted(.number.grouping(.automatic).locale(Locale(identifier: "es_ES"))) }
}
