import * as React from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Bell, CheckCheck, Settings, TriangleAlert, Trash2 } from 'lucide-react'
import { formatDistanceToNow, parseISO } from 'date-fns'
import { es } from 'date-fns/locale'
import { Button } from '@/components/ui/button'
import { Spinner } from '@/components/common/states'
import { cn } from '@/lib/utils'
import { qk } from '@/lib/query-keys'
import { errorMessage } from '@/lib/supabase'
import { notificationsRepo } from '@/data/repositories/notifications.repo'
import { useToast } from '@/components/ui/toast'
import { avisaDeQueNoLlegan, invitaAEncender } from '@/domain/avisos/estado-del-dispositivo'
import { useEstadoDeAvisos } from '@/features/notifications/use-estado-de-avisos'

/**
 * Buzón de notificaciones.
 *
 * NO HAY SUSCRIPCIÓN EN TIEMPO REAL, A PROPÓSITO. Se consulta el número de no
 * leídas cada minuto con una petición `head` que solo devuelve el recuento, sin
 * filas. Una suscripción de Realtime mantendría abierto un websocket por
 * pestaña durante toda la sesión, y el plan gratuito de Supabase limita las
 * conexiones concurrentes: con el grupo entero trabajando sería el primer
 * límite en tocarse, y a cambio de ganar unos segundos en un aviso que no es
 * urgente. La lista completa solo se pide al abrir el panel.
 *
 * Las notificaciones las crean disparadores de la base de datos (migración
 * 0011). El cliente solo las lee, las marca leídas y las borra: `notifications`
 * no tiene política de INSERT, así que nadie puede escribir en el buzón de otro.
 */
