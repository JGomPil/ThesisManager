/**
 * El cuestionario de la encuesta al cerrar un trabajo (migración `0041`).
 *
 * POR QUÉ EL TEXTO DE LOS ÍTEMS VIVE EN EL DOMINIO Y NO EN LA PANTALLA. Porque
 * no es texto de interfaz: es **el instrumento**. Los diez primeros son el
 * System Usability Scale (Brooke, 1996) en su traducción al español, y lo que
 * hace que un resultado del SUS signifique algo es que esos diez ítems son los
 * mismos que han contestado decenas de miles de personas en cientos de estudios
 * — de ahí que exista un baremo (media 68) contra el que comparar. Reescribir
 * uno «para que se entienda mejor» deja de ser el SUS y se queda sin baremo.
 *
 * Aquí están, por tanto, con una prueba que vigila que sean diez, que alternen
 * la polaridad y que nadie los toque sin enterarse.
 *
 * LA POLARIDAD ALTERNA A PROPÓSITO: los impares están escritos en positivo y
 * los pares en negativo, de modo que quien contesta tiene que leer cada frase
 * en vez de marcar la misma columna diez veces. Eso obliga a corregir el signo
 * al puntuar, y es la razón de que la base guarde la respuesta **en crudo**: un
 * error de signo sobre el dato ya corregido no se puede deshacer.
 */

export type RolEncuesta = 'STUDENT' | 'SUPERVISOR'

/** Las claves son **las columnas de `survey_responses`**, a propósito. */
export type ItemId =
  | 'sus_01' | 'sus_02' | 'sus_03' | 'sus_04' | 'sus_05'
  | 'sus_06' | 'sus_07' | 'sus_08' | 'sus_09' | 'sus_10'
  | 'util_seguimiento' | 'util_plazos' | 'util_comunicacion'
  | 'util_autonomia' | 'util_recomendaria'

export type Item = {
  id: ItemId
  texto: string
  /** `false` en los pares del SUS: están escritos en negativo. */
  positivo: boolean
}

/** La versión que se guarda en `survey_responses.instrument`. */
export const INSTRUMENTO = 'SUS10+UTIL5-es-v1'

/**
 * Los diez del SUS. **No se tocan.** «Este sistema» es la plataforma, y así
 * está en el original: cambiarlo por «ThesisManager» personalizaría el
 * instrumento y rompería la comparabilidad que es su único motivo de ser.
 */
export const ITEMS_SUS: Item[] = [
  { id: 'sus_01', positivo: true,  texto: 'Creo que usaría este sistema frecuentemente.' },
  { id: 'sus_02', positivo: false, texto: 'Encuentro este sistema innecesariamente complejo.' },
  { id: 'sus_03', positivo: true,  texto: 'Creo que el sistema es fácil de usar.' },
  { id: 'sus_04', positivo: false, texto: 'Creo que necesitaría la ayuda de una persona con conocimientos técnicos para usar este sistema.' },
  { id: 'sus_05', positivo: true,  texto: 'Encuentro que las diversas funciones de este sistema están bien integradas.' },
  { id: 'sus_06', positivo: false, texto: 'Pienso que hay demasiada inconsistencia en este sistema.' },
  { id: 'sus_07', positivo: true,  texto: 'Imagino que la mayoría de la gente aprendería a usar este sistema rápidamente.' },
  { id: 'sus_08', positivo: false, texto: 'Encuentro que el sistema es muy complicado de usar.' },
  { id: 'sus_09', positivo: true,  texto: 'Me siento muy seguro usando el sistema.' },
  { id: 'sus_10', positivo: false, texto: 'Necesité aprender muchas cosas antes de poder manejarme con este sistema.' },
]

/**
 * Los cinco de utilidad percibida, derivados de UTAUT (expectativa de
 * rendimiento e intención de uso) y bajados a lo que esta plataforma dice
 * hacer. Todos en positivo, y **la redacción cambia según el papel**: no es
 * cortesía, es que «la comunicación con mi dirección» y «la comunicación con el
 * estudiante» no son la misma pregunta. Por eso la base guarda
 * `respondent_role`: dentro de tres años hay que poder saber qué texto se leyó.
 */
