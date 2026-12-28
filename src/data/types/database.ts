/**
 * Tipos de la base de datos.
 *
 * ESCRITO A MANO en la Fase 1 porque todavía no hay un proyecto de Supabase
 * contra el que ejecutar `supabase gen types typescript`. En cuanto exista,
 * `npm run types:db` lo regenera y sustituye este fichero: a partir de ese
 * momento NO se edita a mano, se regenera.
 *
 * Debe mantenerse en correspondencia con supabase/migrations/.
 */

/**
 * Nota de tipado: R, I y U deben ser ALIAS de tipo objeto, no `interface`.
 * TypeScript no da index signature implícita a las interfaces, y los
 * ayudantes de supabase-js exigen que encajen en Record<string, unknown>;
 * con interfaces, los argumentos de insert()/update() colapsan a `never`.
 */
type Table<R, I, U = Partial<I>> = { Row: R; Insert: I; Update: U; Relationships: [] }

/** Columnas que pone la base de datos por defecto. */
type Auto<T, K extends keyof T> = Omit<T, K> & Partial<Pick<T, K>>

// -----------------------------------------------------------------------------
// Filas
// -----------------------------------------------------------------------------

export type ProfileRow = {
  id: string
  full_name: string
  email: string
  avatar_url: string | null
  department: string | null
  position: string | null
  orcid: string | null
  /**
   * La dirección COMPLETA de su LinkedIn (migración 0028), o `null`.
   *
   * Completa y no el nombre de usuario: la aplicación no fabrica enlaces a
   * sitios ajenos. Si LinkedIn cambiara la forma de sus direcciones, un enlace
   * compuesto a mano llevaría a una página que no existe en todas las fichas a
   * la vez, y la base de datos no tendría la dirección buena por ningún lado.
   */
  linkedin_url: string | null
  bio: string | null
  is_active: boolean
  created_at: string
  updated_at: string
}

export type OrganizationRow = {
  id: string
  name: string
  slug: string
  created_at: string
  updated_at: string
}

export type OrganizationMemberRow = {
  id: string
  organization_id: string
  user_id: string
  role: 'OWNER' | 'ADMIN' | 'MEMBER'
  is_active: boolean
  /**
   * Puede crear trabajos sin administrar el grupo (migración 0034).
   *
   * Es un permiso DEL GRUPO y no un rasgo de la persona, de ahí que viva aquí
   * y no en `profiles`. Nace apagado, y lo enciende quien administra desde la
   * ficha de la persona. Quien administra no lo necesita: `app.crear_trabajo`
   * pregunta por las dos cosas.
   */
  can_create_works: boolean
  created_at: string
}

export type ResearchGroupRow = {
  id: string
  organization_id: string
  name: string
  acronym: string | null
  is_active: boolean
  created_at: string
  updated_at: string
}

export type AcademicLevelRow = {
  code: string
  name: string
  display_order: number
}

export type AcademicYearRow = {
  id: string
  organization_id: string
  code: string
  start_date: string
  end_date: string
  is_current: boolean
}

export type ProgramRow = {
  id: string
  organization_id: string
  code: string
  name: string
  academic_level: string | null
  is_active: boolean
}

export type ResearchLineRow = {
  id: string
  organization_id: string
  research_group_id: string | null
  name: string
  description: string | null
  is_active: boolean
}

/** EL catálogo clave: los tipos de trabajo son datos, no código. */
export type WorkTypeRow = {
  id: string
  organization_id: string | null
  code: string
  name: string
  short_name: string
  academic_level: string | null
  color: string
  icon: string | null
  display_order: number
  is_active: boolean
  default_duration_months: number | null
  requires_defense: boolean
  requires_deposit: boolean
  requires_program: boolean
  allows_multiple_students: boolean
  max_supervisors: number | null
  counts_toward_workload: boolean
  default_template_id: string | null
  notes: string | null
  created_by: string | null
  created_at: string
  updated_at: string
}

export type WorkStatusRow = {
  id: string
  code: string
  name: string
  color: string
  display_order: number
  is_terminal: boolean
  is_active: boolean
}

export type WorkTypeStatusRow = {
  work_type_id: string
  status_id: string
  display_order: number
}

export type WorkRoleRow = {
  id: string
  code: string
  name: string
  is_student: boolean
  is_supervisory: boolean
  can_manage_plan: boolean
  can_see_private_notes: boolean
  can_validate_deliverables: boolean
  can_manage_members: boolean
  display_order: number
  is_active: boolean
}

export type DocumentTypeRow = {
  id: string
  organization_id: string | null
  code: string
  name: string
  display_order: number
  is_active: boolean
}

