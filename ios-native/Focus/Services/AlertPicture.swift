import UIKit
import UserNotifications

/// La tarjeta de Focus dentro de un aviso que dibuja el iPhone: ahí no se puede cambiar la letra ni el fondo, pero sí llevar un dibujo.
/// Cerrado se ve el ícono de lo que es, en el color que la persona eligió; al mantenerlo apretado, la tarjeta entera.
enum AlertPicture {
    /// Va junto a los datos del aviso: con otro color o con otro texto, el que espera se vuelve a poner.
    static let key = "look"

    struct Look: Equatable {
        var symbol: String
        var title: String
        /// «Hoy», «Vence hoy», «Ahora».
        var detail: String
        /// La hora, a la derecha y en su color. Nada, si no tiene.
        var hour = ""
        var palette: FocusPalette = .saved

        var stored: String { [palette.rawValue, symbol, title, detail, hour].map { $0.replacingOccurrences(of: "\n", with: " ") }.joined(separator: "\n") }

        init(symbol: String, title: String, detail: String, hour: String = "", palette: FocusPalette = .saved) {
            (self.symbol, self.title, self.detail, self.hour, self.palette) = (symbol, title, detail, hour, palette)
        }

        init?(stored: String) {
            let parts = stored.components(separatedBy: "\n")
            guard parts.count == 5, let palette = FocusPalette(rawValue: parts[0]) else { return nil }
            self.init(symbol: parts[1], title: parts[2], detail: parts[3], hour: parts[4], palette: palette)
        }
    }

    /// Lo que se ve de una actividad o de una tarea a la hora en que suena. La hora no envejece: «En 10 min» sí, si el aviso se lee después.
    static func look(for payload: AlertPayload, firingAt fireDate: Date, palette: FocusPalette = .saved, calendar: Calendar = .current) -> Look {
        if let arrival = payload.arrival { return Look(symbol: "mappin.and.ellipse", title: payload.title, detail: arrival, palette: palette) }
        let isTask = payload.kind == .task, kind = isTask || payload.isReminder ? EventSection.reminder : payload.section
        let when = fireDate < payload.moment ? DayActivityText.day(payload.moment, from: fireDate, calendar) : "Ahora"
        return Look(symbol: payload.isAlarm ? "alarm" : ActivityArt.of(payload.title, kind: kind.rawValue).symbol, title: payload.title,
                    detail: isTask ? "Vence " + when.lowercased() : when, hour: DayActivityText.clock(payload.moment), palette: palette)
    }

    /// Se anota en el aviso; el dibujo se hace al ponerlo en la cola.
    static func mark(_ content: UNMutableNotificationContent, _ look: Look) { content.userInfo[key] = look.stored }
    static func mark(_ content: UNMutableNotificationContent, symbol: String) {
        mark(content, Look(symbol: symbol, title: content.title, detail: content.body))
    }

    /// El mismo aviso con su dibujo. Si no se pudo dibujar, llega igual, sin él.
    static func adding(to request: UNNotificationRequest) -> UNNotificationRequest {
        guard let look = (request.content.userInfo[key] as? String).flatMap(Look.init(stored:)), request.content.attachments.isEmpty,
              let content = request.content.mutableCopy() as? UNMutableNotificationContent, let picture = attachment(look) else { return request }
        content.attachments = [picture]
        return UNNotificationRequest(identifier: request.identifier, content: content, trigger: request.trigger)
    }

    private static func attachment(_ look: Look) -> UNNotificationAttachment? {
        guard let data = image(look)?.pngData() else { return nil }
        // El iPhone se lleva el archivo: cada aviso necesita el suyo.
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("aviso-\(UUID().uuidString).png")
        do {
            try data.write(to: file)
            return try UNNotificationAttachment(identifier: "look", url: file, options: [UNNotificationAttachmentOptionsThumbnailClippingRectKey: thumbnail.dictionaryRepresentation])
        } catch {
            try? FileManager.default.removeItem(at: file)
            return nil
        }
    }

    // MARK: El dibujo

    static let size = CGSize(width: 1080, height: 276)
    private static let circle = CGRect(x: 54, y: 66, width: 144, height: 144)
    /// Cerrado, el aviso muestra solo el centro del círculo: el ícono sobre su color.
    static let thumbnail: CGRect = {
        let side = circle.width * 0.7, inner = CGRect(x: circle.midX - side / 2, y: circle.midY - side / 2, width: side, height: side)
        return CGRect(x: inner.minX / size.width, y: inner.minY / size.height, width: inner.width / size.width, height: inner.height / size.height)
    }()

    /// Siempre oscura, con el color claro encima: se lee igual sobre un aviso claro y sobre uno oscuro.
    static func image(_ look: Look) -> UIImage? {
        let tones = look.palette.tones, accent = FocusPalette.rgb(tones.accent.dark)
        guard let mark = (look.symbol == ActivityArt.dentist.symbol ? tooth(62) : UIImage(systemName: look.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 60, weight: .medium)))?
            .withTintColor(accent, renderingMode: .alwaysOriginal) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque) = (1, true)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            FocusPalette.rgb(0x15171D).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            FocusPalette.rgb(tones.tint.dark).setFill()
            UIBezierPath(ovalIn: circle).fill()
            let shrink = min(1, 76 / max(mark.size.width, mark.size.height)), side = CGSize(width: mark.size.width * shrink, height: mark.size.height * shrink)
            mark.draw(in: CGRect(x: circle.midX - side.width / 2, y: circle.midY - side.height / 2, width: side.width, height: side.height))

            let hour = text(look.hour, .systemFont(ofSize: 48, weight: .semibold), accent), hourWidth = look.hour.isEmpty ? 0 : ceil(hour.size().width) + 36
            let left = circle.maxX + 42, width = size.width - left - 54 - hourWidth
            let title = text(look.title, .systemFont(ofSize: 48, weight: .semibold), .white), detail = text(look.detail, .systemFont(ofSize: 40), UIColor(white: 1, alpha: 0.62))
            title.draw(with: CGRect(x: left, y: 78, width: width, height: 60), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
            detail.draw(with: CGRect(x: left, y: 146, width: width, height: 52), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
            hour.draw(at: CGPoint(x: size.width - 54 - hourWidth + 36, y: (size.height - hour.size().height) / 2))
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
