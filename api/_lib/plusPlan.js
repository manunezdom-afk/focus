// Quién tiene Focus Plus por haberlo comprado. Vive en `user_plans`, que solo escribe el servidor: la app y Apple mandan
// la compra firmada (`appStore.js`) y aquí se decide de quién es y hasta cuándo.
//
// Una compra es de una sola cuenta de Focus a la vez. `notes` lleva el número de la compra y cuándo lo dijo Apple: con eso
// se encuentra a su dueño cuando se renueva, y un aviso que llega tarde no pisa uno más nuevo.

export const BOUGHT = Object.freeze({ store: 'app_store', sandbox: 'app_store_sandbox' })
const isBought = row => Object.values(BOUGHT).includes(row?.granted_by)
const isLive = (row, now) => !row?.expires_at || Date.parse(row.expires_at) > now

const COLUMNS = 'user_id, plan, granted_by, expires_at, notes'
const read = async query => { const { data, error } = await query.maybeSingle(); if (error) throw error; return data || null }
const rowOf = (admin, userId) => read(admin.from('user_plans').select(COLUMNS).eq('user_id', userId))
const holderOf = (admin, { original, isSandbox }) => read(admin.from('user_plans').select(COLUMNS).eq('granted_by', isSandbox ? BOUGHT.sandbox : BOUGHT.store).like('notes', `${original} %`).limit(1))

/**
 * Guarda lo que dice una compra. `userId`: la cuenta que la mandó; sin ella (avisos de Apple) es la que ya la tiene, o la
 * que la compró. `move`: la persona pidió traer a esta cuenta lo que compró con otra.
 *
 * - `saved`: quedó con Plus, o con la fecha nueva. - `over`: esa compra ya venció o se devolvió.
 * - `kept`: su cuenta ya tenía más que eso por otro lado. - `older`: ya se sabía algo más nuevo.
 * - `other_account`: la tiene otra cuenta. - `no_account`: nadie a quien dársela. - `unavailable`: no se pudo leer o guardar.
 */
export async function savePlus(admin, bought, { userId = null, move = false, now = Date.now() } = {}) {
  if (!admin || !bought) return { status: 'unavailable' }
  try {
    const holder = await holderOf(admin, bought), owner = userId || holder?.user_id || bought.account
    if (!owner) return { status: 'no_account' }
    const isElsewhere = !!holder && holder.user_id !== owner, savedAt = Number(holder?.notes.split(' ')[1]) || 0
    // Lo guardado puede ser más nuevo que lo que llega: un aviso que se demoró, o la compra que el iPhone tenía de antes.
    const isOlder = savedAt > bought.signedAt, until = isOlder ? holder.expires_at : bought.until, isOver = Date.parse(until) <= now
    if (isElsewhere && isLive(holder, now) && !isOver && !move) return { status: 'other_account' }
    if (isOlder && !isElsewhere) return { status: 'older' }
    // Lo que ya venció solo interesa si es lo que esa cuenta estaba usando.
    if (isOver && (isElsewhere || !holder)) return { status: 'over' }
    const row = holder && !isElsewhere ? holder : await rowOf(admin, owner)
    if (row && isLive(row, now) && (['admin', 'pro'].includes(row.plan) || row.plan === 'plus' && (!isBought(row) || row !== holder && Date.parse(row.expires_at) >= Date.parse(until)))) return { status: 'kept' }
    if (isElsewhere) {
      const { error } = await admin.from('user_plans').update({ plan: 'free', granted_by: 'app_store_moved', expires_at: null, notes: null }).eq('user_id', holder.user_id)
      if (error) throw error
    }
    const { error } = await admin.from('user_plans').upsert({ user_id: owner, plan: 'plus', granted_by: bought.isSandbox ? BOUGHT.sandbox : BOUGHT.store,
      granted_at: new Date(now).toISOString(), expires_at: until, notes: `${bought.original} ${Math.max(savedAt, bought.signedAt)}` }, { onConflict: 'user_id' })
    // La cuenta ya no existe: se eliminó, y Apple sigue avisando hasta que la persona cancela.
    if (error?.code === '23503') return { status: 'no_account' }
    if (error) throw error
    return { status: isOver ? 'over' : 'saved' }
  } catch (error) {
    console.error('[focus_plus]', JSON.stringify({ status: 'unavailable', code: String(error?.code || error?.name || 'error').slice(0, 40) }))
    return { status: 'unavailable' }
  }
}
