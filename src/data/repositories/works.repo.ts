import { supabase } from '@/lib/supabase'
import { DOCS_BUCKET } from '@/data/repositories/documents.repo'
import type { AcademicWorkRow, Database, TaskStatus, WorkMemberRow } from '@/data/types/database'

type WorkUpdate = Database['public']['Tables']['academic_works']['Update']
type MemberInsert = Database['public']['Tables']['work_members']['Insert']

/** Columnas con los catálogos ya resueltos: evita N+1 en las listas. */
// Las pistas `!<restriccion>` de los embeds NO son opcionales: cuando hay más de
// una clave ajena entre dos tablas, PostgREST responde HTTP 300 PGRST201
// («more than one relationship was found») y la pantalla entera se queda sin
// datos. `work_members` apunta a `profiles` por `user_id` y por `created_by`.
// Verificado contra PostgREST real: sin la pista falla; con la pista equivocada
// devuelve a la persona equivocada. `scripts/check-embeds.sh` lo vigila.
const WORK_SELECT = `
  *,
  work_type:work_types!academic_works_work_type_id_fkey(id,code,name,short_name,color,icon,academic_level,requires_defense,requires_deposit,requires_program,allows_multiple_students,max_supervisors,default_duration_months),
  status:work_statuses(id,code,name,color,display_order,is_terminal),
  program:programs(id,code,name),
  academic_year:academic_years(id,code),
  research_line:research_lines(id,name),
  members:work_members!work_members_work_id_fkey(
    id,user_id,is_primary,status,permissions,
    role:work_roles(id,code,name,is_student,is_supervisory,can_manage_plan,can_see_private_notes,can_validate_deliverables,can_manage_members),
    profile:profiles!work_members_user_id_fkey(id,full_name,email,avatar_url)
  )
`

export type WorkMemberWithRole = Pick<WorkMemberRow, 'id' | 'user_id' | 'is_primary' | 'status' | 'permissions'> & {
  role: {
    id: string; code: string; name: string
    is_student: boolean; is_supervisory: boolean
    can_manage_plan: boolean; can_see_private_notes: boolean
    can_validate_deliverables: boolean; can_manage_members: boolean
  } | null
  profile: { id: string; full_name: string; email: string; avatar_url: string | null } | null
}

export type WorkWithRelations = AcademicWorkRow & {
  work_type: {
    id: string; code: string; name: string; short_name: string; color: string; icon: string | null
    /** GRADO, MASTER o DOCTORADO: decide qué mención de calificación se ofrece (0040). */
    academic_level: string | null
    requires_defense: boolean; requires_deposit: boolean; requires_program: boolean
    allows_multiple_students: boolean; max_supervisors: number | null
    default_duration_months: number | null
  } | null
  status: { id: string; code: string; name: string; color: string; display_order: number; is_terminal: boolean } | null
  program: { id: string; code: string; name: string } | null
  academic_year: { id: string; code: string } | null
  research_line: { id: string; name: string } | null
  members: WorkMemberWithRole[]
}

export type WorkFilters = {
  workTypeId?: string
  statusId?: string
  academicYearId?: string
  search?: string
  onlyActive?: boolean
}

