import UIKit
import UserNotifications

// Este archivo se compila en la app y en la extensión de widgets.

/// El dibujo de los avisos que dibuja el iPhone: ahí no se puede cambiar la letra ni el fondo, pero sí llevar una imagen. Cerrado, el
/// iPhone muestra solo su centro: el ícono de lo que es, en el color que la persona eligió. Al mantenerlo apretado, la banda entera.
enum AlertPicture {
    /// Va junto a los datos del aviso: con otro color o con otro texto, el que espera se vuelve a poner.
    static let key = "look"

    struct Look: Equatable {
        var symbol: String
        /// A la izquierda: «Hoy», «Vence hoy», «Ahora». Nada, si no tiene hora.
        var detail = ""
        /// A la derecha y en su color.
        var hour = ""
        var palette: FocusPalette = .saved

        var stored: String { [palette.rawValue, symbol, detail, hour].map { $0.replacingOccurrences(of: "\n", with: " ") }.joined(separator: "\n") }

        init(symbol: String, detail: String = "", hour: String = "", palette: FocusPalette = .saved) {
            (self.symbol, self.detail, self.hour, self.palette) = (symbol, detail, hour, palette)
        }

        init?(stored: String) {
            let parts = stored.components(separatedBy: "\n")
            guard parts.count == 4, let palette = FocusPalette(rawValue: parts[0]) else { return nil }
            self.init(symbol: parts[1], detail: parts[2], hour: parts[3], palette: palette)
        }
    }

    #if !FOCUS_WIDGET_EXTENSION
    /// Lo que se ve de una actividad o de una tarea a la hora en que suena. La hora no envejece: «En 10 min» sí, si el aviso se lee después.
    static func look(for payload: AlertPayload, firingAt fireDate: Date, palette: FocusPalette = .saved, calendar: Calendar = .current) -> Look {
        if payload.arrival != nil { return Look(symbol: "mappin.and.ellipse", palette: palette) }
        let isTask = payload.kind == .task, kind = isTask || payload.isReminder ? EventSection.reminder : payload.section
        let when = fireDate < payload.moment ? DayActivityText.day(payload.moment, from: fireDate, calendar) : "Ahora"
        return Look(symbol: payload.isAlarm ? "alarm" : ActivityArt.of(payload.title, kind: kind.rawValue).symbol,
                    detail: isTask ? "Vence " + when.lowercased() : when, hour: DayActivityText.clock(payload.moment), palette: palette)
    }
    #endif

    /// Se anota en el aviso; el dibujo se hace al ponerlo en la cola.
    static func mark(_ content: UNMutableNotificationContent, _ look: Look) { content.userInfo[key] = look.stored }
    static func mark(_ content: UNMutableNotificationContent, symbol: String) { mark(content, Look(symbol: symbol)) }

    /// El mismo aviso con su dibujo. Si no se pudo dibujar, llega igual, sin él.
    static func adding(to request: UNNotificationRequest) -> UNNotificationRequest {
        guard let look = (request.content.userInfo[key] as? String).flatMap(Look.init(stored:)), request.content.attachments.isEmpty,
              let content = request.content.mutableCopy() as? UNMutableNotificationContent, let picture = attachment(look) else { return request }
        content.attachments = [picture]
        return UNNotificationRequest(identifier: request.identifier, content: content, trigger: request.trigger)
    }

    /// El mismo aviso sin dibujo y sin decir cuál lleva: si Focus se cierra antes de dibujarlo, la próxima vez se nota que falta.
    static func bare(_ request: UNNotificationRequest) -> UNNotificationRequest {
        guard request.content.userInfo[key] != nil, let content = request.content.mutableCopy() as? UNMutableNotificationContent else { return request }
        content.userInfo[key] = nil
        content.attachments = []
        return UNNotificationRequest(identifier: request.identifier, content: content, trigger: request.trigger)
    }

