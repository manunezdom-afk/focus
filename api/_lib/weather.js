export function describeWeatherCode(code) {
  if (code === 0) return 'Despejado'
  if (code <= 3) return 'Parcialmente nublado'
  if (code <= 48) return 'Niebla'
  if (code <= 55) return 'Llovizna'
  if (code <= 65) return 'Lluvia'
  if (code <= 75) return 'Nieve'
  if (code === 77) return 'Granizo'
  if (code <= 82) return 'Chubascos'
  if (code <= 86) return 'Nieve'
  if (code <= 99) return 'Tormenta eléctrica'
  return 'Desconocido'
}

export async function fetchWeather(lat, lon) {
  const url = `https://api.open-meteo.com/v1/forecast?latitude=${lat}&longitude=${lon}&current=temperature_2m,weather_code,wind_speed_10m,relative_humidity_2m&daily=temperature_2m_max,temperature_2m_min,weather_code,precipitation_probability_max&timezone=auto&forecast_days=3`
  const res = await fetch(url)
  if (!res.ok) throw new Error('weather fetch failed')
  return res.json()
}

export async function buildWeatherContext(location) {
  if (!location?.lat || !location?.lon) {
    return 'Ubicación no disponible — no puedes dar información del clima.'
  }
  try {
    const wData = await fetchWeather(location.lat, location.lon)
    const cur = wData.current
    const daily = wData.daily
    const cityLabel = location.city
      ? `${location.city}${location.country ? ', ' + location.country : ''}`
      : `${location.lat.toFixed(2)}, ${location.lon.toFixed(2)}`

    const forecast = daily.time
      .map((date, i) => {
        const label = i === 0 ? 'Hoy' : i === 1 ? 'Mañana' : date
        return `  ${label}: ${describeWeatherCode(daily.weather_code[i])}, ${daily.temperature_2m_min[i]}°C–${daily.temperature_2m_max[i]}°C, lluvia ${daily.precipitation_probability_max[i]}%`
      })
      .join('\n')

    return `Ubicación del usuario: ${cityLabel}
Clima actual: ${describeWeatherCode(cur.weather_code)}, ${cur.temperature_2m}°C, humedad ${cur.relative_humidity_2m}%, viento ${cur.wind_speed_10m} km/h
Pronóstico próximos 3 días:
${forecast}`
  } catch {
    return location.city
      ? `Ubicación: ${location.city}${location.country ? ', ' + location.country : ''}. Clima no disponible en este momento.`
      : 'Clima no disponible en este momento.'
  }
}

// El pronóstico para el asistente, por el nombre de la ciudad: la app no manda coordenadas y
// aquí sale solo ese nombre, sin nada de la persona. Si no llega a tiempo, se contesta sin él.
const FORECAST_CACHE = new Map(), SPOT_CACHE = new Map()
const FORECAST_TTL_MS = 60 * 60 * 1000
const plain = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim()

/** `{ city, days: [{ date, sky, min, max, rain }] }`, o null si no se encontró. */
export async function cityForecast(place, { country = null, fetchImpl = fetch, now = Date.now(), timeoutMs = 3000 } = {}) {
  const [name, land] = String(place || '').split(',').map(part => part.trim())
  if (!name || name.length > 60) return null
  const key = `${plain(name)}|${plain(land)}|${country || ''}`, known = FORECAST_CACHE.get(key)
  if (known && now - known.at < FORECAST_TTL_MS) return known.data
  try {
    const signal = AbortSignal.timeout(timeoutMs)
    const get = async url => { const res = await fetchImpl(url, { signal }); if (!res.ok) throw new Error('forecast_failed'); return res.json() }
    // Una ciudad no se mueve: se busca una sola vez.
    const found = SPOT_CACHE.has(key) ? [] : (await get(`https://geocoding-api.open-meteo.com/v1/search?name=${encodeURIComponent(name)}&count=10&language=es&format=json`)).results || []
    // «Valdivia» también queda en Colombia: manda el país que dijo o el de la persona.
    const spot = SPOT_CACHE.has(key) ? SPOT_CACHE.get(key) : (land && found.find(item => plain(item.country) === plain(land))) || (!land && country && found.find(item => item.country_code === country)) || (!land && found[0]) || null
    if (SPOT_CACHE.size > 2000) SPOT_CACHE.clear()
    SPOT_CACHE.set(key, spot)
    const data = spot && await get(`https://api.open-meteo.com/v1/forecast?latitude=${spot.latitude}&longitude=${spot.longitude}&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&timezone=auto&forecast_days=16`)
    const daily = data?.daily
    const days = (daily?.time || []).map((date, i) => ({ date, sky: describeWeatherCode(daily.weather_code[i]).toLowerCase(), min: Math.round(daily.temperature_2m_min[i]),
      max: Math.round(daily.temperature_2m_max[i]), rain: Math.round(daily.precipitation_probability_max?.[i] ?? 0) }))
      .filter(day => day.sky !== 'desconocido' && Number.isFinite(day.max))
    const result = days.length ? { city: spot.name, days } : null
    if (FORECAST_CACHE.size > 400) FORECAST_CACHE.delete(FORECAST_CACHE.keys().next().value)
    FORECAST_CACHE.set(key, { at: now, data: result })
    return result
  } catch { return null }
}

/** «¿Va a llover el sábado?», «¿llevo paraguas?» */
export const asksWeather = text => /\b(?:clima|pronostico|temperatura|paraguas|llover[a]?|llueve|lluvia|nevar[a]?|nublado|soleado|(?:hace|hara|hacer) (?:mucho |tanto )?(?:frio|calor|sol|viento)|grados)\b/.test(plain(text))
/** La ciudad que nombra: «¿cómo estará en Puerto Varas?». Con mayúscula, para no tomar «en la tarde». */
export const placeNamed = text => /\b(?:en|a|para) ((?:San |Santa |Los |Las |La |El )?\p{Lu}[\p{L}']+(?: (?:(?:de|del|la|las|los) )*\p{Lu}[\p{L}']+)*)/u.exec(String(text || '').replace(/^\s*\p{Lu}/u, first => first.toLowerCase()))?.[1] || null
/** Para la IA: `{ 'jueves 2026-12-31': 'despejado, de 15 a 31 °C' }`. */
export const weatherContext = (forecast, label) => forecast ? { city: forecast.city, days: Object.fromEntries(forecast.days.map(day => [`${label(day.date)} ${day.date}`,
  `${day.sky}, de ${day.min} a ${day.max} °C${day.rain >= 20 ? `, ${day.rain} % de probabilidad de lluvia` : ''}`])) } : null
