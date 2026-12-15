import { useQuery } from '@tanstack/react-query'
import { ClipboardList } from 'lucide-react'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card'
import { qk } from '@/lib/query-keys'
import { surveysRepo } from '@/data/repositories/surveys.repo'
import { adjetivoSUS } from '@/domain/surveys/instrumento'

/**
 * El resumen de la encuesta (`0041` + `0042`), en Administración.
 *
 * POR QUÉ ESTA TARJETA EXISTE, cuando `SECURITY.md` dejó escrito que las
 * respuestas se leen por SQL y no por una pantalla. Porque las dos cosas son
 * ciertas a la vez: una pantalla con las respuestas **por persona** es la que un
 * día alguien deja abierta en una reunión, y una encuesta que **nadie mira
 * nunca** deja de contestarse. La salida de este conflicto no es elegir: es que
 * la pantalla enseñe **cifras y nunca filas**, y que eso lo garantice la base y
 * no la buena intención de este componente. De ahí que lo de abajo venga de
 * `resumen_de_la_encuesta()`, que devuelve agregados y cuya autocomprobación
 * falla si algún día alguien le añade el comentario.
 *
 * LA CIFRA QUE SE MIRA PRIMERO ES LA TASA DE RESPUESTA, y por eso va delante de
 * las medias: una media de tres respuestas sobre cuarenta personas no dice nada
 * de la herramienta, dice que la encuesta no está llegando. Es además lo
 * primero que pregunta un revisor y lo que más estudios de este tipo no
 * declaran.
 *
 * El 68 va al lado del SUS siempre. Un 73 sin el 68 delante parece un aprobado
 * raspado, cuando en realidad está por encima de la media de la población de
 * referencia; es el error más repetido al informar un SUS y se evita no dejando
 * nunca que el número salga solo.
 */
export function SurveySummaryCard() {
  const resumen = useQuery({
    queryKey: qk.encuestas.resumen,
    queryFn: surveysRepo.resumen,
    staleTime: 300_000,
  })

  // Mientras falte la migración no se enseña nada: una tarjeta con ceros diría
  // que nadie ha contestado, que es afirmar algo falso.
  if (resumen.data === null || resumen.data === undefined) return null
  if (resumen.data.length === 0) {
    return (
      <Card>
        <CardHeader className="pb-3">
          <CardTitle className="flex items-center gap-2 text-sm">
            <ClipboardList className="size-4" /> Encuesta de los trabajos cerrados
          </CardTitle>
          <CardDescription>
            Todavía no hay trabajos cerrados a cuyos participantes preguntar. La encuesta se abre
            sola al pasar un trabajo a un estado final.
          </CardDescription>
        </CardHeader>
      </Card>
    )
  }

  return (
    <Card>
      <CardHeader className="pb-3">
        <CardTitle className="flex items-center gap-2 text-sm">
          <ClipboardList className="size-4" /> Encuesta de los trabajos cerrados
        </CardTitle>
        <CardDescription>
          Solo el agregado. Las respuestas una a una, y los comentarios, se consultan en SQL
          (<code>docs/EXPORTACION.md</code> §9), que es como hay que mirar datos de personas.
        </CardDescription>
      </CardHeader>
      <CardContent className="space-y-3 pt-0">
        {resumen.data.map((fila) => {
          const tasa = fila.elegibles === 0
            ? null
            : Math.round((fila.contestadas / fila.elegibles) * 1000) / 10
          return (
            <div key={fila.papel} className="rounded-md border p-3">
              <p className="mb-2 text-xs font-medium uppercase tracking-wide text-muted-foreground">
                {fila.papel === 'STUDENT' ? 'Estudiantes' : 'Dirección'}
              </p>
              <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
                <Cifra
                  rotulo="Tasa de respuesta"
                  valor={tasa === null ? '—' : `${tasa} %`}
                  pista={`${fila.contestadas} de ${fila.elegibles}`}
                />
                <Cifra
                  rotulo="SUS medio"
                  valor={fila.sus_medio === null ? '—' : String(fila.sus_medio)}
                  pista={
                    fila.sus_medio === null
                      ? 'sin respuestas'
                      : `${adjetivoSUS(Number(fila.sus_medio))} · media de referencia 68`
                  }
                />
                <Cifra
                  rotulo="Desv. típica"
                  valor={fila.sus_desv === null ? '—' : String(fila.sus_desv)}
                  pista="dispersión del SUS"
                />
                <Cifra
                  rotulo="Utilidad"
                  valor={fila.util_media === null ? '—' : `${fila.util_media} / 5`}
                  pista="media de los cinco ítems"
                />
              </div>

              {fila.contestadas > 0 && (
                <dl className="mt-3 grid grid-cols-2 gap-x-4 gap-y-1 border-t pt-2 text-xs sm:grid-cols-5">
                  <Item rotulo="Seguimiento" valor={fila.seguimiento} />
                  <Item rotulo="Plazos" valor={fila.plazos} />
                  <Item rotulo="Comunicación" valor={fila.comunicacion} />
                  <Item rotulo="Autonomía" valor={fila.autonomia} />
                  <Item rotulo="Recomendaría" valor={fila.recomendaria} />
                </dl>
              )}

              {/* Se avisa con pocas respuestas en vez de enseñar la media a
                  secas: con menos de cinco, el número es ruido con dos
                  decimales, y además una cifra sobre dos personas en un grupo
                  pequeño puede apuntar a alguien. */}
              {fila.contestadas > 0 && fila.contestadas < 5 && (
                <p className="mt-2 text-xs text-muted-foreground">
                  Con {fila.contestadas} {fila.contestadas === 1 ? 'respuesta' : 'respuestas'} estas
                  medias no significan todavía nada. Están para ver que la recogida funciona.
                </p>
              )}
            </div>
          )
        })}
      </CardContent>
    </Card>
  )
}

function Cifra({ rotulo, valor, pista }: { rotulo: string; valor: string; pista: string }) {
  return (
    <div>
      <p className="text-xs text-muted-foreground">{rotulo}</p>
      <p className="text-lg font-semibold leading-tight">{valor}</p>
      <p className="text-xs text-muted-foreground">{pista}</p>
    </div>
  )
}

function Item({ rotulo, valor }: { rotulo: string; valor: number | null }) {
  return (
    <div className="flex justify-between gap-2 sm:block">
      <dt className="text-muted-foreground">{rotulo}</dt>
      <dd className="font-medium">{valor === null ? '—' : valor}</dd>
    </div>
  )
}
