import * as React from 'react'
import { useQuery, useQueryClient } from '@tanstack/react-query'
import { qk } from '@/lib/query-keys'
import { pushRepo } from '@/data/repositories/push.repo'
import { estadoDeAvisos, type EstadoDeAvisos } from '@/domain/avisos/estado-del-dispositivo'

/**
 * En qué situación está ESTE aparato respecto a los avisos.
 *
 * ESTÁ APARTE PORQUE LO PREGUNTAN DOS SITIOS: la tarjeta de Avisos del perfil y
 * el pie de la campana, que tiene que decir una cosa distinta según el caso —en
 * un dispositivo que ya recibe avisos, «que me avise también aquí» no invita a
 * nada—. Con el cálculo escrito dos veces, el día que cambiara una de las dos
 * copias la campana y el perfil dirían cosas distintas del mismo aparato.
 *
 * LO QUE SE LEE DEL NAVEGADOR NO ES ESTADO DE REACT: el permiso lo cambia la
 * persona en un diálogo del navegador, y la suscripción vive en el service
 * worker. Ninguna de las dos cosas avisa a React cuando cambia, así que después
 * de encender o apagar hay que volver a preguntar: eso es `recarga()`.
 */
export function useEstadoDeAvisos(): {
  estado: EstadoDeAvisos
  endpointActual: string | null
  cargando: boolean
  recarga: () => void
} {
  const [vuelta, setVuelta] = React.useState(0)
  const qc = useQueryClient()

  const endpoint = useQuery({
    queryKey: [...qk.notifications.dispositivos, 'actual', vuelta],
    queryFn: () => pushRepo.endpointActual(),
  })

  /**
   * Y LO QUE DICE EL SERVIDOR, que no tiene por qué coincidir.
   *
   * Es la misma consulta que la lista de «Dispositivos avisados» de la
   * tarjeta, con la misma clave: react-query la comparte, así que preguntarla
   * aquí no añade ni una petición. Hace falta porque el único estado que no se
   * nota —el aparato se cree encendido y el servidor no lo tiene— solo se ve
   * comparando las dos listas, y hay que verlo también desde la campana, que
   * es donde se mira cuando uno sospecha que no le avisan.
   */
  const dispositivos = useQuery({
    queryKey: qk.notifications.dispositivos,
    queryFn: () => pushRepo.misDispositivos(),
  })

  const esIOS =
    /iPad|iPhone|iPod/.test(navigator.userAgent)
    // El iPad moderno se presenta como un Mac; lo delata la pantalla táctil.
    || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1)

  const instalada =
    window.matchMedia('(display-mode: standalone)').matches
    || ('standalone' in navigator && navigator.standalone === true)

  // `undefined` mientras cualquiera de las dos respuestas no ha llegado: decir
  // «el servidor no te tiene» antes de haber preguntado seria dar la alarma en
  // cada carga de la pagina.
  const registrado = endpoint.data == null || dispositivos.data === undefined
    ? undefined
    : dispositivos.data.some((d) => d.endpoint === endpoint.data)

  const estado = estadoDeAvisos({
    soporta: pushRepo.soporta(),
    permiso: pushRepo.permiso(),
    suscrito: endpoint.data !== null && endpoint.data !== undefined,
    registrado,
    esIOS,
    instalada,
  })

  return {
    estado,
    endpointActual: endpoint.data ?? null,
    cargando: endpoint.isLoading || dispositivos.isLoading,
    // Las DOS respuestas, no solo la del navegador: despues de encender,
    // apagar o reparar, la lista del servidor tambien ha cambiado, y si solo
    // se volviera a mirar el endpoint la pantalla seguiria comparandolo con
    // la lista vieja y daria por desincronizado lo que se acaba de arreglar.
    recarga: () => {
      setVuelta((v) => v + 1)
      void qc.invalidateQueries({ queryKey: qk.notifications.dispositivos })
    },
  }
}