export type AcademicWorkRow = {
  id: string
  organization_id: string
  research_group_id: string | null
  work_type_id: string
  status_id: string
  program_id: string | null
  academic_year_id: string | null
  research_line_id: string | null
  title: string
  description: string | null
  objectives: string | null
  hypothesis: string | null
  methodology: string | null
  keywords: string[]
  notes: string | null
  start_date: string | null
  expected_end_date: string | null
  actual_end_date: string | null
  defense_date: string | null
  progress_override: number | null
  /**
   * POR QUÉ acabó (migración 0040). Lista cerrada: existe para poder contarlo,
   * y un texto libre produce cuatro maneras de escribir «abandono» que no se
   * agrupan. Para un trabajo finalizado suele ser evidente y es opcional; para
   * uno cancelado es todo el dato, porque «cancelado» no distingue un abandono
   * de un cambio de dirección, y solo una de esas dos cosas se puede prevenir.
   */
  closure_reason:
    | 'DEFENDIDO' | 'ENTREGADO' | 'NO_PRESENTADO' | 'ABANDONO'
    | 'CAMBIO_DE_TEMA' | 'CAMBIO_DE_DIRECCION' | 'BAJA_ACADEMICA' | 'OTRO'
    | null
  /**
   * El matiz, en texto, que no se analiza. **Lo lee también el alumno**, como
   * todo lo de esta tabla: lo que no se le pueda decir a la cara va en las
   * notas privadas de reunión, que son otra tabla justamente por esto.
   */
  closure_note: string | null
  is_archived: boolean
  created_by: string | null
  created_at: string
  updated_at: string
  deleted_at: string | null
}

export type WorkMemberRow = {
  id: string
  work_id: string
  user_id: string
  work_role_id: string
  is_primary: boolean
  permissions: Record<string, boolean>
  start_date: string | null
  end_date: string | null
  status: 'ACTIVE' | 'INACTIVE'
  /**
   * La calificación de ESA PERSONA en ESE trabajo (migración 0040), de 0 a 10.
   *
   * Va aquí y no en `academic_works` porque un trabajo puede tener dos alumnos
   * —`work_types.allows_multiple_students`— y una sola nota en la cabecera
   * sería falsa para uno de los dos. Además la cabecera de `academic_works`
   * (0002) es explícita: toda participación vive en `work_members`.
   *
   * Dos reglas que NO están aquí: solo se le puede poner a una fila con función
   * de estudiante (disparador de la 0040) y solo la escribe quien administra el
   * trabajo o tiene `can_manage_members` (`wm_write`, 0003), de modo que un
   * alumno no se puede poner nota.
   */
  grade: number | null
  /** Matrícula de honor (grado y máster) o cum laude (tesis). Admite ir sin nota. */
  grade_distinction: 'MATRICULA_HONOR' | 'CUM_LAUDE' | null
  created_by: string | null
  created_at: string
  updated_at: string
}

/**
 * Una respuesta de la encuesta al cerrar un trabajo (migración `0041`).
 *
 * Los dieciséis valores llegan **en crudo**, de 1 a 5: la corrección de signo
 * de los ítems negativos del SUS se hace al puntuar (`domain/surveys`), nunca
 * al guardar. Se escribe una vez y **no hay forma de reescribirla**: la tabla
 * no tiene política de `update` ni de `delete` para nadie.
 */
export type SurveyResponseRow = {
  id: string
  work_id: string
  respondent_id: string
  respondent_role: 'STUDENT' | 'SUPERVISOR'
  instrument: string
  sus_01: number; sus_02: number; sus_03: number; sus_04: number; sus_05: number
  sus_06: number; sus_07: number; sus_08: number; sus_09: number; sus_10: number
  util_seguimiento: number
  util_plazos: number
  util_comunicacion: number
  util_autonomia: number
  util_recomendaria: number
  comentario: string | null
  consentimiento: boolean
  submitted_at: string
}

export type TaskStatus = 'PENDIENTE' | 'EN_CURSO' | 'BLOQUEADA' | 'EN_REVISION' | 'COMPLETADA'
export type TaskPriority = 'BAJA' | 'MEDIA' | 'ALTA' | 'URGENTE'

