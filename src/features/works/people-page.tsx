import { useQuery } from '@tanstack/react-query'
import { Link } from 'react-router-dom'
import { PageHeader } from '@/app/layout/app-shell'
import { Card } from '@/components/ui/card'
import { Badge, ToneBadge } from '@/components/ui/badge'
import { Avatar } from '@/components/ui/avatar'
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table'
import { EmptyState, ErrorPanel, LoadingPanel } from '@/components/common/states'
import { useRowLink } from '@/components/common/row-link'
import { qk } from '@/lib/query-keys'
import { peopleRepo } from '@/data/repositories/people.repo'
import { worksRepo } from '@/data/repositories/works.repo'
import {
  hayAccesosQueEnsenar, quienEnsenaSuAcceso, textoDeAcceso,
} from '@/domain/people/ultimo-acceso'
import { useAuth } from '@/features/auth/auth-context'

/**
 * Directorio de personas con sus relaciones académicas.
 *
 * Una sola fila por persona, aunque tenga cinco funciones distintas en cinco
 * trabajos: no se duplican cuentas para representar papeles.
 *
 * QUIÉN SALE AQUÍ no lo decide esta pantalla: lo decide `profiles_select`
 * (migración 0016). Antes bastaba compartir organización, y como el despliegue
 * es UNA organización, cualquiera con cuenta tenía aquí el nombre y el correo
 * de todo el grupo. Ahora se ve a quien participa en algún trabajo visible, y
 * la administración ve a todos. La pantalla no filtra nada: si filtrara, el
 * límite dependería de que ella acertara, y la lista completa seguiría estando
 * a una petición de distancia.
 */