export const worksRepo = {
  /**
   * No se filtra por usuario: RLS ya devuelve únicamente los trabajos
   * accesibles. Filtrar aquí daría una falsa sensación de seguridad y
   * duplicaría la lógica de autorización.
   */
  list: async (filters: WorkFilters = {}): Promise<WorkWithRelations[]> => {
    let q = supabase.from('academic_works').select(WORK_SELECT).is('deleted_at', null)

    if (filters.workTypeId) q = q.eq('work_type_id', filters.workTypeId)
    if (filters.statusId) q = q.eq('status_id', filters.statusId)
    if (filters.academicYearId) q = q.eq('academic_year_id', filters.academicYearId)
    // `onlyActive` = sin los trabajos CERRADOS (`is_archived`), no sin los de
    // la papelera: eso lo quita el `is('deleted_at', null)` de arriba, siempre.
    if (filters.onlyActive) q = q.eq('is_archived', false)
    if (filters.search?.trim()) q = q.ilike('title', `%${filters.search.trim()}%`)

    const { data, error } = await q.order('created_at', { ascending: false })
    if (error) throw error
    return (data ?? []) as unknown as WorkWithRelations[]
  },

  get: async (id: string): Promise<WorkWithRelations | null> => {
    const { data, error } = await supabase.from('academic_works').select(WORK_SELECT).eq('id', id).maybeSingle()
    if (error) throw error
    return (data as unknown as WorkWithRelations) ?? null
  },

  /**
   * Crea un trabajo CON SU DIRECCIÓN, en una sola operación (migración 0034).
   *
   * NO ES UN `insert`, Y ES LA DECISIÓN. Un trabajo no es una fila: es una fila
   * más su dirección. `works_select` solo enseña los trabajos de los que eres
   * miembro, así que insertar el trabajo y añadir después a su directora —que
   * es lo que hacía esta pantalla— tiene dos problemas: si el segundo paso
   * falla, el trabajo queda sin participantes, y a quien no administra el grupo
   * le fallaría siempre, porque `wm_write` solo deja añadir participantes a
   * quien ya administra ESE trabajo. Resultado: una fila invisible para quien
   * la acaba de crear. La función de la base de datos hace las dos cosas o
   * ninguna.
   *
   * Devuelve el id del trabajo nuevo. El plan (la plantilla) va aparte y
   * después, porque se puede repetir sin consecuencias desde la ficha.
   */
  crear: async (input: {
    organization_id: string
    title: string
    work_type_id: string
    status_id: string
    program_id: string | null
    academic_year_id: string | null
    research_line_id: string | null
    start_date: string | null
    expected_end_date: string | null
    actual_end_date: string | null
    defense_date: string | null
    progress_override: number | null
    description: string | null
    objectives: string | null
    hypothesis: string | null
    methodology: string | null
    keywords: string[]
    supervisor_id: string | null
    student_id: string | null
  }): Promise<string> => {
    const { data, error } = await supabase.rpc('crear_trabajo', {
      p_organization_id: input.organization_id,
      p_title: input.title,
      p_work_type_id: input.work_type_id,
      p_status_id: input.status_id,
      p_program_id: input.program_id,
      p_academic_year_id: input.academic_year_id,
      p_research_line_id: input.research_line_id,
      p_start_date: input.start_date,
      p_expected_end_date: input.expected_end_date,
      p_actual_end_date: input.actual_end_date,
      p_defense_date: input.defense_date,
      p_progress_override: input.progress_override,
      p_description: input.description,
      p_objectives: input.objectives,
      p_hypothesis: input.hypothesis,
      p_methodology: input.methodology,
      p_keywords: input.keywords,
      p_supervisor_id: input.supervisor_id,
      p_student_id: input.student_id,
    })
    if (error) throw error
    return data
  },

  update: async (id: string, patch: WorkUpdate): Promise<AcademicWorkRow> => {
    const { data, error } = await supabase.from('academic_works').update(patch).eq('id', id).select('*').single()
    if (error) throw error
    return data
  },

  /**
   * CERRAR un trabajo terminado. No confundir con `archive`, que está justo
   * debajo y es otra cosa: aquello es la papelera administrativa (`deleted_at`)
   * y esto es «este trabajo ya está hecho».
   *
   * POR QUÉ HACÍA FALTA. `is_archived` existe desde la 0002 y se LEÍA en tres
   * sitios —el panel, los informes y este repositorio— sin que nada la
   * escribiera nunca. O sea que el filtro «solo activos» no filtraba nada y el
   * selector «Incluir archivados» de Informes no hacía nada: un director con
   * cinco años de TFG los veía todos contados como si siguieran en marcha, y
   * «Necesita atención» avisaba de tesis defendidas hace dos cursos. No daba
   * ningún error; simplemente respondía otra pregunta.
   *
   * Un trabajo cerrado NO desaparece: sigue en el listado, en su ficha y en los
   * informes cuando se piden todos. Lo único que deja de hacer es contar como
   * trabajo vivo.
   *
   * Quién puede: la supervisión del trabajo y la administración. No hace falta
   * ninguna política nueva —`works_update` ya las admite— y al alumno lo frena
   * el disparador `app.enforce_work_update_scope` de la 0030, que solo le deja
   * el contenido académico. Esta función no comprueba nada, igual que las
   * demás: la frontera está en la base.
   */
  cerrar: async (id: string, cerrado: boolean): Promise<void> => {
    const { error } = await supabase
      .from('academic_works')
      .update({ is_archived: cerrado })
      .eq('id', id)
    if (error) throw error
  },

  /**
   * Archivado (borrado lógico): los trabajos históricos tienen valor académico,
   * así que nunca se borran de verdad. Dos cosas que no son evidentes:
   *
   * - Solo la administración puede hacerlo. Lo impone el disparador
   *   `app.enforce_soft_delete_scope()` de la migración 0008, no este código:
   *   un director tiene permiso de UPDATE sobre el trabajo, pero no sobre esta
   *   columna.
   * - La política de SELECT deja ver lo archivado SOLO a la administración.
   *   Es imprescindible: PostgreSQL exige que la fila resultante de un UPDATE
   *   siga siendo visible para quien lo ejecuta, así que sin eso esta llamada
   *   fallaría; y además un archivado invisible para todos sería irreversible.
   */
  archive: async (id: string): Promise<void> => {
    const { error } = await supabase
      .from('academic_works')
      .update({ deleted_at: new Date().toISOString() })
      .eq('id', id)
    if (error) throw error
  },

  restore: async (id: string): Promise<void> => {
    const { error } = await supabase
      .from('academic_works')
      .update({ deleted_at: null })
      .eq('id', id)
    if (error) throw error
  },

  /**
   * BORRADO DEFINITIVO. No tiene vuelta atrás.
   *
   * La política `works_delete` lo reserva a la administración de la
   * organización; esta función no añade ninguna comprobación porque no es ella
   * la frontera. El borrado arrastra en cascada TODO lo del trabajo:
   * participantes, fases, hitos, tareas, reuniones y sus actas y notas
   * privadas, documentos y sus versiones, comentarios, notificaciones y el
   * registro de actividad.
   *
   * Los ficheros del cubo NO se borran en cascada: `storage.objects` no tiene
   * clave ajena hacia `academic_works`, así que quedarían huérfanos ocupando
   * sitio del gigabyte gratuito para siempre. Se borran aquí, ANTES de la fila,
   * porque las políticas del cubo autorizan por el uuid del trabajo: una vez
   * borrado el trabajo, `app.accessible_work_ids()` ya no lo incluye y los
   * ficheros dejarían de ser accesibles incluso para la administración.
   *
   * Si la limpieza de ficheros falla, se aborta sin borrar el trabajo: es
   * preferible un trabajo que sigue ahí a unos ficheros inalcanzables.
   */
  destroy: async (id: string): Promise<{ removedFiles: number }> => {
    let removedFiles = 0
    const { data: files, error: listError } = await supabase.storage
      .from(DOCS_BUCKET)
      .list(id, { limit: 1000 })

    if (listError) throw listError

    // `list` de Storage no es recursivo: devuelve las carpetas de cada
    // documento, y hay que entrar en ellas para encontrar los ficheros.
    const paths: string[] = []
    for (const entry of files ?? []) {
      const { data: inner } = await supabase.storage.from(DOCS_BUCKET).list(`${id}/${entry.name}`, { limit: 1000 })
      if (inner && inner.length > 0) {
        for (const f of inner) paths.push(`${id}/${entry.name}/${f.name}`)
      } else {
        paths.push(`${id}/${entry.name}`)
      }
    }

    if (paths.length > 0) {
      const { error: rmError } = await supabase.storage.from(DOCS_BUCKET).remove(paths)
      if (rmError) throw rmError
      removedFiles = paths.length
    }

    const { error } = await supabase.from('academic_works').delete().eq('id', id)
    if (error) throw error
    return { removedFiles }
  },

  /** Archivados. Solo devuelve filas a la administración, por la política de SELECT. */
  listArchived: async (): Promise<WorkWithRelations[]> => {
    const { data, error } = await supabase
      .from('academic_works')
      .select(WORK_SELECT)
      .not('deleted_at', 'is', null)
      .order('deleted_at', { ascending: false })
    if (error) throw error
    return (data ?? []) as unknown as WorkWithRelations[]
  },

  addMember: async (input: MemberInsert): Promise<WorkMemberRow> => {
    const { data, error } = await supabase.from('work_members').insert(input).select('*').single()
    if (error) throw error
    return data
  },

  removeMember: async (memberId: string): Promise<void> => {
    const { error } = await supabase.from('work_members').delete().eq('id', memberId)
    if (error) throw error
  },

  /**
   * Las calificaciones de un trabajo (migración 0040), en consulta aparte.
   *
   * POR QUÉ APARTE Y NO EN `WORK_SELECT`, que es donde "tocaría". Las
   * migraciones de este proyecto **se pegan a mano** en el panel de Supabase, y
   * entre que el despliegue sube y alguien las pega pasa un rato. Si estas dos
   * columnas fueran dentro del `select` compartido, PostgREST respondería
   * `42703` —«no existe la columna»— y con ella se caería **la consulta
   * entera**: no la calificación, sino el listado de trabajos y la ficha de
   * cualquier trabajo. Un dato nuevo no puede tirar lo que ya funcionaba
   * (mismo criterio que `templates.repo` y que `people.repo` con la `0038`).
   *
   * Devuelve `null` —no `{}`— cuando la migración todavía no está: con un
   * objeto vacío la ficha pintaría «sin calificar» a todo el mundo, que es
   * afirmar algo falso; con `null` sencillamente no enseña nada.
   *
   * Va solo en la ficha y no en los listados a propósito: una nota no es un
   * dato de navegación, y en una lista de treinta trabajos sobra.
   */
  grades: async (workId: string): Promise<Record<string, {
    grade: number | null
    grade_distinction: WorkMemberRow['grade_distinction']
  }> | null> => {
    const { data, error } = await supabase
      .from('work_members')
      .select('id,grade,grade_distinction')
      .eq('work_id', workId)
    if (error) {
      // `42703` es «no existe la columna»; `PGRST204`, la misma falta vista
      // desde la caché de esquema de PostgREST. Cualquier otro error sí es un
      // error de verdad y sube.
      if (error.code === '42703' || error.code === 'PGRST204') return null
      throw error
    }
    const porMiembro: Record<string, {
      grade: number | null
      grade_distinction: WorkMemberRow['grade_distinction']
    }> = {}
    for (const fila of data ?? []) {
      porMiembro[fila.id] = { grade: fila.grade, grade_distinction: fila.grade_distinction }
    }
    return porMiembro
  },

  /**
   * La calificación de una persona en un trabajo (migración 0040).
   *
   * SE PIDE LA FILA DE VUELTA, y no es por gusto: `wm_write` solo deja escribir
   * a quien administra el trabajo o tiene `can_manage_members`, y un UPDATE que
   * la política filtra **no da error** —devuelve cero filas—. Sin esto, a quien
   * no puede calificar le saldría «Calificación guardada» y la nota no estaría
   * (SECURITY.md §5.2.quatervicies).
   *
   * Las dos reglas de contenido las impone la base: el rango 0–10 y que la fila
   * sea de un estudiante. Aquí no se repiten; si fallan, llegan como error y la
   * pantalla lo enseña.
   */
  setGrade: async (
    memberId: string,
    grade: number | null,
    distinction: WorkMemberRow['grade_distinction'],
  ): Promise<void> => {
    const { data, error } = await supabase
      .from('work_members')
      .update({ grade, grade_distinction: distinction })
      .eq('id', memberId)
      .select('id')
      .maybeSingle()
    if (error) throw error
    if (data === null) {
      throw new Error(
        'No se ha podido guardar la calificación: tu cuenta no gestiona los participantes de este '
          + 'trabajo, o esa persona ya no participa en él.',
      )
    }
  },

  setMemberStatus: async (memberId: string, status: 'ACTIVE' | 'INACTIVE'): Promise<void> => {
    const { error } = await supabase.from('work_members').update({ status }).eq('id', memberId)
    if (error) throw error
  },

  /** Recuentos por tipo de trabajo para el dashboard, en una sola consulta. */
  countsByType: async (): Promise<Record<string, number>> => {
    const { data, error } = await supabase
      .from('academic_works')
      .select('work_type_id, status:work_statuses(is_terminal)')
      .is('deleted_at', null)
      .eq('is_archived', false)
    if (error) throw error

    const counts: Record<string, number> = {}
    for (const row of (data ?? []) as unknown as { work_type_id: string; status: { is_terminal: boolean } | null }[]) {
      if (row.status?.is_terminal) continue
      counts[row.work_type_id] = (counts[row.work_type_id] ?? 0) + 1
    }
    return counts
  },
}

export type TaskStatusValue = TaskStatus
