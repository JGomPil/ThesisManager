import { supabase } from '@/lib/supabase'
import type { SurveyResponseRow } from '@/data/types/database'
import type { ItemId, RolEncuesta } from '@/domain/surveys/instrumento'
import { INSTRUMENTO } from '@/domain/surveys/instrumento'

/**
 * La encuesta al cerrar un trabajo (migración `0041`).
 *
 * Igual que `templates.repo` y que la `0038` en `people.repo`: las migraciones
 * de este proyecto se pegan a mano en el panel de Supabase, así que todo lo de
 * aquí **degrada a `null`** mientras la tabla no exista. `null` no es «no
 * puedes contestar»: es «todavía no se puede saber», y la diferencia importa
 * porque con un `false` la ficha del trabajo escondería el aviso para siempre
 * sin que nadie supiera por qué.
 */
function faltaLa0041(error: { code?: string; message?: string } | null): boolean {
  if (!error) return false
  // `42P01` la tabla no existe; `PGRST202` la función no está en el esquema
  // expuesto; `PGRST205`/`PGRST204` la caché de esquema todavía no la ve.
  if (['42P01', 'PGRST202', 'PGRST204', 'PGRST205'].includes(error.code ?? '')) return true
  const m = error.message ?? ''
  return m.includes('survey_responses') || m.includes('mi_papel_en_la_encuesta')
}

export type EstadoDeLaEncuesta = {
  /**
   * Con qué papel le toca contestar, o `null` si no le toca. Lo dice la base,
   * con la MISMA función que usa la política de `insert`.
   */
  rol: RolEncuesta | null
  /** Ya la contestó. No se puede volver a enviar ni corregir. */
  yaContesto: boolean
  /** Su propia respuesta, para poder releerla. */
  propia: SurveyResponseRow | null
  /** Lo que de verdad decide si se enseña el aviso y el formulario. */
  pendiente: boolean
}

/** Una fila del resumen agregado: un papel, sus cifras. Nunca una respuesta. */
export type ResumenDeLaEncuesta = {
  papel: 'STUDENT' | 'SUPERVISOR'
  elegibles: number
  contestadas: number
  sus_medio: number | null
  sus_desv: number | null
  util_media: number | null
  seguimiento: number | null
  plazos: number | null
  comunicacion: number | null
  autonomia: number | null
  recomendaria: number | null
}

export type RespuestaNueva = {
  workId: string
  /**
   * Quien contesta. Va de la pantalla a la fila, y la base no se fía: la
   * política exige `respondent_id = auth.uid()`, así que mandar el de otra
   * persona no escribe nada en lugar de escribir una respuesta falsa.
   */
  userId: string
  rol: RolEncuesta
  respuestas: Record<ItemId, number>
  comentario: string | null
}

export const surveysRepo = {
  /**
   * Si esta persona puede contestar, y si ya lo hizo.
   *
   * QUIÉN DECIDE QUE PUEDE: la base, con la MISMA función que usa la política
   * de `insert`. La pantalla no deduce «es mi trabajo y está cerrado» por su
   * cuenta, porque entonces bastaría con que las dos reglas se separaran un día
   * para que alguien rellenara dieciséis ítems y el envío rebotara al final.
   */
  estado: async (workId: string, userId: string): Promise<EstadoDeLaEncuesta | null> => {
    const { data: papel, error: errorRpc } = await supabase
      .rpc('mi_papel_en_la_encuesta', { work: workId })
    if (errorRpc) {
      if (faltaLa0041(errorRpc)) return null
      throw errorRpc
    }

    // La propia respuesta se pide siempre, también a quien ya no puede
    // contestar: si el trabajo se reabriera, quien ya contestó tiene que poder
    // releer lo que dijo.
    const { data, error } = await supabase
      .from('survey_responses')
      .select('*')
      .eq('work_id', workId)
      // Filtrada por la propia persona Y NO SOLO POR EL TRABAJO: quien
      // administra ve las dos respuestas del trabajo, así que sin esta línea
      // `maybeSingle()` reventaría con «más de una fila» justo en la cuenta
      // que más se usa, y solo cuando alguien contestara el segundo
      // cuestionario. Un fallo que no aparece hasta que hay datos.
      .eq('respondent_id', userId)
      .maybeSingle()
    if (error) {
      if (faltaLa0041(error)) return null
      throw error
    }

    const rol = (papel as RolEncuesta | null) ?? null
    return {
      rol,
      yaContesto: data !== null,
      propia: data,
      pendiente: rol !== null && data === null,
    }
  },

  /**
   * Envía la encuesta. Una vez.
   *
   * `insert` y no `upsert` **a propósito**: no hay política de `update`, así
   * que un `upsert` sobre una respuesta ya enviada fallaría de una forma que no
   * se entiende («new row violates row-level security policy»). Un `insert`
   * choca contra la unicidad `(work_id, respondent_id)` y eso sí se puede
   * traducir a una frase.
   *
   * El consentimiento va a `true` porque la pantalla no deja enviar sin la
   * casilla marcada, y la base tiene `check (consentimiento)`: no es que se
   * escriba siempre `true`, es que una fila con `false` no se puede escribir.
   */
  enviar: async (input: RespuestaNueva): Promise<void> => {
    const { error } = await supabase.from('survey_responses').insert({
      work_id: input.workId,
      respondent_id: input.userId,
      respondent_role: input.rol,
      instrument: INSTRUMENTO,
      ...input.respuestas,
      comentario: input.comentario,
      consentimiento: true,
    })

    if (error) {
      if (error.code === '23505') {
        throw new Error('Ya habías contestado esta encuesta. Una respuesta por persona y trabajo.')
      }
      if (error.code === '42501' || error.message?.includes('row-level security')) {
        throw new Error(
          'La base no acepta esta respuesta: el trabajo tiene que estar cerrado y tú tienes que '
          + 'participar en él con ese papel.',
        )
      }
      throw error
    }
  },

  /**
   * El resumen AGREGADO (`0042`), para la pantalla de Administración.
   *
   * Devuelve cifras y nunca filas, y eso no lo decide este método: lo decide
   * `resumen_de_la_encuesta()`, que es `security definer` con su propia puerta
   * —solo ADMIN/OWNER— y cuya autocomprobación falla si algún día alguien le
   * añade el comentario. A quien no administra le devuelve **cero filas**, no
   * un error: «no te toca» y «está roto» no se pueden ver igual.
   *
   * La tasa de respuesta necesita el denominador —quién podría haber
   * contestado—, y ese no está en la tabla de respuestas: sale de cruzar
   * participaciones con trabajos cerrados, que es justo lo que el cliente no
   * puede hacer bien porque solo ve lo suyo.
   */
  resumen: async (): Promise<ResumenDeLaEncuesta[] | null> => {
    const { data, error } = await supabase.rpc('resumen_de_la_encuesta')
    if (error) {
      if (faltaLa0041(error) || error.code === 'PGRST202') return null
      throw error
    }
    return data ?? []
  },

  /**
   * Las respuestas de un trabajo. Solo las lee quien administra el grupo —y
   * quien contestó, la suya—, y esto es lo que lo hace ver: la dirección del
   * trabajo recibe una lista vacía, no un error.
   */
  delTrabajo: async (workId: string): Promise<SurveyResponseRow[] | null> => {
    const { data, error } = await supabase
      .from('survey_responses')
      .select('*')
      .eq('work_id', workId)
      .order('submitted_at')
    if (error) {
      if (faltaLa0041(error)) return null
      throw error
    }
    return data ?? []
  },
}