const ITEMS_UTIL: Record<RolEncuesta, Item[]> = {
  STUDENT: [
    { id: 'util_seguimiento',  positivo: true, texto: 'La plataforma me ayudó a saber en cada momento qué tenía que hacer a continuación.' },
    { id: 'util_plazos',       positivo: true, texto: 'Usar la plataforma me ayudó a llegar a tiempo a los plazos de mi trabajo.' },
    { id: 'util_comunicacion', positivo: true, texto: 'La plataforma mejoró la comunicación con mi dirección.' },
    { id: 'util_autonomia',    positivo: true, texto: 'La plataforma me permitió avanzar por mi cuenta sin tener que preguntar por otros medios.' },
    { id: 'util_recomendaria', positivo: true, texto: 'Recomendaría usar la plataforma a quien empiece ahora un trabajo como el mío.' },
  ],
  SUPERVISOR: [
    { id: 'util_seguimiento',  positivo: true, texto: 'La plataforma me permitió saber en cada momento por dónde iba el trabajo.' },
    { id: 'util_plazos',       positivo: true, texto: 'Usar la plataforma ayudó a que el trabajo llegara a tiempo a sus plazos.' },
    { id: 'util_comunicacion', positivo: true, texto: 'La plataforma mejoró la comunicación con el estudiante.' },
    { id: 'util_autonomia',    positivo: true, texto: 'La plataforma me ahorró tener que pedir información por otros medios.' },
    { id: 'util_recomendaria', positivo: true, texto: 'Recomendaría usar la plataforma a otra persona que dirija trabajos.' },
  ],
}

export function itemsDeLaEncuesta(rol: RolEncuesta): Item[] {
  return [...ITEMS_SUS, ...ITEMS_UTIL[rol]]
}

/** Los anclajes de la escala. Cinco puntos, que es la escala del SUS original. */
export const ANCLAJES = [
  { valor: 1, texto: 'Totalmente en desacuerdo' },
  { valor: 2, texto: 'En desacuerdo' },
  { valor: 3, texto: 'Ni de acuerdo ni en desacuerdo' },
  { valor: 4, texto: 'De acuerdo' },
  { valor: 5, texto: 'Totalmente de acuerdo' },
] as const

export type Respuestas = Partial<Record<ItemId, number>>

/** Los ítems que faltan por contestar, en el orden en que salen en pantalla. */
export function itemsSinContestar(rol: RolEncuesta, respuestas: Respuestas): ItemId[] {
  return itemsDeLaEncuesta(rol)
    .filter((i) => {
      const v = respuestas[i.id]
      return v === undefined || v < 1 || v > 5
    })
    .map((i) => i.id)
}

export function estaCompleta(rol: RolEncuesta, respuestas: Respuestas): boolean {
  return itemsSinContestar(rol, respuestas).length === 0
}

/**
 * La puntuación SUS, de 0 a 100.
 *
 * La fórmula de Brooke: a los impares se les resta 1, a los pares se les resta
 * su valor a 5, se suman las diez contribuciones (0–4 cada una, 0–40 en total)
 * y se multiplica por 2,5.
 *
 * **No es un porcentaje**, y por eso no se enseña con un `%`: un 68 no es «un
 * 68 % de usabilidad», es la media de la población de referencia. Confundir las
 * dos cosas es el error más repetido al informar un SUS, y hace que un 70 se
 * presente como un aprobado raspado cuando en realidad está por encima de la
 * media.
 *
 * Devuelve `null` si falta algún ítem: con nueve respuestas la fórmula sigue
 * dando un número, y ese número **no es un SUS**.
 */
export function puntuacionSUS(respuestas: Respuestas): number | null {
  let suma = 0
  for (const item of ITEMS_SUS) {
    const v = respuestas[item.id]
    if (v === undefined || v < 1 || v > 5) return null
    suma += item.positivo ? v - 1 : 5 - v
  }
  return suma * 2.5
}

/**
 * La letra del baremo de Bangor, Kortum y Miller (2009), que es lo que permite
 * decir en una frase si un 73 es bueno. Los cortes son los publicados; la media
 * de la población de referencia es 68, de modo que «aceptable» empieza ahí y no
 * en el 50 que sugeriría leerlo como un porcentaje.
 */
export function adjetivoSUS(puntuacion: number | null): string | null {
  if (puntuacion === null) return null
  if (puntuacion >= 85) return 'Excelente'
  if (puntuacion >= 72) return 'Bueno'
  if (puntuacion >= 68) return 'Aceptable (en la media)'
  if (puntuacion >= 51) return 'Mejorable'
  return 'Malo'
}
