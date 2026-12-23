import Foundation

/// El asistente no tiene nombre propio: es Focus (decisión del dueño,
/// 2026-12-21; antes Hilante y, antes, Nova). Cuando un texto distingue la
/// conversación con IA del resto de la app, dice «el asistente». Los
/// identificadores `Hilante*` y `nova*` del código se conservan.
enum AssistantBrand {
    static let displayName = "Focus"
}

/// Reporte de respuestas de la IA (guía 1.2 de Apple). Cada reporte abre un
/// correo a soporte con la respuesta copiada; se revisa a mano y sirve para
/// ajustar las instrucciones del asistente. Mismo correo que /soporte.
enum HilanteReport {
    static let supportEmail = "manunezdom@gmail.com"
    static let actionTitle = "Reportar respuesta"

    static func mailURL(for content: String) -> URL {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = supportEmail
        let excerpt = String(content.prefix(1500))
        components.queryItems = [
            URLQueryItem(name: "subject", value: "Reporte de respuesta de \(AssistantBrand.displayName)"),
            URLQueryItem(name: "body", value: """
            Hola, quiero reportar esta respuesta de \(AssistantBrand.displayName):

            ---
            \(excerpt)
            ---

            Motivo (cuéntanos brevemente):
            """),
        ]
        return components.url ?? URL(string: "mailto:\(supportEmail)")!
    }
}

/// Configuración pública de Focus. NO contiene secretos.
///
/// - `supabaseURL`: URL del proyecto Supabase.
/// - `supabaseAnonKey`: clave pública del cliente (publishable). Es segura
///   en el binario — Supabase RLS controla el acceso real. NUNCA usar
///   `sb_secret_*` ni un JWT con `role: service_role` acá.
/// - `apiOrigin`: base URL del backend Vercel (donde viven /api/*).
///
/// **Formatos válidos para anon key**:
/// - `sb_publishable_*` (nuevo formato Supabase, late 2024+) — *este es el que usamos*.
/// - `eyJ...` (legacy JWT con `role: anon`) — sigue funcionando si lo prefieres.
///
/// **Cómo rotar la key**: Supabase Dashboard → Settings → API → "Publishable key".
/// Pegarla aquí y rebuild.
enum FocusConfig {
    static let supabaseURL = URL(string: "https://hvwqeemtfoyvfmongwzo.supabase.co")!

    /// Publishable key del proyecto Focus. Seguro en cliente — RLS protege los datos.
    /// Si la rotás, actualizá también `VITE_SUPABASE_ANON_KEY` en Vercel.
    static let supabaseAnonKey = "sb_publishable_uZZhxCyQPfb9K_4xawZV6g_FTUGEvhF"

    static let apiOrigin = URL(string: "https://www.usefocus.me")!

    /// Identificador público de Focus en Google (cliente de tipo iOS, sin clave secreta), para conectar
    /// Google Calendar. Mientras sea nil no se muestra ni se anuncia. Cómo se crea: docs/focus-2/CONEXIONES.md.
    static let googleClientID: String? = nil
    /// Leer correos pide otro permiso de Google, más estricto y con una auditoría cada año: va aparte.
    static let gmailEnabled = false

    /// Una intención sin hora puede guardarse como tarea.
    static let tasksEnabled = true

    /// Si no es nil, inyecta el header `x-vercel-protection-bypass` en
    /// CADA request a apiOrigin para saltar la SSO de Vercel Preview.
    /// SOLO debe estar set durante QA local; nil en builds productivas.
    static let vercelBypassToken: String? = nil

    /// Superficies "Próximamente" (importar/exportar calendario, calendarios
    /// conectados, resumen diario, sugerencias inteligentes, apariencia).
    /// Ocultas para App Review — Guideline 2.1/2.3.1 objeta features
    /// anunciadas no funcionales. Volver a true cuando cada una exista de
    /// verdad (o mejor: borrar el flag e ir mostrándolas al implementarlas).
    static let showComingSoonSurfaces = false

    /// True si la auth real puede funcionar (anon key presente).
    static var isAuthConfigured: Bool {
        !supabaseAnonKey.isEmpty
    }
}

/// Consentimiento explícito antes de enviar mensaje y contexto a OpenAI.
/// Solo aplica a la IA remota; las operaciones locales no envían datos.
///
/// La key lleva versión: si cambia el proveedor principal o el texto del
/// aviso de forma sustancial, versionar para volver a pedirlo.
enum NovaAIConsent {
    private static var key: String { FocusLocalStore.scopedStorageKey(for: "novaAIConsent.v3") }

    static var granted: Bool {
        UserDefaults.standard.bool(forKey: key)
    }

    static func revoke() {
        UserDefaults.standard.removeObject(forKey: key)
    }

    static func grant() {
        UserDefaults.standard.set(true, forKey: key)
    }
}

/// Log solo-DEBUG. En Release no imprime nada — los `print` en producción
/// son ruido en Console y rozan fuga de metadata del usuario (keys de
/// memorias, labels de fallback). `@autoclosure` evita hasta el costo de
/// armar el string interpolado en Release.
@inline(__always)
func debugLog(_ message: @autoclosure () -> String) {
    #if DEBUG
    print(message())
    #endif
}
