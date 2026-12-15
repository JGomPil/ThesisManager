/**
 * Cómo acabó un trabajo, y con qué nota.
 *
 * POR QUÉ ESTO ES DOMINIO Y NO UN `Record` DENTRO DE UNA PANTALLA. Los rótulos
 * salen en tres sitios —la ficha del trabajo, el listado y, el día que haga
 * falta, los informes— y una lista escrita tres veces se desincroniza a la
 * segunda. Pero sobre todo: el `Record` está tipado contra la unión de la base
 * de datos, así que **añadir un motivo en la migración y olvidarse del rótulo
 * no compila**. Es la única forma de que el `<select>` y el `check` de
 * PostgreSQL no se separen sin avisar.
 *
 * Los motivos NO son catálogo editable —a diferencia de los estados y las
 * funciones académicas, que sí lo son—: son ocho categorías que no cambian con
 * el curso, y el valor de este dato está justamente en poder agruparlo igual
 * dentro de tres años.
 */
import type { AcademicWorkRow, WorkMemberRow } from '@/data/types/database'

export type MotivoDeCierre = NonNullable<AcademicWorkRow['closure_reason']>
export type Mencion = NonNullable<WorkMemberRow['grade_distinction']>

/**
 * El orden es el del desplegable, y no es alfabético: primero los dos finales
 * buenos —que son la mayoría— y después lo que se quiere poder contar, de lo
 * más grave a lo más administrativo.
 */
export const MOTIVOS_DE_CIERRE: { valor: MotivoDeCierre; rotulo: string; pista: string }[] = [
  { valor: 'DEFENDIDO', rotulo: 'Defendido', pista: 'Se defendió ante el tribunal y aprobó.' },
  { valor: 'ENTREGADO', rotulo: 'Entregado sin defensa', pista: 'Terminó, sin acto de defensa.' },
  { valor: 'NO_PRESENTADO', rotulo: 'No presentado', pista: 'No llegó a entregar, y no hay baja formal.' },
  { valor: 'ABANDONO', rotulo: 'Abandono', pista: 'Lo dejó.' },
  { valor: 'CAMBIO_DE_TEMA', rotulo: 'Cambio de tema', pista: 'Sigue, con otro tema: este trabajo se cierra.' },
  { valor: 'CAMBIO_DE_DIRECCION', rotulo: 'Cambio de dirección', pista: 'Sigue, con otra dirección.' },
  { valor: 'BAJA_ACADEMICA', rotulo: 'Baja académica', pista: 'Dejó la titulación.' },
  { valor: 'OTRO', rotulo: 'Otro', pista: 'Explícalo en la nota.' },
]

/** Tipado contra la unión: si la base añade un motivo, esto deja de compilar. */
const ROTULOS: Record<MotivoDeCierre, string> = {
  DEFENDIDO: 'Defendido',
  ENTREGADO: 'Entregado sin defensa',
  NO_PRESENTADO: 'No presentado',
  ABANDONO: 'Abandono',
  CAMBIO_DE_TEMA: 'Cambio de tema',
  CAMBIO_DE_DIRECCION: 'Cambio de dirección',
  BAJA_ACADEMICA: 'Baja académica',
  OTRO: 'Otro',
}

const MENCIONES: Record<Mencion, string> = {
  MATRICULA_HONOR: 'Matrícula de honor',
  CUM_LAUDE: 'Cum laude',
}

export function rotuloDeMotivo(motivo: string | null): string | null {
  if (motivo === null) return null
  return ROTULOS[motivo as MotivoDeCierre] ?? motivo
}

export function rotuloDeMencion(mencion: string | null): string | null {
  if (mencion === null) return null
  return MENCIONES[mencion as Mencion] ?? mencion
}

