import * as React from 'react'
import { useLocation } from 'react-router-dom'
import { leerFoco, type ClaveDeFoco } from '@/domain/avisos/foco'

/**
 * El foco del aviso: qué cosa de la ficha pide el enlace que se enseñe.
 *
 * Qué significa cada nombre y por qué van en la cadena de consulta está
 * explicado en `@/domain/avisos/foco`, que es su única definición.
 *
 * POR QUÉ DEVUELVE TAMBIÉN `visita`, y por qué todos los efectos que usan esto
 * lo llevan en sus dependencias: `key` cambia en CADA navegación, aunque el
 * destino sea exactamente el mismo. Sin él, pulsar un aviso ESTANDO YA en la
 * ficha de ese trabajo no haría nada —la URL no cambia, el componente no se
 * vuelve a montar, el parámetro vale lo mismo que antes—, que es justo la
 * variante del fallo original más desconcertante: el aviso funciona la primera
 * vez y deja de funcionar la segunda. Es la misma razón que ya está escrita en
 * la tarjeta de Avisos del perfil para el ancla `#avisos`.
 */
export function useFoco(clave: ClaveDeFoco): { id: string | null; visita: string } {
  const { search, key } = useLocation()
  const id = React.useMemo(() => leerFoco(search)[clave], [search, clave])
  return { id, visita: key }
}

/**
 * El resalte de lo que el aviso venía a enseñar: se desplaza hasta ello y se
 * subraya un momento.
 *
 * DESPLAZARSE NO LO HACE EL NAVEGADOR. Con rutas de cliente, cambiar de página
 * no es cargar un documento: nadie mueve el `scroll`. Y SIN EL RESALTE el
 * desplazamiento solo, en una tarjeta con ocho hitos o un hilo con quince
 * comentarios, deja a la vista la zona correcta sin decir cuál de las ocho
 * filas es la del aviso.
 *
 * Es temporal a propósito —dos segundos y medio— porque es un «mira aquí», no
 * un estado: un recuadro permanente se confundiría con una selección y
 * sobreviviría a la navegación siguiente.
 */
export function useResaltado<T extends HTMLElement>(
  esElFoco: boolean,
  visita: string,
): { ref: React.RefObject<T>; resaltado: boolean } {
  const ref = React.useRef<T>(null)
  const [resaltado, setResaltado] = React.useState(false)

  React.useEffect(() => {
    if (!esElFoco) {
      setResaltado(false)
      return
    }
    ref.current?.scrollIntoView({ behavior: 'smooth', block: 'center' })
    setResaltado(true)
    const reloj = window.setTimeout(() => setResaltado(false), 2500)
    return () => window.clearTimeout(reloj)
  }, [esElFoco, visita])

  return { ref, resaltado }
}

/**
 * Para los destinos que hay que ABRIR (la ficha de una tarea, el acta de una
 * reunión, la ficha de un documento): llama a `abrir` con el identificador del
 * aviso, UNA sola vez por aviso pulsado.
 *
 * DOS COSAS QUE PARECEN DETALLES Y NO LO SON.
 *
 * `abrir` devuelve `false` cuando todavía no puede hacer nada —la lista de
 * tareas o de reuniones aún no ha llegado del servidor—, y entonces se
 * reintenta en el render siguiente. Sin eso, un aviso pulsado desde el móvil
 * con la aplicación cerrada no abriría nada: el efecto correría una vez, con
 * las listas vacías, antes de que llegara la respuesta.
 *
 * Y lo atendido se recuerda (`visita` + identificador) para que NO se vuelva a
 * abrir solo. Si no, cualquier recarga de la lista —guardar un comentario,
 * mover una tarjeta— volvería a abrir el diálogo que se acababa de cerrar, y
 * sería imposible cerrarlo.
 */
export function useAbrirElFoco(clave: ClaveDeFoco, abrir: (id: string) => boolean): string | null {
  const { id, visita } = useFoco(clave)
  const atendido = React.useRef<string | null>(null)

  // Sin lista de dependencias a propósito: se comprueba tras cada render, y lo
  // que decide si hay algo que hacer es la marca, no una comparación de datos
  // que cambian de identidad en cada consulta.
  React.useEffect(() => {
    if (id === null) return
    const marca = `${visita}:${id}`
    if (atendido.current === marca) return
    if (abrir(id)) atendido.current = marca
  })

  return id
}

/**
 * Las clases del resalte, en un solo sitio.
 *
 * ESCRITAS COMPLETAS, no armadas al vuelo: Tailwind rastrea los ficheros
 * buscando cadenas que parezcan nombres de clase, y una clase construida con
 * una plantilla desaparece del CSS publicado sin dar ningún error. Es el mismo
 * fallo que `scripts/check-tones.sh` vigila para los colores del catálogo.
 */
export const CLASE_RESALTADO = 'rounded-md ring-2 ring-primary ring-offset-2 ring-offset-background'
