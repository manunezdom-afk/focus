// Lo que firma el App Store: la compra de Focus Plus que manda la app y los avisos que manda Apple. Aquí se comprueba
// la firma y se lee. Quién queda con Plus lo decide `plusPlan.js`.
//
// Cada compra viene firmada (JWS) con los certificados que la firmaron adentro. Vale solo si esa cadena termina en la
// raíz de Apple: lo que diga la app sin esa firma no cuenta.

import { X509Certificate, verify } from 'node:crypto'

/** Apple Root CA - G3, SHA-256. Publicada en https://www.apple.com/certificateauthority/ */
const APPLE_ROOT = '63:34:3A:BF:B8:9A:6A:03:EB:B5:7E:9B:3F:5F:A7:BE:7C:4F:5C:75:6F:30:17:B3:A8:C4:88:C3:65:3E:91:79'
// Lo que Apple les pone a los certificados del App Store: sin esto, otro certificado suyo (el de un desarrollador) pasaría.
const STORE_MARK = Buffer.from('060a2a864886f76364060b01', 'hex'), AUTHORITY_MARK = Buffer.from('060a2a864886f76364060201', 'hex')
const LONGEST = 24_000

const decode = part => JSON.parse(Buffer.from(part, 'base64url').toString('utf8'))

/** Lo que dice algo firmado por el App Store. `null`: no lo firmó Apple, o no se entiende. */
export function readSigned(jws, { root = APPLE_ROOT, now = Date.now() } = {}) {
  try {
    if (typeof jws !== 'string' || jws.length > LONGEST) return null
    const parts = jws.split('.')
    if (parts.length !== 3) return null
    const [head, body, signature] = parts, { alg, x5c } = decode(head)
    if (alg !== 'ES256' || !Array.isArray(x5c) || x5c.length !== 3) return null
    const [leaf, middle, top] = x5c.map(item => new X509Certificate(Buffer.from(String(item), 'base64')))
    if (top.fingerprint256 !== root || !middle.checkIssued(top) || !middle.verify(top.publicKey)) return null
    if (!leaf.checkIssued(middle) || !leaf.verify(middle.publicKey) || !leaf.raw.includes(STORE_MARK) || !middle.raw.includes(AUTHORITY_MARK)) return null
    const said = decode(body), signedAt = Number(said.signedDate)
    if (!(signedAt > 0) || signedAt > now + 600_000) return null
    if (![leaf, middle, top].every(item => Date.parse(item.validFrom) <= signedAt && signedAt <= Date.parse(item.validTo))) return null
    return verify('sha256', Buffer.from(`${head}.${body}`), { key: leaf.publicKey, dsaEncoding: 'ieee-p1363' }, Buffer.from(signature, 'base64url')) ? said : null
  } catch { return null }
}

export const BUNDLE_ID = 'me.usefocus.app'
/** Los mismos nombres que en App Store Connect y en `ios-native/Focus/Models/PlusPlan.swift`. Apple no deja cambiarlos ni usarlos de nuevo. */
export const PLUS_PRODUCTS = Object.freeze({ 'me.usefocus.app.plus.monthly': 'month', 'me.usefocus.app.plus.yearly': 'year' })

const UUID = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i

/**
 * Lo que da una compra: hasta cuándo, y para qué cuenta de Focus se hizo. `null`: no es de Focus Plus.
 * `Sandbox` es de prueba (TestFlight y la revisión de Apple): no se cobra, vence sola y vale igual.
 */
export function plusFrom(transaction, renewal = null) {
  const { bundleId, productId, originalTransactionId: original, environment, appAccountToken } = transaction || {}
  if (bundleId !== BUNDLE_ID || !Object.hasOwn(PLUS_PRODUCTS, productId) || !/^\d{1,30}$/.test(String(original)) || !['Production', 'Sandbox'].includes(environment)) return null
  // Si el cobro falló, Apple sigue intentando unos días y pide no cortar mientras tanto.
  const grace = String(renewal?.originalTransactionId) === String(original) ? Number(renewal.gracePeriodExpiresDate) || 0 : 0
  const ends = Math.max(Number(transaction.expiresDate) || 0, grace), revoked = Number(transaction.revocationDate) || 0
  if (!ends) return null
  return { product: PLUS_PRODUCTS[productId], original: String(original), account: UUID.test(appAccountToken) ? appAccountToken.toLowerCase() : null,
    isSandbox: environment === 'Sandbox', until: new Date(revoked ? Math.min(revoked, ends) : ends).toISOString(), signedAt: Number(transaction.signedDate) || 0 }
}

/**
 * Un aviso de Apple: se renovó, venció, se devolvió la plata. `null`: no lo firmó Apple. `bought: null`: es de Apple y no
 * habla de Focus Plus (uno de prueba, por ejemplo). Ver https://developer.apple.com/documentation/appstoreservernotifications
 */
export function readNotice(signedPayload, options) {
  const notice = readSigned(signedPayload, options)
  if (!notice?.notificationType) return null
  const transaction = notice.data?.signedTransactionInfo ? readSigned(notice.data.signedTransactionInfo, options) : null
  const renewal = notice.data?.signedRenewalInfo ? readSigned(notice.data.signedRenewalInfo, options) : null
  return { type: String(notice.notificationType).slice(0, 40), detail: notice.subtype ? String(notice.subtype).slice(0, 40) : null, bought: plusFrom(transaction, renewal) }
}
