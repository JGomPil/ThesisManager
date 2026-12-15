import * as React from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { ArrowLeft, Check, Lock } from 'lucide-react'
import { PageHeader } from '@/app/layout/app-shell'
import { Button } from '@/components/ui/button'
import { Label } from '@/components/ui/label'
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card'
import { Textarea } from '@/components/ui/input'
import { EmptyState, ErrorPanel, LoadingPanel } from '@/components/common/states'
import { useToast } from '@/components/ui/toast'
import { qk } from '@/lib/query-keys'
import { errorMessage } from '@/lib/supabase'
import { worksRepo } from '@/data/repositories/works.repo'
import { surveysRepo } from '@/data/repositories/surveys.repo'
import { useAuth } from '@/features/auth/auth-context'
import {
  ANCLAJES, estaCompleta, itemsDeLaEncuesta, itemsSinContestar,
  type ItemId, type Respuestas,
} from '@/domain/surveys/instrumento'

/**
 * La encuesta de un trabajo cerrado (migración `0041`).
 *
 * PANTALLA PROPIA Y NO UNA VENTANA DENTRO DE LA FICHA. Son dieciséis ítems:
 * en un diálogo hay que desplazarse dentro de una caja que se cierra al pulsar
 * fuera, y perder catorce respuestas por un clic al margen es la mejor forma de
 * que nadie la vuelva a empezar. Además así tiene dirección propia, que es a
 * donde apunta el aviso.
 *
 * EL PAPEL CON EL QUE SE CONTESTA LO DECIDE LA BASE, no un desplegable: se
 * pregunta primero como estudiante y, si la base dice que no, como dirección.
 * Quien es las dos cosas en el mismo trabajo —pasa: un doctorando que codirige
 * un TFG— contesta como estudiante, que es el papel por el que se le pregunta.
 */
