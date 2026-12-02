/**
 * EL FOCO: a qué cosa concreta lleva un aviso.
 *
 * EL PROBLEMA QUE RESUELVE. Hasta la migración 0037 todos los avisos —tarea
 * asignada, reunión convocada, entrega para revisar, comentario, hito que se
 * acerca— enlazaban a lo mismo: `/trabajos/<id>`. Pulsar el aviso dejaba
 * arriba de la ficha del trabajo, con la cosa de la que hablaba el aviso en
 * cualquier parte de la pantalla o dentro de un diálogo sin abrir; y si ya
 * estabas en esa ficha, no se movía nada en absoluto. De ahí la impresión,
 * exacta, de que el aviso «no lleva a ningún sitio».
 *
 * CÓMO SE DICE AHORA. El enlace del aviso lleva el identificador de la cosa en
 * la cadena de consulta: `/trabajos/<w>?tarea=<t>`, `?hito=<h>`, `?reunion=<r>`,
 * `?documento=<d>`, `?comentario=<c>`. Cada tarjeta de la ficha lee LA SUYA y
 * se abre o se resalta. Se pueden combinar, y hace falta: un comentario en una
 * tarea es `?tarea=<t>&comentario=<c>`, o sea «abre esa tarea y enseña ese
 * comentario del hilo de dentro».
 *
 * POR QUÉ LA CADENA DE CONSULTA Y NO EL ANCLA (`#`). Un ancla solo puede
 * desplazar hasta algo que ya está pintado, y la mitad de los destinos de un
 * aviso viven dentro de un diálogo que hay que abrir —la ficha de la tarea, el
 * acta de la reunión, la ficha del documento—. Con un parámetro, el destino se
 * puede ABRIR; con un ancla, solo buscar.
 *
 * ESTE MÓDULO ES LA ÚNICA DEFINICIÓN de esos nombres en el lado del navegador,
 * y su gemelo en la base de datos es `app.enlace_del_aviso`. Si dejan de
 * coincidir, el aviso vuelve a no llevar a ningún sitio, así que la
 * comprobación 27 de `verify.sql` vigila los nombres por el lado del SQL.
 */

/** Las cosas a las que un aviso puede llevar dentro de la ficha del trabajo. */
export const CLAVES_DE_FOCO = ['tarea', 'hito', 'reunion', 'documento', 'comentario'] as const

export type ClaveDeFoco = (typeof CLAVES_DE_FOCO)[number]

export type Foco = Record<ClaveDeFoco, string | null>

/**
 * Lee el foco de una cadena de consulta.
 *
 * Un parámetro vacío (`?tarea=`) cuenta como ausente: es lo que queda cuando
 * alguien recorta el enlace a mano, y abrir un diálogo de nada sería peor que
 * no hacer caso.
 */
export function leerFoco(search: string): Foco {
  const params = new URLSearchParams(search)
  const foco = {} as Foco
  for (const clave of CLAVES_DE_FOCO) {
    const valor = params.get(clave)
    foco[clave] = valor !== null && valor.trim() !== '' ? valor : null
  }
  return foco
}

/**
 * El enlace a una cosa concreta de la ficha de un trabajo.
 *
 * ES EL GEMELO DE `app.enlace_del_aviso`, y existe por la misma razón que
 * aquella: el nombre del parámetro escrito a mano en cada sitio es el nombre
 * que un día alguien escribe mal, y un enlace mal escrito no da ningún error.
 * Lo usan la campana —por el enlace que escribe la base—, el panel y el
 * calendario, que son los otros tres sitios de la aplicación donde se señala
 * una cosa y hay que poder llegar a ella.
 */
export function enlaceDelFoco(trabajoId: string, clave: ClaveDeFoco, id: string): string {
  return `/trabajos/${trabajoId}?${clave}=${id}`
}

/**
 * Qué TARJETA del tablero hay que abrir para enseñar la tarea `id`.
 *
 * Un punto de una lista de comprobación es una fila de `tasks` con
 * `parent_task_id`, y el tablero no lo pinta como tarjeta: vive dentro de la
 * ficha de su tarea. Pero sí puede tener responsable, así que «tienes una tarea
 * nueva» puede hablar de un punto. Sin esta regla, el aviso de un punto abría un
 * diálogo vacío —el tablero buscaba una tarjeta que no existe— y eso es peor que
 * no llevar a ningún sitio: parece que la tarea se ha perdido.
 *
 * Devuelve `null` si la tarea no está entre las del trabajo: puede estar en la
 * papelera, o el aviso puede ser de una tarea que se movió a otro trabajo.
 */
export function tarjetaDeLaTarea(
  tareas: { id: string; parent_task_id: string | null }[],
  id: string | null,
): string | null {
  if (id === null) return null
  const tarea = tareas.find((t) => t.id === id)
  if (!tarea) return null
  if (tarea.parent_task_id === null) return tarea.id
  // El padre tiene que estar también en la lista; si no está (papelera), no hay
  // tarjeta que abrir.
  return tareas.some((t) => t.id === tarea.parent_task_id) ? tarea.parent_task_id : null
}