export function PeoplePage() {
  const { isOrgAdmin, organizationId, userId } = useAuth()
  // La fila entera abre la ficha de la persona. Las insignias de trabajo que
  // hay dentro siguen llevando a su trabajo: `useRowLink` no navega cuando el
  // clic cae sobre un enlace.
  const rowLink = useRowLink()
  const people = useQuery({ queryKey: qk.people.directory, queryFn: peopleRepo.directory })
  const works = useQuery({ queryKey: qk.works.list({}), queryFn: () => worksRepo.list({}) })
  // Quién administra el grupo. Va aparte del directorio porque no es un dato
  // del perfil: administrar el grupo y participar en un trabajo son los dos
  // ejes independientes de SECURITY.md §2.
  const orgMembers = useQuery({
    queryKey: qk.people.orgMembers(organizationId ?? ''),
    queryFn: () => peopleRepo.orgMembers(organizationId!),
    enabled: organizationId !== null,
  })
  /**
   * EL ÚLTIMO ACCESO (migración 0038). Otra tabla y otra política: quien dirige
   * ve el de sus alumnos, la administración el de cualquiera, y el alumno no ve
   * el de su dirección. Aquí no se filtra nada —lo hace `pacc_select`—, y la
   * respuesta no se cachea tanto como el directorio: un nombre no cambia en una
   * semana y esta fecha cambia cada vez que alguien abre la aplicación.
   */
  const accesos = useQuery({
    queryKey: qk.people.accesos,
    queryFn: peopleRepo.accesos,
    staleTime: 60_000,
  })

  if (people.isLoading || works.isLoading) return <LoadingPanel />
  if (people.isError) return <ErrorPanel error={people.error} />
  if (works.isError) return <ErrorPanel error={works.error} />

  const rows = people.data ?? []
  const allWorks = works.data ?? []
  // `OWNER` y `ADMIN` son hoy lo mismo en todo el sistema: `app.is_org_admin`
  // pregunta `role in ('OWNER','ADMIN')`. Se muestran con la misma insignia
  // porque mostrar dos nombres para la misma capacidad engaña.
  const administran = new Set(
    (orgMembers.data ?? []).filter((m) => m.role !== 'MEMBER').map((m) => m.user_id),
  )

  /**
   * ¿Se dibuja la columna de último acceso, y de quién?
   *
   * Dos condiciones, y las dos importan:
   *
   *  a) `accesos.data` no puede ser `null`. `null` es «la 0038 todavía no está
   *     aplicada en el proyecto»: entre el despliegue y el pegado de la
   *     migración en el panel de Supabase no hay tabla, y una columna que en
   *     ese rato dijera «Nunca ha entrado» de todos los alumnos sería una
   *     acusación falsa, no un dato que falta.
   *  b) Tiene que haber alguien APARTE DE UNO MISMO. Una columna con un solo
   *     valor —el tuyo, que ya sabes— y el resto en blanco es ruido que hay que
   *     leer para descartarlo. Un alumno, por tanto, no ve esta columna nunca.
   *
   * `quienEnsenaSuAcceso` es un ESPEJO de la política, no la regla: sirve para
   * saber de quién se puede decir «Nunca ha entrado» —porque se sabe— y de
   * quién hay que callar, ya que las dos cosas llegan como ausencia de fila.
   */
  const marcas = accesos.data ?? null
  const puedenVerse = quienEnsenaSuAcceso({
    viewerId: userId,
    isOrgAdmin,
    personas: rows.map((p) => p.id),
    works: allWorks,
  })
  const hayAccesos = marcas !== null && hayAccesosQueEnsenar(puedenVerse, userId)
  const ultimoAcceso = new Map((marcas ?? []).map((a) => [a.user_id, a.last_seen_at]))
  const ahora = new Date()

  // Las relaciones de cada persona, una sola vez para las dos vistas.
  const filas = rows.map((p) => ({
    p,
    relaciones: allWorks.flatMap((w) =>
      w.members
        .filter((m) => m.user_id === p.id && m.status === 'ACTIVE')
        .map((m) => ({ work: w, role: m.role })),
    ),
  }))

  return (
    <div className="space-y-4">
      <PageHeader
        title="Personas"
        description="Cada persona tiene una única cuenta. Sus funciones se definen trabajo a trabajo."
      />

      {/* Decirlo evita la lectura equivocada: una lista corta no es un error
          de datos ni «falta gente», es el alcance de quien mira. */}
      <p className="text-sm text-muted-foreground">
        {isOrgAdmin
          ? 'Como administración, ves a todas las personas del grupo.'
          : 'Ves a las personas con las que compartes algún trabajo. Quien no tiene relación contigo no aparece aquí.'}{' '}
        La insignia <strong>Administración</strong> señala a quien administra el grupo: quien da de
        alta a otras personas y gestiona los catálogos.
      </p>

      {/* Decir QUIÉN VE ESTA COLUMNA es parte de enseñarla: quien aparece en
          esta pantalla tiene derecho a saber qué se sabe de él, y quien la mira
          tiene que saber que su alumno no está viendo lo mismo de vuelta. */}
      {hayAccesos && (
        <p className="text-sm text-muted-foreground">
          <strong>Último acceso</strong> es la última vez que esa persona abrió la aplicación.{' '}
          {isOrgAdmin
            ? 'Como administración, lo ves de cualquier persona del grupo.'
            : 'Lo ves de los alumnos de los trabajos que diriges, y ellos no ven el tuyo.'}{' '}
          No se guarda un historial de entradas: solo la última, y nada de qué se miró.
        </p>
      )}

      {rows.length === 0 ? (
        <EmptyState
          title="Sin personas visibles"
          description="Aparecerán aquí las personas con las que compartas algún trabajo."
        />
      ) : (
        <>
          {/* MÓVIL: una ficha por persona. En la tabla, «Relaciones
              académicas» es la columna más ancha y la última, o sea la que
              nunca se ve en un teléfono sin arrastrar hasta el final; y es
              justamente lo que se viene a consultar. */}
          <Card className="divide-y sm:hidden">
            {filas.map(({ p, relaciones }) => (
              <div
                key={p.id}
                className="flex cursor-pointer gap-3 p-3 active:bg-accent"
                {...rowLink(`/personas/${p.id}`)}
              >
                <Avatar name={p.full_name} src={p.avatar_url} size="md" />
                <div className="min-w-0 flex-1">
                <p className="font-medium">
                  <Link to={`/personas/${p.id}`} className="hover:underline">{p.full_name}</Link>
                  {administran.has(p.id) && (
                    <Badge variant="secondary" className="ml-1.5 align-middle">Administración</Badge>
                  )}
                </p>
                {/* El correo, entero: recortado no se puede ni leer ni copiar,
                    y `break-words` parte también una palabra larga sin
                    espacios, que es exactamente lo que es un correo. */}
                <p className="break-words text-sm text-muted-foreground">
                  <a href={`mailto:${p.email}`} className="hover:underline">{p.email}</a>
                </p>
                {p.department && <p className="text-sm text-muted-foreground">{p.department}</p>}
                {/* En el teléfono no hay columnas: el acceso va rotulado, que
                    una fecha suelta entre el departamento y las relaciones no
                    se sabría de qué es. */}
                {hayAccesos && puedenVerse.has(p.id) && (
                  <p className="text-sm">
                    <span className="text-muted-foreground">Último acceso: </span>
                    <UltimoAccesoTexto iso={ultimoAcceso.get(p.id)} ahora={ahora} />
                  </p>
                )}
                {relaciones.length === 0 ? (
                  <p className="mt-1.5 text-sm text-muted-foreground">Sin relaciones académicas contigo.</p>
                ) : (
                  <div className="mt-2 flex flex-wrap gap-1">
                    {relaciones.map(({ work, role }, i) => (
                      <Link key={`${work.id}-${i}`} to={`/trabajos/${work.id}`} title={work.title}>
                        <ToneBadge tone={role?.is_student ? 'sky' : 'violet'}>
                          {role?.name} · {work.work_type?.short_name}
                        </ToneBadge>
                      </Link>
                    ))}
                  </div>
                )}
                </div>
              </div>
            ))}
          </Card>

          <Card className="hidden sm:block">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Nombre</TableHead>
                <TableHead>Correo</TableHead>
                <TableHead>Departamento</TableHead>
                {/* Antes de «Relaciones académicas», que es la columna ancha y
                    se queda la última a propósito (ver el bloque de móvil). */}
                {hayAccesos && <TableHead>Último acceso</TableHead>}
                <TableHead>Relaciones académicas</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {filas.map(({ p, relaciones }) => {
                return (
                  <TableRow key={p.id} className="cursor-pointer" {...rowLink(`/personas/${p.id}`)}>
                    <TableCell className="font-medium">
                      <span className="flex items-center gap-2">
                        <Avatar name={p.full_name} src={p.avatar_url} size="sm" />
                        <Link to={`/personas/${p.id}`} className="min-w-0 truncate hover:underline">
                          {p.full_name}
                        </Link>
                        {administran.has(p.id) && (
                          <Badge variant="secondary" className="shrink-0">Administración</Badge>
                        )}
                      </span>
                    </TableCell>
                    <TableCell className="text-sm text-muted-foreground">{p.email}</TableCell>
                    <TableCell className="text-sm text-muted-foreground">{p.department ?? '—'}</TableCell>
                    {hayAccesos && (
                      <TableCell className="whitespace-nowrap text-sm">
                        {/* En blanco, no «—», cuando no se puede saber: un guion
                            en esta columna se leería como «no ha entrado», que
                            es justo lo que no se sabe de esa persona. */}
                        {puedenVerse.has(p.id) ? (
                          <UltimoAccesoTexto iso={ultimoAcceso.get(p.id)} ahora={ahora} />
                        ) : null}
                      </TableCell>
                    )}
                    <TableCell>
                      {relaciones.length === 0 ? (
                        <span className="text-sm text-muted-foreground">—</span>
                      ) : (
                        <div className="flex flex-wrap gap-1">
                          {relaciones.map(({ work, role }, i) => (
                            <Link key={`${work.id}-${i}`} to={`/trabajos/${work.id}`} title={work.title}>
                              <ToneBadge tone={role?.is_student ? 'sky' : 'violet'}>
                                {role?.name} · {work.work_type?.short_name}
                              </ToneBadge>
                            </Link>
                          ))}
                        </div>
                      )}
                    </TableCell>
                  </TableRow>
                )
              })}
            </TableBody>
          </Table>
          </Card>
        </>
      )}
    </div>
  )
}

/**
 * La fecha del último acceso, dicha como se pregunta.
 *
 * «Nunca ha entrado» va en gris, igual que el resto de lo secundario, y NO en
 * rojo ni con insignia de aviso: no haber entrado todavía no es un
 * incumplimiento —puede ser un alta de esta mañana— y pintarlo de alarma
 * convertiría una pantalla de consulta en un reproche automático.
 *
 * El `title` lleva el día y la hora exactos para quien los necesite. El texto
 * visible no: delante de esta columna lo que se pregunta es «¿hace mucho?».
 */
function UltimoAccesoTexto({ iso, ahora }: { iso: string | undefined; ahora: Date }) {
  const nunca = iso === undefined || iso === null || iso === ''
  return (
    <span
      className={nunca ? 'text-muted-foreground' : undefined}
      title={
        nunca
          ? 'No consta ninguna entrada en la aplicación'
          : new Date(iso!).toLocaleString('es-ES')
      }
    >
      {textoDeAcceso(iso ?? null, ahora)}
    </span>
  )
}
