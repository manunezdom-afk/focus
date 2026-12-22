// El nombre del servidor de la IA se busca una sola vez. En un Mac sin memoria
// libre esa búsqueda tardaba hasta 10 s y parecía lentitud de la IA: cortaba
// el primer intento y pagaba un segundo que en producción no existe.
import dns from 'node:dns'
const real = dns.lookup, known = new Map()
dns.lookup = (host, options, done) => {
  const [settings, callback] = typeof options === 'function' ? [{}, options] : [typeof options === 'number' ? { family: options } : options || {}, done]
  const key = `${host}/${settings.family || 0}/${!!settings.all}`
  if (!known.has(key)) known.set(key, new Promise(resolve => real(host, settings, (...answer) => { if (answer[0]) known.delete(key); resolve(answer) })))
  known.get(key).then(answer => callback(...answer))
}
await fetch('https://api.openai.com/v1/models').catch(() => {})