export type TaskRow = {
  id: string
  work_id: string
  parent_task_id: string | null
  milestone_id: string | null
  title: string
  description: string | null
  assignee_id: string | null
  status: TaskStatus
  priority: TaskPriority
  start_date: string | null
  due_date: string | null
  completed_at: string | null
  order_index: number
  /**
   * En qué COLUMNA del tablero está la tarjeta (migración 0024).
   *
   * `null` es un estado normal, no un olvido: es lo que tienen todas las
   * tareas mientras su trabajo no haya creado columnas —y entonces el tablero
   * agrupa por estado, como siempre— y lo que vuelven a tener si se borra la
   * suya. No tiene nada que ver con `status`: la columna es una clasificación
   * de quien dirige el trabajo y no significa nada para la aplicación.
   */
  board_column_id: string | null
  /**
   * De qué tarea de plantilla sale esta tarea (migración 0014). Es el enlace
   * que le da su material de referencia SIN copiar ningún fichero: la rúbrica
   * vive una sola vez en la plantilla y se corrige para todos los trabajos a la
   * vez. `on delete set null`: si se borra la tarea de plantilla, la tarea se
   * queda sin material y no avisa.
   */
  template_task_id: string | null
  /**
   * Un color, de los tonos del catálogo, o `null` (migración 0026).
   *
   * NO significa nada: es la etiqueta de color de Trello. Quien planifica
   * decide qué quiere decir el violeta en su plan, y la aplicación solo lo
   * pinta y deja filtrar por él. Sin `check` a propósito: el catálogo de tonos
   * vive en `src/lib/utils.ts`, y un tono que ya no exista pinta gris en lugar
   * de romper la tarjeta.
   */
  color: string | null
  /**
   * Papelera (migración 0025). Borrar una tarea es ponerle fecha aquí: las
   * consultas normales filtran `deleted_at is null` y quien puede planificar la
   * sigue viendo para poder restaurarla. Archivar una tarea archiva sus
   * subtareas, y restaurarla las devuelve.
   */
  deleted_at: string | null
  created_by: string | null
  created_at: string
  updated_at: string
}

/**
 * Columna del tablero de tareas (migración 0024): una lista del tablero de UN
 * trabajo, estilo Trello.
 *
 * Solo tiene nombre, color y orden. No significa nada para la aplicación: el
 * estado de la tarea es `tasks.status`, un dato aparte que se ve y se cambia en
 * la propia tarjeta. Mover una tarjeta no cambia el estado, y renombrar una
 * columna no cambia nada más.
 */
export type BoardColumnRow = {
  id: string
  work_id: string
  name: string
  color: string | null
  display_order: number
  created_at: string
}

export type MilestoneRow = {
  id: string
  work_id: string
  phase_id: string | null
  name: string
  description: string | null
  due_date: string
  is_met: boolean
  met_at: string | null
  order_index: number
  created_at: string
}

export type WorkPhaseRow = {
  id: string
  work_id: string
  name: string
  start_date: string | null
  end_date: string | null
  order_index: number
}

/**
 * Dependencia entre tareas. La clave primaria es el par, así que no hay `id`:
 * una dependencia no es una entidad con vida propia, es una arista.
 */
export type TaskDependencyRow = {
  task_id: string
  depends_on_task_id: string
}

export type TemplateRow = {
  id: string
  organization_id: string
  work_type_id: string | null
  name: string
  description: string | null
  is_active: boolean
  created_by: string | null
  created_at: string
}

/**
 * Tarea de una plantilla. Las fechas son RELATIVAS: `offset_days` desde el
 * inicio del trabajo y `duration_days` de duración, de modo que la misma
 * plantilla sirva para un trabajo que empieza en octubre y para otro que
 * empieza en febrero. `parent_index` apunta al `order_index` del padre dentro
 * de la misma plantilla, no a un uuid: cuando se escribe la plantilla las
 * tareas reales todavía no existen. Lo resuelve `app.apply_template`.
 */
export type TemplateTaskRow = {
  id: string
  template_id: string
  title: string
  description: string | null
  offset_days: number
  duration_days: number
  priority: TaskPriority
  order_index: number
  parent_index: number | null
  /**
   * Quién hace la tarea, por FUNCIÓN y no por persona: una plantilla sirve para
   * trabajos que todavía no existen. `app.apply_template` lo resuelve contra
   * los participantes activos del trabajo, prefiriendo al principal.
   */
  assignee_role_id: string | null
}

/**
 * Un documento que la plantilla da por previsto: lo que hay que ENTREGAR en
 * todos los trabajos de ese tipo (memoria, anexos, presentación de la defensa).
 *
 * Al aplicar la plantilla se crea un documento del trabajo con este nombre y
 * SIN ninguna versión, que es la ficha vacía que significa «pendiente de
 * entregar». El documento creado NO guarda de dónde salió: en cuanto nace es
 * del trabajo —se le cambia el nombre, se le suben versiones, se revisa— y
 * guardar el origen solo sugeriría que corregir la plantilla corrige los
 * trabajos ya creados, que no es verdad.
 *
 * `is_required` se muestra y no bloquea nada: sirve para que se vea que falta.
 */