/**
 * Las menciones que tienen sentido para un tipo de trabajo.
 *
 * «Cum laude» es de tesis y «matrícula de honor» es de grado y máster; ofrecer
 * las dos en todos los casos invita a elegir la que no es, y un dato que mezcla
 * las dos no se puede contar. Se decide por el NIVEL ACADÉMICO del catálogo y
 * no por el código del tipo, que es editable: un tipo nuevo de doctorado creado
 * desde Administración tiene que comportarse como la tesis sin tocar código.
 *
 * Si el nivel no se reconoce se ofrecen las dos: equivocarse ofreciendo de más
 * es recuperable; esconder la mención que de verdad corresponde obliga a entrar
 * en la base de datos.
 */
export function mencionesParaNivel(nivel: string | null): { valor: Mencion; rotulo: string }[] {
  const matricula = { valor: 'MATRICULA_HONOR' as const, rotulo: MENCIONES.MATRICULA_HONOR }
  const laude = { valor: 'CUM_LAUDE' as const, rotulo: MENCIONES.CUM_LAUDE }
  if (nivel === 'DOCTORADO') return [laude]
  if (nivel === 'GRADO' || nivel === 'MASTER') return [matricula]
  return [matricula, laude]
}

/**
 * La nota, escrita como se escribe en España: con coma y dos decimales solo si
 * los tiene.
 *
 * `numeric(4,2)` llega de PostgREST como número —8.5, no «8,50»—, así que sin
 * esto la ficha pondría «8.5», que en un acta española no se escribe así. Un 10
 * se escribe «10», no «10,00»: los decimales de relleno hacen que parezca que
 * alguien los midió.
 */
export function formatoDeNota(nota: number | null): string | null {
  if (nota === null || Number.isNaN(nota)) return null
  const entero = Number.isInteger(nota)
  return entero ? String(nota) : nota.toFixed(2).replace('.', ',').replace(/,?0+$/, '')
}

/**
 * ¿Cómo se lee esa nota en el acta?
 *
 * No es decoración: el número solo no dice si un 6,9 está aprobado con qué.
 * Los cortes son los del Real Decreto 1125/2003 (suspenso < 5, aprobado < 7,
 * notable < 9, sobresaliente hasta 10), y es lo que hace que la mención de
 * matrícula de honor tenga sentido al lado.
 */
export function calificacionEnLetra(nota: number | null): string | null {
  if (nota === null || Number.isNaN(nota)) return null
  if (nota < 5) return 'Suspenso'
  if (nota < 7) return 'Aprobado'
  if (nota < 9) return 'Notable'
  return 'Sobresaliente'
}

/**
 * Lee la nota tal y como se teclea, que no es como la guarda PostgreSQL.
 *
 * TRES COSAS QUE PASAN DE VERDAD AL ESCRIBIR UNA NOTA:
 *
 *  a) Se escribe con COMA. En un teclado español la tecla del bloque numérico
 *     pone coma, y `Number('8,5')` es `NaN`: sin esto, la nota más común de
 *     todas —un 8,5— se rechazaría como «no es un número».
 *  b) El campo vacío es «sin calificar», que NO es un cero. Un cero es una nota
 *     y hay que poder ponerla; por eso se devuelve `null` y no `0`.
 *  c) Un 47 es un error de tecleo, y la base lo rechaza con un `check`. Se
 *     comprueba aquí también para poder decirlo con palabras en vez de enseñar
 *     un error de PostgreSQL con el nombre de la restricción dentro.
 *
 * Devuelve el valor ya redondeado a dos decimales, que es lo que cabe en
 * `numeric(4,2)`: escribir 8,555 y que la base lo redondee sola dejaría la
 * pantalla diciendo una cosa y la fila guardando otra.
 */
export function parseNota(texto: string): { ok: true; valor: number | null } | { ok: false; error: string } {
  const limpio = texto.trim().replace(',', '.')
  if (limpio === '') return { ok: true, valor: null }
  if (!/^\d{1,2}(\.\d{1,2})?$/.test(limpio)) {
    return { ok: false, error: 'Escribe un número del 0 al 10, con hasta dos decimales (por ejemplo 8,5).' }
  }
  const valor = Number(limpio)
  if (Number.isNaN(valor) || valor < 0 || valor > 10) {
    return { ok: false, error: 'La calificación va de 0 a 10.' }
  }
  return { ok: true, valor: Math.round(valor * 100) / 100 }
}
