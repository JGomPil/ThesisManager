/**
 * Quién puede ver el último acceso de quién, y cómo se escribe una fecha así.
 *
 * ESTO ES UN ESPEJO DE `app.puede_ver_el_acceso` (migración 0038), NO LA REGLA.
 * La regla vive en la política `pacc_select`: aunque esta función dijera que sí
 * de todo el mundo, `profile_access` devolvería únicamente las filas que RLS
 * deja pasar. Para qué sirve entonces: para saber **qué celda hay que dibujar**.
 * Sin el espejo, una persona cuyo acceso no se puede ver y otra que nunca ha
 * entrado llegarían las dos como «sin fila», y la pantalla diría «Nunca» de
 * alguien de quien no sabe nada. Esa confusión es peor que no enseñar la
 * columna: acusa.
 *
 * Es el mismo patrón que `domain/permissions/work-capabilities.ts`, y tiene la
 * misma obligación: si algún día cambia la política, hay que cambiar esto. Lo
 * que no puede pasar —y por eso el espejo es más estrecho que la política en
 * caso de duda— es que la pantalla prometa un dato que la base no va a dar.
 */

export type MiembroDeTrabajo = {
  user_id: string
  status: 'ACTIVE' | 'INACTIVE'
  role: { is_student: boolean; is_supervisory: boolean } | null
}

export type TrabajoConParticipantes = {
  members: MiembroDeTrabajo[]
}

/**
 * Las personas cuyo último acceso se puede enseñar a quien mira.
 *
 * Tres vías, las mismas tres que la política:
 *   · uno mismo, siempre —es un dato personal suyo—;
 *   · cualquiera, si administra el grupo;
 *   · los ALUMNOS ACTIVOS de los trabajos que dirige.
 *
 * Las dos partes tienen que estar activas. Quien dejó de dirigir no sigue
 * mirando, y de quien dejó de participar no se sigue sabiendo cuándo entra:
 * esto no es historial, es información viva sobre una persona.
 */
export function quienEnsenaSuAcceso(args: {
  viewerId: string | null
  isOrgAdmin: boolean
  /** Los identificadores que la pantalla va a dibujar. */
  personas: string[]
  /** Los trabajos VISIBLES para quien mira; RLS ya los ha filtrado. */
  works: TrabajoConParticipantes[]
}): Set<string> {
  const { viewerId, isOrgAdmin, personas, works } = args
  if (viewerId === null) return new Set()

  const visibles = new Set<string>([viewerId])
  if (isOrgAdmin) {
    for (const id of personas) visibles.add(id)
    return visibles
  }

  for (const w of works) {
    const dirige = w.members.some(
      (m) => m.user_id === viewerId && m.status === 'ACTIVE' && m.role?.is_supervisory === true,
    )
    if (!dirige) continue
    for (const m of w.members) {
      if (m.status === 'ACTIVE' && m.role?.is_student === true) visibles.add(m.user_id)
    }
  }
  return visibles
}

/**
 * La fecha, dicha como se pregunta.
 *
 * Lo que se quiere saber delante de esta columna es «¿hace mucho?», no el
 * minuto exacto: el minuto va en el `title` de la celda, que está ahí para
 * quien necesite la hora. De ahí el corte en días completos y no en horas.
 *
 * `null` es «NUNCA HA ENTRADO», y es la respuesta más útil de todas: hoy no hay
 * forma de distinguir «no ha hecho nada» de «no se ha asomado», y son dos
 * conversaciones distintas con el alumno. Por eso no se dice «—»: un guion
 * parece un hueco de datos, y esto no es un hueco, es un hecho.
 *
 * A partir de un mes se da la fecha en vez de «hace 47 días», porque pasado ese
 * punto los días dejan de decir nada y la fecha sí: «15 de octubre» se sitúa
 * solo en el curso.
 */
export function textoDeAcceso(iso: string | null | undefined, ahora: Date): string {
  if (iso === null || iso === undefined || iso === '') return 'Nunca ha entrado'

  const fecha = new Date(iso)
  if (Number.isNaN(fecha.getTime())) return 'Nunca ha entrado'

  const dias = diasCompletosDesde(fecha, ahora)
  if (dias <= 0) return 'Hoy'
  if (dias === 1) return 'Ayer'
  if (dias < 30) return `Hace ${dias} días`

  return fecha.toLocaleDateString('es-ES', { day: 'numeric', month: 'long', year: 'numeric' })
}

/**
 * Días de CALENDARIO entre las dos fechas, no bloques de 24 horas.
 *
 * Importa la diferencia: quien entró anoche a las 23:50 lleva ocho horas fuera,
 * pero lo que hay que decirle a quien mira es «ayer», no «hoy». Contar en
 * bloques de 24 h haría que la misma visita se llamara «hoy» por la mañana y
 * «ayer» por la tarde, sin que nada hubiera cambiado.
 */
function diasCompletosDesde(fecha: Date, ahora: Date): number {
  const a = new Date(fecha.getFullYear(), fecha.getMonth(), fecha.getDate())
  const b = new Date(ahora.getFullYear(), ahora.getMonth(), ahora.getDate())
  return Math.round((b.getTime() - a.getTime()) / 86_400_000)
}

/**
 * ¿Hay algo que enseñar a quien mira, aparte de su propia fila?
 *
 * La columna NO se dibuja cuando lo único que se vería es el acceso de uno
 * mismo: una columna entera de guiones con un solo valor —el tuyo, que ya sabes
 * porque estás dentro— es ruido que hay que leer para descartarlo, y encima
 * sugiere que a los demás les falta un dato. Un alumno, por tanto, no ve esta
 * columna en ningún caso.
 */
export function hayAccesosQueEnsenar(visibles: Set<string>, viewerId: string | null): boolean {
  if (viewerId === null) return visibles.size > 0
  return [...visibles].some((id) => id !== viewerId)
}
