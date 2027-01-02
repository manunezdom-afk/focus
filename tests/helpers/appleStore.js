// Un App Store de mentira para las pruebas: arma en el momento tres certificados encadenados, con las mismas marcas que
// pone Apple, y firma compras y avisos con ellos. Ninguna clave queda guardada.
import { X509Certificate, generateKeyPairSync, sign } from 'node:crypto'

const length = n => n < 128 ? Buffer.from([n]) : n < 256 ? Buffer.from([0x81, n]) : Buffer.from([0x82, n >> 8, n & 255])
const tlv = (tag, ...parts) => { const body = Buffer.concat(parts); return Buffer.concat([Buffer.from([tag]), length(body.length), body]) }
const seq = (...parts) => tlv(0x30, ...parts), hex = text => Buffer.from(text.replace(/ /g, ''), 'hex')
const ECDSA = seq(hex('06 08 2a8648ce3d040302')), name = text => seq(tlv(0x31, seq(hex('06 03 550403'), tlv(0x0c, Buffer.from(text)))))
const time = date => tlv(0x18, Buffer.from(date.toISOString().replace(/[-:T]|\.\d+/g, '')))
const extension = (oid, value, critical) => seq(oid, ...(critical ? [hex('0101ff')] : []), tlv(0x04, value))
const AUTHORITY = extension(hex('06 03 551d13'), seq(hex('0101ff')), true)
const mark = last => extension(hex(`06 0a 2a864886f7636406${last}`), hex('0500'))

function certificate({ serial, subject, issuer, publicKey, key, from, to, extensions }) {
  const body = seq(tlv(0xa0, hex('020102')), tlv(0x02, Buffer.from([serial])), ECDSA, name(issuer), seq(time(from), time(to)), name(subject),
    publicKey.export({ type: 'spki', format: 'der' }), tlv(0xa3, seq(...extensions)))
  return seq(body, ECDSA, tlv(0x03, Buffer.from([0]), sign('sha256', body, key)))
}

/** `marks: false` deja al firmante sin la marca del App Store; `to` cambia hasta cuándo valen los certificados. */
export function fakeStore({ marks = true, to = new Date('2040-01-01T00:00:00Z'), from = new Date('2020-01-01T00:00:00Z') } = {}) {
  const [root, middle, leaf] = [0, 1, 2].map(() => generateKeyPairSync('ec', { namedCurve: 'P-256' }))
  const top = certificate({ serial: 1, subject: 'Raiz de prueba', issuer: 'Raiz de prueba', publicKey: root.publicKey, key: root.privateKey, from, to, extensions: [AUTHORITY] })
  const second = certificate({ serial: 2, subject: 'Intermedio de prueba', issuer: 'Raiz de prueba', publicKey: middle.publicKey, key: root.privateKey, from, to, extensions: [AUTHORITY, mark('0201')] })
  const last = certificate({ serial: 3, subject: 'Tienda de prueba', issuer: 'Intermedio de prueba', publicKey: leaf.publicKey, key: middle.privateKey, from, to, extensions: marks ? [mark('0b01')] : [extension(hex('06 03 551d0f'), hex('03020780'))] })
  const x5c = [last, second, top].map(item => item.toString('base64')), part = value => Buffer.from(JSON.stringify(value)).toString('base64url')
  const signed = (payload, { key = leaf.privateKey, header = {} } = {}) => {
    const body = `${part({ alg: 'ES256', x5c, ...header })}.${part(payload)}`
    return `${body}.${sign('sha256', Buffer.from(body), { key, dsaEncoding: 'ieee-p1363' }).toString('base64url')}`
  }
  return { root: new X509Certificate(top).fingerprint256, signed }
}