    /// Primero quedan puestos y después se dibujan. Al revés, quien anotaba algo y cerraba Focus enseguida podía quedarse sin el aviso, y
    /// uno que el iPhone no aceptara con su dibujo no llegaba.
    static func put(_ requests: [UNNotificationRequest]) {
        let center = UNUserNotificationCenter.current()
        for request in requests { center.add(bare(request), withCompletionHandler: nil) }
        for request in requests where request.content.userInfo[key] != nil {
            center.add(adding(to: request)) { if $0 != nil { center.add(request, withCompletionHandler: nil) } }
        }
    }

    /// Ahora mismo, y una sola vez: puesto sin dibujo y después con él, sonaría dos veces.
    static func ring(_ request: UNNotificationRequest) async {
        let center = UNUserNotificationCenter.current()
        do { try await center.add(adding(to: request)) } catch { try? await center.add(request) }
    }

    private static func attachment(_ look: Look) -> UNNotificationAttachment? {
        guard let data = image(look)?.jpegData(compressionQuality: 0.9) else { return nil }
        // El iPhone se lleva el archivo: cada aviso necesita el suyo.
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("aviso-\(UUID().uuidString).jpg")
        do {
            try data.write(to: file)
            // Sin decirle qué recortar: al pedírselo, iOS 17 mostraba un pedazo borroso. El centro lo toma solo.
            return try UNNotificationAttachment(identifier: "look", url: file)
        } catch {
            try? FileManager.default.removeItem(at: file)
            return nil
        }
    }

    // MARK: El dibujo

    static let size = CGSize(width: 1080, height: 276)

    /// Siempre oscura, con el color claro encima: se lee igual sobre un aviso claro y sobre uno oscuro.
    static func image(_ look: Look) -> UIImage? {
        let tones = look.palette.tones, accent = FocusPalette.rgb(tones.accent.dark), dark = FocusPalette.rgb(0x15171D), tint = FocusPalette.rgb(tones.tint.dark)
        guard let mark = (look.symbol == ActivityArt.dentist.symbol ? tooth(104) : UIImage(systemName: look.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 104, weight: .medium)))?
            .withTintColor(accent, renderingMode: .alwaysOriginal) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque) = (1, true)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            dark.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            // El color nace en el centro y se va apagando hacia los lados.
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            let fading = [1, 0.96, 0.84, 0.62, 0.36, 0.14, 0].map { tint.withAlphaComponent($0).cgColor }
            if let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: fading as CFArray, locations: nil) {
                context.cgContext.drawRadialGradient(glow, startCenter: middle, startRadius: 0, endCenter: middle, endRadius: 460, options: [])
            }
            let shrink = min(1, 132 / max(mark.size.width, mark.size.height)), side = CGSize(width: mark.size.width * shrink, height: mark.size.height * shrink)
            mark.draw(in: CGRect(x: middle.x - side.width / 2, y: middle.y - side.height / 2, width: side.width, height: side.height))

            let detail = text(look.detail, .systemFont(ofSize: 46, weight: .medium), UIColor(white: 1, alpha: 0.72)), hour = text(look.hour, .systemFont(ofSize: 50, weight: .semibold), accent)
            let edge: CGFloat = 60, room = middle.x - 66 - 36 - edge, height = ceil(detail.size().height)
            detail.draw(with: CGRect(x: edge, y: middle.y - height / 2, width: room, height: height), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
            hour.draw(at: CGPoint(x: size.width - edge - hour.size().width, y: middle.y - hour.size().height / 2))
        }
    }

    private static func tooth(_ side: CGFloat) -> UIImage {
        let box = CGSize(width: side, height: side * 1.1)
        return UIGraphicsImageRenderer(size: box).image { _ in
            let path = UIBezierPath(cgPath: Tooth().path(in: CGRect(origin: .zero, size: box)).cgPath)
            (path.lineWidth, path.lineJoinStyle) = (side * 0.09, .round)
            path.stroke()
        }
    }

    private static func text(_ words: String, _ font: UIFont, _ color: UIColor) -> NSAttributedString {
        let line = NSMutableParagraphStyle()
        line.lineBreakMode = .byTruncatingTail
        return NSAttributedString(string: words, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: line])
    }
}
