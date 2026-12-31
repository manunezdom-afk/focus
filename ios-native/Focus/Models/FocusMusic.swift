import Foundation

/// La lista que la persona escucha para concentrarse (pedido del dueño, 31-12-2026). Focus solo la abre en su app: no la reproduce, no
/// lee qué suena y no se la cuenta al asistente. El enlace queda en este iPhone.
struct FocusMusic: Codable, Hashable {
    let url: URL
    /// `true`: no se abre sola al empezar.
    var waits: Bool?
    var opensAtStart: Bool { waits != true }

    private static let services: [(hosts: [String], name: String)] = [
        (["open.spotify.com", "spotify.link", "spotify.app.link"], "Spotify"), (["music.apple.com", "itunes.apple.com", "embed.music.apple.com"], "Apple Music"),
        (["music.youtube.com"], "YouTube Music"), (["youtube.com", "youtu.be"], "YouTube"), (["soundcloud.com", "on.soundcloud.com"], "SoundCloud"),
        (["deezer.com", "deezer.page.link", "link.deezer.com"], "Deezer"), (["tidal.com"], "TIDAL")
    ]

    /// Lo que se pegó, aunque traiga texto alrededor («Escucha esto: https://…»). `nil`: no es de música.
    init?(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // «spotify:playlist:37i9…», como lo copia el programa del computador.
        if let code = text.range(of: #"^spotify:(?:playlist|album|artist|track|show|episode):[A-Za-z0-9]+$"#, options: .regularExpression),
           let url = URL(string: "https://open.spotify.com/" + text[code].dropFirst("spotify:".count).replacingOccurrences(of: ":", with: "/")) {
            self.url = url
            return
        }
        guard let found = text.range(of: #"https?://[^\s<>«»"]+"#, options: [.regularExpression, .caseInsensitive]),
              var parts = URLComponents(string: text[found].trimmingCharacters(in: CharacterSet(charactersIn: ".,;)"))),
              let host = parts.host?.lowercased(), Self.service(host) != nil, parts.path.count > 1 || parts.queryItems?.isEmpty == false else { return nil }
        (parts.scheme, parts.host) = ("https", host)
        // «si=…» dice quién compartió el enlace: para abrirlo no hace falta.
        let kept = parts.queryItems?.filter { $0.name != "si" && !$0.name.hasPrefix("utm_") }
        parts.queryItems = kept?.isEmpty == false ? kept : nil
        guard let url = parts.url else { return nil }
        self.url = url
    }

    private static func service(_ host: String) -> String? {
        if host.hasPrefix("music.amazon.") { return "Amazon Music" }
        return services.first { $0.hosts.contains { host == $0 || host.hasSuffix("." + $0) } }?.name
    }

    var service: String { url.host.flatMap(Self.service) ?? "tu música" }

    /// «Lista de Spotify», «Álbum de Apple Music».
    var name: String {
        let path = url.path.lowercased(), query = url.query?.lowercased() ?? ""
        func has(_ words: String...) -> Bool { words.contains { path.contains("/\($0)/") } }
        let kind = has("playlist", "sets") || query.contains("list=") ? "Lista de " : has("album") ? "Álbum de " : has("station") ? "Estación de " : has("artist") ? "Artista de " : ""
        return kind + service
    }
}