export function NotificationsMenu() {
  const [open, setOpen] = React.useState(false)
  const ref = React.useRef<HTMLDivElement>(null)
  const qc = useQueryClient()
  const toast = useToast()
  const navigate = useNavigate()
  const { estado } = useEstadoDeAvisos()

  const unread = useQuery({
    queryKey: qk.notifications.unread,
    queryFn: () => notificationsRepo.unreadCount(),
    refetchInterval: 60_000,
    refetchOnWindowFocus: true,
  })

  const list = useQuery({
    queryKey: qk.notifications.list,
    queryFn: () => notificationsRepo.list(),
    enabled: open,
  })

  const refresh = () => {
    void qc.invalidateQueries({ queryKey: qk.notifications.list })
    void qc.invalidateQueries({ queryKey: qk.notifications.unread })
  }

  const markRead = useMutation({
    mutationFn: (id: string) => notificationsRepo.markRead(id),
    onSuccess: refresh,
    onError: (e) => toast.push('error', errorMessage(e)),
  })

  const markAll = useMutation({
    mutationFn: () => notificationsRepo.markAllRead(),
    onSuccess: refresh,
    onError: (e) => toast.push('error', errorMessage(e)),
  })

  const remove = useMutation({
    mutationFn: (id: string) => notificationsRepo.remove(id),
    onSuccess: refresh,
    onError: (e) => toast.push('error', errorMessage(e)),
  })

  React.useEffect(() => {
    if (!open) return
    const onDown = (e: MouseEvent) => {
      if (ref.current && !ref.current.contains(e.target as Node)) setOpen(false)
    }
    const onKey = (e: KeyboardEvent) => { if (e.key === 'Escape') setOpen(false) }
    document.addEventListener('mousedown', onDown)
    document.addEventListener('keydown', onKey)
    return () => {
      document.removeEventListener('mousedown', onDown)
      document.removeEventListener('keydown', onKey)
    }
  }, [open])

  const count = unread.data ?? 0
  const rows = list.data ?? []

  // La frase del pie cambia según el aparato, y la regla está en el dominio con
  // sus pruebas: «que me avise también aquí» es una invitación, y donde no hay
  // nada que encender el enlace se presenta como lo que es, los ajustes.
  const invita = invitaAEncender(estado)
  // Y el caso que no se nota: el aparato se cree encendido y el servidor no lo
  // tiene, asi que no llega nada y nada lo delata. Se dice aqui porque la
  // campana es donde se mira cuando uno sospecha que no le avisan.
  const roto = avisaDeQueNoLlegan(estado)

  return (
    <div className="relative" ref={ref}>
      <Button
        variant="ghost" size="icon"
        onClick={() => setOpen((v) => !v)}
        aria-label={count > 0 ? `Notificaciones (${count} sin leer)` : 'Notificaciones'}
        aria-expanded={open}
      >
        <span className="relative">
          <Bell />
          {count > 0 && (
            <span className="absolute -right-1.5 -top-1.5 flex min-w-4 items-center justify-center rounded-full bg-destructive px-1 text-[10px] font-semibold leading-4 text-destructive-foreground">
              {count > 9 ? '9+' : count}
            </span>
          )}
        </span>
      </Button>

      {open && (
        /*
          EN EL MOVIL NO ES UN DESPLEGABLE, ES UNA LAMINA ANCLADA A LA VENTANA.
          Antes era siempre `absolute right-0` colgando de la campana, con la
          altura de la lista fijada en `22rem`. Las dos cosas se salian de la
          pantalla de un telefono y el panel se veia a la mitad:

            · DE LADO. `right-0` alinea el panel con el borde derecho de la
              CAMPANA, y a su derecha todavia hay dos botones (tema y salir),
              unos 100 px. En una pantalla de 390 px, un panel de 366 px que
              empieza 100 px antes del borde se sale 76 px por la izquierda, y
              ahi no hay nada que lo recupere: `max-w` limitaba el ancho, no
              la posicion.
            · DE ALTO. `max-h-[22rem]` son 352 px de lista mas cabecera y pie:
              unos 434 px que empiezan en el 56. En vertical cabe, pero en
              horizontal, o con el teclado abierto, o en una ventana corta, el
              pie y las ultimas notificaciones quedaban por debajo del borde,
              y un `absolute` dentro de una cabecera `sticky` no alarga la
              pagina: lo que sobra no se alcanza de ninguna manera.

          Asi que por debajo de `sm` se fija a la ventana (`inset-x-3`, mismo
          margen a los dos lados) y la altura maxima se mide en `dvh`, que es
          la ventana de verdad del movil, con la barra del navegador contada.
          De `sm` en adelante vuelve a ser el desplegable de siempre.

          `flex-col` con la lista en `min-h-0 flex-1`: cuando no cabe todo, lo
          que se encoge y se desplaza es la lista, y la cabecera y el pie -que
          es el atajo a los ajustes- se quedan siempre a la vista.
        */
        <div className="fixed inset-x-3 top-14 z-50 flex max-h-[calc(100dvh-4.5rem)] flex-col overflow-hidden rounded-lg border bg-popover shadow-lg sm:absolute sm:inset-x-auto sm:right-0 sm:top-full sm:mt-1 sm:w-[22rem]">
          <div className="flex shrink-0 items-center justify-between border-b px-3 py-2">
            <p className="text-sm font-medium">Notificaciones</p>
            {count > 0 && (
              <Button size="sm" variant="ghost" loading={markAll.isPending} onClick={() => markAll.mutate()}>
                <CheckCheck /> Marcar todo
              </Button>
            )}
          </div>

          {/*
            El atajo a los ajustes va EN LA CAMPANA porque es donde se busca:
            quien quiere que le avisen al movil esta mirando los avisos, no su
            perfil. Los ajustes viven en el perfil porque no los decide la
            direccion, los decide cada uno para si.
          */}
          <div className="min-h-0 flex-1 overflow-y-auto sm:max-h-[22rem]">
            {list.isLoading ? (
              <div className="p-4"><Spinner /></div>
            ) : rows.length === 0 ? (
              <p className="p-4 text-sm text-muted-foreground">
                No tienes notificaciones. Aquí aparecen las tareas que te asignan, las reuniones
                convocadas, las entregas nuevas, los comentarios en tus hilos y las fechas que se
                acercan.
              </p>
            ) : (
              <ul className="divide-y">
                {rows.map((n) => (
                  <li
                    key={n.id}
                    className={cn('flex gap-2 px-3 py-2', n.read_at === null && 'bg-primary/5')}
                  >
                    <button
                      type="button"
                      className="min-w-0 flex-1 text-left"
                      onClick={() => {
                        if (n.read_at === null) markRead.mutate(n.id)
                        if (n.link) { setOpen(false); navigate(n.link) }
                      }}
                    >
                      <span className="flex items-start gap-1.5">
                        {n.read_at === null && (
                          <span className="mt-1.5 size-1.5 shrink-0 rounded-full bg-primary" aria-hidden />
                        )}
                        <span className="min-w-0">
                          <span className="block text-sm font-medium">{n.title}</span>
                          {n.body && (
                            <span className="mt-0.5 block text-xs text-muted-foreground">{n.body}</span>
                          )}
                          <span className="mt-0.5 block text-xs text-muted-foreground">
                            {formatDistanceToNow(parseISO(n.created_at), { locale: es, addSuffix: true })}
                          </span>
                        </span>
                      </span>
                    </button>
                    <Button
                      variant="ghost" size="icon" className="size-7 shrink-0"
                      onClick={() => remove.mutate(n.id)}
                      aria-label="Borrar notificación"
                    >
                      <Trash2 className="size-3.5" />
                    </Button>
                  </li>
                ))}
              </ul>
            )}
          </div>
          {/*
            UN ENLACE DE VERDAD, no un `button` con `navigate`. Dos motivos, y
            el segundo es el que lo rompia: un enlace se ve que es un enlace
            -se puede abrir en otra pestana, el navegador lo subraya al pasar
            por encima-, y lleva al ANCLA de la tarjeta. Antes navegaba al
            perfil y se quedaba arriba, con la tarjeta de Avisos fuera de la
            pantalla, de modo que pulsar aqui no se distinguia de que no
            pasara nada. Y si ya estabas en el perfil, no pasaba nada de
            verdad: navegar a la pagina en la que ya estas no mueve nada.
          */}
          <Link
            to="/perfil#avisos"
            onClick={() => setOpen(false)}
            className={cn(
              'flex shrink-0 items-center gap-2 border-t px-3 py-2.5 text-xs hover:bg-accent',
              roto
                ? 'font-medium text-destructive hover:text-destructive'
                : 'text-muted-foreground hover:text-accent-foreground',
            )}
          >
            {roto
              ? <TriangleAlert className="size-3.5 shrink-0" aria-hidden />
              : <Settings className="size-3.5 shrink-0" aria-hidden />}
            {roto
              ? 'Este aparato no está recibiendo avisos: arréglalo aquí'
              : invita
                ? 'Que me avise también en el móvil y el ordenador'
                : 'Ajustes de avisos y dispositivos'}
          </Link>
        </div>
      )}
    </div>
  )
}
