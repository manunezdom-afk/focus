import Foundation

/// «No me escribas después de las 9», «respóndeme más corto»: se cambia al decirlo, y Focus cuenta cómo quedó.
extension FocusDataStore {
    private static let onTime = "Tus recordatorios y alarmas llegan igual, a su hora."

    /// «Te escribo hasta tres veces al día, entre las 10:00 y las 21:00.»
    var toldOfWriting: String {
        let hours = settings.writingHours ?? WritingHours()
        return ([hours.said(assistantPace, usual: usualWritingSpan)] + [assistantPace == .quiet ? nil : hours.toldOfWeekend(usual: usualWritingSpan, isFocus: true)].compactMap { $0 }).joined(separator: " ")
    }

    func take(_ wish: OwnWish) -> String {
        let failed = "No pude guardar ese cambio en este iPhone. Inténtalo de nuevo."
        switch wish {
        case .length(let length):
            guard length != settings.replies else { return length == .normal ? "Ya te contesto así." : "Ya te contesto \(length == .short ? "breve" : "con detalle"). Si quieres otra cosa, dímelo con tus palabras." }
            guard updateSettings({ $0.replyLength = length == .normal ? nil : length }) else { return failed }
            switch length {
            case .short: return "Listo: desde ahora te contesto más breve."
            case .normal: return "Listo: te contesto como antes."
            case .long: return "Listo: desde ahora te contesto con más detalle."
            }
        case .tone(let tone):
            guard tone != settings.novaPersonality else { return "Ya te hablo con el tono «\(tone.displayName)». Lo que quieras distinto, dímelo con tus palabras." }
            guard updateSettings({ $0.novaPersonality = tone }) else { return failed }
            return "Listo: desde ahora te hablo con el tono «\(tone.displayName)»."
        case .style(let idea):
            let before = settings.ownStyle ?? ""
            guard let after = OwnStyle.adding(idea, to: before) else {
                doorAsked = .page(.style)
                return "Ya tengo varias indicaciones tuyas y no cabe otra. Quita una ahí y agrega esta."
            }
            guard after != before else { return "Ya lo tengo en cuenta: «\(idea)»." }
            guard updateSettings({ $0.ownStyle = after }) else { return failed }
            return "Listo: «\(idea)». Lo tengo en cuenta en lo que te contesto y te escribo."
        case .hours(let from, let until):
            var hours = settings.writingHours ?? WritingHours()
            hours.set(from: from, until: until, usual: usualWritingSpan)
            guard updateSettings({ $0.writingHours = hours.isUsual ? nil : hours }) else { return failed }
            guard assistantPace != .quiet else { return "Ahora no te escribo si no me hablas. Si lo enciendes otra vez, respeto esa hora." }
            return "Listo. \(toldOfWriting) \(Self.onTime)"
        case .weekend(let weekend):
            var hours = settings.writingHours ?? WritingHours()
            hours.weekend = weekend == .same ? nil : weekend
            guard updateSettings({ $0.writingHours = hours.isUsual ? nil : hours }) else { return failed }
            return weekend == .never ? "Listo: sábado y domingo no te escribo. \(Self.onTime)" : "Listo: sábado y domingo te escribo igual que los demás días."
        case .pace(let pace):
            guard pace != assistantPace else { return toldOfWriting }
            // Para escribirle durante el día hace falta su permiso para usar la IA.
            guard pace == .quiet || NovaAIConsent.granted, syncCredentials != nil || pace == .quiet else {
                doorAsked = .page(.writing)
                return "Elige ahí cuánto te escribo."
            }
            Task { await setAssistantPace(pace) }
            return pace == .quiet ? "De acuerdo: no te escribo si no me hablas. \(Self.onTime)"
                : "Listo. \((settings.writingHours ?? WritingHours()).said(pace, usual: usualWritingSpan))"
        }
    }
}