export type TemplateDocumentRow = {
  id: string
  template_id: string
  document_type_id: string | null
  name: string
  description: string | null
  is_required: boolean
  order_index: number
  created_by: string | null
  created_at: string
}

/**
 * Material de referencia de una plantilla: guiones, rúbricas, formatos. Con
 * `template_task_id` cuelga de una tarea concreta; sin él, de la plantilla
 * entera. Dos orígenes posibles, como en `document_versions`: fichero en el
 * cubo `template-files` o enlace externo.
 *
 * NO contiene datos de ninguna persona: es material común a todos los trabajos
 * de ese tipo, y lo lee cualquier miembro de la organización.
 */
export type TemplateFileRow = {
  id: string
  template_id: string
  template_task_id: string | null
  title: string
  description: string | null
  storage_path: string | null
  external_url: string | null
  mime_type: string | null
  size_bytes: number | null
  created_by: string | null
  created_at: string
}

export type NotificationRow = {
  id: string
  user_id: string
  work_id: string | null
  type: string
  title: string
  body: string | null
  link: string | null
  read_at: string | null
  created_at: string
  /**
   * Las dos columnas de la 0032, y ninguna de las dos es de la pantalla.
   *
   * `dedupe_key` la pone la funcion de fechas para no repetir un recordatorio;
   * `pushed_at` la pone el reparto. Aqui estan porque `select *` las trae y el
   * tipo tiene que decir la verdad sobre la fila, no sobre lo que se usa.
   */
  dedupe_key: string | null
  pushed_at: string | null
}

/**
 * Un dispositivo que ha dicho que si a los avisos.
 *
 * UNA FILA POR APARATO, no por persona: el movil y el portatil son dos
 * permisos distintos y se revocan por separado. `p256dh` y `auth_key` son las
 * claves PUBLICAS del navegador, con las que se cifra cada mensaje: no son
 * secretos, y sin ellas no se puede mandar nada a ese aparato.
 */
export type PushSubscriptionRow = {
  id: string
  user_id: string
  endpoint: string
  p256dh: string
  auth_key: string
  user_agent: string | null
  created_at: string
  last_ok_at: string | null
}

/**
 * Las dos casillas. NO HAY FILA HASTA QUE SE TOCA UNA, y la ausencia significa
 * «no he dicho nada», o sea todo encendido (ver la 0032).
 */
export type NotificationPrefsRow = {
  user_id: string
  on_dates: boolean
  on_comments: boolean
  days_before: number
  updated_at: string
}

export type InvitationStatus = 'PENDING' | 'SENT' | 'ACCEPTED' | 'CANCELLED'

export type InvitationRow = {
  id: string
  organization_id: string
  email: string
  full_name: string | null
  intended_role: 'OWNER' | 'ADMIN' | 'MEMBER'
  status: InvitationStatus
  notes: string | null
  sent_at: string | null
  accepted_at: string | null
  accepted_user_id: string | null
  created_by: string | null
  created_at: string
  updated_at: string
}

export type KeepaliveRow = {
  id: number
  label: string
  last_ping_at: string | null
  note: string
  created_at: string
}

// -----------------------------------------------------------------------------
// Database
// -----------------------------------------------------------------------------

export type DocumentReviewStatus =
  | 'BORRADOR' | 'ENTREGADO' | 'EN_REVISION' | 'REVISADO' | 'APROBADO' | 'RECHAZADO'

export type DocumentRow = {
  id: string
  work_id: string
  /** Vínculo OPCIONAL con una tarea (migración 0010). El documento pertenece al trabajo. */
  task_id: string | null
  document_type_id: string | null
  name: string
  description: string | null
  created_by: string | null
  created_at: string
  updated_at: string
  deleted_at: string | null
}

export type DocumentVersionRow = {
  id: string
  document_id: string
  work_id: string
  version_label: string
  /** Fichero que vive fuera (Drive institucional, repositorio de la universidad). */
  external_url: string | null
  /** Ruta dentro del cubo privado `work-documents`: <work_id>/<document_id>/<fichero>. */
  storage_path: string | null
  author_id: string | null
  review_status: DocumentReviewStatus
  submitted_at: string
  reviewed_at: string | null
  reviewer_id: string | null
  notes: string | null
}

/**
 * Comentario sobre una VERSIÓN de un documento (puesto en marcha por la 0015).
 *
 * `work_id` lo deriva el disparador `app.enforce_doc_comment_scope` de la
 * versión comentada: es la columna por la que la política decide quién lo ve, y
 * no debe depender de lo que mande el cliente.
 */
export type DocumentCommentRow = {
  id: string
  version_id: string
  work_id: string
  author_id: string
  content: string
  created_at: string
}