export function SurveyPage() {
  const { id } = useParams<{ id: string }>()
  const navigate = useNavigate()
  const qc = useQueryClient()
  const toast = useToast()
  const { userId } = useAuth()

  const work = useQuery({
    queryKey: qk.works.detail(id!),
    queryFn: () => worksRepo.get(id!),
    enabled: Boolean(id),
  })

  const encuesta = useQuery({
    queryKey: qk.encuestas.estado(id!),
    queryFn: () => surveysRepo.estado(id!, userId!),
    enabled: Boolean(id) && Boolean(userId),
  })

  const [respuestas, setRespuestas] = React.useState<Respuestas>({})
  const [comentario, setComentario] = React.useState('')
  const [consiento, setConsiento] = React.useState(false)
  const [intentado, setIntentado] = React.useState(false)

  const rol = encuesta.data?.pendiente ? encuesta.data.rol : null
  const yaContesto = encuesta.data?.yaContesto === true

  const enviar = useMutation({
    mutationFn: () => surveysRepo.enviar({
      workId: id!,
      userId: userId!,
      rol: rol!,
      respuestas: respuestas as Record<ItemId, number>,
      comentario: comentario.trim() === '' ? null : comentario.trim(),
    }),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: qk.encuestas.all })
      toast.push('success', 'Gracias. Tu respuesta queda guardada.')
      navigate(`/trabajos/${id}`)
    },
    onError: (e) => toast.push('error', errorMessage(e)),
  })

  if (work.isLoading || encuesta.isLoading) return <LoadingPanel />
  if (work.isError) return <ErrorPanel error={work.error} />
  if (!work.data) {
    return (
      <EmptyState
        title="Trabajo no encontrado"
        description="O no existe, o no tienes acceso a él."
      />
    )
  }

  const w = work.data

  /* La migración todavía no está pegada. Se dice, en vez de enseñar un
     formulario que al enviarse rebotaría. */
  if (encuesta.data === null) {
    return (
      <EmptyState
        title="La encuesta todavía no está disponible"
        description="Falta aplicar la última actualización de la base de datos. Vuelve a intentarlo más tarde."
        action={<Button asChild variant="outline"><Link to={`/trabajos/${w.id}`}>Volver al trabajo</Link></Button>}
      />
    )
  }

  if (yaContesto) {
    const propia = encuesta.data?.propia ?? null
    return (
      <div className="space-y-4">
        <PageHeader title="Encuesta contestada" description={w.title} />
        <Card>
          <CardContent className="space-y-3 pt-6 text-sm">
            <p className="flex items-center gap-2 font-medium">
              <Lock className="size-4 shrink-0" /> Ya contestaste esta encuesta
              {propia && ` el ${new Date(propia.submitted_at).toLocaleDateString('es-ES')}`}.
            </p>
            <p className="text-muted-foreground">
              No se puede cambiar ni volver a enviar: una respuesta que se puede retocar después
              deja de ser un dato. Si hay algo que quieras contar, escríbenos por otro medio.
            </p>
            {propia?.comentario && (
              <blockquote className="border-l-2 pl-3 text-muted-foreground">{propia.comentario}</blockquote>
            )}
            <Button asChild variant="outline"><Link to={`/trabajos/${w.id}`}><ArrowLeft /> Volver al trabajo</Link></Button>
          </CardContent>
        </Card>
      </div>
    )
  }

  if (rol === null) {
    /* Ni alumno ni dirección de un trabajo cerrado. Se dice por qué, porque el
       motivo casi siempre es que el trabajo sigue abierto, y eso tiene
       arreglo. */
    return (
      <EmptyState
        title="Esta encuesta no es para ti"
        description={
          w.status?.is_terminal
            ? 'Se pregunta a quien hizo el trabajo y a quien lo dirigió.'
            : 'El trabajo todavía no está cerrado: la encuesta se abre cuando pasa a un estado final.'
        }
        action={<Button asChild variant="outline"><Link to={`/trabajos/${w.id}`}>Volver al trabajo</Link></Button>}
      />
    )
  }

  const items = itemsDeLaEncuesta(rol)
  const faltan = itemsSinContestar(rol, respuestas)
  const completa = estaCompleta(rol, respuestas)

  return (
    <div className="space-y-4">
      <PageHeader
        title="Cuéntanos qué tal fue"
        description={w.title}
        actions={
          <Button asChild variant="outline"><Link to={`/trabajos/${w.id}`}><ArrowLeft /> Volver</Link></Button>
        }
      />

      {/* EL CONSENTIMIENTO, ARRIBA Y EN PROSA. No es letra pequeña: quien
          contesta tiene derecho a saber quién lee antes de escribir, no
          después. Dice la verdad entera, incluido lo incómodo —que quien
          administra el grupo dirige trabajos—, porque la alternativa es que lo
          deduzca solo y deje de fiarse de todo lo demás. */}
      <Card>
        <CardHeader className="pb-3"><CardTitle className="text-sm">Antes de empezar</CardTitle></CardHeader>
        <CardContent className="space-y-2 pt-0 text-sm text-muted-foreground">
          <p>
            Son <strong className="text-foreground">dieciséis preguntas y unos cuatro minutos</strong>.
            Es <strong className="text-foreground">voluntaria</strong> y no contestarla no tiene
            ninguna consecuencia: el trabajo ya está cerrado y la calificación, puesta.
          </p>
          <p>
            Las respuestas <strong className="text-foreground">no las ve la dirección del
            trabajo</strong>, ni siquiera si has contestado. Las lee quien administra el grupo, que
            en este grupo dirige también trabajos: te lo decimos para que lo sepas al escribir.
            Se usan para mejorar la herramienta y, si algún día salen de aquí para una publicación,
            saldrán agregadas y sin nombres.
          </p>
          <p>
            Se contesta <strong className="text-foreground">una sola vez</strong> y no se puede
            corregir después. En el comentario final, por favor, no escribas nombres de personas.
          </p>
        </CardContent>
      </Card>

      <Card>
        <CardHeader className="pb-3">
          <CardTitle className="text-sm">Sobre la plataforma</CardTitle>
        </CardHeader>
        <CardContent className="space-y-1 pt-0">
          {items.map((item, indice) => (
            <Fila
              key={item.id}
              numero={indice + 1}
              texto={item.texto}
              valor={respuestas[item.id]}
              falta={intentado && faltan.includes(item.id)}
              onElegir={(v) => setRespuestas((previas) => ({ ...previas, [item.id]: v }))}
            />
          ))}
        </CardContent>
      </Card>

      <Card>
        <CardHeader className="pb-3"><CardTitle className="text-sm">¿Qué cambiarías?</CardTitle></CardHeader>
        <CardContent className="space-y-2 pt-0">
          <Textarea
            id="comentario"
            rows={4}
            maxLength={2000}
            placeholder="Lo que eches en falta, lo que sobre, lo que no entendiste. Opcional."
            value={comentario}
            onChange={(e) => setComentario(e.target.value)}
          />
          <p className="text-xs text-muted-foreground">{comentario.length} / 2000</p>
        </CardContent>
      </Card>

      <Card>
        <CardContent className="space-y-3 pt-6">
          <label className="flex items-start gap-2.5 text-sm">
            <input
              type="checkbox"
              className="mt-0.5 size-4 shrink-0"
              checked={consiento}
              onChange={(e) => setConsiento(e.target.checked)}
            />
            <span>
              He leído para qué se usan estas respuestas y <strong>las envío voluntariamente</strong>.
            </span>
          </label>

          {intentado && !completa && (
            <p className="text-sm font-medium text-destructive">
              Faltan {faltan.length} {faltan.length === 1 ? 'pregunta' : 'preguntas'} por contestar.
              Están marcadas arriba. Hacen falta todas: con quince de dieciséis, la puntuación no se
              puede calcular y la respuesta no serviría.
            </p>
          )}

          <Button
            className="w-full sm:w-auto"
            loading={enviar.isPending}
            disabled={!consiento}
            onClick={() => {
              setIntentado(true)
              if (!completa) return
              enviar.mutate()
            }}
          >
            <Check /> Enviar
          </Button>
          {!consiento && (
            <p className="text-xs text-muted-foreground">
              Marca la casilla para poder enviar.
            </p>
          )}
        </CardContent>
      </Card>
    </div>
  )
}