export type MeetingModality = 'PRESENCIAL' | 'ONLINE' | 'HIBRIDA'

export type MeetingRow = {
  id: string
  work_id: string
  title: string
  scheduled_at: string
  duration_min: number | null
  modality: MeetingModality
  location: string | null
  topics: string | null
  /** Acta COMPARTIDA: la ve también el estudiante. */
  summary: string | null
  next_meeting_at: string | null
  created_by: string | null
  created_at: string
  updated_at: string
}

export type MeetingParticipantRow = {
  meeting_id: string
  user_id: string
  attended: boolean | null
}

export type MeetingAgreementRow = {
  id: string
  meeting_id: string
  work_id: string
  description: string
  /** Tarea derivada del acuerdo, si se ha generado. */
  task_id: string | null
  order_index: number
}

/**
 * Notas privadas de dirección. Tabla SEPARADA de `meetings` a propósito: si
 * fuesen una columna más del acta, cualquier consulta que trajera la reunión
 * traería la nota, y bastaría un `select *` mal puesto para filtrarla al
 * estudiante. Separarlas hace que la política de RLS sea la única puerta.
 */
export type MeetingPrivateNoteRow = {
  id: string
  meeting_id: string
  work_id: string
  author_id: string
  content: string
  created_at: string
  updated_at: string
}

export type CommentEntityType = 'WORK' | 'TASK' | 'DOCUMENT' | 'MEETING'

export type CommentRow = {
  id: string
  work_id: string
  entity_type: CommentEntityType
  entity_id: string | null
  parent_comment_id: string | null
  author_id: string
  content: string
  mentions: string[]
  created_at: string
  updated_at: string
  deleted_at: string | null
}

/**
 * La última vez que alguien abrió la aplicación (migración 0038).
 *
 * TABLA APARTE DE `profiles`, Y NO POR ORDEN: RLS filtra FILAS, no columnas. Un
 * alumno puede leer la fila de perfil de su director —necesita su nombre y su
 * correo—, así que una columna aquí sería visible para él el día que se
 * añadiera, y esconderla en la pantalla no es una frontera. Con tabla propia
 * hay política propia, y esa política es lo único que sostiene la regla: la
 * dirección ve el acceso de sus alumnos, el alumno no ve el de su dirección, y
 * la administración ve el de cualquiera.
 *
 * `last_seen_at` NO es `auth.users.last_sign_in_at`: la sesión del navegador se
 * renueva sola, de modo que esa columna se queda en el último día que alguien
 * tecleó su contraseña. La pone `public.registrar_acceso()`.
 */
export type ProfileAccessRow = {
  user_id: string
  last_seen_at: string
}

/**
 * Un cambio de estado, de fecha prevista, de progreso o de cierre de un trabajo
 * (migración 0039).
 *
 * ES LO ÚNICO QUE NO SE PUEDE RECONSTRUIR DESPUÉS. El resto de la base guarda
 * el valor de hoy: cuando la dirección mueve el fin previsto de junio a
 * septiembre, la fecha vieja se sobreescribe y no queda en ningún sitio. Una
 * columna que falta se añade mañana; una serie temporal que no se ha ido
 * escribiendo, no.
 *
 * La escribe un disparador, no la aplicación: aquí no hay ninguna función de
 * escritura, y es deliberado (ver la cabecera de la migración). `field`
 * `status` guarda el **código** del estado, no su nombre, porque el catálogo se
 * puede renombrar y el código es inmutable desde la `0020`.
 */
export type WorkHistoryRow = {
  id: string
  work_id: string
  field:
    | 'status' | 'start_date' | 'expected_end_date' | 'actual_end_date'
    | 'defense_date' | 'progress' | 'archived' | 'deleted_at'
  old_value: string | null
  new_value: string | null
  changed_by: string | null
  changed_at: string
}

export type Database = {
  public: {
    Tables: {
      profiles: Table<ProfileRow, Auto<ProfileRow, 'avatar_url' | 'department' | 'position' | 'orcid' | 'bio' | 'is_active' | 'created_at' | 'updated_at'>>
      organizations: Table<OrganizationRow, Auto<OrganizationRow, 'id' | 'created_at' | 'updated_at'>>
      organization_members: Table<OrganizationMemberRow, Auto<OrganizationMemberRow, 'id' | 'is_active' | 'can_create_works' | 'created_at'>>
      research_groups: Table<ResearchGroupRow, Auto<ResearchGroupRow, 'id' | 'acronym' | 'is_active' | 'created_at' | 'updated_at'>>
      academic_levels: Table<AcademicLevelRow, Auto<AcademicLevelRow, 'display_order'>>
      academic_years: Table<AcademicYearRow, Auto<AcademicYearRow, 'id' | 'is_current'>>
      programs: Table<ProgramRow, Auto<ProgramRow, 'id' | 'academic_level' | 'is_active'>>
      research_lines: Table<ResearchLineRow, Auto<ResearchLineRow, 'id' | 'research_group_id' | 'description' | 'is_active'>>
      work_types: Table<WorkTypeRow, Auto<WorkTypeRow, 'id' | 'color' | 'icon' | 'display_order' | 'is_active' | 'default_duration_months' | 'requires_defense' | 'requires_deposit' | 'requires_program' | 'allows_multiple_students' | 'max_supervisors' | 'counts_toward_workload' | 'default_template_id' | 'notes' | 'academic_level' | 'created_by' | 'created_at' | 'updated_at'>>
      work_statuses: Table<WorkStatusRow, Auto<WorkStatusRow, 'id' | 'color' | 'display_order' | 'is_terminal' | 'is_active'>>
      work_type_statuses: Table<WorkTypeStatusRow, Auto<WorkTypeStatusRow, 'display_order'>>
      // Las seis banderas tienen `default false` en la 0001, así que no hacen
      // falta al insertar; y es justo lo que se quiere, porque la política
      // `roles_insert` (0020) rechaza un rol nuevo con capacidades.
      work_roles: Table<WorkRoleRow, Auto<WorkRoleRow, 'id' | 'display_order' | 'is_active'
        | 'is_student' | 'is_supervisory' | 'can_manage_plan' | 'can_see_private_notes'
        | 'can_validate_deliverables' | 'can_manage_members'>>
      document_types: Table<DocumentTypeRow, Auto<DocumentTypeRow, 'id' | 'organization_id' | 'display_order' | 'is_active'>>
      academic_works: Table<AcademicWorkRow, Auto<AcademicWorkRow, 'id' | 'research_group_id' | 'program_id' | 'academic_year_id' | 'research_line_id' | 'description' | 'objectives' | 'hypothesis' | 'methodology' | 'keywords' | 'notes' | 'start_date' | 'expected_end_date' | 'actual_end_date' | 'defense_date' | 'progress_override' | 'closure_reason' | 'closure_note' | 'is_archived' | 'created_by' | 'created_at' | 'updated_at' | 'deleted_at'>>
      work_members: Table<WorkMemberRow, Auto<WorkMemberRow, 'id' | 'is_primary' | 'permissions' | 'start_date' | 'end_date' | 'status' | 'grade' | 'grade_distinction' | 'created_by' | 'created_at' | 'updated_at'>>
      tasks: Table<TaskRow, Auto<TaskRow, 'id' | 'parent_task_id' | 'milestone_id' | 'description' | 'assignee_id' | 'status' | 'priority' | 'start_date' | 'due_date' | 'completed_at' | 'order_index' | 'board_column_id' | 'template_task_id' | 'color' | 'deleted_at' | 'created_by' | 'created_at' | 'updated_at'>>
      board_columns: Table<BoardColumnRow, Auto<BoardColumnRow, 'id' | 'color' | 'display_order' | 'created_at'>>
      milestones: Table<MilestoneRow, Auto<MilestoneRow, 'id' | 'phase_id' | 'description' | 'is_met' | 'met_at' | 'order_index' | 'created_at'>>
      meetings: Table<MeetingRow, Auto<MeetingRow, 'id' | 'duration_min' | 'modality' | 'location' | 'topics' | 'summary' | 'next_meeting_at' | 'created_by' | 'created_at' | 'updated_at'>>
      meeting_participants: Table<MeetingParticipantRow, Auto<MeetingParticipantRow, 'attended'>>
      meeting_agreements: Table<MeetingAgreementRow, Auto<MeetingAgreementRow, 'id' | 'task_id' | 'order_index'>>
      meeting_private_notes: Table<MeetingPrivateNoteRow, Auto<MeetingPrivateNoteRow, 'id' | 'created_at' | 'updated_at'>>
      comments: Table<CommentRow, Auto<CommentRow, 'id' | 'entity_id' | 'parent_comment_id' | 'mentions' | 'created_at' | 'updated_at' | 'deleted_at'>>
      notifications: Table<NotificationRow, Auto<NotificationRow, 'id' | 'work_id' | 'body' | 'link' | 'read_at' | 'created_at' | 'dedupe_key' | 'pushed_at'>>
      push_subscriptions: Table<PushSubscriptionRow, Auto<PushSubscriptionRow, 'id' | 'user_agent' | 'created_at' | 'last_ok_at'>>
      notification_prefs: Table<NotificationPrefsRow, Auto<NotificationPrefsRow, 'on_dates' | 'on_comments' | 'days_before' | 'updated_at'>>
      invitations: Table<InvitationRow, Auto<InvitationRow, 'id' | 'full_name' | 'intended_role' | 'status' | 'notes' | 'sent_at' | 'accepted_at' | 'accepted_user_id' | 'created_by' | 'created_at' | 'updated_at'>>
      documents: Table<DocumentRow, Auto<DocumentRow, 'id' | 'task_id' | 'document_type_id' | 'description' | 'created_by' | 'created_at' | 'updated_at' | 'deleted_at'>>
      document_versions: Table<DocumentVersionRow, Auto<DocumentVersionRow, 'id' | 'external_url' | 'storage_path' | 'author_id' | 'review_status' | 'submitted_at' | 'reviewed_at' | 'reviewer_id' | 'notes'>>
      work_phases: Table<WorkPhaseRow, Auto<WorkPhaseRow, 'id' | 'start_date' | 'end_date' | 'order_index'>>
      task_dependencies: Table<TaskDependencyRow, TaskDependencyRow>
      templates: Table<TemplateRow, Auto<TemplateRow, 'id' | 'work_type_id' | 'description' | 'is_active' | 'created_by' | 'created_at'>>
      template_tasks: Table<TemplateTaskRow, Auto<TemplateTaskRow, 'id' | 'description' | 'offset_days' | 'duration_days' | 'priority' | 'order_index' | 'parent_index' | 'assignee_role_id'>>
      template_files: Table<TemplateFileRow, Auto<TemplateFileRow, 'id' | 'template_task_id' | 'description' | 'storage_path' | 'external_url' | 'mime_type' | 'size_bytes' | 'created_by' | 'created_at'>>
      template_documents: Table<TemplateDocumentRow, Auto<TemplateDocumentRow, 'id' | 'document_type_id' | 'description' | 'is_required' | 'order_index' | 'created_by' | 'created_at'>>
      document_comments: Table<DocumentCommentRow, Auto<DocumentCommentRow, 'id' | 'work_id' | 'created_at'>>
      keepalive: Table<KeepaliveRow, Auto<KeepaliveRow, 'id' | 'label' | 'last_ping_at' | 'note' | 'created_at'>>
      // Solo de lectura para el cliente, y eso NO lo dice este tipo: la tabla no
      // tiene política de insert, update ni delete (0038). Si alguien escribe
      // aquí desde la aplicación, no falla la compilación: devuelve cero filas o
      // un error de privilegios.
      profile_access: Table<ProfileAccessRow, Auto<ProfileAccessRow, 'last_seen_at'>>
      // Igual que la anterior: de lectura para el cliente. Aquí la escribe un
      // disparador (0039), así que ni siquiera hay una función que llamar.
      work_history: Table<WorkHistoryRow, Auto<WorkHistoryRow, 'id' | 'old_value' | 'new_value' | 'changed_by' | 'changed_at'>>
      survey_responses: Table<SurveyResponseRow, Auto<SurveyResponseRow, 'id' | 'instrument' | 'comentario' | 'submitted_at'>>
    }
    Views: Record<string, never>
    Functions: {
      keepalive_ping: { Args: Record<string, never>; Returns: string }
      /**
       * Envoltura en `public` de `app.apply_template` (migración 0012):
       * PostgREST no expone el esquema `app`. Devuelve el número de tareas
       * creadas. No lleva `security definer`, así que las políticas de `tasks`
       * siguen decidiendo quién puede planificar.
       */
      /**
       * Cuentas que existen pero no pertenecen a ninguna organización
       * (migración 0013). Devuelve filas solo si quien llama administra alguna;
       * al resto, una lista vacía. Existe porque `profiles_select` —a
       * propósito— no deja ver a quien no comparte organización, y una cuenta
       * creada a mano no comparte ninguna con nadie.
       */
      pending_accounts: {
        Args: Record<string, never>
        Returns: { id: string; full_name: string; email: string; created_at: string }[]
      }
      apply_template: {
        Args: { p_work: string; p_template: string; p_start?: string | null }
        Returns: number
      }
      /**
       * Localiza a UNA persona por su correo exacto (migración 0016).
       *
       * `profiles_select` ya no deja ver a toda la organización, así que para
       * poder añadir a un codirector con el que no se ha coincidido nunca hace
       * falta esto. Exige igualdad de correo —sin comodines— y solo contesta a
       * quien puede añadir participantes en algún trabajo; al resto, lista
       * vacía. Devuelve 0 o 1 filas.
       */
      find_person_by_email: {
        Args: { p_email: string }
        Returns: { id: string; full_name: string; email: string; department: string | null }[]
      }
      /**
       * Muda una tarea de un trabajo a otro (migración 0031), con los puntos de
       * su lista y su hilo de comentarios, soltando lo que era del trabajo
       * viejo: la columna del tablero, el hito, las dependencias, los
       * documentos vinculados y los acuerdos de acta que la señalaban.
       *
       * Exige PLANIFICAR LOS DOS trabajos, y lo comprueba ella: es `security
       * definer`, así que esa comprobación es toda la seguridad que hay.
       */
      mover_tarea_de_trabajo: {
        Args: { p_tarea: string; p_destino: string }
        Returns: void
      }
      /**
       * Crea un trabajo CON SU DIRECCIÓN, de una vez (migración 0034).
       *
       * Son dos inserciones que tienen que ir juntas: `works_select` solo
       * enseña los trabajos de los que eres miembro, así que un trabajo sin
       * participantes es invisible para quien lo acaba de crear. Devuelve el id
       * del trabajo nuevo.
       *
       * Quien crea, dirige —salvo que administre el grupo, que entonces puede
       * poner a otra persona en `p_supervisor_id`—. El permiso lo da
       * `organization_members.can_create_works`, y la función lo comprueba por
       * dentro: es `security definer` y se salta RLS.
       */
      crear_trabajo: {
        Args: {
          p_organization_id: string
          p_title: string
          p_work_type_id: string
          p_status_id: string
          p_program_id?: string | null
          p_academic_year_id?: string | null
          p_research_line_id?: string | null
          p_start_date?: string | null
          p_expected_end_date?: string | null
          p_actual_end_date?: string | null
          p_defense_date?: string | null
          p_progress_override?: number | null
          p_description?: string | null
          p_objectives?: string | null
          p_hypothesis?: string | null
          p_methodology?: string | null
          p_keywords?: string[]
          p_supervisor_id?: string | null
          p_student_id?: string | null
        }
        Returns: string
      }
      /**
       * Apunta que quien llama acaba de abrir la aplicación (migración 0038).
       *
       * SIN PARÁMETROS, a propósito: lo único que puede escribir es «yo, ahora».
       * Un `p_user_id` sería la puerta de atrás de la política de lectura, y una
       * fecha dejaría elegir la respuesta a la pregunta que se le hace a uno.
       * Como mucho escribe una vez cada diez minutos por persona.
       */
      registrar_acceso: { Args: Record<string, never>; Returns: void }
      /**
       * ¿Puedo contestar la encuesta de este trabajo con este papel? (`0041`)
       *
       * Lo pregunta la pantalla ANTES de pintar el formulario, y la respuesta
       * la da la misma función que usa la política de `insert`: si la pantalla
       * decidiera por su cuenta —«es mi trabajo y está cerrado»— acabaría
       * enseñando un cuestionario de dieciséis ítems que al enviarse rebota.
       */
      puedo_contestar_la_encuesta: { Args: { work: string; rol: string }; Returns: boolean }
      /**
       * Con qué papel le toca contestar la encuesta de este trabajo, o `null`
       * si no le toca (`0041`). Una sola llamada en lugar de preguntar dos
       * veces, que es lo que haría la ficha de cada trabajo cerrado.
       */
      mi_papel_en_la_encuesta: { Args: { work: string }; Returns: string | null }
      /**
       * Resumen AGREGADO de la encuesta (`0042`). Cifras y nunca filas: de
       * aquí no sale una respuesta individual ni un comentario. Cero filas
       * para quien no administra.
       */
      resumen_de_la_encuesta: {
        Args: Record<string, never>
        Returns: {
          papel: 'STUDENT' | 'SUPERVISOR'
          elegibles: number
          contestadas: number
          sus_medio: number | null
          sus_desv: number | null
          util_media: number | null
          seguimiento: number | null
          plazos: number | null
          comunicacion: number | null
          autonomia: number | null
          recomendaria: number | null
        }[]
      }

      /**
       * El aviso de prueba que recorre la cadena entera (migracion 0043).
       *
       * `Record<string, never>` NO ES PEREZA: la funcion no acepta argumentos y
       * ahi esta toda su seguridad. El destinatario se calcula dentro con
       * `app.uid()`, asi que no hay nada que falsificar en la llamada, y por eso
       * puede existir sin abrir `notifications` a INSERT. Si algun dia aparece
       * aqui un `p_user_id`, es que alguien ha convertido un boton de
       * diagnostico en un generador de avisos para el buzon de otro.
       *
       * Devuelve cuantos ha creado: 0 si ya habia uno de este mismo minuto.
       */
      aviso_de_prueba: {
        Args: Record<string, never>
        Returns: number
      }
    }
    Enums: Record<string, never>
    CompositeTypes: Record<string, never>
  }
}