/**
 * Un ítem: la frase y cinco botones.
 *
 * BOTONES Y NO UN DESPLEGABLE. Dieciséis desplegables son dieciséis veces dos
 * clics y, sobre todo, esconden la escala: hay que abrirlo para recordar hacia
 * dónde crece. Con cinco botones a la vista, la fila se contesta de un toque y
 * en el móvil también.
 *
 * Los extremos llevan su texto debajo en la primera pregunta y en ninguna más:
 * repetir «Totalmente en desacuerdo / Totalmente de acuerdo» dieciséis veces
 * convierte el cuestionario en una pared de texto.
 */
function Fila({
  numero, texto, valor, falta, onElegir,
}: {
  numero: number
  texto: string
  valor: number | undefined
  falta: boolean
  onElegir: (v: number) => void
}) {
  return (
    <div className={`border-t py-3 first:border-t-0 ${falta ? 'rounded-md bg-destructive/5 px-2' : ''}`}>
      <Label className={`mb-2 block font-normal ${falta ? 'text-destructive' : ''}`}>
        <span className="mr-1.5 text-muted-foreground">{numero}.</span>
        {texto}
      </Label>
      <div className="flex flex-wrap gap-1.5">
        {ANCLAJES.map((a) => (
          <button
            key={a.valor}
            type="button"
            aria-label={`${numero}. ${a.texto}`}
            aria-pressed={valor === a.valor}
            onClick={() => onElegir(a.valor)}
            className={
              'h-9 min-w-9 flex-1 rounded-md border px-2 text-sm transition-colors sm:flex-none '
              + (valor === a.valor
                ? 'border-primary bg-primary text-primary-foreground'
                : 'hover:bg-muted')
            }
            title={a.texto}
          >
            {a.valor}
          </button>
        ))}
      </div>
      {numero === 1 && (
        <div className="mt-1 flex justify-between text-xs text-muted-foreground">
          <span>1 · Totalmente en desacuerdo</span>
          <span>5 · Totalmente de acuerdo</span>
        </div>
      )}
    </div>
  )
}
