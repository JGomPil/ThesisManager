-- =============================================================================
-- INSTALACIÓN COMPLETA DE THESIS MANAGER
--
-- Fichero generado: no se edita a mano. Se regenera con
--   ./scripts/build-install-sql.sh
--
-- Contiene, en orden: las migraciones y los catálogos iniciales.
-- NO contiene los datos de demostración (están en seed/0002_demo_data.sql).
--
-- CÓMO USARLO
--   1. Panel de Supabase → SQL Editor → New query
--   2. Pegar TODO este fichero
--   3. Run
-- =============================================================================



-- #############################################################################
-- ### supabase/migrations/0001_foundation_and_catalogs.sql
-- #############################################################################

-- =============================================================================
-- 0001_foundation_and_catalogs.sql
-- Thesis Manager · Fase 0 (PROPUESTA — no aplicar hasta aprobación)
--
-- Organización, perfiles y CATÁLOGOS CONFIGURABLES.
-- Los tipos de trabajo (TFG / TFM / Tesis / Academia de Alumnos Internos / futuros)
-- son FILAS de `work_types`, no valores de un ENUM: pueden crearse desde la
-- interfaz de administración sin migración ni despliegue.
-- =============================================================================

create extension if not exists "pgcrypto";

-- Esquema para las funciones auxiliares de autorización.
create schema if not exists app;

-- -----------------------------------------------------------------------------
-- Utilidad: updated_at
-- -----------------------------------------------------------------------------
create or replace function app.set_updated_at()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- -----------------------------------------------------------------------------
-- Organización y grupos
-- -----------------------------------------------------------------------------
create table organizations (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  slug        text not null unique,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table research_groups (
  id              uuid primary key default gen_random_uuid(),
  organization_id uuid not null references organizations(id) on delete cascade,
  name            text not null,
  acronym         text,
  is_active       boolean not null default true,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  unique (organization_id, name)
);

-- Perfil: identidad ÚNICA por persona. 1:1 con auth.users.
create table profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  full_name   text not null,
  email       text not null,
  avatar_url  text,
  department  text,
  position    text,
  orcid       text,
  bio         text,
  is_active   boolean not null default true,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

-- Permisos ADMINISTRATIVOS. Independientes de las relaciones académicas.
create table organization_members (
  id              uuid primary key default gen_random_uuid(),
  organization_id uuid not null references organizations(id) on delete cascade,
  user_id         uuid not null references profiles(id) on delete cascade,
  role            text not null check (role in ('OWNER','ADMIN','MEMBER')),
  is_active       boolean not null default true,
  created_at      timestamptz not null default now(),
  unique (organization_id, user_id)
);
create index on organization_members (user_id, is_active);

create table research_group_members (
  id                uuid primary key default gen_random_uuid(),
  research_group_id uuid not null references research_groups(id) on delete cascade,
  user_id           uuid not null references profiles(id) on delete cascade,
  is_active         boolean not null default true,
  created_at        timestamptz not null default now(),
  unique (research_group_id, user_id)
);

-- -----------------------------------------------------------------------------
-- CATÁLOGOS
-- -----------------------------------------------------------------------------

create table academic_levels (
  code          text primary key,          -- GRADO | MASTER | DOCTORADO | OTRO
  name          text not null,
  display_order int  not null default 0
);

create table academic_years (
  id              uuid primary key default gen_random_uuid(),
  organization_id uuid not null references organizations(id) on delete cascade,
  code            text not null,           -- '2025/2026'
  start_date      date not null,
  end_date        date not null,
  is_current      boolean not null default false,
  unique (organization_id, code),
  check (end_date > start_date)
);
-- Un único curso marcado como actual por organización.
create unique index academic_years_one_current
  on academic_years (organization_id) where is_current;

-- Titulaciones y programas de doctorado. NULLABLE en academic_works:
-- hay tipos de trabajo (p. ej. ACADEMIA) que no cuelgan de una titulación.
create table programs (
  id              uuid primary key default gen_random_uuid(),
  organization_id uuid not null references organizations(id) on delete cascade,
  code            text not null,
  name            text not null,
  academic_level  text references academic_levels(code),
  is_active       boolean not null default true,
  unique (organization_id, code)
);

create table research_lines (
  id                uuid primary key default gen_random_uuid(),
  organization_id   uuid not null references organizations(id) on delete cascade,
  research_group_id uuid references research_groups(id) on delete set null,
  name              text not null,
  description       text,
  is_active         boolean not null default true,
  unique (organization_id, name)
);

-- =============================================================================
-- work_types · EL CATÁLOGO CLAVE
-- Añadir un tipo nuevo = INSERT desde la UI de administración.
-- =============================================================================
create table work_types (
  id                       uuid primary key default gen_random_uuid(),
  organization_id          uuid references organizations(id) on delete cascade, -- NULL = global
  code                     text not null,
  name                     text not null,
  short_name               text not null,
  academic_level           text references academic_levels(code),
  color                    text not null default 'slate',
  icon                     text,
  display_order            int  not null default 0,
  is_active                boolean not null default true,

  -- Reglas declarativas por tipo. Evitan `if (tipo === 'TFG')` en el código.
  default_duration_months  int,
  requires_defense         boolean not null default true,
  requires_deposit         boolean not null default true,
  requires_program         boolean not null default true,
  allows_multiple_students boolean not null default false,
  max_supervisors          int,
  counts_toward_workload   boolean not null default true,
  default_template_id      uuid,          -- FK añadida en 0002 (templates aún no existe)

  notes                    text,
  created_by               uuid references profiles(id),
  created_at               timestamptz not null default now(),
  updated_at               timestamptz not null default now(),
  check (default_duration_months is null or default_duration_months between 1 and 120),
  check (max_supervisors is null or max_supervisors >= 1)
);
-- `code` único por organización, y único entre los globales.
create unique index work_types_code_org  on work_types (organization_id, upper(code))
  where organization_id is not null;
create unique index work_types_code_glob on work_types (upper(code))
  where organization_id is null;

create trigger work_types_updated_at before update on work_types
  for each row execute function app.set_updated_at();

-- -----------------------------------------------------------------------------
-- Estados del trabajo + ciclo de vida OPCIONAL por tipo
-- -----------------------------------------------------------------------------
create table work_statuses (
  id            uuid primary key default gen_random_uuid(),
  code          text not null unique,
  name          text not null,
  color         text not null default 'slate',
  display_order int  not null default 0,
  is_terminal   boolean not null default false,
  is_active     boolean not null default true
);

-- Si un work_type NO tiene filas aquí, le aplican TODOS los estados activos.
-- Si las tiene, solo esos. Permite que ACADEMIA no pase por depósito ni defensa.
create table work_type_statuses (
  work_type_id  uuid not null references work_types(id) on delete cascade,
  status_id     uuid not null references work_statuses(id) on delete cascade,
  display_order int  not null default 0,
  primary key (work_type_id, status_id)
);

-- -----------------------------------------------------------------------------
-- Funciones académicas. Las políticas RLS leen los FLAGS, nunca el `code`:
-- así se puede añadir un rol nuevo sin reescribir seguridad.
-- -----------------------------------------------------------------------------
create table work_roles (
  id                       uuid primary key default gen_random_uuid(),
  code                     text not null unique,
  name                     text not null,
  is_student               boolean not null default false,
  is_supervisory           boolean not null default false,
  can_manage_plan          boolean not null default false,
  can_see_private_notes    boolean not null default false,
  can_validate_deliverables boolean not null default false,
  can_manage_members       boolean not null default false,
  display_order            int  not null default 0,
  is_active                boolean not null default true,
  check (not (is_student and is_supervisory))
);

create table document_types (
  id              uuid primary key default gen_random_uuid(),
  organization_id uuid references organizations(id) on delete cascade,
  code            text not null,
  name            text not null,
  display_order   int  not null default 0,
  is_active       boolean not null default true
);
create unique index document_types_code on document_types (coalesce(organization_id, '00000000-0000-0000-0000-000000000000'::uuid), upper(code));

-- -----------------------------------------------------------------------------
-- Ajustes
-- -----------------------------------------------------------------------------
create table system_settings (
  id              uuid primary key default gen_random_uuid(),
  organization_id uuid not null references organizations(id) on delete cascade,
  key             text not null,
  value           jsonb not null default '{}'::jsonb,
  updated_at      timestamptz not null default now(),
  unique (organization_id, key)
);

-- -----------------------------------------------------------------------------
-- Alta de perfil al crear el usuario en auth.
-- NO crea organization_members: la pertenencia es un acto administrativo
-- explícito. Sin esa fila, el usuario entra y no ve nada.
-- -----------------------------------------------------------------------------
create or replace function app.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.profiles (id, full_name, email)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name', split_part(new.email, '@', 1)),
    new.email
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function app.handle_new_user();


-- #############################################################################
-- ### supabase/migrations/0002_academic_core.sql
-- #############################################################################

-- =============================================================================
-- 0002_academic_core.sql
-- Trabajos académicos, relaciones usuario↔trabajo, planificación, reuniones,
-- documentos, comunicación y plantillas.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- academic_works
-- Sin student_id ni supervisor_id: TODA participación vive en work_members.
-- -----------------------------------------------------------------------------
create table academic_works (
  id                  uuid primary key default gen_random_uuid(),
  organization_id     uuid not null references organizations(id) on delete cascade,
  research_group_id   uuid references research_groups(id) on delete set null,
  work_type_id        uuid not null references work_types(id) on delete restrict,
  status_id           uuid not null references work_statuses(id) on delete restrict,
  program_id          uuid references programs(id) on delete set null,
  academic_year_id    uuid references academic_years(id) on delete set null,
  research_line_id    uuid references research_lines(id) on delete set null,

  title               text not null,
  description         text,
  objectives          text,
  hypothesis          text,
  methodology         text,
  keywords            text[] not null default '{}',
  notes               text,

  start_date          date,
  expected_end_date   date,
  actual_end_date     date,
  defense_date        date,

  -- Progreso académico REAL, a juicio del supervisor. Distinto del % de tareas
  -- completadas, que se calcula y se muestra aparte. Nunca se confunden.
  progress_override   smallint check (progress_override between 0 and 100),

  is_archived         boolean not null default false,
  created_by          uuid references profiles(id),
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  deleted_at          timestamptz,
  check (expected_end_date is null or start_date is null or expected_end_date >= start_date)
);
create index on academic_works (organization_id) where deleted_at is null;
create index on academic_works (work_type_id);
create index on academic_works (status_id);
create index on academic_works (academic_year_id);

create trigger academic_works_updated_at before update on academic_works
  for each row execute function app.set_updated_at();

-- -----------------------------------------------------------------------------
-- work_members · roles NO excluyentes, por trabajo
-- Una persona puede tener varias filas en el mismo trabajo (p. ej. codirector
-- y colaborador): los permisos se resuelven como UNIÓN de capacidades.
-- -----------------------------------------------------------------------------
create table work_members (
  id            uuid primary key default gen_random_uuid(),
  work_id       uuid not null references academic_works(id) on delete cascade,
  user_id       uuid not null references profiles(id) on delete restrict,
  work_role_id  uuid not null references work_roles(id) on delete restrict,
  is_primary    boolean not null default false,
  permissions   jsonb   not null default '{}'::jsonb,   -- excepciones puntuales
  start_date    date,
  end_date      date,
  status        text not null default 'ACTIVE' check (status in ('ACTIVE','INACTIVE')),
  created_by    uuid references profiles(id),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (work_id, user_id, work_role_id),
  check (end_date is null or start_date is null or end_date >= start_date)
);
-- Un solo "principal" por función y trabajo (un supervisor principal, etc.).
create unique index work_members_one_primary
  on work_members (work_id, work_role_id) where is_primary;
-- Índices que sostienen el rendimiento de RLS.
create index on work_members (user_id, status);
create index on work_members (work_id, status);

create trigger work_members_updated_at before update on work_members
  for each row execute function app.set_updated_at();

-- -----------------------------------------------------------------------------
-- Fases e hitos
-- -----------------------------------------------------------------------------
create table work_phases (
  id          uuid primary key default gen_random_uuid(),
  work_id     uuid not null references academic_works(id) on delete cascade,
  name        text not null,
  start_date  date,
  end_date    date,
  order_index int  not null default 0
);
create index on work_phases (work_id);

create table milestones (
  id          uuid primary key default gen_random_uuid(),
  work_id     uuid not null references academic_works(id) on delete cascade,
  phase_id    uuid references work_phases(id) on delete set null,
  name        text not null,
  description text,
  due_date    date not null,
  is_met      boolean not null default false,
  met_at      timestamptz,
  order_index int  not null default 0,
  created_at  timestamptz not null default now()
);
create index on milestones (work_id, due_date);

-- -----------------------------------------------------------------------------
-- Tareas
-- task_statuses / task_priorities van como CHECK y no como catálogo: el prompt
-- los fija, son estables, y dos JOIN más penalizarían la vista Kanban.
-- -----------------------------------------------------------------------------
create table tasks (
  id              uuid primary key default gen_random_uuid(),
  work_id         uuid not null references academic_works(id) on delete cascade,
  parent_task_id  uuid references tasks(id) on delete cascade,
  milestone_id    uuid references milestones(id) on delete set null,
  title           text not null,
  description     text,
  assignee_id     uuid references profiles(id) on delete set null,
  status          text not null default 'PENDIENTE'
                    check (status in ('PENDIENTE','EN_CURSO','BLOQUEADA','EN_REVISION','COMPLETADA')),
  priority        text not null default 'MEDIA'
                    check (priority in ('BAJA','MEDIA','ALTA','URGENTE')),
  start_date      date,
  due_date        date,
  completed_at    timestamptz,
  order_index     int  not null default 0,
  created_by      uuid references profiles(id),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  check (due_date is null or start_date is null or due_date >= start_date)
);
create index on tasks (work_id, status);
create index on tasks (assignee_id, status);
create index on tasks (due_date) where status <> 'COMPLETADA';

create trigger tasks_updated_at before update on tasks
  for each row execute function app.set_updated_at();

create table task_dependencies (
  task_id            uuid not null references tasks(id) on delete cascade,
  depends_on_task_id uuid not null references tasks(id) on delete cascade,
  primary key (task_id, depends_on_task_id),
  check (task_id <> depends_on_task_id)   -- los ciclos se validan en aplicación
);

-- -----------------------------------------------------------------------------
-- Reuniones
-- -----------------------------------------------------------------------------
create table meetings (
  id            uuid primary key default gen_random_uuid(),
  work_id       uuid not null references academic_works(id) on delete cascade,
  title         text not null,
  scheduled_at  timestamptz not null,
  duration_min  int,
  modality      text not null default 'PRESENCIAL'
                  check (modality in ('PRESENCIAL','ONLINE','HIBRIDA')),
  location      text,
  topics        text,
  summary       text,          -- acta COMPARTIDA con el estudiante
  next_meeting_at timestamptz,
  created_by    uuid references profiles(id),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create index on meetings (work_id, scheduled_at desc);

create table meeting_participants (
  meeting_id  uuid not null references meetings(id) on delete cascade,
  user_id     uuid not null references profiles(id) on delete cascade,
  attended    boolean,
  primary key (meeting_id, user_id)
);

create table meeting_agreements (
  id          uuid primary key default gen_random_uuid(),
  meeting_id  uuid not null references meetings(id) on delete cascade,
  work_id     uuid not null references academic_works(id) on delete cascade, -- desnormalizado para RLS
  description text not null,
  task_id     uuid references tasks(id) on delete set null,  -- tarea derivada
  order_index int not null default 0
);
create index on meeting_agreements (work_id);

-- TABLA APARTE, no columna de `meetings`: así RLS la protege por sí misma y
-- es imposible que se filtre en un SELECT * del acta.
create table meeting_private_notes (
  id          uuid primary key default gen_random_uuid(),
  meeting_id  uuid not null references meetings(id) on delete cascade,
  work_id     uuid not null references academic_works(id) on delete cascade,
  author_id   uuid not null references profiles(id) on delete cascade,
  content     text not null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index on meeting_private_notes (work_id);

-- -----------------------------------------------------------------------------
-- Documentos. Se prioriza enlazar a Drive/OneDrive institucional (external_url)
-- sobre subir a Supabase Storage (storage_path), por límites del plan Free.
-- -----------------------------------------------------------------------------
create table documents (
  id               uuid primary key default gen_random_uuid(),
  work_id          uuid not null references academic_works(id) on delete cascade,
  document_type_id uuid references document_types(id) on delete set null,
  name             text not null,
  description      text,
  created_by       uuid references profiles(id),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  deleted_at       timestamptz
);
create index on documents (work_id) where deleted_at is null;

create table document_versions (
  id            uuid primary key default gen_random_uuid(),
  document_id   uuid not null references documents(id) on delete cascade,
  work_id       uuid not null references academic_works(id) on delete cascade,
  version_label text not null,
  external_url  text,
  storage_path  text,
  author_id     uuid references profiles(id) on delete set null,
  review_status text not null default 'ENTREGADO'
                  check (review_status in ('BORRADOR','ENTREGADO','EN_REVISION','REVISADO','APROBADO','RECHAZADO')),
  submitted_at  timestamptz not null default now(),
  reviewed_at   timestamptz,
  reviewer_id   uuid references profiles(id) on delete set null,
  notes         text,
  check (external_url is not null or storage_path is not null)
);
create index on document_versions (document_id, submitted_at desc);
create index on document_versions (work_id);

create table document_comments (
  id          uuid primary key default gen_random_uuid(),
  version_id  uuid not null references document_versions(id) on delete cascade,
  work_id     uuid not null references academic_works(id) on delete cascade,
  author_id   uuid not null references profiles(id) on delete cascade,
  content     text not null,
  created_at  timestamptz not null default now()
);
create index on document_comments (work_id);

-- -----------------------------------------------------------------------------
-- Comunicación. `work_id` siempre presente: permite UNA política RLS eficiente
-- para todos los comentarios, sea cual sea la entidad comentada.
-- -----------------------------------------------------------------------------
create table comments (
  id                uuid primary key default gen_random_uuid(),
  work_id           uuid not null references academic_works(id) on delete cascade,
  entity_type       text not null check (entity_type in ('WORK','TASK','DOCUMENT','MEETING')),
  entity_id         uuid,
  parent_comment_id uuid references comments(id) on delete cascade,
  author_id         uuid not null references profiles(id) on delete cascade,
  content           text not null,
  mentions          uuid[] not null default '{}',
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  deleted_at        timestamptz
);
create index on comments (work_id, created_at desc);
create index on comments (entity_type, entity_id);

create table notifications (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references profiles(id) on delete cascade,
  work_id     uuid references academic_works(id) on delete cascade,
  type        text not null,
  title       text not null,
  body        text,
  link        text,
  read_at     timestamptz,
  created_at  timestamptz not null default now()
);
create index on notifications (user_id, read_at, created_at desc);

create table activity_logs (
  id          uuid primary key default gen_random_uuid(),
  work_id     uuid references academic_works(id) on delete cascade,
  actor_id    uuid references profiles(id) on delete set null,
  action      text not null,
  entity_type text not null,
  entity_id   uuid,
  diff        jsonb,
  created_at  timestamptz not null default now()
);
create index on activity_logs (work_id, created_at desc);
create index on activity_logs (created_at);   -- purga a 24 meses

-- -----------------------------------------------------------------------------
-- Plantillas de planificación POR TIPO DE TRABAJO
-- -----------------------------------------------------------------------------
create table templates (
  id              uuid primary key default gen_random_uuid(),
  organization_id uuid not null references organizations(id) on delete cascade,
  work_type_id    uuid references work_types(id) on delete cascade,
  name            text not null,
  description     text,
  is_active       boolean not null default true,
  created_by      uuid references profiles(id),
  created_at      timestamptz not null default now()
);
create index on templates (work_type_id);

create table template_tasks (
  id            uuid primary key default gen_random_uuid(),
  template_id   uuid not null references templates(id) on delete cascade,
  title         text not null,
  description   text,
  offset_days   int  not null default 0,     -- desde el inicio del trabajo
  duration_days int  not null default 7,
  priority      text not null default 'MEDIA'
                  check (priority in ('BAJA','MEDIA','ALTA','URGENTE')),
  order_index   int  not null default 0,
  parent_index  int                           -- jerarquía dentro de la plantilla
);
create index on template_tasks (template_id, order_index);

-- FK diferida de 0001: ya existe `templates`.
alter table work_types
  add constraint work_types_default_template_fk
  foreign key (default_template_id) references templates(id) on delete set null;


-- #############################################################################
-- ### supabase/migrations/0003_rls_policies.sql
-- #############################################################################

-- =============================================================================
-- 0003_rls_policies.sql
-- Funciones auxiliares de autorización + Row Level Security.
--
-- El repositorio es PÚBLICO y la clave `anon` es pública por diseño: estas
-- políticas son la ÚNICA frontera de seguridad del sistema.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Funciones auxiliares.
-- SECURITY DEFINER por dos razones, no por comodidad:
--   1) Rompen la recursión infinita de una política sobre work_members que
--      necesita consultar work_members.
--   2) STABLE ⇒ el planificador las evalúa una vez por consulta, no por fila.
-- search_path fijado para que no puedan ser secuestradas.
-- -----------------------------------------------------------------------------

create or replace function app.uid()
returns uuid language sql stable
set search_path = public, pg_temp
as $$ select auth.uid() $$;

create or replace function app.is_org_admin(org uuid)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from organization_members m
    where m.user_id = auth.uid()
      and m.organization_id = org
      and m.is_active
      and m.role in ('OWNER','ADMIN')
  );
$$;

-- ¿Es administrador de la organización a la que pertenece ESTE trabajo?
create or replace function app.is_admin_of_work(work uuid)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from academic_works w
    join organization_members m on m.organization_id = w.organization_id
    where w.id = work
      and m.user_id = auth.uid()
      and m.is_active
      and m.role in ('OWNER','ADMIN')
  );
$$;

create or replace function app.is_work_member(work uuid)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from work_members wm
    where wm.work_id = work
      and wm.user_id = auth.uid()
      and wm.status = 'ACTIVE'
      and (wm.end_date is null or wm.end_date >= current_date)
  ) or app.is_admin_of_work(work);
$$;

create or replace function app.is_work_supervisor(work uuid)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from work_members wm
    join work_roles r on r.id = wm.work_role_id
    where wm.work_id = work
      and wm.user_id = auth.uid()
      and wm.status = 'ACTIVE'
      and (wm.end_date is null or wm.end_date >= current_date)
      and r.is_supervisory
  );
$$;

-- Unión de capacidades de todas las filas activas (§4 de SECURITY.md),
-- con work_members.permissions como última palabra.
create or replace function app.has_work_capability(work uuid, cap text)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select coalesce(
    bool_or(
      coalesce(
        (wm.permissions ->> cap)::boolean,          -- excepción explícita
        case cap
          when 'can_manage_plan'           then r.can_manage_plan
          when 'can_see_private_notes'     then r.can_see_private_notes
          when 'can_validate_deliverables' then r.can_validate_deliverables
          when 'can_manage_members'        then r.can_manage_members
          else false
        end
      )
    ), false)
  from work_members wm
  join work_roles r on r.id = wm.work_role_id
  where wm.work_id = work
    and wm.user_id = auth.uid()
    and wm.status = 'ACTIVE'
    and (wm.end_date is null or wm.end_date >= current_date);
$$;

create or replace function app.can_manage_plan(work uuid)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select app.has_work_capability(work, 'can_manage_plan') or app.is_admin_of_work(work);
$$;

-- Regla de protección del estudiante: si alguna función activa del usuario en
-- este trabajo es de estudiante, NUNCA ve las notas privadas, aunque otra de
-- sus funciones lo permitiera. Caso real: el doctorando que dirige TFG.
create or replace function app.can_see_private_notes(work uuid)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select case
    when exists (
      select 1 from work_members wm
      join work_roles r on r.id = wm.work_role_id
      where wm.work_id = work and wm.user_id = auth.uid()
        and wm.status = 'ACTIVE' and r.is_student
    ) then false
    else app.has_work_capability(work, 'can_see_private_notes') or app.is_admin_of_work(work)
  end;
$$;

-- Conjunto de trabajos accesibles: propios + todos los de la organización
-- donde el usuario sea administrador.
create or replace function app.accessible_work_ids()
returns setof uuid language sql stable security definer
set search_path = public, pg_temp
as $$
  select wm.work_id
  from work_members wm
  where wm.user_id = auth.uid()
    and wm.status = 'ACTIVE'
    and (wm.end_date is null or wm.end_date >= current_date)
  union
  select w.id
  from academic_works w
  join organization_members m
    on m.organization_id = w.organization_id
   and m.user_id = auth.uid()
   and m.is_active
   and m.role in ('OWNER','ADMIN');
$$;

create or replace function app.shares_organization(target uuid)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from organization_members a
    join organization_members b on b.organization_id = a.organization_id
    where a.user_id = auth.uid() and a.is_active
      and b.user_id = target and b.is_active
  );
$$;

create or replace function app.my_org_ids()
returns setof uuid language sql stable security definer
set search_path = public, pg_temp
as $$
  select organization_id from organization_members
  where user_id = auth.uid() and is_active;
$$;

revoke all on function app.has_work_capability(uuid, text) from public;

-- =============================================================================
-- RLS: activado en TODAS las tablas. Una tabla sin RLS en Supabase es pública.
-- =============================================================================
do $$
declare t text;
begin
  for t in
    select tablename from pg_tables
    where schemaname = 'public'
  loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

-- -----------------------------------------------------------------------------
-- Perfiles y organización
-- -----------------------------------------------------------------------------
create policy profiles_select on profiles for select to authenticated
  using (id = app.uid() or app.shares_organization(id));
create policy profiles_update_self on profiles for update to authenticated
  using (id = app.uid()) with check (id = app.uid());

create policy orgs_select on organizations for select to authenticated
  using (id in (select app.my_org_ids()));

create policy org_members_select on organization_members for select to authenticated
  using (organization_id in (select app.my_org_ids()));
create policy org_members_write on organization_members for all to authenticated
  using (app.is_org_admin(organization_id)) with check (app.is_org_admin(organization_id));

create policy groups_select on research_groups for select to authenticated
  using (organization_id in (select app.my_org_ids()));
create policy groups_write on research_groups for all to authenticated
  using (app.is_org_admin(organization_id)) with check (app.is_org_admin(organization_id));

create policy group_members_select on research_group_members for select to authenticated
  using (exists (select 1 from research_groups g
                 where g.id = research_group_id
                   and g.organization_id in (select app.my_org_ids())));

-- -----------------------------------------------------------------------------
-- CATÁLOGOS: lectura para cualquier autenticado de la organización
-- (y de los catálogos globales); escritura SOLO administradores.
-- Así un admin crea "Academia de Alumnos Internos" desde la interfaz.
-- -----------------------------------------------------------------------------
create policy levels_select on academic_levels for select to authenticated using (true);

create policy work_types_select on work_types for select to authenticated
  using (organization_id is null or organization_id in (select app.my_org_ids()));
create policy work_types_write on work_types for all to authenticated
  using (organization_id is not null and app.is_org_admin(organization_id))
  with check (organization_id is not null and app.is_org_admin(organization_id));

create policy work_statuses_select on work_statuses for select to authenticated using (true);
create policy work_type_statuses_select on work_type_statuses for select to authenticated using (true);
create policy work_roles_select on work_roles for select to authenticated using (true);

create policy years_select on academic_years for select to authenticated
  using (organization_id in (select app.my_org_ids()));
create policy years_write on academic_years for all to authenticated
  using (app.is_org_admin(organization_id)) with check (app.is_org_admin(organization_id));

create policy programs_select on programs for select to authenticated
  using (organization_id in (select app.my_org_ids()));
create policy programs_write on programs for all to authenticated
  using (app.is_org_admin(organization_id)) with check (app.is_org_admin(organization_id));

create policy lines_select on research_lines for select to authenticated
  using (organization_id in (select app.my_org_ids()));
create policy lines_write on research_lines for all to authenticated
  using (app.is_org_admin(organization_id)) with check (app.is_org_admin(organization_id));

create policy doctypes_select on document_types for select to authenticated
  using (organization_id is null or organization_id in (select app.my_org_ids()));

create policy settings_select on system_settings for select to authenticated
  using (organization_id in (select app.my_org_ids()));
create policy settings_write on system_settings for all to authenticated
  using (app.is_org_admin(organization_id)) with check (app.is_org_admin(organization_id));

-- -----------------------------------------------------------------------------
-- Trabajos y participación
-- -----------------------------------------------------------------------------
-- El término `app.is_org_admin(organization_id)` no es redundante con
-- accessible_work_ids(): esa función es STABLE y ve el snapshot del inicio de
-- la sentencia, por lo que en un INSERT ... RETURNING (lo que hace por defecto
-- supabase-js con .insert().select()) la fila nueva todavía no aparece en ella
-- y la política de SELECT fallaría. Al comprobar `organization_id` de la propia
-- fila, la condición no depende del snapshot. De paso evita el auto-JOIN para
-- los administradores.
create policy works_select on academic_works for select to authenticated
  using (
    deleted_at is null
    and (app.is_org_admin(organization_id) or id in (select app.accessible_work_ids()))
  );
create policy works_insert on academic_works for insert to authenticated
  with check (app.is_org_admin(organization_id));
create policy works_update on academic_works for update to authenticated
  using (app.is_org_admin(organization_id) or app.is_work_supervisor(id))
  with check (app.is_org_admin(organization_id) or app.is_work_supervisor(id));
create policy works_delete on academic_works for delete to authenticated
  using (app.is_org_admin(organization_id));

create policy wm_select on work_members for select to authenticated
  using (work_id in (select app.accessible_work_ids()));
create policy wm_write on work_members for all to authenticated
  using (app.is_admin_of_work(work_id) or app.has_work_capability(work_id, 'can_manage_members'))
  with check (app.is_admin_of_work(work_id) or app.has_work_capability(work_id, 'can_manage_members'));

-- -----------------------------------------------------------------------------
-- Planificación
-- -----------------------------------------------------------------------------
create policy phases_select on work_phases for select to authenticated
  using (work_id in (select app.accessible_work_ids()));
create policy phases_write on work_phases for all to authenticated
  using (app.can_manage_plan(work_id)) with check (app.can_manage_plan(work_id));

create policy milestones_select on milestones for select to authenticated
  using (work_id in (select app.accessible_work_ids()));
create policy milestones_write on milestones for all to authenticated
  using (app.can_manage_plan(work_id)) with check (app.can_manage_plan(work_id));

create policy tasks_select on tasks for select to authenticated
  using (work_id in (select app.accessible_work_ids()));
create policy tasks_insert on tasks for insert to authenticated
  with check (app.can_manage_plan(work_id));
create policy tasks_delete on tasks for delete to authenticated
  using (app.can_manage_plan(work_id));
-- El estudiante puede actualizar SU tarea; el trigger de abajo limita a qué
-- columnas. RLS decide SI se puede tocar la fila, no QUÉ columnas.
create policy tasks_update on tasks for update to authenticated
  using (app.can_manage_plan(work_id) or assignee_id = app.uid())
  with check (app.can_manage_plan(work_id) or assignee_id = app.uid());

create or replace function app.enforce_task_update_scope()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if app.can_manage_plan(new.work_id) then
    return new;
  end if;
  -- Sin can_manage_plan solo se permite mover el estado (y su marca temporal).
  if (new.title, new.description, new.assignee_id, new.priority, new.start_date,
      new.due_date, new.work_id, new.parent_task_id, new.milestone_id, new.order_index)
     is distinct from
     (old.title, old.description, old.assignee_id, old.priority, old.start_date,
      old.due_date, old.work_id, old.parent_task_id, old.milestone_id, old.order_index)
  then
    raise exception 'Solo puede actualizarse el estado de la tarea';
  end if;
  return new;
end;
$$;

create trigger tasks_update_scope before update on tasks
  for each row execute function app.enforce_task_update_scope();

create policy taskdeps_select on task_dependencies for select to authenticated
  using (exists (select 1 from tasks t where t.id = task_id
                 and t.work_id in (select app.accessible_work_ids())));
create policy taskdeps_write on task_dependencies for all to authenticated
  using (exists (select 1 from tasks t where t.id = task_id and app.can_manage_plan(t.work_id)))
  with check (exists (select 1 from tasks t where t.id = task_id and app.can_manage_plan(t.work_id)));

-- -----------------------------------------------------------------------------
-- Reuniones. El acta compartida la ve el estudiante; las notas privadas, no.
-- -----------------------------------------------------------------------------
create policy meetings_select on meetings for select to authenticated
  using (work_id in (select app.accessible_work_ids()));
create policy meetings_write on meetings for all to authenticated
  using (app.is_work_supervisor(work_id) or app.is_admin_of_work(work_id))
  with check (app.is_work_supervisor(work_id) or app.is_admin_of_work(work_id));

create policy mparts_select on meeting_participants for select to authenticated
  using (exists (select 1 from meetings m where m.id = meeting_id
                 and m.work_id in (select app.accessible_work_ids())));
create policy mparts_write on meeting_participants for all to authenticated
  using (exists (select 1 from meetings m where m.id = meeting_id and app.is_work_supervisor(m.work_id)))
  with check (exists (select 1 from meetings m where m.id = meeting_id and app.is_work_supervisor(m.work_id)));

create policy agreements_select on meeting_agreements for select to authenticated
  using (work_id in (select app.accessible_work_ids()));
create policy agreements_write on meeting_agreements for all to authenticated
  using (app.is_work_supervisor(work_id)) with check (app.is_work_supervisor(work_id));

-- LA política crítica del sistema.
create policy private_notes_select on meeting_private_notes for select to authenticated
  using (app.can_see_private_notes(work_id));
create policy private_notes_write on meeting_private_notes for all to authenticated
  using (app.can_see_private_notes(work_id) and author_id = app.uid())
  with check (app.can_see_private_notes(work_id) and author_id = app.uid());

-- -----------------------------------------------------------------------------
-- Documentos
-- -----------------------------------------------------------------------------
create policy docs_select on documents for select to authenticated
  using (deleted_at is null and work_id in (select app.accessible_work_ids()));
create policy docs_write on documents for all to authenticated
  using (app.is_work_member(work_id)) with check (app.is_work_member(work_id));

create policy versions_select on document_versions for select to authenticated
  using (work_id in (select app.accessible_work_ids()));
create policy versions_insert on document_versions for insert to authenticated
  with check (app.is_work_member(work_id) and author_id = app.uid());
-- Cambiar el estado de revisión es acto de supervisión.
create policy versions_update on document_versions for update to authenticated
  using (app.has_work_capability(work_id, 'can_validate_deliverables') or app.is_admin_of_work(work_id))
  with check (app.has_work_capability(work_id, 'can_validate_deliverables') or app.is_admin_of_work(work_id));

create policy doccomments_select on document_comments for select to authenticated
  using (work_id in (select app.accessible_work_ids()));
create policy doccomments_insert on document_comments for insert to authenticated
  with check (app.is_work_member(work_id) and author_id = app.uid());
create policy doccomments_modify on document_comments for update to authenticated
  using (author_id = app.uid()) with check (author_id = app.uid());
create policy doccomments_delete on document_comments for delete to authenticated
  using (author_id = app.uid());

-- -----------------------------------------------------------------------------
-- Comunicación
-- -----------------------------------------------------------------------------
create policy comments_select on comments for select to authenticated
  using (deleted_at is null and work_id in (select app.accessible_work_ids()));
create policy comments_insert on comments for insert to authenticated
  with check (app.is_work_member(work_id) and author_id = app.uid());
create policy comments_update on comments for update to authenticated
  using (author_id = app.uid()) with check (author_id = app.uid());
create policy comments_delete on comments for delete to authenticated
  using (author_id = app.uid());

create policy notifs_select on notifications for select to authenticated
  using (user_id = app.uid());
create policy notifs_update on notifications for update to authenticated
  using (user_id = app.uid()) with check (user_id = app.uid());

create policy logs_select on activity_logs for select to authenticated
  using (work_id in (select app.accessible_work_ids()));

-- -----------------------------------------------------------------------------
-- Plantillas
-- -----------------------------------------------------------------------------
create policy templates_select on templates for select to authenticated
  using (organization_id in (select app.my_org_ids()));
create policy templates_write on templates for all to authenticated
  using (app.is_org_admin(organization_id)) with check (app.is_org_admin(organization_id));

create policy ttasks_select on template_tasks for select to authenticated
  using (exists (select 1 from templates t where t.id = template_id
                 and t.organization_id in (select app.my_org_ids())));
create policy ttasks_write on template_tasks for all to authenticated
  using (exists (select 1 from templates t where t.id = template_id and app.is_org_admin(t.organization_id)))
  with check (exists (select 1 from templates t where t.id = template_id and app.is_org_admin(t.organization_id)));

-- -----------------------------------------------------------------------------
-- Cierre: nada para anon salvo lo que conceda 0004 (keepalive).
-- -----------------------------------------------------------------------------
revoke all on all tables in schema public from anon;
revoke all on all functions in schema public from anon;


-- #############################################################################
-- ### supabase/migrations/0004_keepalive.sql
-- #############################################################################

-- =============================================================================
-- 0004_keepalive.sql
-- Mantenimiento técnico contra la pausa por inactividad del plan Free.
--
-- Supabase pausa los proyectos Free con muy pocas peticiones a la base de datos
-- durante 7 días. GitHub Actions hace un SELECT real a esta tabla cada 8 horas.
--
-- Es la ÚNICA tabla legible sin autenticación de toda la base de datos, y no
-- contiene ningún dato personal ni académico.
-- =============================================================================

create table keepalive (
  id           int primary key default 1 check (id = 1),  -- fila única
  label        text not null default 'keepalive',
  last_ping_at timestamptz,
  note         text not null default
    'Fila tecnica de mantenimiento. Sin datos personales. Lectura publica intencionada.',
  created_at   timestamptz not null default now()
);

insert into keepalive (id, label) values (1, 'keepalive')
  on conflict (id) do nothing;

alter table keepalive enable row level security;

-- Lectura pública deliberada: el workflow usa la clave anon.
create policy keepalive_select on keepalive
  for select to anon, authenticated
  using (true);

-- Sin INSERT, UPDATE ni DELETE para anon ni authenticated: no se definen
-- políticas para esas operaciones, por lo que quedan denegadas.

grant usage on schema public to anon;
grant select on table keepalive to anon;

-- -----------------------------------------------------------------------------
-- OPCIONAL: registrar la marca temporal del último ping para poder mostrarla
-- dentro de la aplicación ("último mantenimiento: hace 3 h").
--
-- Compromiso asumido y documentado: cualquiera con la clave anon (que es
-- pública) puede invocar esta función. Lo único que logra es actualizar una
-- marca de tiempo en una fila técnica. No expone ni modifica ningún dato
-- académico. Si prefieres no asumirlo, basta con no llamarla desde el workflow:
-- el SELECT por sí solo ya cuenta como actividad de base de datos.
-- -----------------------------------------------------------------------------
create or replace function public.keepalive_ping()
returns timestamptz
language sql
security definer
set search_path = public, pg_temp
as $$
  update keepalive set last_ping_at = now() where id = 1
  returning last_ping_at;
$$;

grant execute on function public.keepalive_ping() to anon, authenticated;


-- #############################################################################
-- ### supabase/migrations/0005_invitations.sql
-- #############################################################################

-- =============================================================================
-- 0005_invitations.sql · Cola de invitaciones (decisión D3)
--
-- POR QUÉ EXISTE ESTA TABLA, Y POR QUÉ NO ENVÍA CORREOS POR SÍ SOLA:
--
-- Enviar una invitación de Supabase Auth requiere la clave `service_role`, que
-- salta todas las políticas RLS. Esa clave NO puede estar en el frontend, que
-- es código público servido desde un repositorio público. Por tanto la
-- aplicación no puede enviar invitaciones por sí misma.
--
-- Esta tabla es, de momento, una LISTA DE TRABAJO para el administrador:
-- registra a quién hay que invitar, con qué función prevista y si ya se ha
-- hecho. El envío se realiza desde el panel de Supabase.
--
-- Esto es además lo que hace manejable el límite de 2–4 correos/hora del plan
-- gratuito: con 30 altas en septiembre, el administrador necesita saber por
-- dónde iba. Un formulario de envío masivo daría por enviadas 30 invitaciones
-- de las que solo habrían salido tres.
--
-- Camino de automatización futura, dentro de la arquitectura ya elegida y sin
-- coste: una Edge Function de Supabase con la `service_role` en sus secrets,
-- invocada por el administrador autenticado. Esta tabla ya está preparada para
-- ello: solo cambiaría quién pone `status = 'SENT'`.
-- =============================================================================

create table invitations (
  id               uuid primary key default gen_random_uuid(),
  organization_id  uuid not null references organizations(id) on delete cascade,
  email            text not null,
  full_name        text,
  -- Función administrativa prevista al aceptar. Las relaciones académicas se
  -- asignan después, trabajo a trabajo.
  intended_role    text not null default 'MEMBER' check (intended_role in ('OWNER','ADMIN','MEMBER')),
  status           text not null default 'PENDING'
                     check (status in ('PENDING','SENT','ACCEPTED','CANCELLED')),
  notes            text,
  sent_at          timestamptz,
  accepted_at      timestamptz,
  -- Perfil resultante, cuando la persona acepta y entra por primera vez.
  accepted_user_id uuid references profiles(id) on delete set null,
  created_by       uuid references profiles(id),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  -- El correo se normaliza a minúsculas en la aplicación; el índice lo asegura.
  constraint invitations_email_lower check (email = lower(email))
);

-- Una sola invitación viva por correo y organización. Las canceladas no
-- cuentan, para poder reintentar una invitación fallida.
create unique index invitations_unique_live
  on invitations (organization_id, email)
  where status <> 'CANCELLED';

create index on invitations (organization_id, status);

create trigger invitations_updated_at before update on invitations
  for each row execute function app.set_updated_at();

alter table invitations enable row level security;

-- Solo la administración del grupo ve y gestiona las invitaciones: contienen
-- correos de personas que todavía no son usuarias.
create policy invitations_select on invitations for select to authenticated
  using (app.is_org_admin(organization_id));
create policy invitations_write on invitations for all to authenticated
  using (app.is_org_admin(organization_id))
  with check (app.is_org_admin(organization_id));

-- -----------------------------------------------------------------------------
-- Cierre automático de la invitación cuando la persona entra por primera vez.
--
-- El trigger de 0001 crea el perfil al crearse el usuario en auth; este cierra
-- la invitación correspondiente y, además, LE DA DE ALTA en la organización
-- con la función prevista. Es el único punto del sistema donde la pertenencia
-- se concede sin intervención manual, y solo porque un administrador la
-- autorizó previamente al crear la invitación.
-- -----------------------------------------------------------------------------
create or replace function app.accept_invitation()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  inv invitations;
begin
  select * into inv
  from invitations
  where email = lower(new.email)
    and status in ('PENDING','SENT')
  order by created_at
  limit 1;

  if not found then
    return new;   -- Sin invitación: la cuenta queda sin organización y sin acceso.
  end if;

  update invitations
  set status = 'ACCEPTED', accepted_at = now(), accepted_user_id = new.id
  where id = inv.id;

  insert into organization_members (organization_id, user_id, role)
  values (inv.organization_id, new.id, inv.intended_role)
  on conflict (organization_id, user_id) do nothing;

  return new;
end;
$$;

-- Se ejecuta después del trigger que crea el perfil: el nombre del trigger
-- determina el orden alfabético de ejecución, y 'zz_' lo deja al final.
create trigger zz_on_profile_created
  after insert on profiles
  for each row execute function app.accept_invitation();


-- #############################################################################
-- ### supabase/migrations/0006_harden_anon_grants.sql
-- #############################################################################

-- =============================================================================
-- 0006_harden_anon_grants.sql
--
-- PROBLEMA DETECTADO EN PRODUCCIÓN (5 de noviembre de 2026)
--
-- La migración 0003 termina con `revoke all on all tables in schema public
-- from anon`, pero esa sentencia solo afecta a las tablas que EXISTEN en ese
-- momento. Supabase define privilegios por defecto (ALTER DEFAULT PRIVILEGES)
-- que conceden a `anon` permisos sobre cada tabla nueva del esquema public,
-- así que `invitations` (creada en 0005) acabó con SELECT para `anon`.
--
-- No había fuga de datos: su política RLS exige ser administrador de la
-- organización y devolvía 0 filas. Pero dejaba la seguridad dependiendo de una
-- sola capa. En una tabla que contiene correos de personas que todavía no son
-- usuarias, eso no es aceptable: un error futuro en la política quedaría
-- expuesto directamente a Internet.
--
-- Esta migración hace tres cosas:
--   1. Revoca de nuevo los privilegios de `anon` sobre TODAS las tablas,
--      dejando solo la lectura de `keepalive`. Es idempotente.
--   2. Cambia los privilegios POR DEFECTO para que ninguna tabla futura los
--      herede. Esto es lo que evita que el problema se repita.
--   3. Deja una comprobación que falla si algo se ha escapado.
-- =============================================================================

-- --- 1. Revocar de nuevo, TODAS las tablas sin excepción --------------------
-- `keepalive` incluida: se creó en 0004, también después del revoke de 0003, y
-- por tanto heredó privilegios de escritura que nunca debió tener. RLS los
-- bloqueaba (0 filas afectadas), pero el privilegio de tabla sobraba.
do $$
declare t text;
begin
  for t in
    select tablename from pg_tables where schemaname = 'public'
  loop
    execute format('revoke all on public.%I from anon', t);
  end loop;
end $$;

revoke all on all functions in schema public from anon;

-- Y ahora se concede, de forma mínima y explícita, lo único que `anon` necesita:
--   · leer la fila técnica de mantenimiento,
--   · invocar la RPC que actualiza su marca de tiempo.
grant select on table keepalive to anon;
grant execute on function public.keepalive_ping() to anon;

-- --- 2. Que ninguna tabla futura herede privilegios de anon -----------------
-- Afecta a los objetos que cree en adelante el rol que ejecuta esta migración,
-- que es el mismo con el que se aplican todas las demás.
alter default privileges in schema public revoke all on tables from anon;
alter default privileges in schema public revoke all on sequences from anon;
alter default privileges in schema public revoke all on functions from anon;

-- --- 3. Comprobación: si queda algo, la migración falla ---------------------
do $$
declare
  leaked text;
begin
  -- Lo único admisible es SELECT sobre keepalive. Cualquier otra combinación
  -- de tabla y privilegio para `anon` hace fallar la migración.
  select string_agg(distinct table_name || ':' || privilege_type, ', ')
  into leaked
  from information_schema.role_table_grants
  where grantee = 'anon'
    and table_schema = 'public'
    and not (table_name = 'keepalive' and privilege_type = 'SELECT');

  if leaked is not null then
    raise exception 'El rol anon conserva privilegios indebidos: %', leaked;
  end if;

  raise notice 'Correcto: anon solo puede hacer SELECT sobre keepalive.';
end $$;

-- --- 4. Y que RLS siga activo en todo, incluidas las tablas nuevas ----------
do $$
declare t text;
begin
  for t in
    select tablename from pg_tables where schemaname = 'public'
  loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

do $$
declare
  sin_rls text;
begin
  select string_agg(tablename, ', ')
  into sin_rls
  from pg_tables
  where schemaname = 'public' and not rowsecurity;

  if sin_rls is not null then
    raise exception 'Tablas sin RLS: %', sin_rls;
  end if;

  raise notice 'Correcto: RLS activo en todas las tablas de public.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0007_grant_app_functions.sql
-- #############################################################################

-- =============================================================================
-- 0007 · Permisos explícitos sobre las funciones auxiliares del esquema `app`
--
-- EL FALLO QUE CORRIGE
-- La migración 0003 terminaba con una línea suelta:
--     revoke all on function app.has_work_capability(uuid, text) from public;
-- que quitaba el EXECUTE al pseudo-rol `public` sin devolvérselo a
-- `authenticated`. Como esa función se invoca desde las políticas de RLS de
-- `tasks`, `milestones`, `documents` y `meetings`, cualquier consulta a esas
-- tablas abortaba con «permission denied for function has_work_capability» y
-- la pantalla se quedaba sin datos. Las demás funciones de `app` seguían
-- funcionando porque conservaban el EXECUTE por defecto de `public`, lo que
-- hacía el fallo desconcertante: los catálogos iban bien y el resumen no.
--
-- POR QUÉ NO BASTA CON BORRAR AQUEL `revoke`
-- La intención de aquella línea era buena, solo estaba a medias. Dejar estas
-- funciones ejecutables por `public` significa que también las puede ejecutar
-- `anon`. Hoy no es explotable porque PostgREST solo expone el esquema
-- `public` y estas viven en `app`, pero depender de eso es apoyarse en una
-- configuración que no controlamos. Así que se hace lo contrario: se revoca a
-- `public` y a `anon` en TODAS, y se concede a `authenticated` una por una.
--
-- Son SECURITY DEFINER: se ejecutan con los privilegios de su propietario y
-- con `search_path` fijado. Conceder EXECUTE a `authenticated` no abre nada
-- indebido, porque todas filtran internamente por `auth.uid()`.
--
-- Idempotente: se puede ejecutar varias veces.
-- =============================================================================

-- 1. El esquema. Supabase lo concede por su cuenta a los roles de la API, pero
--    no lo documenta como garantía, así que lo dejamos explícito. Sin esto el
--    error sería «permission denied for schema app», distinto y más temprano.
grant usage on schema app to authenticated;

-- 2. Punto de partida limpio: nadie por defecto.
revoke all on all functions in schema app from public;
revoke all on all functions in schema app from anon;

-- 3. Y ahora, explícitamente, las que invocan las políticas de RLS.
grant execute on function app.uid()                              to authenticated;
grant execute on function app.is_org_admin(uuid)                 to authenticated;
grant execute on function app.is_admin_of_work(uuid)             to authenticated;
grant execute on function app.is_work_member(uuid)               to authenticated;
grant execute on function app.is_work_supervisor(uuid)           to authenticated;
grant execute on function app.has_work_capability(uuid, text)    to authenticated;
grant execute on function app.can_manage_plan(uuid)              to authenticated;
grant execute on function app.can_see_private_notes(uuid)        to authenticated;
grant execute on function app.accessible_work_ids()              to authenticated;
grant execute on function app.shares_organization(uuid)          to authenticated;
grant execute on function app.my_org_ids()                       to authenticated;

-- Las funciones de disparador (`app.enforce_task_update_scope`,
-- `app.handle_new_user`, `app.accept_invitation`) se quedan SIN conceder a
-- propósito: PostgreSQL no comprueba EXECUTE sobre la función de un trigger
-- cuando se ejecuta el INSERT/UPDATE que lo dispara, así que no hace falta, y
-- no concederlo evita que nadie las llame a mano. Verificado en las pruebas.

-- 4. Que las funciones futuras de `app` nazcan ya sin permisos para `anon`.
alter default privileges in schema app revoke all on functions from public;
alter default privileges in schema app revoke all on functions from anon;

-- =============================================================================
-- 5. Verificación: esta migración falla sola si queda algo mal.
-- =============================================================================
do $$
declare
  faltan text;
  sobran text;
begin
  -- Toda función invocada desde una política debe ser ejecutable por authenticated.
  select string_agg(p.oid::regprocedure::text, ', ' order by p.oid::regprocedure::text)
    into faltan
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'app'
    and p.prorettype <> 'trigger'::regtype
    and not has_function_privilege('authenticated', p.oid, 'execute');
  if faltan is not null then
    raise exception 'authenticated no puede ejecutar: %', faltan;
  end if;

  -- Y anon no debe poder ejecutar ninguna.
  select string_agg(p.oid::regprocedure::text, ', ' order by p.oid::regprocedure::text)
    into sobran
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'app'
    and has_function_privilege('anon', p.oid, 'execute');
  if sobran is not null then
    raise exception 'anon puede ejecutar funciones de app: %', sobran;
  end if;

  if not has_schema_privilege('authenticated', 'app', 'usage') then
    raise exception 'authenticated no tiene USAGE sobre el esquema app';
  end if;
  if has_schema_privilege('anon', 'app', 'usage') then
    raise notice 'Aviso: anon tiene USAGE sobre el esquema app; sin EXECUTE no puede hacer nada, pero conviene revisarlo.';
  end if;

  raise notice 'Permisos del esquema app correctos.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0008_soft_delete_scope.sql
-- #############################################################################

-- =============================================================================
-- 0008 · El archivado de un trabajo queda reservado a la administración
--
-- POR QUÉ
-- Archivar un trabajo se implementa como `update academic_works set deleted_at
-- = now()`, y la política `works_update` permite actualizar a los directores
-- del trabajo además de a la administración. Es decir: tal cual, un director
-- podía hacer desaparecer un trabajo de todas las listas.
--
-- La política `works_delete` (borrado físico) sí estaba reservada a la
-- administración, así que las dos vías no coincidían. Este disparador las
-- alinea: tocar `deleted_at` exige ser administrador de la organización.
--
-- Se hace con un disparador y no con una política porque una política no puede
-- distinguir QUÉ columna ha cambiado: `works_update` tendría que negar toda
-- actualización a los directores, y eso les quitaría la edición legítima del
-- trabajo. Es el mismo patrón que `app.enforce_task_update_scope()`, que
-- limita al estudiante a la columna `status` de sus tareas.
--
-- La interfaz esconde además el botón para quien no es administrador, pero eso
-- es comodidad, no seguridad: la frontera real es esta.
-- =============================================================================

create or replace function app.enforce_soft_delete_scope()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if new.deleted_at is distinct from old.deleted_at
     and not app.is_org_admin(new.organization_id) then
    raise exception 'Solo la administración puede archivar o restaurar un trabajo'
      using errcode = 'insufficient_privilege';
  end if;
  return new;
end;
$$;

drop trigger if exists enforce_soft_delete_scope on academic_works;
create trigger enforce_soft_delete_scope
  before update on academic_works
  for each row execute function app.enforce_soft_delete_scope();

-- Coherente con la 0007: las funciones de `app` no son ejecutables por nadie
-- salvo concesión explícita, y las de disparador no la necesitan.
revoke all on function app.enforce_soft_delete_scope() from public;
revoke all on function app.enforce_soft_delete_scope() from anon;


-- -----------------------------------------------------------------------------
-- SEGUNDA PARTE: la administración debe VER lo archivado
--
-- Al escribir las pruebas apareció un problema de diseño que no era evidente.
-- La política de SELECT era:
--     using (deleted_at is null and (...))
-- y PostgreSQL exige que, tras un UPDATE, la fila resultante siga siendo
-- visible para quien lo ejecuta. Comprobado en PostgreSQL 16.15: el
-- `update academic_works set deleted_at = now()` fallaba con «new row
-- violates row-level security policy», y bastaba quitar `deleted_at is null`
-- de la política de SELECT para que pasara. Es decir: archivar era imposible
-- por construcción, y ninguna prueba lo cubría porque ninguna archivaba.
--
-- La consecuencia era aún peor que el fallo: si se hubiera conseguido
-- archivar, el trabajo habría quedado invisible para TODO EL MUNDO, también
-- para la administración, y por tanto irrecuperable desde la aplicación. Un
-- archivado del que no se puede volver no es un archivado, es un borrado.
--
-- Así que la política pasa a dejar ver lo archivado a la administración y solo
-- a ella. Los listados normales siguen limpios porque el repositorio filtra
-- `deleted_at is null` explícitamente, y la administración gana una vista de
-- archivados desde la que restaurar.
-- -----------------------------------------------------------------------------
alter policy works_select on academic_works
  using (
    app.is_org_admin(organization_id)
    or (deleted_at is null and id in (select app.accessible_work_ids()))
  );

do $$
begin
  if not exists (
    select 1 from pg_trigger
    where tgname = 'enforce_soft_delete_scope'
      and tgrelid = 'public.academic_works'::regclass
  ) then
    raise exception 'El disparador enforce_soft_delete_scope no se ha creado';
  end if;
  raise notice 'Archivado restringido a la administración.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0009_checklist_items.sql
-- #############################################################################

-- =============================================================================
-- 0009 · Quien tiene la tarea puede marcar los puntos de su lista
--
-- EL PROBLEMA
-- Las listas de comprobación se implementan como subtareas reales
-- (`tasks.parent_task_id`), de modo que heredan la seguridad de `tasks` sin
-- añadir políticas nuevas. Pero la política `tasks_update` exige
-- `assignee_id = app.uid()`, y los puntos de una lista no llevan responsable:
-- el responsable es el de la tarea que los contiene.
--
-- Resultado: el estudiante veía su lista y al marcar un punto la operación no
-- afectaba a ninguna fila. Sin error de permisos, sin mensaje: una casilla que
-- parecía funcionar y no hacía nada. Lo detectó la prueba [43] antes de que
-- llegara a la aplicación.
--
-- POR QUÉ NO SE RESUELVE COPIANDO EL RESPONSABLE AL CREAR EL PUNTO
-- Sería más simple, pero quedaría desincronizado: al reasignar la tarea a otra
-- persona, los puntos seguirían apuntando a la anterior y volvería el mismo
-- fallo silencioso. La pertenencia de un punto es la de su tarea, así que es
-- la política la que debe mirar ahí, y no un dato duplicado.
--
-- La consulta va en una función SECURITY DEFINER, como el resto de `app`, por
-- dos razones: evita que una política sobre `tasks` tenga que leer `tasks`
-- pasando otra vez por RLS, y al ser STABLE se evalúa una vez por sentencia en
-- lugar de una por fila.
-- =============================================================================

create or replace function app.is_parent_task_assignee(parent uuid)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select parent is not null
     and exists (
       select 1 from tasks
       where id = parent and assignee_id = auth.uid()
     );
$$;

revoke all on function app.is_parent_task_assignee(uuid) from public;
revoke all on function app.is_parent_task_assignee(uuid) from anon;
grant execute on function app.is_parent_task_assignee(uuid) to authenticated;

-- El disparador `app.enforce_task_update_scope()` sigue limitando a esta
-- persona a la columna `status`: puede marcar el punto, no renombrarlo ni
-- moverlo de tarea. Esta política decide SI puede tocar la fila; el disparador,
-- QUÉ columnas.
alter policy tasks_update on tasks
  using (
    app.can_manage_plan(work_id)
    or assignee_id = app.uid()
    or app.is_parent_task_assignee(parent_task_id)
  )
  with check (
    app.can_manage_plan(work_id)
    or assignee_id = app.uid()
    or app.is_parent_task_assignee(parent_task_id)
  );

do $$
begin
  if not has_function_privilege('authenticated', 'app.is_parent_task_assignee(uuid)', 'execute') then
    raise exception 'authenticated no puede ejecutar app.is_parent_task_assignee';
  end if;
  if has_function_privilege('anon', 'app.is_parent_task_assignee(uuid)', 'execute') then
    raise exception 'anon puede ejecutar app.is_parent_task_assignee';
  end if;
  raise notice 'Listas de comprobacion: el responsable de la tarea puede marcar sus puntos.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0010_documents_and_storage.sql
-- #############################################################################

-- =============================================================================
-- 0010 · Documentos: vínculo opcional con una tarea y almacenamiento de ficheros
--
-- QUÉ YA ESTABA
-- `documents` y `document_versions` existen desde la 0002, con versiones y
-- estados de revisión, y la tabla de versiones ya preveía los dos orígenes:
-- `storage_path` para un fichero alojado aquí y `external_url` para uno que
-- vive fuera (Drive institucional, el repositorio de la universidad), con un
-- `check` de que haya al menos uno de los dos. Esta migración no cambia ese
-- diseño: lo pone en marcha.
--
-- QUÉ AÑADE
--  1. `documents.task_id`: vínculo OPCIONAL con una tarea. Los documentos
--     cuelgan del trabajo, porque una memoria o un artículo pertenecen al
--     trabajo entero y no a una tarea suya; pero poder decir «este borrador es
--     el entregable de esta tarea» es justo lo que se necesita al trabajar.
--     `on delete set null`: borrar una tarea no se lleva por delante el
--     documento.
--  2. El cubo privado de Storage y sus políticas, que son independientes de las
--     de las tablas: `storage.objects` tiene su propia RLS. Sin esto, una fila
--     de `document_versions` protegida apuntaría a un fichero que cualquiera
--     podría descargar.
--  3. El arreglo de `docs_select`, que repetía el fallo de `academic_works`.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Vínculo opcional con una tarea
-- -----------------------------------------------------------------------------
alter table documents
  add column if not exists task_id uuid references tasks(id) on delete set null;

create index if not exists documents_task_id on documents (task_id) where task_id is not null;

-- Un documento vinculado a una tarea debe pertenecer al MISMO trabajo que ella.
-- Una restricción de integridad referencial no puede expresar esto (son dos
-- caminos distintos hacia `academic_works`), así que va en un disparador.
create or replace function app.enforce_document_task_same_work()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if new.task_id is not null
     and not exists (select 1 from tasks where id = new.task_id and work_id = new.work_id) then
    raise exception 'La tarea vinculada pertenece a otro trabajo'
      using errcode = 'check_violation';
  end if;
  return new;
end;
$$;

drop trigger if exists documents_task_same_work on documents;
create trigger documents_task_same_work
  before insert or update on documents
  for each row execute function app.enforce_document_task_same_work();

revoke all on function app.enforce_document_task_same_work() from public;
revoke all on function app.enforce_document_task_same_work() from anon;

-- -----------------------------------------------------------------------------
-- 2. `docs_select` y el mismo fallo que tenía `academic_works`
--
-- La política llevaba `deleted_at is null`, y PostgreSQL exige que la fila
-- resultante de un UPDATE siga siendo visible para quien lo ejecuta: archivar
-- un documento habría fallado igual que fallaba archivar un trabajo (§5.2.quater
-- de SECURITY.md), y si hubiera funcionado habría sido irreversible. Quien
-- valida entregables, y la administración, ven también lo archivado.
-- -----------------------------------------------------------------------------
alter policy docs_select on documents
  using (
    work_id in (select app.accessible_work_ids())
    and (
      deleted_at is null
      -- `created_by` no es un añadido cosmético: sin él, el autor no puede
      -- retirar su propio documento. Al poner `deleted_at`, la fila dejaría de
      -- serle visible y PostgreSQL rechaza el UPDATE. Lo detectó la prueba [57].
      or created_by = app.uid()
      or app.has_work_capability(work_id, 'can_validate_deliverables')
      or app.is_admin_of_work(work_id)
    )
  );

-- REGLA GENERAL, aprendida a base de tropezar tres veces con ella:
-- toda política de SELECT que filtre por `deleted_at` debe dejar ver lo
-- archivado a TODOS los que puedan archivarlo. Si no, el borrado lógico falla
-- con «new row violates row-level security policy», porque PostgreSQL exige
-- que la fila resultante de un UPDATE siga siendo visible para quien lo hace.
-- Y si por algún camino llegara a archivarse, sería irrecuperable.

-- -----------------------------------------------------------------------------
-- 2.bis. `docs_write` era demasiado ancha
--
-- La política original era una sola, `for all`, con `app.is_work_member(work_id)`
-- tanto en `using` como en `with check`. Eso significa que CUALQUIER
-- participante del trabajo podía modificar y BORRAR cualquier documento: un
-- estudiante podía hacer desaparecer la memoria que había subido su director.
-- No es un escenario rebuscado: es un clic en un icono de papelera.
--
-- Se parte en tres, con el reparto que corresponde:
--   · INSERT  cualquier participante (el estudiante debe poder entregar),
--   · UPDATE  su propio autor, quien valida entregables, o la administración,
--   · DELETE  solo quien valida entregables o la administración.
--
-- Que el autor pueda modificar el suyo es a propósito: debe poder retirar o
-- corregir lo que acaba de subir. Lo que no puede es tocar lo de los demás.
-- -----------------------------------------------------------------------------
drop policy if exists docs_write on documents;

create policy docs_insert on documents for insert to authenticated
  with check (app.is_work_member(work_id) or app.is_admin_of_work(work_id));

create policy docs_update on documents for update to authenticated
  using (
    created_by = app.uid()
    or app.has_work_capability(work_id, 'can_validate_deliverables')
    or app.is_admin_of_work(work_id)
  )
  with check (
    created_by = app.uid()
    or app.has_work_capability(work_id, 'can_validate_deliverables')
    or app.is_admin_of_work(work_id)
  );

create policy docs_delete on documents for delete to authenticated
  using (
    app.has_work_capability(work_id, 'can_validate_deliverables')
    or app.is_admin_of_work(work_id)
  );

-- -----------------------------------------------------------------------------
-- 3. Storage
--
-- Convención de ruta: <work_id>/<document_id>/<nombre de fichero>
-- El primer segmento es la llave de autorización: de él se deduce a qué
-- trabajo pertenece el objeto, y con eso basta para reutilizar
-- `app.accessible_work_ids()` sin duplicar ninguna regla.
--
-- El cubo es PRIVADO. Las descargas se hacen con URL firmadas de duración
-- corta, generadas por la aplicación con la clave pública: Storage solo las
-- emite si estas políticas dejan leer el objeto.
-- -----------------------------------------------------------------------------
do $$
begin
  if to_regclass('storage.buckets') is null then
    raise notice 'Sin esquema storage (entorno de pruebas): se omite la parte de ficheros.';
    return;
  end if;

  insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values (
    'work-documents', 'work-documents', false,
    26214400,  -- 25 MB por fichero: de sobra para memorias y artículos, y deja
               -- margen dentro del 1 GB del plan gratuito.
    array[
      'application/pdf',
      'application/msword',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'application/vnd.oasis.opendocument.text',
      'application/vnd.ms-powerpoint',
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'application/vnd.ms-excel',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'text/plain', 'text/csv', 'text/markdown',
      'image/png', 'image/jpeg',
      'application/zip', 'application/x-tex'
    ]
  )
  on conflict (id) do update
    set public = false,
        file_size_limit = excluded.file_size_limit,
        allowed_mime_types = excluded.allowed_mime_types;

  raise notice 'Cubo work-documents listo (privado, 25 MB por fichero).';
end $$;

-- Función de autorización reutilizada por las cuatro políticas del cubo.
-- Se declara siempre, también en el entorno de pruebas, para poder verificarla.
create or replace function app.can_access_storage_object(object_name text)
returns boolean language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  w uuid;
begin
  -- El primer segmento de la ruta es el trabajo. Si no es un uuid válido, la
  -- ruta no la ha generado la aplicación: se deniega.
  begin
    w := split_part(object_name, '/', 1)::uuid;
  exception when others then
    return false;
  end;
  return w in (select app.accessible_work_ids());
end;
$$;

revoke all on function app.can_access_storage_object(text) from public;
revoke all on function app.can_access_storage_object(text) from anon;
grant execute on function app.can_access_storage_object(text) to authenticated;

-- Quien puede gestionar el plan del trabajo, o es miembro, puede subir; el
-- detalle de quién sube qué lo marca `document_versions.author_id`, cuya
-- política ya exige `author_id = app.uid()`.
create or replace function app.can_write_storage_object(object_name text)
returns boolean language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  w uuid;
begin
  begin
    w := split_part(object_name, '/', 1)::uuid;
  exception when others then
    return false;
  end;
  return app.is_work_member(w) or app.is_admin_of_work(w);
end;
$$;

revoke all on function app.can_write_storage_object(text) from public;
revoke all on function app.can_write_storage_object(text) from anon;
grant execute on function app.can_write_storage_object(text) to authenticated;

do $$
begin
  if to_regclass('storage.objects') is null then
    raise notice 'Sin storage.objects: se omiten las politicas del cubo.';
    return;
  end if;

  execute 'drop policy if exists work_documents_select on storage.objects';
  execute 'drop policy if exists work_documents_insert on storage.objects';
  execute 'drop policy if exists work_documents_update on storage.objects';
  execute 'drop policy if exists work_documents_delete on storage.objects';

  execute $p$
    create policy work_documents_select on storage.objects for select to authenticated
      using (bucket_id = 'work-documents' and app.can_access_storage_object(name))
  $p$;
  execute $p$
    create policy work_documents_insert on storage.objects for insert to authenticated
      with check (bucket_id = 'work-documents' and app.can_write_storage_object(name))
  $p$;
  execute $p$
    create policy work_documents_update on storage.objects for update to authenticated
      using (bucket_id = 'work-documents' and app.can_write_storage_object(name))
      with check (bucket_id = 'work-documents' and app.can_write_storage_object(name))
  $p$;
  execute $p$
    create policy work_documents_delete on storage.objects for delete to authenticated
      using (bucket_id = 'work-documents' and app.can_write_storage_object(name))
  $p$;

  raise notice 'Politicas del cubo work-documents aplicadas.';
end $$;

-- -----------------------------------------------------------------------------
-- 4. Verificación
-- -----------------------------------------------------------------------------
do $$
begin
  if not exists (
    select 1 from information_schema.columns
    where table_name = 'documents' and column_name = 'task_id'
  ) then
    raise exception 'documents.task_id no existe';
  end if;
  if not has_function_privilege('authenticated', 'app.can_access_storage_object(text)', 'execute') then
    raise exception 'authenticated no puede ejecutar app.can_access_storage_object';
  end if;
  if has_function_privilege('anon', 'app.can_access_storage_object(text)', 'execute') then
    raise exception 'anon puede ejecutar app.can_access_storage_object';
  end if;
  raise notice 'Migracion 0010 correcta.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0011_meetings_and_notifications.sql
-- #############################################################################

-- =============================================================================
-- 0011 · Fase 2: reuniones, comentarios y notificaciones internas
--
-- Las tablas existen desde la 0002 y sus políticas desde la 0003. Esta
-- migración corrige cuatro cosas que aparecieron al ir a construir la interfaz
-- encima, y añade lo único que faltaba de verdad: cómo nacen las
-- notificaciones.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. `comments_select` repetía el fallo del borrado lógico
--
-- Llevaba `deleted_at is null`, así que un autor no podía borrar su propio
-- comentario: al poner `deleted_at` la fila dejaría de serle visible y
-- PostgreSQL rechaza el UPDATE. Es la cuarta aparición del mismo patrón, y la
-- regla ya está escrita en SECURITY.md §5.2.septies: toda política de SELECT
-- que filtre por `deleted_at` debe dejar ver lo archivado a quien pueda
-- archivarlo.
-- -----------------------------------------------------------------------------
alter policy comments_select on comments
  using (
    work_id in (select app.accessible_work_ids())
    and (deleted_at is null or author_id = app.uid())
  );

-- -----------------------------------------------------------------------------
-- 2. La administración quedaba fuera de las reuniones
--
-- `meetings_write` admitía supervisión O administración, pero las políticas de
-- participantes y de acuerdos solo admitían supervisión. Resultado: un
-- administrador podía crear una reunión y después no podía añadirle
-- participantes ni acuerdos. Incoherencia, no decisión.
-- -----------------------------------------------------------------------------
alter policy mparts_write on meeting_participants
  using (exists (
    select 1 from meetings m
    where m.id = meeting_id
      and (app.is_work_supervisor(m.work_id) or app.is_admin_of_work(m.work_id))
  ))
  with check (exists (
    select 1 from meetings m
    where m.id = meeting_id
      and (app.is_work_supervisor(m.work_id) or app.is_admin_of_work(m.work_id))
  ));

alter policy agreements_write on meeting_agreements
  using (app.is_work_supervisor(work_id) or app.is_admin_of_work(work_id))
  with check (app.is_work_supervisor(work_id) or app.is_admin_of_work(work_id));

-- -----------------------------------------------------------------------------
-- 3. Las notas privadas y el autor
--
-- `private_notes_write` exige `author_id = app.uid()`, lo que está bien para
-- escribir, pero también se aplica al borrado: un director no podía borrar una
-- nota de otro director, que es correcto, pero tampoco podía la
-- administración... y eso no es un problema, es lo que queremos. Se deja como
-- está: cada cual es dueño de sus notas y nadie más las toca.
--
-- Lo que sí se verifica aquí es que la política de lectura sigue siendo la
-- crítica del sistema, con la regla de protección del estudiante dentro de
-- `app.can_see_private_notes`: si alguien es estudiante del trabajo, no ve las
-- notas privadas NI SIENDO ADEMÁS administrador de la organización.
-- -----------------------------------------------------------------------------
do $$
begin
  if not exists (
    select 1 from pg_policies
    where tablename = 'meeting_private_notes' and policyname = 'private_notes_select'
  ) then
    raise exception 'Falta la politica private_notes_select';
  end if;
end $$;

-- -----------------------------------------------------------------------------
-- 4. Las notificaciones no podían existir
--
-- `notifications` tenía políticas de SELECT y de UPDATE (para marcar como
-- leída) y NINGUNA de INSERT, así que nadie podía crear una notificación. No
-- se arregla dando permiso de INSERT al cliente: con él, cualquier usuario
-- podría escribir notificaciones en el buzón de cualquier otro, y eso es
-- suplantación. Las notificaciones las crean DISPARADORES, que se ejecutan con
-- los privilegios de su propietario y por tanto no necesitan política.
--
-- Deliberadamente NO hay disparador sobre `meeting_private_notes`: una
-- notificación de que «se ha añadido una nota» revelaría la existencia de la
-- nota a quien no puede leerla. Avisar de algo privado es filtrarlo.
-- -----------------------------------------------------------------------------

create or replace function app.notify(
  target uuid, work uuid, kind text, subject text, body text, link text
) returns void language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  -- Nadie se notifica a sí mismo: quien hace la acción ya lo sabe.
  if target is null or target = auth.uid() then
    return;
  end if;
  insert into notifications (user_id, work_id, type, title, body, link)
  values (target, work, kind, subject, body, link);
end;
$$;

revoke all on function app.notify(uuid, uuid, text, text, text, text) from public;
revoke all on function app.notify(uuid, uuid, text, text, text, text) from anon;

-- 4.1 Tarea asignada ----------------------------------------------------------
create or replace function app.notify_task_assigned()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare titulo text;
begin
  if new.assignee_id is null then return new; end if;
  if tg_op = 'UPDATE' and new.assignee_id is not distinct from old.assignee_id then
    return new;
  end if;

  select w.title into titulo from academic_works w where w.id = new.work_id;
  perform app.notify(
    new.assignee_id, new.work_id, 'TASK_ASSIGNED',
    'Tienes una tarea nueva',
    new.title || ' · ' || coalesce(titulo, 'trabajo'),
    '/trabajos/' || new.work_id
  );
  return new;
end;
$$;

drop trigger if exists tasks_notify_assignee on tasks;
create trigger tasks_notify_assignee
  after insert or update of assignee_id on tasks
  for each row execute function app.notify_task_assigned();

-- 4.2 Menciones en comentarios ------------------------------------------------
create or replace function app.notify_comment_mentions()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  destinatario uuid;
  titulo text;
  quien text;
begin
  if array_length(new.mentions, 1) is null then return new; end if;

  select w.title into titulo from academic_works w where w.id = new.work_id;
  select p.full_name into quien from profiles p where p.id = new.author_id;

  foreach destinatario in array new.mentions loop
    -- Solo se avisa a quien ya tiene acceso al trabajo. Mencionar a alguien de
    -- fuera no le da acceso ni le dice que el trabajo existe.
    if exists (
      select 1 from work_members m
      where m.work_id = new.work_id and m.user_id = destinatario and m.status = 'ACTIVE'
    ) then
      perform app.notify(
        destinatario, new.work_id, 'MENTION',
        coalesce(quien, 'Alguien') || ' te ha mencionado',
        left(new.content, 140) || case when length(new.content) > 140 then '…' else '' end,
        '/trabajos/' || new.work_id
      );
    end if;
  end loop;
  return new;
end;
$$;

drop trigger if exists comments_notify_mentions on comments;
create trigger comments_notify_mentions
  after insert on comments
  for each row execute function app.notify_comment_mentions();

-- 4.3 Entrega de una versión de documento -------------------------------------
create or replace function app.notify_document_version()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  destinatario uuid;
  nombre text;
begin
  select d.name into nombre from documents d where d.id = new.document_id;

  -- A quien valida entregables en ese trabajo: es quien tiene que revisarlo.
  for destinatario in
    select m.user_id
    from work_members m
    join work_roles r on r.id = m.work_role_id
    where m.work_id = new.work_id
      and m.status = 'ACTIVE'
      and coalesce((m.permissions->>'can_validate_deliverables')::boolean,
                   r.can_validate_deliverables)
  loop
    perform app.notify(
      destinatario, new.work_id, 'DOCUMENT_SUBMITTED',
      'Hay una entrega para revisar',
      coalesce(nombre, 'Documento') || ' · ' || new.version_label,
      '/trabajos/' || new.work_id
    );
  end loop;
  return new;
end;
$$;

drop trigger if exists versions_notify on document_versions;
create trigger versions_notify
  after insert on document_versions
  for each row execute function app.notify_document_version();

-- 4.4 Reunión convocada -------------------------------------------------------
create or replace function app.notify_meeting()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare destinatario uuid;
begin
  if tg_op = 'UPDATE' and new.scheduled_at is not distinct from old.scheduled_at then
    return new;
  end if;

  for destinatario in
    select m.user_id from work_members m
    where m.work_id = new.work_id and m.status = 'ACTIVE'
  loop
    perform app.notify(
      destinatario, new.work_id,
      case when tg_op = 'INSERT' then 'MEETING_SCHEDULED' else 'MEETING_MOVED' end,
      case when tg_op = 'INSERT' then 'Reunión convocada' else 'Reunión movida de fecha' end,
      new.title || ' · ' || to_char(new.scheduled_at, 'DD/MM/YYYY HH24:MI'),
      '/trabajos/' || new.work_id
    );
  end loop;
  return new;
end;
$$;

drop trigger if exists meetings_notify on meetings;
create trigger meetings_notify
  after insert or update of scheduled_at on meetings
  for each row execute function app.notify_meeting();

-- Las funciones de disparador no necesitan EXECUTE para el usuario que provoca
-- la sentencia, así que se les quita a todo el mundo. Coherente con la 0007.
do $$
declare f text;
begin
  for f in
    select p.oid::regprocedure::text
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'app' and p.proname like 'notify%'
  loop
    execute format('revoke all on function %s from public', f);
    execute format('revoke all on function %s from anon', f);
  end loop;
end $$;

-- Borrar una notificación propia (vaciar el buzón) no estaba contemplado.
drop policy if exists notifs_delete on notifications;
create policy notifs_delete on notifications for delete to authenticated
  using (user_id = app.uid());

-- -----------------------------------------------------------------------------
-- 5. Verificación
-- -----------------------------------------------------------------------------
do $$
declare n int;
begin
  select count(*) into n from pg_trigger
  where tgname in ('tasks_notify_assignee','comments_notify_mentions','versions_notify','meetings_notify');
  if n <> 4 then
    raise exception 'Faltan disparadores de notificacion: hay % de 4', n;
  end if;

  if exists (
    select 1 from pg_policies
    where tablename = 'notifications' and cmd = 'INSERT'
  ) then
    raise exception 'notifications tiene politica de INSERT: las notificaciones solo las crean disparadores';
  end if;

  raise notice 'Migracion 0011 correcta: 4 disparadores, sin INSERT para el cliente.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0012_plan_advanced.sql
-- #############################################################################

-- =============================================================================
-- 0012 · Planificación avanzada (Fase 3): integridad del grafo de tareas,
--        hitos y aplicación atómica de plantillas.
--
-- El esquema de la Fase 3 ya estaba en la 0002 (milestones, task_dependencies,
-- templates, template_tasks) y sus políticas en la 0003. Al implementar la fase
-- aparecieron TRES huecos que no son de permisos sino de integridad, y que la
-- interfaz no puede cerrar porque cualquiera puede hablar con PostgREST
-- directamente.
--
-- -----------------------------------------------------------------------------
-- 1. LOS CICLOS SE VALIDABAN «EN APLICACIÓN»
--
-- La 0002 lo dejó escrito en un comentario: `check (task_id <> depends_on_task_id)
-- -- los ciclos se validan en aplicación`. Eso impide A→A, pero no A→B→A ni
-- nada más largo. Y un ciclo no es un dato feo: es un dato que CUELGA a quien lo
-- lea. El recorrido del grafo para ordenar el Gantt, para calcular qué tarea
-- está bloqueada o para propagar una fecha entra en bucle infinito. Da igual lo
-- cuidadosa que sea la interfaz: dos peticiones REST seguidas desde cualquier
-- cliente, o dos personas planificando a la vez, crean el ciclo igual.
--
-- Se valida con un CTE recursivo en un disparador. `cycle` de PostgreSQL corta
-- el recorrido en cuanto repite un nodo, así que la comprobación termina
-- siempre, incluso si por cualquier razón ya hubiera un ciclo en la tabla.
--
-- -----------------------------------------------------------------------------
-- 2. UNA TAREA PODÍA DEPENDER DE UNA TAREA DE OTRO TRABAJO
--
-- `taskdeps_write` comprobaba `app.can_manage_plan` sobre el trabajo de
-- `task_id` y no miraba `depends_on_task_id`. Con dirigir un trabajo bastaba
-- para colgar una dependencia de una tarea de un trabajo ajeno, posiblemente
-- invisible para quien la crea. Consecuencias: el Gantt de un trabajo
-- mostraría un vínculo que apunta a la nada (la fila de la otra tarea no pasa
-- el filtro de RLS), y el estado «bloqueada» de una tarea dependería de algo
-- que su propio equipo no puede ver ni desbloquear.
--
-- Se cierra por los dos lados: la política ahora exige permiso en AMBOS
-- extremos, y un disparador exige además que los dos sean del MISMO trabajo.
-- Son cosas distintas: la política dice quién puede escribir; el disparador,
-- qué es un dato válido. Un administrador de la organización pasa la política
-- para dos trabajos suyos y sigue sin poder cruzarlos.
--
-- -----------------------------------------------------------------------------
-- 3. APLICAR UNA PLANTILLA DESDE EL CLIENTE NO ERA ATÓMICO
--
-- Una plantilla son N tareas con jerarquía. Hacerlo con N inserciones desde el
-- navegador tiene dos problemas: si la quinta falla queda medio plan creado y
-- nadie sabe cuál era el estado bueno; y `template_tasks.parent_index` apunta
-- al `order_index` del padre DENTRO de la plantilla, de modo que el cliente
-- tendría que ir resolviendo identificadores reales a mitad de la secuencia.
--
-- `app.apply_template(...)` lo hace en una sola sentencia, dentro de una sola
-- transacción: o está el plan entero o no está nada.
--
-- OJO A LO QUE **NO** ES: no lleva `security definer`. Se ejecuta con los
-- privilegios de quien llama, así que las políticas de `tasks` siguen
-- decidiendo. Un estudiante que la invoque sobre su propio trabajo es
-- rechazado por `tasks_insert`, igual que si insertara a mano. Ponerle
-- `security definer` para «que funcione» habría convertido una comodidad en un
-- agujero: cualquiera podría llenar de tareas el trabajo de cualquiera.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Ciclos en el grafo de dependencias
-- -----------------------------------------------------------------------------
create or replace function app.assert_no_dependency_cycle()
returns trigger language plpgsql
set search_path = public, pg_temp
as $$
declare
  v_ciclo boolean;
begin
  -- ¿Se puede llegar desde `depends_on_task_id` hasta `task_id` siguiendo las
  -- dependencias? Si se puede, la fila nueva cierra el círculo.
  --
  -- La fila ya está insertada cuando corre el disparador (`after insert`), así
  -- que el recorrido la incluye sin sumarla a mano. La cláusula `cycle` del
  -- estándar deja de expandir un nodo en cuanto se repite, de modo que el
  -- recorrido TERMINA siempre: también si la tabla ya tuviera un ciclo de antes
  -- de esta migración, que es justo el caso en el que un CTE recursivo ingenuo
  -- se quedaría colgado comprobando si puede colgarse.
  with recursive camino(nodo) as (
    select new.depends_on_task_id
    union all
    select d.depends_on_task_id
    from camino c
    join task_dependencies d on d.task_id = c.nodo
  ) cycle nodo set es_ciclo using ruta
  select exists (select 1 from camino where nodo = new.task_id) into v_ciclo;

  if v_ciclo then
    raise exception 'Esa dependencia crearía un ciclo: la tarea acabaría dependiendo de sí misma a través de otras. Revisa el orden del plan.';
  end if;

  return null;
end;
$$;

drop trigger if exists taskdeps_no_cycle on task_dependencies;
create trigger taskdeps_no_cycle
  after insert or update on task_dependencies
  for each row execute function app.assert_no_dependency_cycle();

-- -----------------------------------------------------------------------------
-- 2. Las dos tareas de una dependencia son del mismo trabajo
-- -----------------------------------------------------------------------------
create or replace function app.enforce_dependency_same_work()
returns trigger language plpgsql
set search_path = public, pg_temp
as $$
declare
  v_a uuid;
  v_b uuid;
begin
  -- Lectura directa de `tasks`, sin pasar por RLS: este disparador comprueba un
  -- invariante del dato, no un permiso. Quién puede escribir lo decide
  -- `taskdeps_write`. Por eso la función es `security definer` aunque la de
  -- plantillas no lo sea: aquí se trata de leer dos `work_id` para compararlos,
  -- no de conceder nada.
  select work_id into v_a from tasks where id = new.task_id;
  select work_id into v_b from tasks where id = new.depends_on_task_id;

  if v_a is null or v_b is null then
    raise exception 'Alguna de las dos tareas de la dependencia no existe.';
  end if;

  if v_a <> v_b then
    raise exception 'Una tarea solo puede depender de otra tarea del MISMO trabajo. Las dependencias entre trabajos distintos crearían vínculos que el equipo no puede ver ni resolver.';
  end if;

  return new;
end;
$$;
alter function app.enforce_dependency_same_work() security definer;

drop trigger if exists taskdeps_same_work on task_dependencies;
create trigger taskdeps_same_work
  before insert or update on task_dependencies
  for each row execute function app.enforce_dependency_same_work();

-- Permiso en AMBOS extremos, no solo en el que se escribe.
alter policy taskdeps_select on task_dependencies
  using (
    exists (select 1 from tasks t where t.id = task_id
            and t.work_id in (select app.accessible_work_ids()))
  );

alter policy taskdeps_write on task_dependencies
  using (
    exists (select 1 from tasks t where t.id = task_id and app.can_manage_plan(t.work_id))
    and exists (select 1 from tasks t where t.id = depends_on_task_id and app.can_manage_plan(t.work_id))
  )
  with check (
    exists (select 1 from tasks t where t.id = task_id and app.can_manage_plan(t.work_id))
    and exists (select 1 from tasks t where t.id = depends_on_task_id and app.can_manage_plan(t.work_id))
  );

-- -----------------------------------------------------------------------------
-- 3. Hitos: `met_at` lo pone la base de datos
--
-- `is_met` y `met_at` son dos columnas que cuentan lo mismo, y dos columnas que
-- cuentan lo mismo se desincronizan en cuanto haya dos sitios que las escriban
-- (la interfaz, un script de importación, una corrección a mano en el panel de
-- Supabase). La fecha de cumplimiento la pone el disparador a partir del
-- booleano, y así no hay forma de tener un hito cumplido sin fecha ni una fecha
-- de cumplimiento en un hito pendiente.
-- -----------------------------------------------------------------------------
create or replace function app.set_milestone_met_at()
returns trigger language plpgsql
set search_path = public, pg_temp
as $$
begin
  if new.is_met and (old is null or not old.is_met) then
    new.met_at := now();
  elsif not new.is_met then
    new.met_at := null;
  end if;
  return new;
end;
$$;

drop trigger if exists milestones_met_at on milestones;
create trigger milestones_met_at
  before insert or update on milestones
  for each row execute function app.set_milestone_met_at();

-- -----------------------------------------------------------------------------
-- 4. Aplicación atómica de una plantilla
-- -----------------------------------------------------------------------------
create or replace function app.apply_template(
  p_work     uuid,
  p_template uuid,
  p_start    date default null
)
returns int
language plpgsql
-- SIN `security definer`: ver la cabecera del fichero. Las políticas de `tasks`
-- siguen mandando, de modo que planificar sigue siendo cosa de quien puede
-- planificar.
set search_path = public, pg_temp
as $$
declare
  v_inicio      date;
  v_work_type   uuid;
  v_tpl_type    uuid;
  v_tpl_org     uuid;
  v_work_org    uuid;
  v_fila        record;
  v_nueva       uuid;
  v_padres      jsonb := '{}'::jsonb;   -- order_index de la plantilla -> uuid creado
  v_padre       uuid;
  v_base        int;
  v_total       int := 0;
begin
  -- Se leen trabajo y plantilla a través de RLS a propósito: si quien llama no
  -- puede ver uno de los dos, la función no debe decirle si existe.
  select work_type_id, start_date, organization_id
    into v_work_type, v_inicio, v_work_org
    from academic_works where id = p_work;
  if not found then
    raise exception 'El trabajo no existe o no tienes acceso a él.';
  end if;

  select work_type_id, organization_id into v_tpl_type, v_tpl_org
    from templates where id = p_template and is_active;
  if not found then
    raise exception 'La plantilla no existe, no está activa o no tienes acceso a ella.';
  end if;

  if v_tpl_org <> v_work_org then
    raise exception 'La plantilla pertenece a otra organización.';
  end if;

  -- Una plantilla sin tipo sirve para cualquier trabajo; con tipo, solo para el
  -- suyo. Aplicar la plantilla de un TFG a una tesis daría un plan sin sentido,
  -- y el usuario no tendría forma de saber por qué le ha salido así.
  if v_tpl_type is not null and v_tpl_type <> v_work_type then
    raise exception 'Esa plantilla es de otro tipo de trabajo.';
  end if;

  -- Orden de preferencia para el día cero del plan: lo que pida quien llama,
  -- el inicio real del trabajo, y por último hoy.
  v_inicio := coalesce(p_start, v_inicio, current_date);

  -- `order_index` fija el orden, y `parent_index` apunta al `order_index` del
  -- padre dentro de la MISMA plantilla. Se recorre en orden para que el padre
  -- exista siempre antes que el hijo; si una plantilla apunta hacia adelante,
  -- se dice en vez de dejar la tarea suelta sin avisar.
  select coalesce(max(order_index), -1) + 1 into v_base
    from tasks where work_id = p_work and parent_task_id is null;

  for v_fila in
    select * from template_tasks where template_id = p_template order by order_index
  loop
    v_padre := null;
    if v_fila.parent_index is not null then
      v_padre := (v_padres ->> v_fila.parent_index::text)::uuid;
      if v_padre is null then
        raise exception 'La plantilla está mal formada: la tarea «%» dice depender de la posición % de la plantilla, que todavía no se ha creado. El padre debe ir antes que el hijo.',
          v_fila.title, v_fila.parent_index;
      end if;
    end if;

    insert into tasks (
      work_id, parent_task_id, title, description, priority,
      start_date, due_date, order_index, created_by
    ) values (
      p_work, v_padre, v_fila.title, v_fila.description, v_fila.priority,
      v_inicio + v_fila.offset_days,
      v_inicio + v_fila.offset_days + greatest(v_fila.duration_days, 0),
      v_base + v_fila.order_index, auth.uid()
    )
    returning id into v_nueva;

    v_padres := v_padres || jsonb_build_object(v_fila.order_index::text, v_nueva);
    v_total := v_total + 1;
  end loop;

  if v_total = 0 then
    raise exception 'Esa plantilla no tiene ninguna tarea.';
  end if;

  return v_total;
end;
$$;

-- -----------------------------------------------------------------------------
-- 5. Privilegios de las funciones nuevas
--
-- LA 0007 NO PROTEGE A LAS FUNCIONES FUTURAS, AUNQUE LO PARECÍA. Termina con:
--
--     alter default privileges in schema app revoke all on functions from public;
--
-- que se lee como «y las que vengan, también». No es verdad. Comprobado contra
-- PostgreSQL 16: esa sentencia no deja ninguna fila en `pg_default_acl`, y una
-- función creada después sigue siendo ejecutable por `anon`, que es miembro de
-- PUBLIC. Las tres funciones de disparador de esta migración nacieron abiertas
-- a `anon` por esto mismo.
--
-- No lo descubrí leyendo: lo cazó la prueba estructural [33], que recorre todas
-- las funciones del esquema `app` y exige que `anon` no pueda ejecutar ninguna.
-- Es la segunda vez que una prueba estructural encuentra un agujero de
-- privilegios que la lectura del SQL no veía (la primera, `SECURITY.md`
-- §5.2.ter). De ahí la regla para las migraciones siguientes:
--
--   TODA migración que cree funciones en `app` termina con el `revoke` en
--   bloque de abajo y concede después, una por una, solo las que hagan falta.
--
-- El `revoke` en bloque es inmediato y no toca lo concedido a `authenticated`,
-- así que no deshace los permisos de la 0007: solo cierra lo que PUBLIC abre
-- por su cuenta cada vez que se crea una función. Las de disparador no
-- necesitan permiso alguno —PostgreSQL no comprueba EXECUTE al dispararlas—,
-- de modo que se quedan sin conceder.
-- -----------------------------------------------------------------------------
revoke all on all functions in schema app from public;
revoke all on all functions in schema app from anon;

grant execute on function app.apply_template(uuid, uuid, date) to authenticated;

-- -----------------------------------------------------------------------------
-- 6. Envoltura en `public`, porque PostgREST no ve el esquema `app`
--
-- PostgREST solo expone los esquemas configurados, y en Supabase son `public`,
-- `graphql_public` y `storage`. `app` queda fuera a propósito: es donde viven
-- los ayudantes de las políticas, y no tendría ningún sentido que un cliente
-- pudiera llamarlos. Pero eso significa que `supabase.rpc('apply_template')`
-- NO encontraría la función: aplicar una plantilla desde la interfaz sería
-- imposible.
--
-- De ahí esta envoltura de una línea en `public`. No añade ningún privilegio:
-- tampoco lleva `security definer`, así que la cadena entera —envoltura,
-- función y las inserciones en `tasks`— se ejecuta con los permisos de quien
-- llama. Lo que sí hay que recordar es que todo lo que vive en `public` SÍ lo
-- ve PostgREST, y por tanto también el rol `anon`; de ahí los `revoke`.
-- -----------------------------------------------------------------------------
create or replace function public.apply_template(
  p_work uuid, p_template uuid, p_start date default null
)
returns int language sql
set search_path = public, pg_temp
as $$ select app.apply_template(p_work, p_template, p_start) $$;

revoke all on function public.apply_template(uuid, uuid, date) from public;
revoke all on function public.apply_template(uuid, uuid, date) from anon;
grant execute on function public.apply_template(uuid, uuid, date) to authenticated;

-- -----------------------------------------------------------------------------
-- Comprobaciones de la propia migración
-- -----------------------------------------------------------------------------
do $$
declare
  v_disparadores int;
  v_definer      boolean;
  v_anon         boolean;
begin
  select count(*) into v_disparadores from pg_trigger
   where not tgisinternal
     and tgname in ('taskdeps_no_cycle', 'taskdeps_same_work', 'milestones_met_at');
  if v_disparadores <> 3 then
    raise exception 'Faltan disparadores de la 0012: hay %, se esperaban 3.', v_disparadores;
  end if;

  -- Que `apply_template` NO sea security definer es parte del contrato de
  -- seguridad, no una preferencia de estilo. Se comprueba aquí para que nadie
  -- lo cambie «para que funcione» sin que salte nada.
  select prosecdef into v_definer from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = 'apply_template';
  if v_definer then
    raise exception 'app.apply_template no debe ser SECURITY DEFINER: dejaría planificar a quien no puede.';
  end if;

  select has_function_privilege('anon', p.oid, 'execute') into v_anon
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = 'apply_template';
  if v_anon then
    raise exception 'anon no debe poder ejecutar app.apply_template.';
  end if;

  select prosecdef into v_definer from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'apply_template';
  if v_definer then
    raise exception 'public.apply_template no debe ser SECURITY DEFINER.';
  end if;
  if has_function_privilege('anon', 'public.apply_template(uuid,uuid,date)', 'execute') then
    raise exception 'anon no debe poder ejecutar public.apply_template.';
  end if;

  -- Que ninguna función del esquema quede abierta a `anon`, no solo las de
  -- esta migración: si la siguiente olvida el `revoke`, salta aquí.
  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'app' and has_function_privilege('anon', p.oid, 'execute')
  ) then
    raise exception 'Alguna función de app es ejecutable por anon.';
  end if;

  raise notice 'Migracion 0012 correcta: 3 disparadores, apply_template con privilegios de quien llama, nada abierto a anon.';
end;
$$;


-- #############################################################################
-- ### supabase/migrations/0013_pending_accounts.sql
-- #############################################################################

-- =============================================================================
-- 0013 · Cuentas creadas a mano: hacerlas visibles para poder autorizarlas
--
-- EL PROBLEMA
-- `profiles_select` dice: «veo mi perfil, y veo los perfiles de quien comparte
-- organización conmigo». Es la invariante correcta y no se toca.
--
-- Pero tiene una consecuencia que no se había pensado. Cuando alguien crea un
-- usuario a mano en Authentication → Users del panel de Supabase, el disparador
-- `on_auth_user_created` le crea su fila en `profiles`, y nada más: la
-- pertenencia a la organización es un acto administrativo explícito y no se
-- deduce del registro (y eso está bien: sin ella, el usuario entra y no ve
-- nada). El resultado es que esa cuenta existe pero **no comparte organización
-- con nadie**, así que NO LA VE NADIE, tampoco la administración. El
-- administrador no puede autorizar desde la aplicación a alguien que la
-- aplicación no le deja ver, y se queda sin más salida que escribir a mano en
-- `organization_members` desde el panel de Supabase.
--
-- La cola de invitaciones (0005) cubre el camino previsto —invitar y que el
-- alta se haga sola al aceptar—, pero no este, que es el que se usa cuando se
-- crea la cuenta directamente.
--
-- LA SOLUCIÓN, Y POR QUÉ NO ES UNA POLÍTICA MÁS AMPLIA
-- La tentación es añadir a `profiles_select` algo como «...o soy administrador
-- y el perfil no tiene organización». Funcionaría, pero ensancha la lectura
-- general de `profiles` para siempre y en todas las consultas: cualquier
-- `select * from profiles` de cualquier pantalla empezaría a devolver cuentas
-- ajenas, y el día que alguien añada un filtro mal puesto no se notaría.
--
-- En su lugar se expone UNA función que devuelve exactamente lo que hace falta
-- y nada más: las cuentas sin ninguna pertenencia activa, solo si quien
-- pregunta es administrador de alguna organización. `profiles_select` sigue
-- igual de estrecha, y la excepción está en un sitio único, con nombre, que se
-- puede leer y probar.
--
-- LIMITACIÓN CONOCIDA, escrita a propósito
-- Si algún día este despliegue alojara VARIAS organizaciones independientes,
-- cualquier administrador vería las cuentas pendientes de todas, porque una
-- cuenta sin organización no tiene nada que la vincule a una. Hoy el
-- despliegue es de un solo grupo y el caso no se da. Si se diera, la forma de
-- acotarlo es cruzar con `invitations` por correo y mostrar solo las cuentas
-- cuyo correo tenga una invitación de esa organización; se deja apuntado aquí
-- para no tener que volver a razonarlo.
-- =============================================================================

create or replace function app.is_any_org_admin()
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from organization_members m
    where m.user_id = auth.uid()
      and m.is_active
      and m.role in ('OWNER', 'ADMIN')
  );
$$;

/**
 * Cuentas que existen pero no pertenecen a ninguna organización.
 *
 * Va en `public` porque PostgREST no expone el esquema `app` y la interfaz
 * tiene que poder llamarla.
 */
create or replace function public.pending_accounts()
returns table (id uuid, full_name text, email text, created_at timestamptz)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  -- Quien no administra nada no recibe un error, recibe una lista vacía. Un
  -- error diría «aquí hay algo que no puedes ver», que es más de lo que hace
  -- falta contar. Y la comprobación va DENTRO de la función porque es
  -- `security definer`: sin ella, el `grant` a `authenticated` dejaría la lista
  -- de correos de las cuentas nuevas al alcance de cualquier usuario.
  if not app.is_any_org_admin() then
    return;
  end if;

  return query
    select p.id, p.full_name, p.email, p.created_at
    from profiles p
    where not exists (
      select 1 from organization_members m
      where m.user_id = p.id and m.is_active
    )
    order by p.created_at desc
    limit 200;
end;
$$;

-- Privilegios: el `revoke` en bloque del esquema `app` (ver la cabecera de la
-- 0012) y, para la función de `public`, uno explícito. Todo lo que vive en
-- `public` lo ve PostgREST, y por tanto también `anon`.
revoke all on all functions in schema app from public;
revoke all on all functions in schema app from anon;

revoke all on function public.pending_accounts() from public;
revoke all on function public.pending_accounts() from anon;
grant execute on function public.pending_accounts() to authenticated;

-- -----------------------------------------------------------------------------
-- Comprobaciones de la propia migración
-- -----------------------------------------------------------------------------
do $$
begin
  if has_function_privilege('anon', 'public.pending_accounts()', 'execute') then
    raise exception 'anon no debe poder listar las cuentas pendientes.';
  end if;
  if not has_function_privilege('authenticated', 'public.pending_accounts()', 'execute') then
    raise exception 'authenticated debe poder listar las cuentas pendientes.';
  end if;

  -- `profiles_select` NO debe haberse ensanchado: es el punto de todo esto.
  if pg_get_expr(
       (select polqual from pg_policy where polname = 'profiles_select'),
       (select polrelid from pg_policy where polname = 'profiles_select')
     ) not like '%shares_organization%' then
    raise exception 'profiles_select ha cambiado de forma inesperada.';
  end if;

  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'app' and has_function_privilege('anon', p.oid, 'execute')
  ) then
    raise exception 'Alguna función de app es ejecutable por anon.';
  end if;

  raise notice 'Migracion 0013 correcta: cuentas pendientes visibles solo para la administracion.';
end;
$$;


-- #############################################################################
-- ### supabase/migrations/0014_template_contents.sql
-- #############################################################################

-- =============================================================================
-- 0014 · Plantillas completas: tareas con todo su contenido y material adjunto
--
-- QUÉ FALTABA
-- Una tarea de plantilla solo tenía título, desplazamiento, duración y
-- prioridad. Las tareas reales tienen además descripción, responsable, lista de
-- comprobación y documentos; de todo eso la plantilla solo podía reproducir el
-- esqueleto, así que «aplicar la plantilla» dejaba veinte títulos vacíos que
-- había que rellenar a mano uno por uno. Era la mitad del trabajo que la
-- plantilla venía a ahorrar.
--
-- Lo que se pide es poder dejar preparada la tarea COMPLETA: en qué consiste,
-- quién la hace, y con qué material. El caso concreto: una tarea «revisión de
-- la memoria» con el guion y la rúbrica adjuntos, igual para todos los
-- estudiantes de ese tipo de trabajo.
--
-- LAS CUATRO DECISIONES DE DISEÑO
--
-- 1. LOS FICHEROS SE ENLAZAN, NO SE COPIAN.
--    Al aplicar una plantilla NO se duplica ningún fichero: la tarea creada
--    guarda de qué tarea de plantilla sale (`tasks.template_task_id`) y de ahí
--    cuelga su material. Tres razones, por orden de peso:
--      · Corregir la rúbrica una vez la corrige para todos los trabajos, en
--        curso incluidos. Con copias habría que repasar veinte trabajos, y
--        nadie lo haría: cada estudiante leería una versión distinta.
--      · El plan gratuito da 1 GB de Storage. Una rúbrica de 2 MB copiada en
--        treinta trabajos son 60 MB por un fichero que es el mismo.
--      · Lo que sí es de cada trabajo —el entregable del estudiante— ya tiene
--        su sitio desde la 0010: `documents` con `task_id`. Son dos cosas
--        distintas y conviene que no se confundan: material de referencia que
--        baja de la plantilla, y entregables que suben del trabajo.
--
-- 2. LA LISTA DE COMPROBACIÓN NO NECESITA NADA NUEVO.
--    En las tareas reales los puntos de la lista son subtareas
--    (`tasks.parent_task_id`, ver 0009), y en las plantillas la jerarquía ya
--    existe con `template_tasks.parent_index`. Una tarea de plantilla con hijos
--    produce, al aplicarse, una tarea con su lista de comprobación. No hay
--    tabla nueva ni política nueva: es la misma decisión de la 0009 llevada
--    hasta aquí.
--
-- 3. EL RESPONSABLE SE GUARDA POR FUNCIÓN, NO POR PERSONA.
--    Una plantilla no puede nombrar a nadie: sirve para trabajos que todavía no
--    existen. Pero sí puede decir «esto lo hace quien dirige» o «esto lo hace
--    el estudiante», y eso es justo lo que distingue una tarea de revisión de
--    una de entrega. `template_tasks.assignee_role_id` apunta a `work_roles`, y
--    al aplicar la plantilla se resuelve contra los participantes activos del
--    trabajo. Si nadie tiene esa función, la tarea queda sin responsable: un
--    plan con una tarea sin asignar es mejor que negarse a crear el plan.
--
-- 4. QUIÉN VE EL MATERIAL: toda la organización, y es a propósito.
--    El material de plantilla es lo contrario de un dato personal: son guiones,
--    rúbricas y formatos pensados para que los lean todos los estudiantes de
--    ese perfil. Así que `template_files` se lee como `templates` —cualquier
--    miembro de la organización— y se escribe como ellas —solo la
--    administración—. Nada de esto debe contener datos de ninguna persona
--    concreta; el aviso está también en la interfaz.
--
-- RIESGO ASUMIDO Y DOCUMENTADO
-- `tasks.template_task_id` es `on delete set null`: borrar una tarea de
-- plantilla NO falla y deja sin material a las tareas ya creadas desde ella,
-- sin rastro de cuál era. Es el mismo peligro que las líneas de investigación
-- de la 0013 (prueba [92]), y se trata igual: la base de datos lo permite y la
-- interfaz avisa antes. Lo que no se hace es ponerlo `restrict`, porque
-- entonces una plantilla vieja no se podría limpiar nunca.
--
-- Y al borrar una tarea de plantilla, sus filas de `template_files` caen con
-- ella (`on delete cascade`) pero los OBJETOS de Storage no: eso lo hace la
-- aplicación antes de borrar la fila. Si falla, quedan bytes huérfanos
-- inaccesibles (las políticas del cubo solo dan acceso por plantilla), no un
-- fichero expuesto.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Columnas nuevas
-- -----------------------------------------------------------------------------
alter table template_tasks
  add column if not exists assignee_role_id uuid references work_roles(id) on delete set null;

alter table tasks
  add column if not exists template_task_id uuid references template_tasks(id) on delete set null;

create index if not exists tasks_template_task_id
  on tasks (template_task_id) where template_task_id is not null;

-- -----------------------------------------------------------------------------
-- 2. El material de la plantilla
--
-- Dos orígenes posibles, como en `document_versions` desde la 0002:
-- `storage_path` para un fichero alojado aquí y `external_url` para uno que
-- vive fuera (Drive institucional, la web del departamento). El `check` exige
-- al menos uno: una fila sin ninguno de los dos no es un material, es un
-- registro roto que la interfaz mostraría como un adjunto que no se puede
-- abrir.
--
-- `template_task_id` nulo = material de la plantilla entera (la guía general
-- del TFG), no de una tarea suya.
-- -----------------------------------------------------------------------------
create table if not exists template_files (
  id               uuid primary key default gen_random_uuid(),
  template_id      uuid not null references templates(id) on delete cascade,
  template_task_id uuid references template_tasks(id) on delete cascade,
  title            text not null,
  description      text,
  storage_path     text,
  external_url     text,
  mime_type        text,
  size_bytes       bigint,
  created_by       uuid references profiles(id),
  created_at       timestamptz not null default now(),
  check (storage_path is not null or external_url is not null)
);

create index if not exists template_files_template_id on template_files (template_id);
create index if not exists template_files_task_id
  on template_files (template_task_id) where template_task_id is not null;

-- Un material vinculado a una tarea debe ser de la MISMA plantilla que ella.
-- La integridad referencial no puede expresarlo (son dos caminos distintos
-- hacia `templates`), así que va en un disparador, igual que
-- `app.enforce_document_task_same_work()` de la 0010.
create or replace function app.enforce_template_file_scope()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if new.template_task_id is not null
     and not exists (
       select 1 from template_tasks
       where id = new.template_task_id and template_id = new.template_id
     ) then
    raise exception 'Ese material pertenece a otra plantilla'
      using errcode = 'check_violation';
  end if;
  return new;
end;
$$;

drop trigger if exists template_files_scope on template_files;
create trigger template_files_scope
  before insert or update on template_files
  for each row execute function app.enforce_template_file_scope();

-- -----------------------------------------------------------------------------
-- 3. Políticas: se lee como `templates`, se escribe como `templates`
-- -----------------------------------------------------------------------------
alter table template_files enable row level security;

drop policy if exists tfiles_select on template_files;
drop policy if exists tfiles_write on template_files;

create policy tfiles_select on template_files for select to authenticated
  using (exists (
    select 1 from templates t
    where t.id = template_id and t.organization_id in (select app.my_org_ids())
  ));

create policy tfiles_write on template_files for all to authenticated
  using (exists (
    select 1 from templates t
    where t.id = template_id and app.is_org_admin(t.organization_id)
  ))
  with check (exists (
    select 1 from templates t
    where t.id = template_id and app.is_org_admin(t.organization_id)
  ));

-- -----------------------------------------------------------------------------
-- 4. Storage: un cubo propio para el material de plantilla
--
-- No vale reutilizar `work-documents`: sus políticas deducen la autorización
-- del PRIMER SEGMENTO de la ruta, que allí es un `work_id` (0010). Un material
-- de plantilla no pertenece a ningún trabajo, así que su ruta es
-- `<template_id>/<file_id>/<fichero>` y necesita sus propias políticas. Mezclar
-- las dos convenciones en un cubo sería la forma más fácil de abrirlo por error.
--
-- El cubo es PRIVADO también aquí. Podría ser público —es material de
-- referencia— pero público en Supabase significa legible por internet entero
-- sin sesión, y el repositorio de este proyecto es público: la URL del cubo
-- estaría a la vista. Se descarga con URL firmada de duración corta, como todo
-- lo demás.
-- -----------------------------------------------------------------------------
do $$
begin
  if to_regclass('storage.buckets') is null then
    raise notice 'Sin esquema storage (entorno de pruebas): se omite el cubo.';
    return;
  end if;

  insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values (
    'template-files', 'template-files', false,
    10485760,  -- 10 MB: son guiones y rúbricas, no memorias. Y al ser material
               -- compartido por todos los trabajos, conviene que sea ligero.
    array[
      'application/pdf',
      'application/msword',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'application/vnd.oasis.opendocument.text',
      'application/vnd.ms-powerpoint',
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'application/vnd.ms-excel',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'text/plain', 'text/csv', 'text/markdown',
      'image/png', 'image/jpeg',
      'application/zip', 'application/x-tex'
    ]
  )
  on conflict (id) do update
    set public = false,
        file_size_limit = excluded.file_size_limit,
        allowed_mime_types = excluded.allowed_mime_types;

  raise notice 'Cubo template-files listo (privado, 10 MB por fichero).';
end $$;

-- Leer: cualquier miembro de la organización dueña de la plantilla. Es el mismo
-- criterio que `tfiles_select`, porque de nada sirve proteger la fila si el
-- fichero se descarga igual.
create or replace function app.can_access_template_object(object_name text)
returns boolean language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  t uuid;
begin
  -- El primer segmento es la plantilla. Si no es un uuid, la ruta no la ha
  -- generado esta aplicación: se deniega.
  begin
    t := split_part(object_name, '/', 1)::uuid;
  exception when others then
    return false;
  end;
  return exists (
    select 1 from templates
    where id = t and organization_id in (select app.my_org_ids())
  );
end;
$$;

-- Escribir: solo la administración de la organización, igual que `tfiles_write`.
create or replace function app.can_write_template_object(object_name text)
returns boolean language plpgsql stable security definer
set search_path = public, pg_temp
as $$
declare
  t uuid;
begin
  begin
    t := split_part(object_name, '/', 1)::uuid;
  exception when others then
    return false;
  end;
  return exists (
    select 1 from templates
    where id = t and app.is_org_admin(organization_id)
  );
end;
$$;

do $$
begin
  if to_regclass('storage.objects') is null then
    raise notice 'Sin storage.objects: se omiten las politicas del cubo.';
    return;
  end if;

  execute 'drop policy if exists template_files_select on storage.objects';
  execute 'drop policy if exists template_files_insert on storage.objects';
  execute 'drop policy if exists template_files_update on storage.objects';
  execute 'drop policy if exists template_files_delete on storage.objects';

  execute $p$
    create policy template_files_select on storage.objects for select to authenticated
      using (bucket_id = 'template-files' and app.can_access_template_object(name))
  $p$;
  execute $p$
    create policy template_files_insert on storage.objects for insert to authenticated
      with check (bucket_id = 'template-files' and app.can_write_template_object(name))
  $p$;
  execute $p$
    create policy template_files_update on storage.objects for update to authenticated
      using (bucket_id = 'template-files' and app.can_write_template_object(name))
      with check (bucket_id = 'template-files' and app.can_write_template_object(name))
  $p$;
  execute $p$
    create policy template_files_delete on storage.objects for delete to authenticated
      using (bucket_id = 'template-files' and app.can_write_template_object(name))
  $p$;

  raise notice 'Politicas del cubo template-files aplicadas.';
end $$;

-- -----------------------------------------------------------------------------
-- 5. `app.apply_template` aprende a resolver el responsable y a dejar el enlace
--
-- SIGUE SIN SER `security definer`, y sigue siendo a propósito (prueba [88]):
-- las inserciones pasan por las políticas de `tasks`, de modo que aplicar una
-- plantilla solo puede hacerlo quien podría teclear esas tareas a mano. Que la
-- función resuelva responsables no cambia nada de eso: `work_members` se lee
-- también a través de RLS.
-- -----------------------------------------------------------------------------
create or replace function app.apply_template(p_work uuid, p_template uuid, p_start date default null)
returns integer
language plpgsql
set search_path = public, pg_temp
as $$
declare
  v_inicio      date;
  v_work_type   uuid;
  v_tpl_type    uuid;
  v_tpl_org     uuid;
  v_work_org    uuid;
  v_fila        record;
  v_nueva       uuid;
  v_padres      jsonb := '{}'::jsonb;   -- order_index de la plantilla -> uuid creado
  v_padre       uuid;
  v_asignado    uuid;
  v_base        int;
  v_total       int := 0;
begin
  -- Se leen trabajo y plantilla a través de RLS a propósito: si quien llama no
  -- puede ver uno de los dos, la función no debe decirle si existe.
  select work_type_id, start_date, organization_id
    into v_work_type, v_inicio, v_work_org
    from academic_works where id = p_work;
  if not found then
    raise exception 'El trabajo no existe o no tienes acceso a él.';
  end if;

  select work_type_id, organization_id into v_tpl_type, v_tpl_org
    from templates where id = p_template and is_active;
  if not found then
    raise exception 'La plantilla no existe, no está activa o no tienes acceso a ella.';
  end if;

  if v_tpl_org <> v_work_org then
    raise exception 'La plantilla pertenece a otra organización.';
  end if;

  -- Una plantilla sin tipo sirve para cualquier trabajo; con tipo, solo para el
  -- suyo. Aplicar la plantilla de un TFG a una tesis daría un plan sin sentido,
  -- y el usuario no tendría forma de saber por qué le ha salido así.
  if v_tpl_type is not null and v_tpl_type <> v_work_type then
    raise exception 'Esa plantilla es de otro tipo de trabajo.';
  end if;

  -- Orden de preferencia para el día cero del plan: lo que pida quien llama,
  -- el inicio real del trabajo, y por último hoy.
  v_inicio := coalesce(p_start, v_inicio, current_date);

  -- `order_index` fija el orden, y `parent_index` apunta al `order_index` del
  -- padre dentro de la MISMA plantilla. Se recorre en orden para que el padre
  -- exista siempre antes que el hijo; si una plantilla apunta hacia adelante,
  -- se dice en vez de dejar la tarea suelta sin avisar.
  select coalesce(max(order_index), -1) + 1 into v_base
    from tasks where work_id = p_work and parent_task_id is null;

  for v_fila in
    select * from template_tasks where template_id = p_template order by order_index
  loop
    v_padre := null;
    if v_fila.parent_index is not null then
      v_padre := (v_padres ->> v_fila.parent_index::text)::uuid;
      if v_padre is null then
        raise exception 'La plantilla está mal formada: la tarea «%» dice depender de la posición % de la plantilla, que todavía no se ha creado. El padre debe ir antes que el hijo.',
          v_fila.title, v_fila.parent_index;
      end if;
    end if;

    -- El responsable se guarda en la plantilla como FUNCIÓN y aquí se resuelve
    -- a la persona que la ejerce en ESTE trabajo. `is_primary` primero: si hay
    -- un director principal y un codirector, la tarea de supervisión es del
    -- principal. Si nadie tiene esa función, queda sin responsable a propósito:
    -- negarse a crear el plan por eso sería peor.
    v_asignado := null;
    if v_fila.assignee_role_id is not null then
      select wm.user_id into v_asignado
        from work_members wm
       where wm.work_id = p_work
         and wm.work_role_id = v_fila.assignee_role_id
         and wm.status = 'ACTIVE'
       order by wm.is_primary desc, wm.created_at
       limit 1;
    end if;

    insert into tasks (
      work_id, parent_task_id, title, description, priority,
      start_date, due_date, order_index, assignee_id, template_task_id, created_by
    ) values (
      p_work, v_padre, v_fila.title, v_fila.description, v_fila.priority,
      v_inicio + v_fila.offset_days,
      v_inicio + v_fila.offset_days + greatest(v_fila.duration_days, 0),
      v_base + v_fila.order_index, v_asignado, v_fila.id, auth.uid()
    )
    returning id into v_nueva;

    v_padres := v_padres || jsonb_build_object(v_fila.order_index::text, v_nueva);
    v_total := v_total + 1;
  end loop;

  if v_total = 0 then
    raise exception 'Esa plantilla no tiene ninguna tarea.';
  end if;

  return v_total;
end;
$$;

-- -----------------------------------------------------------------------------
-- 6. Privilegios
--
-- El `revoke` en bloque, otra vez: `alter default privileges ... revoke` no
-- protege a las funciones futuras (comprobado contra PostgreSQL 16, ver el
-- apartado 5 de la 0012), así que toda función nueva en `app` nace ejecutable
-- por PUBLIC —y `anon` es miembro de PUBLIC— hasta que se cierre aquí.
-- -----------------------------------------------------------------------------
revoke all on all functions in schema app from public;
revoke all on all functions in schema app from anon;

grant execute on function app.apply_template(uuid, uuid, date) to authenticated;
grant execute on function app.can_access_template_object(text) to authenticated;
grant execute on function app.can_write_template_object(text) to authenticated;
-- `app.enforce_template_file_scope()` no recibe nada: PostgreSQL no comprueba
-- EXECUTE al disparar un trigger.

-- -----------------------------------------------------------------------------
-- 7. Verificación
-- -----------------------------------------------------------------------------
do $$
declare
  v_abiertas text;
  v_definer  boolean;
begin
  if to_regclass('template_files') is null then
    raise exception 'template_files no existe';
  end if;
  if not exists (
    select 1 from pg_class where relname = 'template_files' and relrowsecurity
  ) then
    raise exception 'template_files sin RLS: seria legible por cualquiera';
  end if;
  if not exists (select 1 from pg_policy where polname = 'tfiles_select') then
    raise exception 'falta la politica tfiles_select';
  end if;
  if not exists (select 1 from pg_policy where polname = 'tfiles_write') then
    raise exception 'falta la politica tfiles_write';
  end if;
  if not exists (
    select 1 from information_schema.columns
    where table_name = 'template_tasks' and column_name = 'assignee_role_id'
  ) then
    raise exception 'template_tasks.assignee_role_id no existe';
  end if;
  if not exists (
    select 1 from information_schema.columns
    where table_name = 'tasks' and column_name = 'template_task_id'
  ) then
    raise exception 'tasks.template_task_id no existe';
  end if;

  -- Que siga sin ser definer no es un detalle: es lo que mantiene el reparto de
  -- permisos al aplicar una plantilla.
  select p.prosecdef into v_definer
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = 'apply_template';
  if v_definer then
    raise exception 'app.apply_template ha pasado a SECURITY DEFINER: eso salta las politicas de tasks';
  end if;

  if not has_function_privilege('authenticated', 'app.can_access_template_object(text)', 'execute') then
    raise exception 'authenticated no puede ejecutar app.can_access_template_object';
  end if;

  -- La comprobación que cazó el agujero de la 0012: ninguna función de `app`
  -- ejecutable por `anon`, se mire como se mire.
  select string_agg(p.proname, ', ') into v_abiertas
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app'
     and has_function_privilege('anon', p.oid, 'execute');
  if v_abiertas is not null then
    raise exception 'anon puede ejecutar funciones de app: %', v_abiertas;
  end if;

  raise notice 'Migracion 0014 correcta: plantillas con tareas completas y material adjunto.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0015_document_comments.sql
-- #############################################################################

-- =============================================================================
-- 0015 · Comentarios sobre la versión de un documento
--
-- QUÉ YA ESTABA Y POR QUÉ NO SERVÍA TAL CUAL
-- `document_comments` existe desde la 0002, con sus cuatro políticas en la
-- 0003, y no se había usado nunca. Al ponerla en marcha aparecen tres cosas que
-- la tabla por sí sola no resuelve.
--
-- 1. EL `work_id` AHORA SE DERIVA, NO SE CREE.
--    La fila lleva `version_id` y `work_id` como dos claves ajenas
--    independientes, así que nada impedía una fila cuya versión perteneciera a
--    un trabajo y cuyo `work_id` dijera otro. Y `work_id` no es un dato
--    cualquiera: es la columna por la que `doccomments_select` decide QUIÉN VE
--    el comentario. Un `work_id` equivocado es un comentario mostrado al grupo
--    de personas equivocado.
--
--    No se valida: se sobrescribe. El disparador BEFORE lo rellena a partir de
--    la versión, y como PostgreSQL aplica el `with check` de RLS DESPUÉS de los
--    disparadores BEFORE, la política acaba decidiendo sobre el trabajo de
--    verdad. Si alguien manda la versión de un trabajo ajeno, el `work_id` pasa
--    a ser el de ese trabajo y la política lo rechaza por no ser miembro. Es
--    mejor que validar y devolver un error: no hay forma de equivocarse.
--
-- 2. `doccomments_insert` EXIGÍA SER MIEMBRO DEL TRABAJO.
--    La administración del grupo no lo es necesariamente, así que no podía
--    comentar una entrega. Es el mismo arreglo que la 0011 hizo con los
--    acuerdos y los participantes de reunión; se añade `app.is_admin_of_work`.
--
-- 3. UN COMENTARIO QUE NADIE VE NO SIRVE DE NADA.
--    Las notificaciones las crean disparadores, nunca el cliente (§5.2.nonies
--    de SECURITY.md), así que hace falta uno. A quién avisa está razonado abajo.
--
-- LO QUE NO SE HACE: anclar el comentario a una página o a un párrafo. Haría
-- falta guardar una posición dentro del fichero, y el fichero puede ser un PDF,
-- un .docx o un enlace a Drive; una posición que no se puede resolver es peor
-- que ninguna. El anclaje es la VERSIÓN, que es la unidad que de verdad existe:
-- «esto, en la v3» se entiende siempre y no se rompe al subir la v4.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. El trabajo del comentario es el de su versión, sin excepción
-- -----------------------------------------------------------------------------
create or replace function app.enforce_doc_comment_scope()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_work uuid;
begin
  select work_id into v_work from document_versions where id = new.version_id;
  if v_work is null then
    raise exception 'La versión comentada no existe'
      using errcode = 'foreign_key_violation';
  end if;
  -- Se impone, no se comprueba: así un cliente que mande otro `work_id` no
  -- consigue nada, ni siquiera un comentario mal colocado.
  new.work_id := v_work;
  return new;
end;
$$;

drop trigger if exists doccomments_scope on document_comments;
create trigger doccomments_scope
  before insert or update on document_comments
  for each row execute function app.enforce_doc_comment_scope();

-- -----------------------------------------------------------------------------
-- 2. La administración del trabajo también puede comentar
-- -----------------------------------------------------------------------------
alter policy doccomments_insert on document_comments
  with check (
    (app.is_work_member(work_id) or app.is_admin_of_work(work_id))
    and author_id = app.uid()
  );

-- -----------------------------------------------------------------------------
-- 3. A quién avisa un comentario
--
-- A tres grupos, en una sola consulta con UNION (que ya quita duplicados):
--   · quien subió la versión, porque el comentario es sobre su entrega;
--   · quien ya había comentado esa versión, para que el hilo funcione en los
--     dos sentidos: si la dirección comenta y el estudiante responde, la
--     respuesta llega a quien preguntó;
--   · quien valida entregables en ese trabajo, para que un comentario del
--     estudiante no se quede sin leer si la dirección aún no había escrito.
--
-- NO se avisa a todos los participantes del trabajo. En un trabajo con tribunal
-- y codirección, cada comentario sobre un borrador generaría media docena de
-- avisos y el buzón dejaría de significar nada, que es la forma habitual de que
-- las notificaciones se vuelvan invisibles.
--
-- `app.notify` se salta a quien actúa, de modo que nadie se avisa a sí mismo.
-- -----------------------------------------------------------------------------
create or replace function app.notify_doc_comment()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  destinatario uuid;
  nombre text;
  etiqueta text;
  quien text;
begin
  select d.name, v.version_label into nombre, etiqueta
    from document_versions v
    join documents d on d.id = v.document_id
   where v.id = new.version_id;

  select p.full_name into quien from profiles p where p.id = new.author_id;

  for destinatario in
        select v.author_id as uid from document_versions v where v.id = new.version_id
    union
        select c.author_id from document_comments c
         where c.version_id = new.version_id and c.id <> new.id
    union
        select m.user_id
          from work_members m
          join work_roles r on r.id = m.work_role_id
         where m.work_id = new.work_id
           and m.status = 'ACTIVE'
           and coalesce((m.permissions->>'can_validate_deliverables')::boolean,
                        r.can_validate_deliverables)
  loop
    perform app.notify(
      destinatario, new.work_id, 'DOCUMENT_COMMENT',
      'Comentario sobre un documento',
      coalesce(quien, 'Alguien') || ' ha comentado ' ||
        coalesce(nombre, 'un documento') || ' · ' || coalesce(etiqueta, 'versión'),
      '/trabajos/' || new.work_id
    );
  end loop;
  return new;
end;
$$;

drop trigger if exists doccomments_notify on document_comments;
create trigger doccomments_notify
  after insert on document_comments
  for each row execute function app.notify_doc_comment();

-- -----------------------------------------------------------------------------
-- 4. Privilegios
--
-- El `revoke` en bloque otra vez: `alter default privileges ... revoke` no
-- protege a las funciones futuras (apartado 5 de la 0012), así que las dos
-- funciones nuevas nacen ejecutables por PUBLIC —y `anon` es miembro de
-- PUBLIC— hasta que se cierre aquí. Las de disparador no necesitan EXECUTE:
-- PostgreSQL no lo comprueba al dispararlas, así que no se concede nada.
-- -----------------------------------------------------------------------------
revoke all on all functions in schema app from public;
revoke all on all functions in schema app from anon;

-- -----------------------------------------------------------------------------
-- 5. Verificación
-- -----------------------------------------------------------------------------
do $$
declare
  v_abiertas text;
  n int;
begin
  select count(*) into n from pg_trigger
   where tgname in ('doccomments_scope', 'doccomments_notify');
  if n <> 2 then
    raise exception 'Faltan disparadores de document_comments: hay % de 2', n;
  end if;

  -- La regla de las notificaciones no ha cambiado: las crea la base de datos.
  if exists (
    select 1 from pg_policies where tablename = 'notifications' and cmd = 'INSERT'
  ) then
    raise exception 'notifications tiene politica de INSERT: las notificaciones solo las crean disparadores';
  end if;

  if not exists (
    select 1 from pg_policies
    where tablename = 'document_comments' and policyname = 'doccomments_insert'
      and with_check like '%is_admin_of_work%'
  ) then
    raise exception 'doccomments_insert no admite a la administracion del trabajo';
  end if;

  select string_agg(p.proname, ', ') into v_abiertas
    from pg_proc p join pg_namespace n2 on n2.oid = p.pronamespace
   where n2.nspname = 'app'
     and has_function_privilege('anon', p.oid, 'execute');
  if v_abiertas is not null then
    raise exception 'anon puede ejecutar funciones de app: %', v_abiertas;
  end if;

  raise notice 'Migracion 0015 correcta: comentarios anclados a la version, con aviso al hilo.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0016_profile_visibility.sql
-- #############################################################################

-- =============================================================================
-- 0016 · Quién puede ver a quién
--
-- EL PROBLEMA
-- `profiles_select` decía: «veo mi perfil y el de cualquiera que comparta
-- organización conmigo». Como este despliegue es UNA organización —el grupo
-- entero—, en la práctica significaba que todo el mundo veía a todo el mundo:
-- nombre, correo, departamento y puesto de los 40 miembros del grupo, también
-- un estudiante de TFG que no tiene relación con nadie salvo su director.
--
-- Eso no es un fallo de pantalla. La pantalla «Personas» era el síntoma; la
-- causa es que la POLÍTICA lo permitía, así que cualquier consulta desde
-- cualquier sitio devolvía lo mismo, y la lista completa de correos del grupo
-- estaba a una petición de distancia de cualquiera con cuenta. Minimizar los
-- datos personales accesibles no se hace ocultando una tabla en el frontend.
--
-- LA REGLA NUEVA: se ve a quien participa en un trabajo que yo puedo ver
--   1. mi propio perfil, siempre;
--   2. quien participa en alguno de los trabajos de `accessible_work_ids()`
--      —los míos, y todos los de la organización si soy administrador—;
--   3. quien pertenece a una organización que yo administro.
--
-- Por qué la 2 se define sobre los TRABAJOS accesibles y no sobre «trabajos
-- donde soy miembro»: porque `wm_select` ya deja leer las filas de
-- `work_members` de esos trabajos. Si `profiles` fuera más estrecho que
-- `work_members`, las pantallas mostrarían participantes sin nombre —filas con
-- un hueco— en lugar de no mostrarlos. Las dos políticas tienen que hablar del
-- mismo conjunto, y ahora lo hacen: una sola expresión, `accessible_work_ids()`.
--
-- POR QUÉ NO SE FILTRA POR `status` DE LA OTRA PERSONA
-- A propósito. Un director que dejó el trabajo el año pasado sigue siendo
-- alguien con quien he trabajado, y su nombre tiene que seguir resolviéndose en
-- las actas, los comentarios y las versiones que firmó. Filtrar por membresía
-- activa convertiría el historial en «Sin nombre», que es peor que inútil:
-- parece un error de datos. Quien SÍ se filtra por actividad es el que mira
-- (dentro de `accessible_work_ids`): si a mí me dieron de baja del trabajo,
-- deja de ser mío y no veo a nadie por esa vía.
--
-- LO QUE ESTO ROMPE, Y CÓMO SE ARREGLA
-- Añadir un participante exige elegir a una persona de una lista, y la lista
-- salía de `profiles`. Un director que no es administrador deja de ver a los
-- codirectores con los que nunca ha coincidido, y no podría añadirlos.
-- La salida NO es devolverle el directorio entero: es
-- `public.find_person_by_email`, que resuelve UN correo exacto. Hay que saber a
-- quién se busca; no se puede pasear por la lista. Es la diferencia entre
-- «localizar a alguien» y «navegar el padrón del grupo».
--
-- `app.shares_organization` se queda, pero ya NO es la regla de visibilidad de
-- perfiles: solo acota la búsqueda por correo al propio grupo.
--
-- LO QUE SIGUE SIENDO VISIBLE PARA CUALQUIERA CON CUENTA (y es correcto)
-- Los catálogos (tipos de trabajo, estados, funciones académicas) y la lista de
-- organizaciones a las que pertenece. No son datos de personas.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Los dos predicados de la regla nueva
-- -----------------------------------------------------------------------------

/**
 * ¿`target` participa en algún trabajo que yo pueda ver?
 *
 * SECURITY DEFINER y sin filtro de `status` sobre `target`: ver la cabecera.
 * La recursión no es un problema porque consulta `work_members`, no `profiles`.
 */
create or replace function app.shares_visible_work(target uuid)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from work_members wm
    where wm.user_id = target
      and wm.work_id in (select app.accessible_work_ids())
  );
$$;

/**
 * ¿Administro alguna organización a la que pertenezca `target`?
 *
 * No vale `is_any_org_admin()`: eso diría «administro algo, luego veo a todo el
 * mundo», y en un despliegue con dos grupos independientes sería falso. Se
 * cruza por organización, que es lo que de verdad autoriza.
 */
create or replace function app.administers_profile(target uuid)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from organization_members suya
    join organization_members mia on mia.organization_id = suya.organization_id
    where suya.user_id = target
      and mia.user_id = auth.uid()
      and mia.is_active
      and mia.role in ('OWNER', 'ADMIN')
  );
$$;

-- -----------------------------------------------------------------------------
-- 2. La política
-- -----------------------------------------------------------------------------
drop policy if exists profiles_select on profiles;
create policy profiles_select on profiles for select to authenticated
  using (
    id = app.uid()
    or app.shares_visible_work(id)
    or app.administers_profile(id)
  );

-- -----------------------------------------------------------------------------
-- 3. Localizar a una persona por su correo exacto
--
-- Para poder añadir participantes sin abrir el directorio. Tres cautelas:
--
--   a) IGUALDAD, no `like`: con un `%` se enumeraría el grupo entero, que es
--      justo lo que esta migración cierra. Se normaliza a minúsculas y se
--      recortan espacios porque el correo se teclea a mano.
--   b) Solo contesta a quien puede añadir gente a algún trabajo: la
--      administración, o quien tiene `can_manage_members` en algún trabajo
--      activo. A un estudiante le devuelve vacío, no un error: no se le
--      confirma que exista algo que no puede ver.
--   c) Solo encuentra a quien comparte organización con quien pregunta.
--
-- Queda una fuga conocida y asumida: quien puede añadir participantes puede
-- confirmar si una dirección concreta tiene cuenta. Es inevitable para poder
-- buscar, y es muchísimo menos que la lista completa.
-- -----------------------------------------------------------------------------
create or replace function app.can_add_people()
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select app.is_any_org_admin() or exists (
    select 1
    from work_members wm
    join work_roles r on r.id = wm.work_role_id
    where wm.user_id = auth.uid()
      and wm.status = 'ACTIVE'
      and (wm.end_date is null or wm.end_date >= current_date)
      and coalesce(
            (wm.permissions ->> 'can_manage_members')::boolean,
            r.can_manage_members
          )
  );
$$;

create or replace function public.find_person_by_email(p_email text)
returns table (id uuid, full_name text, email text, department text)
language sql stable security definer
set search_path = public, pg_temp
as $$
  select p.id, p.full_name, p.email, p.department
  from profiles p
  where app.can_add_people()
    and p.is_active
    and lower(p.email) = lower(trim(coalesce(p_email, '')))
    and trim(coalesce(p_email, '')) <> ''
    and (p.id = auth.uid() or app.shares_organization(p.id))
  limit 1;
$$;

-- -----------------------------------------------------------------------------
-- 4. Privilegios
-- -----------------------------------------------------------------------------
revoke all on all functions in schema app from public;
revoke all on all functions in schema app from anon;

grant execute on function app.shares_visible_work(uuid) to authenticated;
grant execute on function app.administers_profile(uuid)  to authenticated;
grant execute on function app.can_add_people()           to authenticated;

revoke all on function public.find_person_by_email(text) from public;
revoke all on function public.find_person_by_email(text) from anon;
grant execute on function public.find_person_by_email(text) to authenticated;

-- -----------------------------------------------------------------------------
-- 5. Verificación
-- -----------------------------------------------------------------------------
do $$
declare v_abiertas text; v_using text;
begin
  v_using := pg_get_expr(
    (select polqual from pg_policy where polname = 'profiles_select'),
    (select polrelid from pg_policy where polname = 'profiles_select')
  );
  if v_using not like '%shares_visible_work%' or v_using not like '%administers_profile%' then
    raise exception 'profiles_select no aplica la regla nueva: %', v_using;
  end if;
  -- La regla antigua no debe quedar como alternativa: con un `or` de sobra,
  -- seguiria viendose todo el grupo y esta migracion no haria nada.
  if v_using like '%shares_organization%' then
    raise exception 'profiles_select sigue dejando ver a toda la organizacion';
  end if;

  if has_function_privilege('anon', 'public.find_person_by_email(text)', 'execute') then
    raise exception 'anon no debe poder buscar personas por correo.';
  end if;
  if not has_function_privilege('authenticated', 'public.find_person_by_email(text)', 'execute') then
    raise exception 'authenticated debe poder buscar personas por correo.';
  end if;

  select string_agg(p.proname, ', ') into v_abiertas
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app'
     and has_function_privilege('anon', p.oid, 'execute');
  if v_abiertas is not null then
    raise exception 'anon puede ejecutar funciones de app: %', v_abiertas;
  end if;

  raise notice 'Migracion 0016 correcta: solo se ve a quien participa en un trabajo visible.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0017_avatars.sql
-- #############################################################################

-- =============================================================================
-- 0017 · Fotos de perfil
--
-- QUÉ APORTAN, PARA NO HACERLAS POR DECORACIÓN
-- En un tablero con veinte tarjetas, una cara se reconoce de un vistazo y un
-- nombre hay que leerlo. Es lo único que esto mejora, y basta: `avatar_url` ya
-- existía desde la `0001` y cinco consultas ya la traían; nadie la pintaba.
--
-- LA REGLA DE VISIBILIDAD: LA MISMA QUE LA DEL NOMBRE, LITERALMENTE
-- Una foto es un dato personal más revelador que un nombre, así que proteger la
-- fila y dejar el fichero accesible no protegería nada: se vería la cara de
-- cualquiera con la URL. Por eso la `0016` y esta comparten UNA función,
-- `app.can_see_profile`, que es ahora la única definición de «a quién veo»:
--
--   · mi propio perfil;
--   · quien participa en algún trabajo que yo pueda ver;
--   · quien pertenece a una organización que yo administro.
--
-- `profiles_select` se reescribe para llamarla. No cambia de criterio —es la
-- misma expresión de la `0016` metida en una función con nombre—, y a cambio
-- las dos fronteras (la fila y el fichero) **no pueden** divergir: si algún día
-- se afina la regla, se afina en un sitio. Dos políticas que dicen lo mismo con
-- dos textos distintos son dos políticas que acabarán diciendo cosas distintas.
--
-- EL CUBO ES PRIVADO, y aquí pesa más que en los otros dos. Público en Supabase
-- significa legible por internet entero sin sesión; serían las caras del grupo
-- en una URL abierta, indexable, y este repositorio es público. Se sirven con
-- URL firmada de duración corta.
--
-- POR QUÉ `avatar_url` GUARDA UNA RUTA Y NO UNA URL (pese al nombre)
-- Porque la URL de un cubo privado va firmada y **caduca**: guardarla sería
-- guardar algo que mañana no funciona, y nadie sabría por qué. Se guarda la
-- ruta dentro del cubo y se firma al pintar. La columna no se renombra para no
-- romper cinco consultas y los tipos por un nombre; queda dicho aquí y en el
-- componente. El frontend acepta además una URL `http(s)` por si algún perfil
-- tuviera ya una externa.
--
-- LÍMITE DE 2 MB Y REDIMENSIÓN EN EL NAVEGADOR
-- El plan gratuito da 1 GB de Storage. Una foto de móvil son 4-6 MB: cuarenta
-- personas subiendo la suya se comerían un cuarto del cubo para mostrar
-- círculos de 40 px. El cliente la reduce a 256 px antes de subir (~20 kB) y el
-- cubo rechaza lo que pase de 2 MB, que es el cinturón por si el cliente falla.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. La regla de visibilidad, en una sola función
-- -----------------------------------------------------------------------------
create or replace function app.can_see_profile(target uuid)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select target = auth.uid()
      or app.shares_visible_work(target)
      or app.administers_profile(target);
$$;

-- `profiles_select` pasa a usarla. Mismo criterio que la 0016, un solo sitio.
drop policy if exists profiles_select on profiles;
create policy profiles_select on profiles for select to authenticated
  using (app.can_see_profile(id));

-- -----------------------------------------------------------------------------
-- 2. El cubo
-- -----------------------------------------------------------------------------
do $$
begin
  if to_regclass('storage.buckets') is null then
    raise notice 'Sin storage.buckets (entorno de pruebas): se omite el cubo.';
    return;
  end if;

  insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values (
    'avatars', 'avatars', false,
    2097152,  -- 2 MB. El cliente sube ~20 kB; esto es el tope por si no lo hace.
    array['image/webp', 'image/jpeg', 'image/png']
  )
  on conflict (id) do update
    set public = false,
        file_size_limit = excluded.file_size_limit,
        allowed_mime_types = excluded.allowed_mime_types;

  raise notice 'Cubo avatars listo (privado, 2 MB por fichero).';
end $$;

-- -----------------------------------------------------------------------------
-- 3. Autorización de los objetos
--
-- La ruta es `<user_id>/<fichero>`: el primer segmento NO es decorativo, es la
-- llave. Igual que en los cubos de la 0010 y la 0014, cambiar la convención sin
-- cambiar estas funciones abriría el cubo.
-- -----------------------------------------------------------------------------
create or replace function app.avatar_owner(object_name text)
returns uuid language plpgsql immutable
set search_path = public, pg_temp
as $$
declare v uuid;
begin
  -- Si el primer segmento no es un uuid, la ruta no la ha generado esta
  -- aplicación: devuelve null y las dos funciones de abajo deniegan.
  begin
    v := split_part(object_name, '/', 1)::uuid;
  exception when others then
    return null;
  end;
  return v;
end;
$$;

/** Ver la foto de alguien = poder ver su perfil. Una sola regla (apartado 1). */
create or replace function app.can_read_avatar(object_name text)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select app.avatar_owner(object_name) is not null
     and app.can_see_profile(app.avatar_owner(object_name));
$$;

/**
 * Escribir = ser el dueño de la carpeta. Nadie le cambia la foto a nadie.
 *
 * La administración puede BORRAR (abajo, en su propia política) pero no subir:
 * retirar una foto inapropiada es moderación; poner una en nombre de otro no
 * tiene ningún uso legítimo.
 */
create or replace function app.can_write_avatar(object_name text)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select app.avatar_owner(object_name) = auth.uid();
$$;

do $$
begin
  if to_regclass('storage.objects') is null then
    raise notice 'Sin storage.objects: se omiten las politicas del cubo.';
    return;
  end if;

  execute 'drop policy if exists avatars_select on storage.objects';
  execute 'drop policy if exists avatars_insert on storage.objects';
  execute 'drop policy if exists avatars_update on storage.objects';
  execute 'drop policy if exists avatars_delete on storage.objects';

  execute $p$
    create policy avatars_select on storage.objects for select to authenticated
      using (bucket_id = 'avatars' and app.can_read_avatar(name))
  $p$;
  execute $p$
    create policy avatars_insert on storage.objects for insert to authenticated
      with check (bucket_id = 'avatars' and app.can_write_avatar(name))
  $p$;
  execute $p$
    create policy avatars_update on storage.objects for update to authenticated
      using (bucket_id = 'avatars' and app.can_write_avatar(name))
      with check (bucket_id = 'avatars' and app.can_write_avatar(name))
  $p$;
  -- Borrar: el dueño, o quien administre la organización de ese perfil.
  execute $p$
    create policy avatars_delete on storage.objects for delete to authenticated
      using (
        bucket_id = 'avatars'
        and (
          app.can_write_avatar(name)
          or (app.avatar_owner(name) is not null
              and app.administers_profile(app.avatar_owner(name)))
        )
      )
  $p$;

  raise notice 'Politicas del cubo avatars aplicadas.';
end $$;

-- -----------------------------------------------------------------------------
-- 4. Privilegios
-- -----------------------------------------------------------------------------
revoke all on all functions in schema app from public;
revoke all on all functions in schema app from anon;

grant execute on function app.can_see_profile(uuid)   to authenticated;
grant execute on function app.avatar_owner(text)      to authenticated;
grant execute on function app.can_read_avatar(text)   to authenticated;
grant execute on function app.can_write_avatar(text)  to authenticated;

-- -----------------------------------------------------------------------------
-- 5. Verificación
-- -----------------------------------------------------------------------------
do $$
declare v_abiertas text; v_using text; v_publico boolean;
begin
  v_using := pg_get_expr(
    (select polqual from pg_policy where polname = 'profiles_select'),
    (select polrelid from pg_policy where polname = 'profiles_select')
  );
  if v_using not like '%can_see_profile%' then
    raise exception 'profiles_select ya no usa la regla unica: %', v_using;
  end if;

  if to_regclass('storage.buckets') is not null then
    select public into v_publico from storage.buckets where id = 'avatars';
    if v_publico then
      raise exception 'El cubo avatars es PUBLICO: serian las caras del grupo en una URL abierta.';
    end if;
  end if;

  if to_regclass('storage.objects') is not null then
    if (select count(*) from pg_policies
         where tablename = 'objects' and policyname like 'avatars_%') <> 4 then
      raise exception 'Faltan politicas del cubo avatars.';
    end if;
  end if;

  select string_agg(p.proname, ', ') into v_abiertas
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app'
     and has_function_privilege('anon', p.oid, 'execute');
  if v_abiertas is not null then
    raise exception 'anon puede ejecutar funciones de app: %', v_abiertas;
  end if;

  raise notice 'Migracion 0017 correcta: la foto se ve exactamente como el nombre.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0018_role_names.sql
-- #############################################################################

-- =============================================================================
-- 0018 · «Director», no «Director principal»
--
-- EL PORQUÉ, que es de lenguaje y no de modelo
-- El catálogo llamaba `Director principal` a la función `PRIMARY_SUPERVISOR`, y
-- ese nombre se pinta tal cual en la pantalla de Personas, en los informes y en
-- los participantes de cada trabajo. En el uso académico real, quien dirige una
-- tesis o un TFG es **el director**, sin apellido: lo de «principal» solo tiene
-- sentido frente a «codirector», y para eso ya está la palabra «codirector».
--
-- LO QUE NO CAMBIA, Y CONVIENE TENERLO CLARO
--   · El `code` sigue siendo `PRIMARY_SUPERVISOR`. Las políticas RLS leen los
--     FLAGS (`is_supervisory`, `can_manage_plan`…), nunca el nombre ni el
--     código, así que esto no toca la seguridad ni por asomo.
--   · `work_members.is_primary` sigue existiendo y significando otra cosa: de
--     entre varias personas con la MISMA función en un trabajo, cuál es la de
--     referencia. Que el nombre de la función ya no diga «principal» no lo
--     vuelve ambiguo; al contrario, deja de competir con él.
--
-- SE ACTUALIZA CON CUIDADO: solo si el nombre sigue siendo el que puso el
-- catálogo inicial. Si alguien lo ha cambiado a mano desde Administración →
-- Catálogos, esta migración no le pisa su decisión. Un `update` incondicional
-- sobre datos que el usuario puede editar es una forma silenciosa de deshacer
-- el trabajo de otro.
-- =============================================================================

update work_roles
   set name = 'Director'
 where code = 'PRIMARY_SUPERVISOR'
   and name = 'Director principal';

do $$
declare v_nombre text;
begin
  select name into v_nombre from work_roles where code = 'PRIMARY_SUPERVISOR';

  if v_nombre is null then
    raise notice 'Migracion 0018: no existe PRIMARY_SUPERVISOR en este despliegue, nada que hacer.';
  elsif v_nombre = 'Director principal' then
    raise exception 'La funcion sigue llamandose «Director principal» y deberia ser «Director».';
  else
    raise notice 'Migracion 0018 correcta: la funcion se llama «%».', v_nombre;
  end if;
end $$;


-- #############################################################################
-- ### supabase/migrations/0019_template_documents.sql
-- #############################################################################

-- =============================================================================
-- 0019 · Documentos previstos en la plantilla
--
-- EL PROBLEMA
-- Una plantilla sabía qué TAREAS hay que hacer y qué material de referencia hay
-- que leer, pero no qué hay que ENTREGAR. Y lo que hay que entregar en un TFG
-- es siempre lo mismo —memoria, anexos, presentación de la defensa— y lo sabe
-- la coordinación, no cada director por su cuenta. Sin esto, cada trabajo
-- empieza con el panel de documentos en blanco y nadie sabe si falta algo hasta
-- que es tarde.
--
-- LA DECISIÓN QUE ESTO REVIERTE, Y CONVIENE LEERLA
-- La 0010 dejó escrito que un documento sin ninguna versión «no significa nada
-- y ensucia el listado», y el formulario de alta llega a borrar la ficha si
-- falla la subida del fichero para no dejarla vacía. A partir de aquí un
-- documento sin versiones SÍ significa algo: «previsto, todavía sin entregar».
-- No es una contradicción, es un significado nuevo: antes solo podía nacer por
-- un error, y ahora nace a propósito. La interfaz tiene que decirlo con esas
-- palabras —«pendiente de entregar»—, porque una ficha vacía sin explicación
-- sigue pareciendo un fallo.
--
-- LO QUE NO SE COPIA
-- El documento del trabajo NO guarda de qué documento previsto salió. El
-- vínculo tarea → plantilla (`tasks.template_task_id`) existe porque de ahí se
-- lee el material de referencia, que vive en la plantilla y se corrige allí. Un
-- documento, en cambio, es del trabajo en cuanto nace: su nombre se cambia, se
-- le suben versiones y se revisa. Guardar el origen solo serviría para sugerir
-- que corregir la plantilla corrige los trabajos ya creados, y no es verdad.
--
-- `is_required` se guarda y se muestra, pero NO bloquea nada: no impide cerrar
-- un trabajo ni mueve ningún indicador. Marcar algo como obligatorio sirve para
-- que se vea que falta, no para que la aplicación se niegue a continuar.
-- =============================================================================

create table if not exists template_documents (
  id               uuid primary key default gen_random_uuid(),
  template_id      uuid not null references templates(id) on delete cascade,
  -- El tipo se hereda por el documento creado. Opcional: hay entregables que
  -- no encajan en ninguna categoría del catálogo y obligar a clasificarlos
  -- llenaría el catálogo de categorías de una sola fila.
  document_type_id uuid references document_types(id) on delete set null,
  name             text not null,
  description      text,
  is_required      boolean not null default true,
  order_index      int not null default 0,
  created_by       uuid references profiles(id),
  created_at       timestamptz not null default now(),
  constraint template_documents_name_no_vacio check (length(btrim(name)) > 0)
);

create index if not exists template_documents_template_idx
  on template_documents (template_id, order_index);

-- Dos documentos previstos con el mismo nombre en la misma plantilla crearían
-- uno solo en el trabajo (el alta salta los nombres repetidos), así que el
-- segundo se perdería sin avisar. Mejor no admitirlo.
create unique index if not exists template_documents_nombre_unico
  on template_documents (template_id, lower(btrim(name)));

-- -----------------------------------------------------------------------------
-- Políticas: se lee como `templates`, se escribe como `templates`
--
-- Igual que `template_files` (0014): lo lee cualquier miembro de la
-- organización —es material común, sin datos de nadie— y lo escribe solo quien
-- administra la organización. No hay nada personal aquí: son nombres de
-- entregables.
-- -----------------------------------------------------------------------------
alter table template_documents enable row level security;

drop policy if exists tdocs_select on template_documents;
drop policy if exists tdocs_write on template_documents;

create policy tdocs_select on template_documents for select to authenticated
  using (exists (
    select 1 from templates t
    where t.id = template_id and t.organization_id in (select app.my_org_ids())
  ));

create policy tdocs_write on template_documents for all to authenticated
  using (exists (
    select 1 from templates t
    where t.id = template_id and app.is_org_admin(t.organization_id)
  ))
  with check (exists (
    select 1 from templates t
    where t.id = template_id and app.is_org_admin(t.organization_id)
  ));

-- -----------------------------------------------------------------------------
-- `app.apply_template` crea también los documentos previstos
--
-- SIGUE SIN SER `security definer`, y sigue siendo el punto importante: la
-- inserción pasa por `docs_insert`, así que los documentos los crea quien
-- podría crearlos a mano. La función no concede nada.
--
-- NO DUPLICA: se salta los nombres que ya existen en el trabajo. Aplicar dos
-- veces una plantilla duplica las tareas —eso ya era así y tiene sentido, son
-- trabajo por hacer— pero no debe duplicar los entregables: «Memoria» es una,
-- y dos fichas con el mismo nombre no se distinguen en el listado.
--
-- El valor devuelto SIGUE SIENDO el número de tareas creadas. Cambiarlo a algo
-- compuesto obligaría a cambiar la firma, el `grant` y la pantalla, y lo único
-- que aporta es un número que la interfaz ya sabe: cuántos documentos tiene la
-- plantilla que acaba de aplicar.
-- -----------------------------------------------------------------------------
create or replace function app.apply_template(p_work uuid, p_template uuid, p_start date default null)
returns integer
language plpgsql
set search_path = public, pg_temp
as $$
declare
  v_inicio      date;
  v_work_type   uuid;
  v_tpl_type    uuid;
  v_tpl_org     uuid;
  v_work_org    uuid;
  v_fila        record;
  v_nueva       uuid;
  v_padres      jsonb := '{}'::jsonb;   -- order_index de la plantilla -> uuid creado
  v_padre       uuid;
  v_asignado    uuid;
  v_base        int;
  v_total       int := 0;
begin
  -- Se leen trabajo y plantilla a través de RLS a propósito: si quien llama no
  -- puede ver uno de los dos, la función no debe decirle si existe.
  select work_type_id, start_date, organization_id
    into v_work_type, v_inicio, v_work_org
    from academic_works where id = p_work;
  if not found then
    raise exception 'El trabajo no existe o no tienes acceso a él.';
  end if;

  select work_type_id, organization_id into v_tpl_type, v_tpl_org
    from templates where id = p_template and is_active;
  if not found then
    raise exception 'La plantilla no existe, no está activa o no tienes acceso a ella.';
  end if;

  if v_tpl_org <> v_work_org then
    raise exception 'La plantilla pertenece a otra organización.';
  end if;

  -- Una plantilla sin tipo sirve para cualquier trabajo; con tipo, solo para el
  -- suyo. Aplicar la plantilla de un TFG a una tesis daría un plan sin sentido,
  -- y el usuario no tendría forma de saber por qué le ha salido así.
  if v_tpl_type is not null and v_tpl_type <> v_work_type then
    raise exception 'Esa plantilla es de otro tipo de trabajo.';
  end if;

  -- Orden de preferencia para el día cero del plan: lo que pida quien llama,
  -- el inicio real del trabajo, y por último hoy.
  v_inicio := coalesce(p_start, v_inicio, current_date);

  -- `order_index` fija el orden, y `parent_index` apunta al `order_index` del
  -- padre dentro de la MISMA plantilla. Se recorre en orden para que el padre
  -- exista siempre antes que el hijo; si una plantilla apunta hacia adelante,
  -- se dice en vez de dejar la tarea suelta sin avisar.
  select coalesce(max(order_index), -1) + 1 into v_base
    from tasks where work_id = p_work and parent_task_id is null;

  for v_fila in
    select * from template_tasks where template_id = p_template order by order_index
  loop
    v_padre := null;
    if v_fila.parent_index is not null then
      v_padre := (v_padres ->> v_fila.parent_index::text)::uuid;
      if v_padre is null then
        raise exception 'La plantilla está mal formada: la tarea «%» dice depender de la posición % de la plantilla, que todavía no se ha creado. El padre debe ir antes que el hijo.',
          v_fila.title, v_fila.parent_index;
      end if;
    end if;

    -- El responsable se guarda en la plantilla como FUNCIÓN y aquí se resuelve
    -- a la persona que la ejerce en ESTE trabajo. `is_primary` primero: si hay
    -- un director y un codirector, la tarea de supervisión es del primero. Si
    -- nadie tiene esa función, queda sin responsable a propósito: negarse a
    -- crear el plan por eso sería peor.
    v_asignado := null;
    if v_fila.assignee_role_id is not null then
      select wm.user_id into v_asignado
        from work_members wm
       where wm.work_id = p_work
         and wm.work_role_id = v_fila.assignee_role_id
         and wm.status = 'ACTIVE'
       order by wm.is_primary desc, wm.created_at
       limit 1;
    end if;

    insert into tasks (
      work_id, parent_task_id, title, description, priority,
      start_date, due_date, order_index, assignee_id, template_task_id, created_by
    ) values (
      p_work, v_padre, v_fila.title, v_fila.description, v_fila.priority,
      v_inicio + v_fila.offset_days,
      v_inicio + v_fila.offset_days + greatest(v_fila.duration_days, 0),
      v_base + v_fila.order_index, v_asignado, v_fila.id, auth.uid()
    )
    returning id into v_nueva;

    v_padres := v_padres || jsonb_build_object(v_fila.order_index::text, v_nueva);
    v_total := v_total + 1;
  end loop;

  if v_total = 0 then
    raise exception 'Esa plantilla no tiene ninguna tarea.';
  end if;

  -- Los documentos previstos, sin ninguna versión: es la ficha vacía que
  -- significa «pendiente de entregar». La comparación es por nombre
  -- normalizado, y solo ve los documentos NO archivados, porque `docs_select`
  -- filtra `deleted_at is null` y esta función lee a través de RLS. O sea: si
  -- alguien archiva «Memoria» y se vuelve a aplicar la plantilla, «Memoria»
  -- reaparece. Es el precio de no ser `security definer`, y se paga a gusto:
  -- la alternativa es que la función vea filas que quien la llama no ve.
  insert into documents (work_id, document_type_id, name, description, created_by)
  select p_work, td.document_type_id, btrim(td.name), td.description, auth.uid()
    from template_documents td
   where td.template_id = p_template
     and not exists (
       select 1 from documents d
        where d.work_id = p_work
          and lower(btrim(d.name)) = lower(btrim(td.name))
     )
   order by td.order_index;

  return v_total;
end;
$$;

-- -----------------------------------------------------------------------------
-- Privilegios. El `revoke` en bloque, otra vez: `alter default privileges ...
-- revoke` no protege a las funciones futuras (comprobado contra PostgreSQL 16,
-- apartado 5 de la 0012), y `apply_template` se acaba de recrear.
-- -----------------------------------------------------------------------------
revoke all on all functions in schema app from public;
revoke all on all functions in schema app from anon;

grant execute on function app.apply_template(uuid, uuid, date) to authenticated;

-- -----------------------------------------------------------------------------
-- Comprobaciones
-- -----------------------------------------------------------------------------
do $$
declare
  v_rls      boolean;
  v_pol      int;
  v_cuerpo   text;
  v_definer  boolean;
  v_anon     boolean;
begin
  select relrowsecurity into v_rls from pg_class where oid = 'public.template_documents'::regclass;
  if not coalesce(v_rls, false) then
    raise exception 'template_documents se ha creado SIN row level security.';
  end if;

  select count(*) into v_pol from pg_policies
   where schemaname = 'public' and tablename = 'template_documents';
  if v_pol <> 2 then
    raise exception 'template_documents deberia tener 2 politicas y tiene %.', v_pol;
  end if;

  -- El cuerpo para saber QUÉ hace; `prosecdef` para saber CON QUÉ PERMISOS lo
  -- hace. Buscar «security definer» en el texto del cuerpo era el error obvio y
  -- me lo comí: el cuerpo lo menciona en un comentario —justo para explicar que
  -- NO lo es— y la comprobación saltó contra una función correcta.
  select prosrc, prosecdef into v_cuerpo, v_definer
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = 'apply_template';
  if v_cuerpo not like '%template_documents%' then
    raise exception 'app.apply_template no crea los documentos previstos.';
  end if;
  if v_definer then
    raise exception 'app.apply_template no debe ser security definer.';
  end if;

  select has_function_privilege('anon', 'app.apply_template(uuid, uuid, date)', 'execute')
    into v_anon;
  if v_anon then
    raise exception 'anon puede ejecutar app.apply_template.';
  end if;

  raise notice 'Migracion 0019 correcta: la plantilla dice tambien que hay que entregar.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0020_catalog_admin.sql
-- #############################################################################

-- =============================================================================
-- 0020 · Administrar los estados de trabajo y los roles académicos
--
-- QUÉ FALTABA
-- `work_statuses` y `work_roles` solo tenían política de SELECT (0003), así que
-- cambiar «Director principal» por «Director» hubo que hacerlo con una
-- migración, la 0018. Para un nombre, eso es desproporcionado: obliga a pasar
-- por un portátil con Docker, un fichero y un despliegue para corregir una
-- palabra que la dirección ve mal escrita en su pantalla.
--
-- -----------------------------------------------------------------------------
-- LO QUE **NO** SE VA A PODER TOCAR, Y POR QUÉ
--
-- `work_roles` tiene cinco columnas que NO son descriptivas:
--   can_manage_plan, can_see_private_notes, can_validate_deliverables,
--   can_manage_members, is_supervisory (y is_student).
--
-- Las lee `app.has_work_capability`, que es a su vez lo que invocan las
-- políticas de `tasks`, `milestones`, `documents`, `meetings`,
-- `document_comments` y `profiles`. Es decir: **son el modelo de permisos**. Un
-- formulario que las editara sería un formulario que edita RLS en caliente.
-- Marcar `can_see_private_notes` en el rol «Estudiante» publicaría, en ese
-- mismo instante y en todos los trabajos, las notas privadas que la dirección
-- escribió creyéndolas privadas. No habría aviso ni rastro: la siguiente
-- consulta simplemente devolvería más filas.
--
-- Así que esta migración abre lo DESCRIPTIVO y cierra lo demás:
--
--   work_statuses  →  nombre, color, orden, is_terminal, is_active, y crear y
--                     borrar (si nadie lo usa). El `code` es inmutable: el cronograma colorea por
--                     código (`EN_CURSO`) y las pruebas del dominio casan por
--                     código, así que renombrar un código rompe pantallas sin
--                     dar error.
--   work_roles     →  nombre, orden, is_active, y crear y borrar. Lo que NO se
--                     puede es tocar las capacidades, ni dárselas a un rol
--                     nuevo: nace sin ninguna. El catálogo inicial dice que
--                     «las políticas leen los FLAGS, no el code», o sea que un
--                     rol nuevo funciona sin tocar seguridad —y eso solo es
--                     cierto mientras no traiga capacidades—. Dar una capacidad
--                     sigue siendo una migración, revisable y con pruebas.
--                     Borrar un rol en uso lo impide la clave ajena
--                     (`on delete restrict`), no esta migración.
--
-- Y LA PROHIBICIÓN VIVE AQUÍ, NO EN EL FORMULARIO. No pintar los interruptores
-- en la pantalla no protege nada: cualquiera con sesión puede hablar con
-- PostgREST directamente. Lo que lo impide son los dos disparadores de abajo,
-- y esta migración los prueba antes de terminar.
--
-- -----------------------------------------------------------------------------
-- UNA LIMITACIÓN QUE HAY QUE DECIR
-- Estos dos catálogos son GLOBALES: no tienen `organization_id`, a diferencia
-- de `work_types` o `research_lines`. Sus nombres los comparten todas las
-- organizaciones. Hoy hay una sola —el grupo— y por eso es aceptable que su
-- administración pueda renombrarlos. El día que haya una segunda, esto tiene
-- que convertirse en catálogos por organización, y hasta entonces la pantalla
-- lo dice en voz alta.
--
-- Idempotente.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. ¿Es administración de ALGUNA organización?
--
-- `app.is_org_admin(org)` necesita una organización, y estas filas no son de
-- ninguna. Hace falta la pregunta sin argumento.
-- -----------------------------------------------------------------------------
create or replace function app.is_any_org_admin()
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from organization_members m
    where m.user_id = auth.uid()
      and m.is_active
      and m.role in ('OWNER','ADMIN')
  );
$$;

revoke all on function app.is_any_org_admin() from public;
revoke all on function app.is_any_org_admin() from anon;
grant execute on function app.is_any_org_admin() to authenticated;

-- -----------------------------------------------------------------------------
-- 2. Políticas de escritura
-- -----------------------------------------------------------------------------
drop policy if exists statuses_write on work_statuses;
create policy statuses_write on work_statuses for all to authenticated
  using (app.is_any_org_admin())
  with check (app.is_any_org_admin());

-- TRES POLÍTICAS Y NO UNA, por un motivo que no es estético.
--
-- «Un rol nuevo no nace con capacidades» se expresa como un WITH CHECK sobre la
-- fila nueva. Pero WITH CHECK se aplica igual al INSERT y al UPDATE, y en el
-- UPDATE se evalúa sobre la fila RESULTANTE: con una sola política, renombrar
-- «Director» —que tiene `can_manage_plan`— violaría su propio check y quedaría
-- prohibido. Es decir, justo lo que se venía a permitir.
--
-- Y va en la política, no en el disparador, a propósito: el propietario de la
-- tabla NO sufre RLS, así que el catálogo inicial puede seguir creando los
-- cuatro roles con sus capacidades, mientras que cualquiera que entre por la
-- API —que nunca es el propietario— sí la sufre. Un disparador habría cerrado
-- las dos puertas y habría roto toda instalación nueva desde `install.sql`.
drop policy if exists roles_update on work_roles;
drop policy if exists roles_write on work_roles;
drop policy if exists roles_insert on work_roles;
drop policy if exists roles_delete on work_roles;

create policy roles_insert on work_roles for insert to authenticated
  with check (
    app.is_any_org_admin()
    and not (can_manage_plan or can_see_private_notes
             or can_validate_deliverables or can_manage_members)
  );

create policy roles_update on work_roles for update to authenticated
  using (app.is_any_org_admin())
  with check (app.is_any_org_admin());

-- Borrar un rol EN USO lo impide la clave ajena de `work_members`
-- (`on delete restrict`), no esta política: el error llega de PostgreSQL y la
-- pantalla lo traduce.
create policy roles_delete on work_roles for delete to authenticated
  using (app.is_any_org_admin());

-- -----------------------------------------------------------------------------
-- 3. Los disparadores que cierran lo que no es descriptivo
--
-- NO son `security definer`: no necesitan privilegios, solo comparan OLD y NEW.
--
-- LA SALIDA PARA UNA MIGRACIÓN FUTURA: una migración que de verdad tenga que
-- cambiar un permiso hace
--     set local app.migracion_catalogos = 'on';
-- dentro de su transacción. Queda escrito en el fichero de la migración, que es
-- revisable, y no hay forma de ponerlo desde PostgREST: `set local` no viaja en
-- una petición REST.
-- -----------------------------------------------------------------------------
create or replace function app.enforce_status_code_inmutable()
returns trigger language plpgsql
set search_path = public, pg_temp
as $$
begin
  if new.code is distinct from old.code
     and coalesce(current_setting('app.migracion_catalogos', true), '') <> 'on' then
    raise exception 'El codigo de un estado no se puede cambiar (% -> %): el cronograma y el dominio casan por codigo',
      old.code, new.code;
  end if;
  return new;
end;
$$;

drop trigger if exists work_statuses_code_inmutable on work_statuses;
create trigger work_statuses_code_inmutable
  before update on work_statuses
  for each row execute function app.enforce_status_code_inmutable();

create or replace function app.enforce_role_solo_descriptivo()
returns trigger language plpgsql
set search_path = public, pg_temp
as $$
begin
  if coalesce(current_setting('app.migracion_catalogos', true), '') = 'on' then
    return new;
  end if;

  -- Lo de «un rol nuevo nace sin capacidades» NO esta aqui sino en la politica
  -- `roles_insert`, porque el catalogo inicial tiene que poder crear los cuatro
  -- roles con las suyas y el propietario no sufre RLS. Aqui solo se cierra el
  -- cambio POSTERIOR, que es el que convertiria un rol inofensivo en otra cosa.
  if (new.code, new.is_student, new.is_supervisory, new.can_manage_plan,
      new.can_see_private_notes, new.can_validate_deliverables, new.can_manage_members)
     is distinct from
     (old.code, old.is_student, old.is_supervisory, old.can_manage_plan,
      old.can_see_private_notes, old.can_validate_deliverables, old.can_manage_members)
  then
    raise exception 'De un rol solo se pueden cambiar el nombre, el orden y si esta activo: los permisos son el modelo de seguridad y se cambian con una migracion';
  end if;
  return new;
end;
$$;

drop trigger if exists work_roles_solo_descriptivo on work_roles;
create trigger work_roles_solo_descriptivo
  before update on work_roles
  for each row execute function app.enforce_role_solo_descriptivo();

-- Las funciones de disparador tambien son funciones del esquema `app`, y al no
-- ser `security definer` nacen con EXECUTE para `public`, es decir tambien para
-- `anon`. Lo pillo la prueba [33], que comprueba justo eso en TODO el esquema.
-- Un disparador no necesita que nadie tenga EXECUTE: lo invoca el motor.
revoke all on function app.enforce_status_code_inmutable() from public;
revoke all on function app.enforce_status_code_inmutable() from anon;
revoke all on function app.enforce_role_solo_descriptivo() from public;
revoke all on function app.enforce_role_solo_descriptivo() from anon;

-- -----------------------------------------------------------------------------
-- 4. Comprobaciones. Si algo de esto no se cumple, la migración no termina.
-- -----------------------------------------------------------------------------
do $$
declare
  v_codigo text;
  v_falla boolean;
  v_n int;
begin
  -- 4.1 Las políticas están donde deben, y work_roles NO tiene de insert/delete.
  select count(*) into v_n from pg_policies
   where schemaname = 'public' and tablename = 'work_statuses' and policyname = 'statuses_write';
  if v_n <> 1 then raise exception '0020: falta la politica statuses_write'; end if;

  select count(*) into v_n from pg_policies
   where schemaname = 'public' and tablename = 'work_roles'
     and policyname in ('roles_insert','roles_update','roles_delete');
  if v_n <> 3 then
    raise exception '0020: work_roles deberia tener las tres politicas de escritura, y tiene %', v_n;
  end if;

  -- Y NINGUNA que valga para todo a la vez: una politica `for all` traeria de
  -- vuelta el problema que obligo a separarlas (el WITH CHECK del INSERT
  -- aplicandose al UPDATE y prohibiendo renombrar «Director»).
  select count(*) into v_n from pg_policies
   where schemaname = 'public' and tablename = 'work_roles' and cmd = 'ALL'
     and policyname <> 'work_roles_select';
  if v_n <> 0 then
    raise exception '0020: work_roles no debe tener una politica de escritura para todo (%)', v_n;
  end if;

  -- 4.2 Los disparadores no son security definer.
  select bool_or(p.prosecdef) into v_falla
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app'
     and p.proname in ('enforce_status_code_inmutable','enforce_role_solo_descriptivo');
  if coalesce(v_falla, true) then
    raise exception '0020: los disparadores no deben ser security definer';
  end if;

  -- 4.3 `anon` no ejecuta la funcion nueva.
  if has_function_privilege('anon', 'app.is_any_org_admin()', 'execute') then
    raise exception '0020: anon no debe poder ejecutar app.is_any_org_admin';
  end if;

  -- 4.4 Y AHORA LO QUE DE VERDAD IMPORTA: que los disparadores muerdan.
  --     Se intenta de verdad, con los privilegios del propietario, que es el
  --     caso mas favorable que existe. Si pasara aqui, pasaria en cualquier sitio.
  select code into v_codigo from work_statuses order by display_order limit 1;
  if v_codigo is not null then
    begin
      update work_statuses set code = code || '_X' where code = v_codigo;
      raise exception '0020: el disparador NO impidio cambiar el codigo de un estado';
    exception
      when others then
        if position('no se puede cambiar' in sqlerrm) = 0 then raise; end if;
    end;
    raise notice 'CORRECTO: 0020 el codigo de un estado es inmutable';
  end if;

  if exists (select 1 from work_roles) then
    begin
      update work_roles set can_see_private_notes = not can_see_private_notes
       where id = (select id from work_roles order by display_order limit 1);
      raise exception '0020: el disparador NO impidio cambiar un permiso de rol';
    exception
      when others then
        if position('solo se pueden cambiar' in sqlerrm) = 0 then raise; end if;
    end;
    raise notice 'CORRECTO: 0020 los permisos de un rol no se pueden cambiar por la API';
  end if;

  -- 4.5 La politica de INSERT menciona las cuatro capacidades. Comprobar aqui su
  --     EFECTO es imposible: esta migracion corre como propietario y el
  --     propietario no sufre RLS, que es precisamente lo que la hace funcionar.
  --     El comportamiento lo prueba la [147], con una sesion de verdad.
  select count(*) into v_n from pg_policies
   where schemaname = 'public' and tablename = 'work_roles'
     and policyname = 'roles_insert'
     and with_check like '%can_see_private_notes%'
     and with_check like '%can_manage_plan%';
  if v_n <> 1 then
    raise exception '0020: roles_insert no restringe las capacidades de un rol nuevo';
  end if;
  raise notice 'CORRECTO: 0020 un rol nuevo no puede nacer con capacidades';

  -- 4.6 Y que el nombre SÍ se pueda cambiar: una prohibicion que lo prohibe todo
  --     cumple la comprobacion anterior y no sirve para nada.
  if exists (select 1 from work_roles) then
    update work_roles set name = name where id = (select id from work_roles order by display_order limit 1);
    raise notice 'CORRECTO: 0020 el nombre de un rol si se puede cambiar';
  end if;

  raise notice '0020 aplicada: estados y roles administrables, permisos cerrados.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0021_doctypes_and_lifecycle.sql
-- #############################################################################

-- =============================================================================
-- 0021 · Tipos de documento y ciclo de vida por tipo de trabajo, administrables
--
-- QUÉ FALTABA
-- Eran los dos últimos catálogos sin política de escritura y sin pantalla:
--
--   `document_types`      · qué clases de entregable existen (memoria, plan,
--                           estado del arte, póster, anexo de datos…).
--   `work_type_statuses`  · qué estados aplican a cada tipo de trabajo. Es la
--                           regla que permite que la Academia de Alumnos
--                           Internos no pase por «Pendiente de depósito» ni por
--                           «Defendido» sin que eso esté escrito en el código:
--                           un tipo SIN filas aquí admite todos los estados
--                           activos; con filas, solo esos (DATABASE.md §3.2).
--
-- Con esto, la Fase 1 queda cerrada de verdad: su punto 5 pedía administrar
-- desde la interfaz «tipos de trabajo (con sus reglas), estados, roles,
-- titulaciones, líneas y cursos», y el ciclo de vida por tipo era «sus reglas».
--
-- -----------------------------------------------------------------------------
-- LO QUE NO SE PUEDE HACER, Y POR QUÉ
--
-- 1. BORRAR UN TIPO DE DOCUMENTO GLOBAL. `documents.document_type_id` y
--    `template_documents.document_type_id` son `on delete set null`: borrar un
--    tipo **no da error**, deja en blanco el tipo de todos los documentos que lo
--    usaban y no queda rastro de cuál era. En un grupo de investigación eso es
--    perder información histórica sin enterarse. Para los tipos de la propia
--    organización el borrado se permite —la pantalla dice a cuántos documentos
--    afecta antes de hacerlo, como en las líneas de investigación— pero para los
--    globales, que los comparten todas las organizaciones, no: ahí solo se puede
--    RETIRAR (`is_active = false`), que desaparece de los formularios y conserva
--    lo que ya estaba escrito.
--
-- 2. MOVER UN TIPO DE DOCUMENTO DE ORGANIZACIÓN. Esto SÍ necesita un
--    disparador, y el motivo merece quedar escrito porque es fácil de creer al
--    revés: en un UPDATE se evalúa el USING sobre la fila vieja y el WITH CHECK
--    sobre la nueva, de modo que con UNA política cuyas dos condiciones piden lo
--    mismo, cambiar `organization_id` dejaría de cumplir una de las dos. Pero
--    aquí hay DOS políticas permisivas, y PostgreSQL combina con OR los USING
--    entre sí y los WITH CHECK entre sí, **por separado**. Un tipo propio que
--    pasa a global cumple el USING de `doctypes_write` (era propio) y el WITH
--    CHECK de `doctypes_update_global` (ahora es global), así que pasa. Lo
--    comprobó la prueba [152], que fallaba mientras esto se dejaba a las
--    políticas.
--
-- UNA LIMITACIÓN QUE SE DICE, igual que en la 0020: los tipos de documento
-- globales y el ciclo de vida de los tipos de trabajo globales los comparten
-- todas las organizaciones. Hoy hay una —el grupo—, y por eso se admite que su
-- administración los toque.
--
-- Idempotente.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Tipos de documento
-- -----------------------------------------------------------------------------

-- 1.a Los de la propia organización: crear, editar, retirar y borrar.
drop policy if exists doctypes_write on document_types;
create policy doctypes_write on document_types for all to authenticated
  using (organization_id is not null and app.is_org_admin(organization_id))
  with check (organization_id is not null and app.is_org_admin(organization_id));

-- 1.b Los globales: solo UPDATE. Renombrar y retirar, sí; borrar, no (ver arriba).
drop policy if exists doctypes_update_global on document_types;
create policy doctypes_update_global on document_types for update to authenticated
  using (organization_id is null and app.is_any_org_admin())
  with check (organization_id is null and app.is_any_org_admin());

-- 1.c Y la organización de un tipo de documento es inmutable.
--     Ver el punto 2 de la cabecera: con dos políticas permisivas esto NO lo
--     puede impedir el WITH CHECK.
create or replace function app.enforce_doctype_org_inmutable()
returns trigger language plpgsql
set search_path = public, pg_temp
as $$
begin
  if new.organization_id is distinct from old.organization_id
     and coalesce(current_setting('app.migracion_catalogos', true), '') <> 'on' then
    raise exception 'La organizacion de un tipo de documento no se puede cambiar: un tipo global lo comparten todas, y uno propio es de quien lo creo';
  end if;
  return new;
end;
$$;

revoke all on function app.enforce_doctype_org_inmutable() from public;
revoke all on function app.enforce_doctype_org_inmutable() from anon;

drop trigger if exists doctypes_org_inmutable on document_types;
create trigger doctypes_org_inmutable
  before update on document_types
  for each row execute function app.enforce_doctype_org_inmutable();

-- -----------------------------------------------------------------------------
-- 2. Ciclo de vida por tipo de trabajo
--
-- Quién puede: la administración de la organización del tipo de trabajo, y para
-- los tipos GLOBALES —que son los del catálogo inicial: TFG, TFM, TESIS,
-- ACADEMIA— la administración de cualquiera, por lo dicho arriba.
--
-- No hay nada «descriptivo» que proteger aquí: una fila de esta tabla no
-- concede acceso a nada, solo decide qué opciones salen en un desplegable.
-- Equivocarse es visible al instante y se arregla quitando la fila.
-- -----------------------------------------------------------------------------
create or replace function app.can_manage_work_type(wt uuid)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from work_types t
     where t.id = wt
       and case
             when t.organization_id is null then app.is_any_org_admin()
             else app.is_org_admin(t.organization_id)
           end
  );
$$;

revoke all on function app.can_manage_work_type(uuid) from public;
revoke all on function app.can_manage_work_type(uuid) from anon;
grant execute on function app.can_manage_work_type(uuid) to authenticated;

drop policy if exists wtstatuses_write on work_type_statuses;
create policy wtstatuses_write on work_type_statuses for all to authenticated
  using (app.can_manage_work_type(work_type_id))
  with check (app.can_manage_work_type(work_type_id));

-- -----------------------------------------------------------------------------
-- 3. Comprobaciones
-- -----------------------------------------------------------------------------
do $$
declare v_n int; v_definer boolean; v_id uuid;
begin
  -- 3.1 Las políticas están.
  select count(*) into v_n from pg_policies
   where schemaname = 'public'
     and policyname in ('doctypes_write','doctypes_update_global','wtstatuses_write');
  if v_n <> 3 then
    raise exception '0021: faltan politicas de escritura (hay %)', v_n;
  end if;

  -- 3.2 Y la de los globales es SOLO de update: con un `for all` se podrian
  --     borrar, que es justo lo que no debe poder hacerse.
  select count(*) into v_n from pg_policies
   where schemaname = 'public' and policyname = 'doctypes_update_global' and cmd = 'UPDATE';
  if v_n <> 1 then
    raise exception '0021: doctypes_update_global deberia ser solo de UPDATE';
  end if;

  -- 3.3 `anon` no ejecuta la función nueva, y es `security definer` a propósito
  --     (lee `work_types`, que el llamante puede no ver entera).
  if has_function_privilege('anon', 'app.can_manage_work_type(uuid)', 'execute') then
    raise exception '0021: anon no debe poder ejecutar app.can_manage_work_type';
  end if;
  select prosecdef into v_definer from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = 'can_manage_work_type';
  if not coalesce(v_definer, false) then
    raise exception '0021: app.can_manage_work_type debe ser security definer';
  end if;

  -- 3.4 La regla del modelo sigue siendo la que dice DATABASE.md: un tipo sin
  --     filas admite todos los estados. Si el catálogo inicial dejara de tener
  --     la restricción de ACADEMIA, esta migración no es el problema, pero
  --     conviene que salte aquí y no en una pantalla.
  select id into v_id from work_types where code = 'ACADEMIA' and organization_id is null;
  if v_id is not null then
    select count(*) into v_n from work_type_statuses where work_type_id = v_id;
    if v_n = 0 then
      raise warning '0021: ACADEMIA no tiene ciclo de vida propio; admitira todos los estados';
    else
      raise notice 'CORRECTO: 0021 ACADEMIA conserva su ciclo de vida (% estados)', v_n;
    end if;
  end if;

  -- 3.5 Que el disparador de la organizacion muerda, probado de verdad y con los
  --     privilegios del propietario, que es el caso mas favorable.
  select id into v_id from document_types where organization_id is null limit 1;
  if v_id is not null then
    begin
      update document_types
         set organization_id = '00000000-0000-0000-0000-000000000000'
       where id = v_id;
      raise exception '0021: el disparador NO impidio mover un tipo de documento de organizacion';
    exception
      when others then
        if position('no se puede cambiar' in sqlerrm) = 0 then raise; end if;
    end;
    raise notice 'CORRECTO: 0021 la organizacion de un tipo de documento es inmutable';
  end if;

  raise notice '0021 aplicada: tipos de documento y ciclo de vida por tipo, administrables.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0022_global_work_types.sql
-- #############################################################################

-- =============================================================================
-- 0022 · Los tipos de trabajo GLOBALES, administrables
--
-- QUÉ FALLABA, Y CÓMO SE VIO
-- Al editar un tipo de trabajo precargado —TFG, TFM, TESIS, ACADEMIA— la
-- pantalla respondía:
--
--     Cannot coerce the result to a single JSON object [PGRST116]
--     The result contains 0 rows
--
-- No era un fallo de la interfaz. La política `work_types_write` de la 0003
-- exige `organization_id is not null`, así que un UPDATE sobre una fila global
-- no afectaba a NINGUNA fila: PostgreSQL no da error cuando una política
-- descarta filas en un UPDATE, simplemente no las toca, y el cliente pedía una
-- fila de vuelta (`.single()`) y recibía cero. El código de PostgREST que
-- asomaba en el aviso era el síntoma; la causa era que no se podía editar.
--
-- Y la pantalla afirmaba dos cosas que no eran ciertas:
--   · el aviso ámbar del diálogo decía «si lo editas, el cambio afecta a todas
--     las organizaciones», cuando no se podía editar en absoluto;
--   · el pie decía que los datos de un tipo global «solo pueden editarse si se
--     copian a tu organización», un camino que no existe en ninguna parte.
--
-- El mismo agujero dejaba inútil el botón de desactivar de la lista: retirar un
-- tipo es un UPDATE de `is_active`, así que fallaba igual.
--
-- Síntoma gemelo, y por eso se explica aquí: «en todos los tipos pone global
-- menos en Prácticas». Correcto y esperado —Prácticas la creó la organización y
-- los otros vienen del catálogo inicial—, pero era además la razón por la que
-- Prácticas era el ÚNICO tipo editable.
--
-- -----------------------------------------------------------------------------
-- LA DECISIÓN, Y POR QUÉ ESTA Y NO LA OTRA
--
-- Había dos salidas. La primera, ofrecer un «adoptar en mi organización» que
-- copie el tipo global a la organización y edite la copia. Se descarta: deja
-- dos TFG en el catálogo, y el global no se puede ni ocultar —ocultarlo es
-- justamente el UPDATE que no se podía hacer—, con lo que el desplegable de
-- alta de trabajo acabaría con el tipo duplicado para siempre.
--
-- La segunda, que es esta: la administración edita las filas globales, con el
-- mismo razonamiento y los mismos límites que la 0020 y la 0021 ya aplicaron a
-- los estados, los roles y los tipos de documento. Hoy hay UNA organización
-- —el grupo—, los catálogos globales los comparte quien no existe, y el aviso
-- de la pantalla pasa a ser verdad en lugar de mentira.
--
-- SOLO UPDATE, NUNCA DELETE, por lo mismo que en la 0021: un tipo global lo
-- comparten todas las organizaciones, y `academic_works.work_type_id` es
-- `on delete restrict`, que protege los tipos EN USO pero no uno recién creado
-- y sin trabajos. Retirar (`is_active = false`) es reversible y conserva el
-- histórico; borrar no. Los tipos propios de la organización se siguen
-- pudiendo borrar con `work_types_write`, que no se toca.
--
-- Y DOS COSAS QUE SE CIERRAN AL ABRIR ESTA PUERTA:
--
--   1. La ORGANIZACIÓN de un tipo es inmutable. Con dos políticas permisivas,
--      PostgreSQL combina con OR los `USING` entre sí y los `WITH CHECK` entre
--      sí, por separado: no empareja las dos condiciones de la misma política
--      (SECURITY.md §5.2.tervicies, descubierto por la prueba [152] con los
--      tipos de documento). Un tipo global que pasa a propio cumpliría el
--      `USING` de la política nueva y el `WITH CHECK` de `work_types_write`, y
--      el cambio pasaría. Lo impide un disparador, que es lo único que puede.
--
--   2. El CÓDIGO de un tipo es inmutable, como el de los estados en la 0020.
--      La aplicación no casa nunca por código —de eso va el catálogo: evita el
--      `if (tipo === 'TFG')`—, pero el catálogo inicial y la 0021 sí buscan
--      `code = 'ACADEMIA'`, y el `on conflict` del `seed` casa por código. Un
--      TFG renombrado a mano haría que una reinstalación creara un segundo TFG
--      sin avisar. La interfaz ya trataba el código como inmutable al editar
--      («puede estar referenciado»); ahora lo trata también la base de datos,
--      que es donde las prohibiciones se cumplen.
--
-- La salida para una migración futura es la de la 0020: `set local
-- app.migracion_catalogos = 'on'` dentro de su transacción, que queda escrito
-- en un fichero revisable y no viaja en una petición REST.
--
-- Idempotente.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Los tipos globales: solo UPDATE
--
-- `app.is_any_org_admin()` es de la 0020: `app.is_org_admin(org)` necesita una
-- organización y estas filas no son de ninguna.
-- -----------------------------------------------------------------------------
drop policy if exists work_types_update_global on work_types;
create policy work_types_update_global on work_types for update to authenticated
  using (organization_id is null and app.is_any_org_admin())
  with check (organization_id is null and app.is_any_org_admin());

-- -----------------------------------------------------------------------------
-- 2. La organización y el código, inmutables
--
-- NO es `security definer`: no necesita privilegios, solo compara OLD y NEW.
-- -----------------------------------------------------------------------------
create or replace function app.enforce_work_type_inmutables()
returns trigger language plpgsql
set search_path = public, pg_temp
as $$
begin
  if coalesce(current_setting('app.migracion_catalogos', true), '') = 'on' then
    return new;
  end if;

  if new.organization_id is distinct from old.organization_id then
    raise exception 'La organizacion de un tipo de trabajo no se puede cambiar: un tipo global lo comparten todas, y uno propio es de quien lo creo';
  end if;

  if new.code is distinct from old.code then
    raise exception 'El codigo de un tipo de trabajo no se puede cambiar (% -> %): el catalogo inicial y las migraciones casan por codigo',
      old.code, new.code;
  end if;

  return new;
end;
$$;

revoke all on function app.enforce_work_type_inmutables() from public;
revoke all on function app.enforce_work_type_inmutables() from anon;

drop trigger if exists work_types_inmutables on work_types;
create trigger work_types_inmutables
  before update on work_types
  for each row execute function app.enforce_work_type_inmutables();

-- -----------------------------------------------------------------------------
-- 3. Comprobaciones
-- -----------------------------------------------------------------------------
do $$
declare v_n int; v_id uuid; v_org uuid;
begin
  -- 3.1 Las dos políticas de escritura están, la vieja y la nueva.
  select count(*) into v_n from pg_policies
   where schemaname = 'public'
     and policyname in ('work_types_write','work_types_update_global');
  if v_n <> 2 then
    raise exception '0022: faltan politicas de escritura de work_types (hay %)', v_n;
  end if;

  -- 3.2 Y la de los globales es SOLO de update: con un `for all` se podrian
  --     borrar, que es justo lo que no debe poder hacerse.
  select count(*) into v_n from pg_policies
   where schemaname = 'public' and policyname = 'work_types_update_global' and cmd = 'UPDATE';
  if v_n <> 1 then
    raise exception '0022: work_types_update_global deberia ser solo de UPDATE';
  end if;

  -- 3.3 El disparador está.
  select count(*) into v_n from pg_trigger
   where tgname = 'work_types_inmutables' and not tgisinternal;
  if v_n <> 1 then
    raise exception '0022: falta el disparador work_types_inmutables';
  end if;

  -- 3.4 Y MUERDE, probado de verdad y con los privilegios del propietario, que
  --     es el caso mas favorable: si aqui no salta, no salta nunca.
  select id, organization_id into v_id, v_org
    from work_types where organization_id is null limit 1;
  if v_id is not null then
    begin
      update work_types
         set organization_id = '00000000-0000-0000-0000-000000000000'
       where id = v_id;
      raise exception '0022: el disparador NO impidio mover un tipo de trabajo de organizacion';
    exception
      when others then
        if position('no se puede cambiar' in sqlerrm) = 0 then raise; end if;
    end;

    begin
      update work_types set code = code || '_X' where id = v_id;
      raise exception '0022: el disparador NO impidio cambiar el codigo de un tipo de trabajo';
    exception
      when others then
        if position('no se puede cambiar' in sqlerrm) = 0 then raise; end if;
    end;

    raise notice 'CORRECTO: 0022 la organizacion y el codigo de un tipo de trabajo son inmutables';
  end if;

  raise notice '0022 aplicada: los tipos de trabajo globales se editan y se retiran; no se borran.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0023_last_org_admin.sql
-- #############################################################################

-- =============================================================================
-- 0023 · El grupo no se puede quedar sin administradores
--
-- QUÉ SE AÑADE Y POR QUÉ HACE FALTA UNA REGLA
-- Hasta ahora el papel administrativo de una persona (`organization_members.
-- role`) se fijaba al entrar —al autorizar una cuenta pendiente o al invitar— y
-- no había ninguna pantalla para cambiarlo después. La `0023` acompaña a esa
-- pantalla nueva, y con ella aparece un riesgo que antes no existía: quitarse
-- el propio papel.
--
-- PORQUE ESTO NO TIENE VUELTA DESDE LA APLICACIÓN. Conceder el papel de
-- administrador lo permite `org_members_write`, que exige ser administrador
-- (`app.is_org_admin`). Es decir: el único que puede nombrar administradores es
-- un administrador. Si el último se degrada a sí mismo —o se desactiva—, no
-- queda nadie que pueda devolver el papel a nadie: ni él, ni el resto del
-- grupo. La única salida sería un UPDATE a mano en el panel de Supabase.
--
-- Es exactamente la misma trampa que el botón «Retirar» de los tipos de trabajo
-- (7 de noviembre de 2026): una acción de un clic, sin aviso, cuya vuelta atrás
-- no está en la aplicación. Allí la solución fue añadir la vuelta; aquí no se
-- puede, porque el que tendría que deshacerlo es justamente el que se ha
-- quedado sin permiso. Así que lo que se hace es impedirlo.
--
-- -----------------------------------------------------------------------------
-- Y VA EN UN DISPARADOR, NO EN LA PANTALLA
-- Un formulario que no ofrece la opción no protege nada: cualquiera con sesión
-- puede llamar a PostgREST directamente, que es la razón por la que
-- `work-capabilities.ts` no es una medida de seguridad (SECURITY.md §5.2.quater).
-- Tampoco puede ser una política de RLS: una política decide si una fila se deja
-- tocar, mirando esa fila; esto es una condición sobre el CONJUNTO —cuántos
-- administradores quedan— que solo se puede evaluar después del cambio.
--
-- POR ESO ES `AFTER`. Un disparador `BEFORE` tendría que simular el resultado
-- («si esta fila deja de ser administradora, ¿cuántas quedan?»), y simular es
-- justo donde se cuelan los errores. Un `AFTER` cuenta sobre la tabla ya
-- cambiada y deshace la transacción si el resultado no vale. Además, PostgreSQL
-- encola los disparadores `AFTER ... FOR EACH ROW` hasta el final de la
-- sentencia, así que un solo UPDATE que degrade a los dos administradores de
-- golpe también queda cazado: no hay ventana entre fila y fila.
--
-- LO QUE NO SE IMPIDE, a propósito:
--   · INSERT, que nunca puede dejar el grupo sin administradores;
--   · el borrado de la organización entera: sus filas se van en cascada y el
--     disparador se aparta si la organización ya no existe. Protegerlo haría
--     imposible borrar una organización, que es otra cosa;
--   · nombrar a varios administradores, que es justo lo que se pretende.
--
-- La salida para una migración futura es la de la 0020: `set local
-- app.migracion_catalogos = 'on'` dentro de su transacción. Queda escrito en un
-- fichero revisable y no viaja en una petición REST.
--
-- Idempotente.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Y ES `SECURITY DEFINER`, A DIFERENCIA DE LOS DISPARADORES DE LA 0020 Y LA 0021
--
-- Aquellos solo comparan OLD y NEW, así que no necesitan privilegios. Este LEE
-- la tabla para contar, y eso cambia todo: sin `security definer`, la consulta
-- del disparador pasa por RLS con los permisos de quien hizo el cambio.
--
-- La primera versión no lo era y la prueba [161] la tumbó. El caso exacto:
-- el último administrador se desactiva a sí mismo (`is_active = false`).
-- `app.my_org_ids()` solo devuelve las organizaciones donde la pertenencia está
-- ACTIVA, de modo que, en el instante siguiente al cambio, su propia
-- organización ya no era visible para él. La guarda de abajo —«si la
-- organización ya no existe, no hay nada que proteger», puesta para no impedir
-- el borrado de una organización— se cumplía por el motivo equivocado: la
-- organización existía; él había dejado de poder verla. El disparador se
-- apartaba y dejaba pasar justo la operación que venía a impedir.
--
-- Es decir: fallaba ABIERTO, y en silencio. Una comprobación de seguridad que
-- se desactiva sola en el único caso que importa es peor que no tenerla, porque
-- ocupa su sitio. Las comprobaciones que leen tablas van con los privilegios del
-- propietario, como el resto de `app.*`.
-- -----------------------------------------------------------------------------
create or replace function app.enforce_last_org_admin()
returns trigger language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_org    uuid;
  v_admins int;
begin
  if coalesce(current_setting('app.migracion_catalogos', true), '') = 'on' then
    return null;
  end if;

  -- En un DELETE no hay NEW; en un UPDATE, las dos existen. La organización es
  -- inmutable en la práctica, pero se toma de OLD primero por si no lo fuera.
  v_org := coalesce(old.organization_id, new.organization_id);

  -- La organización entera puede haberse ido en cascada. Entonces no hay nada
  -- que proteger: exigir un administrador aquí impediría borrarla.
  if not exists (select 1 from organizations where id = v_org) then
    return null;
  end if;

  select count(*) into v_admins
    from organization_members
   where organization_id = v_org
     and is_active
     and role in ('OWNER','ADMIN');

  if v_admins = 0 then
    raise exception 'El grupo se quedaria sin ningun administrador. Nombra antes a otra persona: el papel de administrador solo lo puede conceder un administrador, asi que sin ninguno no habria forma de recuperarlo desde la aplicacion.';
  end if;

  return null;
end;
$$;

revoke all on function app.enforce_last_org_admin() from public;
revoke all on function app.enforce_last_org_admin() from anon;

drop trigger if exists org_members_last_admin on organization_members;
create trigger org_members_last_admin
  after update or delete on organization_members
  for each row execute function app.enforce_last_org_admin();

-- -----------------------------------------------------------------------------
-- Comprobaciones
-- -----------------------------------------------------------------------------
do $$
declare
  v_n     int;
  v_org   uuid;
  v_admin uuid;
begin
  -- 1. El disparador está, y en las dos operaciones que importan.
  select count(*) into v_n from pg_trigger
   where tgname = 'org_members_last_admin' and not tgisinternal;
  if v_n <> 1 then
    raise exception '0023: falta el disparador org_members_last_admin';
  end if;

  -- 1.bis Y es `security definer`. No es un detalle de estilo: sin eso, la
  --       consulta que cuenta administradores pasa por RLS con los permisos de
  --       quien hizo el cambio, y un administrador que se desactiva deja de ver
  --       su propia organizacion. La comprobacion se apartaria sola justo en el
  --       caso que debe impedir. Lo cazo la prueba [161].
  if not (select prosecdef from pg_proc p
            join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'app' and p.proname = 'enforce_last_org_admin') then
    raise exception '0023: app.enforce_last_org_admin debe ser security definer o falla ABIERTO';
  end if;

  -- 2. Y MUERDE, probado de verdad: se busca una organizacion con UN solo
  --    administrador y se intenta degradarlo. Con los privilegios del
  --    propietario, que es el caso mas favorable: si aqui no salta, no salta
  --    nunca. Si no hay datos todavia (migracion aplicada antes del seed), se
  --    dice y no se finge que se ha comprobado.
  select organization_id into v_org
    from organization_members
   where is_active and role in ('OWNER','ADMIN')
   group by organization_id
  having count(*) = 1
   limit 1;

  if v_org is null then
    raise notice '0023: sin datos para probar el disparador (ninguna organizacion con un unico administrador)';
  else
    select user_id into v_admin
      from organization_members
     where organization_id = v_org and is_active and role in ('OWNER','ADMIN')
     limit 1;

    begin
      update organization_members set role = 'MEMBER'
       where organization_id = v_org and user_id = v_admin;
      raise exception '0023: el disparador NO impidio quedarse sin administradores';
    exception
      when others then
        if position('sin ningun administrador' in sqlerrm) = 0 then raise; end if;
    end;

    begin
      delete from organization_members
       where organization_id = v_org and user_id = v_admin;
      raise exception '0023: el disparador NO impidio borrar al ultimo administrador';
    exception
      when others then
        if position('sin ningun administrador' in sqlerrm) = 0 then raise; end if;
    end;

    -- Y que no sea un disparador que lo bloquea TODO: desactivar a un miembro
    -- normal tiene que seguir funcionando.
    if exists (select 1 from organization_members
                where organization_id = v_org and role = 'MEMBER' and is_active) then
      update organization_members set is_active = false
       where organization_id = v_org and role = 'MEMBER' and is_active
         and user_id = (select user_id from organization_members
                         where organization_id = v_org and role = 'MEMBER' and is_active limit 1);
      -- Se deja como estaba: esto es una comprobacion, no un cambio de datos.
      update organization_members set is_active = true
       where organization_id = v_org and role = 'MEMBER' and not is_active;
    end if;

    raise notice 'CORRECTO: 0023 el ultimo administrador no se puede degradar ni borrar';
  end if;

  raise notice '0023 aplicada: el grupo no se queda sin administradores.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0024_board_columns.sql
-- #############################################################################

-- =============================================================================
-- 0024 · Las columnas del tablero son del TRABAJO, y solo tienen nombre
--
-- QUE RESUELVE
-- El tablero dibujaba una columna por cada valor del `check` de `tasks.status`
-- —Pendiente, En curso, Bloqueada, En revision, Completada— y agrupaba las
-- tarjetas por ese estado. Es decir: el tablero lo decidia el codigo, y el
-- orden dentro de cada columna no lo decidia nadie.
--
-- Esto se parece a Trello, que es lo que se ha pedido: un tablero por trabajo,
-- con las LISTAS que quiera quien lo dirige —«Papers», «Estudios», «Enviado a
-- revision»— y las tarjetas arrastrandose entre ellas y dentro de ellas.
--
-- TRES DECISIONES, Y LAS TRES SE PUEDEN LEER EN LA TABLA
--
-- 1. LAS COLUMNAS SON DEL TRABAJO, no de la organizacion: `work_id`. Un
--    tablero es de un trabajo igual que una lista de Trello es de su tablero.
--    Por eso quien las administra es quien dirige ese trabajo —la politica usa
--    `app.can_manage_plan`, la misma que los hitos y las fases—, y no la
--    administracion del grupo: la direccion de una tesis no tiene por que
--    pedirle a nadie que le cambie el nombre de una columna.
--
-- 2. UNA COLUMNA NO SIGNIFICA NADA. No hay `maps_to`: la columna tiene nombre,
--    color y orden, y ya. El estado de la tarea —`tasks.status`— sigue siendo
--    un dato suyo, independiente, que se ve y se cambia en la propia tarjeta.
--    Mover una tarjeta NO cambia el estado, y cambiar el estado NO mueve la
--    tarjeta. Son dos clasificaciones a la vez, que es justo lo que hace falta:
--    «Papers» no es un estado, y una tarjeta de «Papers» puede estar pendiente
--    o en curso.
--
--    La primera version de esta migracion hacia que cada columna declarase su
--    significado y derivaba `tasks.status` de ella. Sobraba: obligaba a elegir
--    un significado para cada nombre que se inventara, y el significado ya esta
--    en la tarjeta. Lo que si hay que mantener es que el progreso del trabajo,
--    los colores del cronograma, los bloqueos por dependencia y los informes
--    siguen leyendo `tasks.status`, que es lo que hacen desde la 0002: esta
--    migracion no toca ese campo.
--
-- 3. SIN COLUMNAS, EL TABLERO ES EL DE ANTES. Ningun trabajo nace con
--    columnas, y la migracion no siembra ninguna: mientras un trabajo no tenga
--    las suyas, el tablero agrupa por estado exactamente como hasta ahora. Es
--    la unica forma de que esto no sea un cambio obligatorio para quien no lo
--    ha pedido.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Si estaba aplicada la PRIMERA version de esta misma migracion
-- -----------------------------------------------------------------------------
-- Aquella tenia las columnas por organizacion y con `maps_to`. Entre una y
-- otra no hay conversion posible —ni sensata: una columna del grupo no se
-- reparte entre trabajos—, asi que se tira y se vuelve a empezar. Lo que se
-- pierde son las columnas que se hubieran creado, no las tareas: las tarjetas
-- se quedan sin columna, y sin columna el tablero las agrupa por estado, que es
-- el comportamiento de siempre.
do $$
begin
  if exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'board_columns'
       and column_name = 'organization_id'
  ) then
    update tasks set board_column_id = null where board_column_id is not null;
    drop table board_columns cascade;
    raise notice 'AVISO: se descarta la version anterior de board_columns (columnas por organizacion)';
  end if;
end $$;

drop trigger if exists sync_task_board_column on tasks;
drop function if exists app.sync_task_board_column();
drop function if exists app.sync_board_column_meaning();

-- -----------------------------------------------------------------------------
-- Las columnas
-- -----------------------------------------------------------------------------
create table if not exists board_columns (
  id            uuid primary key default gen_random_uuid(),
  work_id       uuid not null references academic_works(id) on delete cascade,
  name          text not null,
  color         text,
  display_order int  not null default 0,
  created_at    timestamptz not null default now(),
  -- Dos columnas con el mismo nombre en el mismo tablero no se distinguen, y
  -- arrastrar una tarjeta a «la de Papers» dejaria de querer decir algo.
  constraint board_columns_nombre_unico unique (work_id, name),
  constraint board_columns_nombre_no_vacio check (char_length(btrim(name)) between 1 and 60)
);

create index if not exists board_columns_work_idx on board_columns (work_id, display_order);

alter table board_columns enable row level security;

-- Las ve cualquiera que vea el trabajo: sin las columnas no se puede dibujar el
-- tablero, y el nombre de una columna no es un dato de nadie.
drop policy if exists board_columns_select on board_columns;
create policy board_columns_select on board_columns for select to authenticated
  using (work_id in (select app.accessible_work_ids()));

-- Y las administra quien planifica ESE trabajo: la direccion, y la
-- administracion del grupo por la via de `app.is_admin_of_work`. La misma
-- politica que los hitos y las fases de la 0003, que es la frase que ya
-- significaba «esto es el plan de trabajo».
drop policy if exists board_columns_write on board_columns;
create policy board_columns_write on board_columns for all to authenticated
  using (app.can_manage_plan(work_id)) with check (app.can_manage_plan(work_id));

-- -----------------------------------------------------------------------------
-- En que columna esta cada tarjeta
-- -----------------------------------------------------------------------------
-- NULL = sin columna. No es un hueco a rellenar: es lo que tienen todas las
-- tareas hasta que alguien crea columnas, y lo que vuelven a tener si se borra
-- la suya.
alter table tasks add column if not exists board_column_id uuid;
alter table tasks drop constraint if exists tasks_board_column_id_fkey;
-- `restrict` y no `set null`: borrar una columna con tarjetas dentro las
-- esparciria sin que nadie lo haya pedido. La aplicacion solo ofrece borrar las
-- vacias, y la base de datos lo garantiza aunque la peticion venga de otro
-- sitio.
alter table tasks add constraint tasks_board_column_id_fkey
  foreign key (board_column_id) references board_columns(id) on delete restrict;

create index if not exists tasks_board_column_idx on tasks (board_column_id);

-- -----------------------------------------------------------------------------
-- La columna tiene que ser del MISMO trabajo que la tarea
-- -----------------------------------------------------------------------------
-- Es lo unico que la clave ajena no puede comprobar, y sin esto una tarjeta
-- podria acabar en el tablero de otro trabajo: invisible donde estaba y
-- apareciendo donde no es.
--
-- `security definer`, y es imprescindible: esta funcion LEE `board_columns`
-- para saber de que trabajo es la columna. Con los permisos de quien escribe,
-- RLS le esconderia precisamente la columna de otro trabajo —la que hay que
-- rechazar—, el `select` no devolveria fila y la comprobacion se apartaria
-- sola. Es el fallo ABIERTO que tumbo la primera version de la 0023
-- (SECURITY.md §5.2.quatervicies.bis): una comprobacion que se desactiva en el
-- unico caso que importa.
create or replace function app.assert_task_board_column_same_work()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare v_work uuid;
begin
  if new.board_column_id is not null
     and (tg_op = 'INSERT' or new.board_column_id is distinct from old.board_column_id)
  then
    select work_id into v_work from board_columns where id = new.board_column_id;
    if not found then
      raise exception 'La columna del tablero no existe' using errcode = 'foreign_key_violation';
    end if;
    if v_work is distinct from new.work_id then
      raise exception 'Esa columna es de otro trabajo' using errcode = 'check_violation';
    end if;
  end if;
  return new;
end;
$$;
revoke all on function app.assert_task_board_column_same_work() from public;

drop trigger if exists assert_task_board_column_same_work on tasks;
create trigger assert_task_board_column_same_work
  before insert or update on tasks
  for each row execute function app.assert_task_board_column_same_work();

-- -----------------------------------------------------------------------------
-- De paso: la marca de completado, en un solo sitio
-- -----------------------------------------------------------------------------
-- `completed_at` la ponia el cliente al cambiar el estado desde el desplegable.
-- Cualquier otra via de cambiar el estado —la lista de comprobacion, una
-- peticion a PostgREST— dejaba una tarea COMPLETADA sin `completed_at`, y una
-- tarea asi no aparece en ningun recuento por fechas: no da error, falta de los
-- informes. Aqui se decide una vez y para todas las vias.
--
-- Solo rellena lo que falta: una fecha de completado puesta a mano —poner al
-- dia una tarea que se termino la semana pasada— se respeta.
create or replace function app.sync_task_completed_at()
returns trigger language plpgsql
set search_path = public, pg_temp
as $$
begin
  if new.status = 'COMPLETADA' and new.completed_at is null then
    new.completed_at := now();
  elsif new.status <> 'COMPLETADA' and new.completed_at is not null then
    new.completed_at := null;
  end if;
  return new;
end;
$$;
revoke all on function app.sync_task_completed_at() from public;

drop trigger if exists sync_task_completed_at on tasks;
create trigger sync_task_completed_at
  before insert or update on tasks
  for each row execute function app.sync_task_completed_at();

-- -----------------------------------------------------------------------------
-- Lo que puede tocar quien no planifica: su columna y su sitio
-- -----------------------------------------------------------------------------
-- `app.enforce_task_update_scope()` (0003) enumeraba lo que NO puede cambiar
-- quien no tiene `can_manage_plan`, y en esa lista estaba `order_index`, con el
-- argumento de que ordenar el tablero es planificar.
--
-- Con un tablero que se arrastra, ese argumento se vuelve contra si mismo:
-- soltar una tarjeta ESCRIBE una posicion, siempre. Si se permite cambiar de
-- columna pero no la posicion, el gesto falla con «Solo puede actualizarse el
-- estado de la tarea», que no le dice nada a quien acaba de arrastrar su propia
-- tarea. Y RLS ya limita el daño: `tasks_update` solo le deja escribir las
-- filas donde es responsable, asi que mueve SUS tarjetas y ninguna otra.
--
-- Lo que sigue prohibido es lo que cambia el plan: titulo, descripcion,
-- responsable, prioridad, fechas, trabajo, tarea padre e hito.
create or replace function app.enforce_task_update_scope()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if app.can_manage_plan(new.work_id) then
    return new;
  end if;
  if (new.title, new.description, new.assignee_id, new.priority, new.start_date,
      new.due_date, new.work_id, new.parent_task_id, new.milestone_id)
     is distinct from
     (old.title, old.description, old.assignee_id, old.priority, old.start_date,
      old.due_date, old.work_id, old.parent_task_id, old.milestone_id)
  then
    raise exception 'Solo puede actualizarse el estado de la tarea y su sitio en el tablero';
  end if;
  return new;
end;
$$;
revoke all on function app.enforce_task_update_scope() from public;

-- -----------------------------------------------------------------------------
-- Autocomprobaciones
-- -----------------------------------------------------------------------------
do $$
begin
  if not exists (select 1 from pg_policy where polname = 'board_columns_write') then
    raise exception '0024: falta la politica board_columns_write';
  end if;
  -- Que las columnas sean del TRABAJO no es un detalle de forma: de ahi sale
  -- que las administre la direccion y no la administracion del grupo.
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'board_columns' and column_name = 'work_id'
  ) then
    raise exception '0024: board_columns tiene que ser del trabajo (falta work_id)';
  end if;
  if exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'board_columns' and column_name = 'maps_to'
  ) then
    raise exception '0024: board_columns.maps_to sigue ahi; una columna solo tiene nombre';
  end if;
  if not exists (
    select 1 from pg_trigger t join pg_proc p on p.oid = t.tgfoid
     where t.tgname = 'assert_task_board_column_same_work' and p.prosecdef
  ) then
    raise exception '0024: el disparador assert_task_board_column_same_work no existe o no es security definer (fallaria ABIERTO)';
  end if;
  if not exists (
    select 1 from pg_trigger where tgname = 'sync_task_completed_at'
  ) then
    raise exception '0024: falta el disparador sync_task_completed_at';
  end if;
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'tasks' and column_name = 'board_column_id'
  ) then
    raise exception '0024: falta tasks.board_column_id';
  end if;
  raise notice 'CORRECTO: 0024 columnas del tablero, del trabajo y con nombre libre';
end $$;


-- #############################################################################
-- ### supabase/migrations/0025_tasks_papelera.sql
-- #############################################################################

-- =============================================================================
-- 0025 · Borrar una tarea deja de ser definitivo
--
-- QUE PASO
-- La papelera del icono de la tarjeta hacia `delete from tasks`: borrado real,
-- en cascada sobre sus subtareas, de un solo clic y sin preguntar nada. Una
-- tarea borrada sin querer NO SE PODIA RECUPERAR de ninguna manera desde la
-- aplicacion: `tasks` no tenia `deleted_at`, y ningun disparador registraba el
-- contenido de lo borrado en `activity_logs`. Paso de verdad, el 8 de noviembre
-- de 2026.
--
-- Y era una incoherencia dentro del propio modelo: los trabajos se archivan
-- desde la 0008 (`deleted_at` + pantalla de archivados), los documentos y los
-- comentarios tambien. Lo mas fragil del plan de trabajo —una tarea, que se
-- borra con un icono que esta al lado de todo lo demas— era lo unico sin vuelta
-- atras.
--
-- QUE HACE ESTA MIGRACION
--   1. `tasks.deleted_at`: borrar es archivar.
--   2. La politica de SELECT deja ver lo archivado a quien puede planificar, y
--      solo a quien puede planificar. Esto NO es un detalle: PostgreSQL exige
--      que la fila resultante de un UPDATE siga siendo visible para quien lo
--      ejecuta, asi que sin esto archivar fallaria; y un archivado invisible
--      para todos seria un borrado con otro nombre. Es la leccion de la 0008
--      (SECURITY.md §5.2.quinquies), aplicada aqui desde el principio.
--   3. Archivar una tarea se lleva sus SUBTAREAS, y restaurarla las devuelve.
--      Sin eso, los puntos de la lista de comprobacion de una tarea archivada
--      se quedarian sueltos: sin padre visible no los ve nadie, pero siguen
--      contando en cualquier consulta que los sume.
--   4. Quien solo informa de lo suyo no archiva ni restaura: `deleted_at` entra
--      en la lista de campos que `app.enforce_task_update_scope` protege.
--
-- El borrado definitivo sigue existiendo (`tasks_delete`, para quien
-- planifica), pero ahora es una segunda decision que se toma mirando la
-- papelera, y no el efecto de pulsar un icono.
-- =============================================================================

alter table tasks add column if not exists deleted_at timestamptz;

-- Las listas normales lo filtran en el repositorio (`.is('deleted_at', null)`),
-- igual que los trabajos archivados. Este indice es para la papelera.
create index if not exists tasks_papelera_idx on tasks (work_id, deleted_at)
  where deleted_at is not null;

-- -----------------------------------------------------------------------------
-- Ver lo archivado: quien planifica, y nadie mas
-- -----------------------------------------------------------------------------
drop policy if exists tasks_select on tasks;
create policy tasks_select on tasks for select to authenticated
  using (
    work_id in (select app.accessible_work_ids())
    and (deleted_at is null or app.can_manage_plan(work_id))
  );

-- -----------------------------------------------------------------------------
-- Archivar una tarea se lleva sus subtareas; restaurarla, las devuelve
-- -----------------------------------------------------------------------------
-- `security definer` porque tiene que alcanzarlas TODAS. Con los permisos de
-- quien escribe, la politica de UPDATE de `tasks` podria descartarle alguna
-- fila —y un UPDATE con filas descartadas no da error—, dejando media lista de
-- comprobacion archivada y la otra media no, en silencio.
--
-- La recursion termina sola: el `where` exige que la subtarea tenga un
-- `deleted_at` distinto del que se le va a poner, asi que la segunda vuelta no
-- encuentra nada que escribir.
create or replace function app.cascade_task_soft_delete()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  update tasks set deleted_at = new.deleted_at
   where parent_task_id = new.id
     and deleted_at is distinct from new.deleted_at;
  return null;
end;
$$;
revoke all on function app.cascade_task_soft_delete() from public;

drop trigger if exists cascade_task_soft_delete on tasks;
create trigger cascade_task_soft_delete
  after update of deleted_at on tasks
  for each row when (new.deleted_at is distinct from old.deleted_at)
  execute function app.cascade_task_soft_delete();

-- -----------------------------------------------------------------------------
-- Quien no planifica no archiva
-- -----------------------------------------------------------------------------
-- Se reescribe entera (venia de la 0024) para añadir `deleted_at` a la lista.
-- Mover su tarjeta y cambiar su estado, si; hacer desaparecer la tarea del plan
-- de trabajo, no: eso es planificar.
create or replace function app.enforce_task_update_scope()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if app.can_manage_plan(new.work_id) then
    return new;
  end if;
  if (new.title, new.description, new.assignee_id, new.priority, new.start_date,
      new.due_date, new.work_id, new.parent_task_id, new.milestone_id, new.deleted_at)
     is distinct from
     (old.title, old.description, old.assignee_id, old.priority, old.start_date,
      old.due_date, old.work_id, old.parent_task_id, old.milestone_id, old.deleted_at)
  then
    raise exception 'Solo puede actualizarse el estado de la tarea y su sitio en el tablero';
  end if;
  return new;
end;
$$;
revoke all on function app.enforce_task_update_scope() from public;

-- -----------------------------------------------------------------------------
-- Autocomprobaciones
-- -----------------------------------------------------------------------------
do $$
begin
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'tasks' and column_name = 'deleted_at'
  ) then
    raise exception '0025: falta tasks.deleted_at';
  end if;
  -- Que la politica de SELECT mencione `deleted_at`: sin eso, o no se puede
  -- archivar, o lo archivado no lo ve nadie.
  if not exists (
    select 1 from pg_policies
     where schemaname = 'public' and tablename = 'tasks' and policyname = 'tasks_select'
       and qual like '%deleted_at%'
  ) then
    raise exception '0025: tasks_select no mira deleted_at; archivar seria imposible o irreversible';
  end if;
  if not exists (
    select 1 from pg_trigger t join pg_proc p on p.oid = t.tgfoid
     where t.tgname = 'cascade_task_soft_delete' and p.prosecdef
  ) then
    raise exception '0025: falta cascade_task_soft_delete (o no es security definer): las subtareas se quedarian sueltas';
  end if;
  if (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
       where n.nspname = 'app' and p.proname = 'enforce_task_update_scope') not like '%deleted_at%' then
    raise exception '0025: enforce_task_update_scope no protege deleted_at; cualquiera podria archivar su tarea';
  end if;
  raise notice 'CORRECTO: 0025 la papelera de tareas, con vuelta atras';
end $$;


-- #############################################################################
-- ### supabase/migrations/0026_task_color.sql
-- #############################################################################

-- =============================================================================
-- 0026 · Un color por tarea
--
-- QUE RESUELVE
-- Con las columnas libres de la 0024, el tablero contesta «¿donde esta esto?».
-- Falta la otra pregunta, la que cruza con esa: «¿de que es?». En un plan con
-- treinta tareas repartidas en «Papers», «Estudios» y «Escritura», lo que no se
-- ve de un vistazo es cuales son del mismo asunto, o cuales son las dos que hay
-- que sacar esta semana.
--
-- Es la etiqueta de color de Trello, con una diferencia deliberada: NO LLEVA
-- NOMBRE NI SIGNIFICADO. Un color no declara nada, igual que una columna no
-- declara nada (0024): quien planifica decide que quiere decir el violeta, y la
-- aplicacion no tiene ninguna opinion. Lo unico que hace con el color es
-- pintarlo y dejar filtrar por el.
--
-- `color` es `text` nullable y sin `check`: el catalogo de tonos vive en
-- `src/lib/utils.ts` y lo comprueba `scripts/check-tones.sh` sobre el CSS
-- compilado. Un `check` aqui obligaria a una migracion para añadir un color, y
-- un tono que no exista pinta gris por `toneClass`, que es la degradacion
-- correcta: una tarjeta con un color viejo se sigue leyendo.
--
-- NULL es «sin color», y es el valor de todas las tareas que ya existen: esto
-- no cambia ni una pantalla hasta que alguien pinte algo.
-- =============================================================================

alter table tasks add column if not exists color text;

-- -----------------------------------------------------------------------------
-- El color lo pone quien planifica
-- -----------------------------------------------------------------------------
-- Se reescribe `app.enforce_task_update_scope` (venia de la 0025) para añadir
-- `color` a la lista de campos protegidos.
--
-- POR QUE AQUI SI Y EN `board_column_id` NO: mover una tarjeta es informar de
-- por donde va lo tuyo, y el gesto es de quien hace el trabajo. Pintarla es
-- clasificar el plan entero con un criterio que solo conoce quien lo hizo —el
-- color no significa nada por si mismo—, asi que si cada cual pintara el suyo,
-- el criterio dejaria de existir y nadie veria un error: solo colores que no
-- quieren decir nada.
--
-- Si no se añadiera a la lista, el estudiante podria pintar su tarea y esto no
-- daria ningun aviso: la columna no esta protegida por defecto, lo esta por
-- figurar aqui.
create or replace function app.enforce_task_update_scope()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if app.can_manage_plan(new.work_id) then
    return new;
  end if;
  if (new.title, new.description, new.assignee_id, new.priority, new.start_date,
      new.due_date, new.work_id, new.parent_task_id, new.milestone_id,
      new.deleted_at, new.color)
     is distinct from
     (old.title, old.description, old.assignee_id, old.priority, old.start_date,
      old.due_date, old.work_id, old.parent_task_id, old.milestone_id,
      old.deleted_at, old.color)
  then
    raise exception 'Solo puede actualizarse el estado de la tarea y su sitio en el tablero';
  end if;
  return new;
end;
$$;
revoke all on function app.enforce_task_update_scope() from public;

-- -----------------------------------------------------------------------------
-- Autocomprobaciones
-- -----------------------------------------------------------------------------
do $$
begin
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'tasks' and column_name = 'color'
  ) then
    raise exception '0026: falta tasks.color';
  end if;
  -- La lista de campos protegidos es lo unico que impide que cualquiera repinte
  -- el plan, y es una lista escrita a mano: se comprueba que `color` este.
  if (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
       where n.nspname = 'app' and p.proname = 'enforce_task_update_scope') not like '%color%' then
    raise exception '0026: enforce_task_update_scope no protege color; cualquiera podria repintar el plan';
  end if;
  -- Y que no se haya perdido lo que protegia antes, que es el riesgo de
  -- reescribir una funcion entera en cada migracion.
  if (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
       where n.nspname = 'app' and p.proname = 'enforce_task_update_scope') not like '%deleted_at%' then
    raise exception '0026: la reescritura ha perdido la proteccion de deleted_at (0025)';
  end if;
  raise notice 'CORRECTO: 0026 un color por tarea, sin significado';
end $$;


-- #############################################################################
-- ### supabase/migrations/0027_cambio_de_correo.sql
-- #############################################################################

-- =============================================================================
-- 0027 · El correo se cambia, y el perfil sigue siendo el mismo
--
-- POR QUE
-- Quien pierde su correo institucional —cambia de centro, se le acaba el
-- contrato, le renombran el dominio— no puede entrar. La salida que quedaba era
-- crear otra cuenta, y eso ROMPE EL HISTORIAL: la identidad de esta aplicacion
-- es el perfil (`profiles.id`), y de el cuelgan las relaciones academicas, las
-- tareas, los comentarios, las actas y el registro de actividad. Una cuenta
-- nueva es otra persona para la base de datos, y el trabajo de la anterior se
-- queda a nombre de un perfil que ya no usa nadie.
--
-- Asi que el correo tiene que poder cambiar SIN cambiar el perfil. El cambio de
-- verdad lo hace Supabase Auth (`auth.updateUser({ email })`, con confirmacion
-- por enlace), que es quien manda sobre las credenciales. Lo que falta, y es lo
-- que hace esta migracion, son las dos mitades que no estaban:
--
--   1. QUE EL PERFIL SIGA A LA CUENTA. `profiles.email` es la copia que lee la
--      aplicacion —el directorio, la ficha de la persona, los avisos—. Nadie la
--      actualizaba al cambiar el correo en auth: la persona entraba con el
--      nuevo y el grupo seguia viendo el viejo. Sin ningun error.
--
--   2. QUE EL PERFIL NO PUEDA DESVIARSE. `profiles_update_self` (0003) deja a
--      cada cual escribir su propia fila ENTERA, columna de correo incluida. O
--      sea que cualquiera podia poner en su perfil un correo que no es el de su
--      cuenta: seguiria entrando con el suyo, y en el directorio del grupo
--      apareceria el de otra persona. Es una suplantacion barata y silenciosa.
--
-- Las dos se resuelven con el mismo criterio: el correo del perfil NO es un dato
-- editable, es el reflejo de `auth.users.email`.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. El perfil sigue a la cuenta
-- -----------------------------------------------------------------------------
-- `security definer` porque escribe `public.profiles` desde un disparador de
-- `auth.users`: la sesion que confirma un cambio de correo no es la de nadie que
-- tenga permiso sobre esa fila.
--
-- Vale para las dos vias, y eso es justamente lo que se busca: la persona lo
-- cambia desde «Mi perfil», o la administracion se lo cambia desde el panel de
-- Supabase cuando el enlace no llega. En los dos casos el perfil se entera.
create or replace function app.sync_profile_email()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  update public.profiles
     set email = new.email, updated_at = now()
   where id = new.id;
  return new;
end;
$$;
revoke all on function app.sync_profile_email() from public;

drop trigger if exists on_auth_user_email_changed on auth.users;
create trigger on_auth_user_email_changed
  after update of email on auth.users
  for each row when (new.email is distinct from old.email)
  execute function app.sync_profile_email();

-- -----------------------------------------------------------------------------
-- 2. El perfil no se desvia de la cuenta
-- -----------------------------------------------------------------------------
-- Un cambio de `profiles.email` solo se admite si deja la fila diciendo lo que
-- dice `auth.users`. El disparador de arriba cumple la condicion —escribe
-- exactamente el correo nuevo de la cuenta—; una peticion a PostgREST con otro
-- valor, no.
--
-- `security definer` para poder leer `auth.users`, que no es legible para
-- `authenticated`. Si no lo fuera, el `select` no devolveria fila, el correo de
-- la cuenta se leeria como nulo y la comprobacion rechazaria TODO cambio,
-- incluido el legitimo: fallaria cerrada, que es menos grave que lo contrario
-- pero deja el cambio de correo sin funcionar y sin motivo visible.
create or replace function app.enforce_profile_email_matches_auth()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare v_cuenta text;
begin
  if new.email is distinct from old.email then
    select email into v_cuenta from auth.users where id = new.id;
    if new.email is distinct from v_cuenta then
      raise exception 'El correo del perfil es el de la cuenta: se cambia desde «Mi perfil» y se confirma por correo'
        using errcode = 'insufficient_privilege';
    end if;
  end if;
  return new;
end;
$$;
revoke all on function app.enforce_profile_email_matches_auth() from public;

drop trigger if exists enforce_profile_email on profiles;
create trigger enforce_profile_email
  before update of email on profiles
  for each row execute function app.enforce_profile_email_matches_auth();

-- -----------------------------------------------------------------------------
-- Autocomprobaciones
-- -----------------------------------------------------------------------------
do $$
begin
  if not exists (
    select 1 from pg_trigger t join pg_proc p on p.oid = t.tgfoid
     where t.tgname = 'on_auth_user_email_changed' and p.prosecdef
  ) then
    raise exception '0027: falta on_auth_user_email_changed (o no es security definer): el perfil seguiria diciendo el correo viejo';
  end if;
  if not exists (
    select 1 from pg_trigger t join pg_proc p on p.oid = t.tgfoid
     where t.tgname = 'enforce_profile_email' and p.prosecdef
  ) then
    raise exception '0027: falta enforce_profile_email (o no es security definer): cualquiera podria poner en su perfil el correo de otro';
  end if;
  raise notice 'CORRECTO: 0027 el correo se cambia en la cuenta y el perfil lo sigue';
end $$;


-- #############################################################################
-- ### supabase/migrations/0028_perfil_linkedin.sql
-- #############################################################################

-- =============================================================================
-- 0028 · LinkedIn en el perfil
--
-- Un campo mas en `profiles`, al lado de ORCID y por el mismo motivo: en un
-- grupo de investigacion la identidad profesional de cada cual vive fuera, y la
-- ficha de una persona sirve para llegar a ella. ORCID lleva a su produccion
-- cientifica; LinkedIn, a su trayectoria, que es lo que miran los estudiantes
-- que acaban y la gente de fuera del mundo academico.
--
-- SIN `check` DE FORMATO, a proposito. El formato se valida en el formulario
-- (`src/schemas` y la pantalla del perfil), no aqui, por lo mismo que el maximo
-- de directores: un `check` sobre una direccion de un sitio ajeno es una regla
-- que caduca cuando ese sitio cambia de URL, y cambiarla pide una migracion. Lo
-- que si hace la aplicacion es no fabricar enlaces: guarda la direccion
-- completa y la pinta tal cual, asi que un valor raro es un enlace que no
-- lleva a ningun sitio y no una pantalla rota.
--
-- NO HACE FALTA NINGUNA POLITICA NUEVA, y conviene decir por que: la
-- visibilidad de `profiles` es POR FILA (`app.can_see_profile`, 0016 y 0017),
-- de modo que una columna nueva hereda exactamente la misma regla —solo la ve
-- quien tiene relacion academica con esa persona, o quien la administra—. Es la
-- cara buena de lo que la 0027 descubrio por el lado malo: una politica decide
-- que filas, no que columnas. Aqui es justo lo que se quiere; alli hizo falta un
-- disparador porque habia una columna que no debia ser editable.
-- =============================================================================

alter table profiles add column if not exists linkedin_url text;

do $$
begin
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'profiles' and column_name = 'linkedin_url'
  ) then
    raise exception '0028: falta profiles.linkedin_url';
  end if;
  raise notice 'CORRECTO: 0028 LinkedIn en el perfil';
end $$;


-- #############################################################################
-- ### supabase/migrations/0029_comentarios_editables.sql
-- #############################################################################

-- =============================================================================
-- 0029 · Un comentario lo edita quien lo escribio, y solo el texto
--
-- Hasta ahora un comentario solo se podia borrar. Eso convierte cualquier
-- errata en «borrar y volver a escribir», que en un hilo de seguimiento no es
-- lo mismo: el comentario cambia de sitio, pierde su fecha y las respuestas
-- que colgaran de el se quedan sin padre.
--
-- QUIEN PUEDE: solo el autor. Eso NO ES NUEVO y conviene decirlo, porque es la
-- razon de que esta migracion sea corta: `comments_update` (0003) ya exige
-- `author_id = app.uid()` en el `using` y en el `with check`. La direccion del
-- trabajo no puede reescribir lo que dijo otro, y un administrador de la
-- organizacion tampoco. Lo que falta aqui son las dos cosas que esa politica
-- no puede dar.
--
-- 1. QUE LA FECHA DE EDICION SEA VERDAD
-- `comments.updated_at` existe desde la 0002 pero nadie la tocaba: la tabla se
-- quedo sin el disparador `set_updated_at` que si tienen `academic_works`,
-- `work_members` y `tasks`. La pantalla marca los comentarios editados con esa
-- fecha, y una marca que depende de que el cliente se acuerde de mandarla es
-- una marca en la que no se puede confiar: cualquiera que hable con la API
-- directamente edita sin dejar rastro. Con el disparador, el rastro lo pone la
-- base de datos.
--
-- 2. QUE EDITAR SEA CAMBIAR EL TEXTO, Y NADA MAS
-- Una politica de RLS decide QUE FILAS se pueden tocar, no QUE COLUMNAS: es la
-- misma limitacion que encontro la 0027 con el correo del perfil, y se resuelve
-- igual, con un disparador. Sin el, el autor de un comentario podia cambiarle
-- el `work_id` —el `using` solo mira el autor, no la pertenencia al trabajo— y
-- plantar su comentario en el hilo de un trabajo del que no es miembro. No lo
-- veria (`comments_select` si comprueba el acceso), pero los miembros de ese
-- trabajo si verian aparecer el comentario de un desconocido.
--
-- Se congelan `work_id`, `entity_type`, `entity_id`, `author_id` y
-- `created_at`. Quedan editables `content`, `mentions` y `deleted_at`, que es
-- por donde pasa el borrado logico.
--
-- LAS MENCIONES NO SE REPITEN AL EDITAR, y no hace falta tocar nada para eso:
-- `comments_notify_mentions` (0011) es `after insert`, no `after update`. Si
-- algun dia se pasa a avisar tambien al editar, habra que decidir antes que
-- pasa con quien ya recibio el aviso.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. La fecha de edicion la pone la base de datos
-- -----------------------------------------------------------------------------
drop trigger if exists comments_updated_at on comments;
create trigger comments_updated_at
  before update on comments
  for each row execute function app.set_updated_at();

-- -----------------------------------------------------------------------------
-- 2. Un comentario no se muda de sitio ni cambia de autor
-- -----------------------------------------------------------------------------
create or replace function app.enforce_comment_immutable_columns()
returns trigger language plpgsql
set search_path = public, pg_temp
as $$
begin
  if new.work_id     is distinct from old.work_id
  or new.entity_type is distinct from old.entity_type
  or new.entity_id   is distinct from old.entity_id
  or new.author_id   is distinct from old.author_id
  or new.created_at  is distinct from old.created_at then
    raise exception 'De un comentario solo se puede cambiar el texto'
      using errcode = 'insufficient_privilege';
  end if;
  return new;
end;
$$;
revoke all on function app.enforce_comment_immutable_columns() from public;

drop trigger if exists enforce_comment_immutable on comments;
create trigger enforce_comment_immutable
  before update on comments
  for each row execute function app.enforce_comment_immutable_columns();

-- -----------------------------------------------------------------------------
-- 3. Comprobacion
-- -----------------------------------------------------------------------------
do $$
declare n int;
begin
  select count(*) into n from pg_trigger
   where tgrelid = 'public.comments'::regclass
     and tgname in ('comments_updated_at', 'enforce_comment_immutable');
  if n <> 2 then
    raise exception '0029: faltan disparadores en comments (hay %, se esperaban 2)', n;
  end if;
  raise notice '0029 OK: los comentarios se editan, y solo en su texto.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0030_el_alumno_participa.sql
-- #############################################################################

-- =============================================================================
-- 0030 · El alumno participa en su trabajo
--
-- QUE CAMBIA, Y POR QUE
-- El modelo trataba al estudiante como alguien a quien se le planifica: podia
-- cambiar el estado de SU tarea, moverla de columna y poco mas. Todo lo demas
-- —escribir los pasos de su propio trabajo, convocar una reunion, poner sus
-- hitos, corregir la metodologia que ha escrito el— pasaba por pedirselo a la
-- direccion. Para una tesis de cuatro anos eso no es una salvaguarda: es un
-- cuello de botella que convierte la herramienta en algo que solo usa quien
-- dirige.
--
-- LO QUE NO SE TOCA, Y ES LO IMPORTANTE DE ESTA MIGRACION:
--   · El PROGRESO ACADEMICO sigue siendo de la direccion. La columna dice
--     literalmente «a juicio del supervisor»: un alumno que se pone el 100 %
--     convierte el dato en ruido.
--   · El ESTADO DEL TRABAJO, las fechas, el tipo, el programa y el curso,
--     tambien. Son el expediente, no el contenido.
--   · El RESPONSABLE de una tarea lo decide quien planifica. Asignarse trabajo
--     a uno mismo es planificar.
--   · ARCHIVAR una tarea, igual.
--   · Las NOTAS PRIVADAS de supervision siguen invisibles para el estudiante
--     (`can_see_private_notes` se fuerza a falso si alguna funcion activa es de
--     estudiante). Esta migracion no las roza.
--
-- Las cuatro cosas que se conceden —puntos de lista y edicion de la tarea
-- propia, reuniones, hitos y contenido academico— son del TRABAJO DE UNO: no
-- dan acceso a nada ajeno, porque todas las funciones de abajo comprueban el
-- trabajo.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. ¿Soy el alumno de este trabajo?
--
-- Se mira la FUNCION ACADEMICA (`work_roles.is_student`), no el rol
-- administrativo: ser administrador del grupo no te hace alumno de nada, y al
-- reves, el alumno de un trabajo no tiene nada que hacer en otro. La condicion
-- de `end_date` es la misma que usa `app.has_work_capability`: una relacion
-- academica terminada deja de dar derechos sin tener que borrar la fila, que es
-- lo que conserva el historial.
-- -----------------------------------------------------------------------------
create or replace function app.is_work_student(work uuid)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
      from work_members wm
      join work_roles r on r.id = wm.work_role_id
     where wm.work_id = work
       and wm.user_id = auth.uid()
       and wm.status = 'ACTIVE'
       and r.is_student
       and (wm.end_date is null or wm.end_date >= current_date)
  );
$$;
revoke all on function app.is_work_student(uuid) from public;
revoke all on function app.is_work_student(uuid) from anon;
grant execute on function app.is_work_student(uuid) to authenticated;

-- -----------------------------------------------------------------------------
-- 2. Las reuniones del trabajo
--
-- UNA FUNCION Y NO LA CONDICION REPETIDA TRES VECES. La 0011 existe justamente
-- porque `meetings_write` admitia administracion y las politicas de
-- participantes y acuerdos no: un administrador creaba una reunion y despues no
-- podia anadirle a nadie. Incoherencia, no decision. Con las tres politicas
-- mirando al mismo sitio, eso no puede volver a pasar.
-- -----------------------------------------------------------------------------
create or replace function app.can_manage_meetings(work uuid)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select app.is_work_supervisor(work)
      or app.is_admin_of_work(work)
      or app.is_work_student(work);
$$;
revoke all on function app.can_manage_meetings(uuid) from public;
revoke all on function app.can_manage_meetings(uuid) from anon;
grant execute on function app.can_manage_meetings(uuid) to authenticated;

alter policy meetings_write on meetings
  using (app.can_manage_meetings(work_id))
  with check (app.can_manage_meetings(work_id));

alter policy mparts_write on meeting_participants
  using (exists (
    select 1 from meetings m where m.id = meeting_id and app.can_manage_meetings(m.work_id)
  ))
  with check (exists (
    select 1 from meetings m where m.id = meeting_id and app.can_manage_meetings(m.work_id)
  ));

alter policy agreements_write on meeting_agreements
  using (app.can_manage_meetings(work_id))
  with check (app.can_manage_meetings(work_id));

-- -----------------------------------------------------------------------------
-- 3. Los hitos
--
-- Un hito es una fecha que hay que cumplir —deposito, defensa, envio de un
-- articulo—, y quien la cumple es el alumno. Que tuviera que pedir que le
-- apunten la suya era el ejemplo mas claro del cuello de botella.
-- -----------------------------------------------------------------------------
alter policy milestones_write on milestones
  using (app.can_manage_plan(work_id) or app.is_work_student(work_id))
  with check (app.can_manage_plan(work_id) or app.is_work_student(work_id));

-- -----------------------------------------------------------------------------
-- 4. Los puntos de la lista de comprobacion
--
-- Un punto es una subtarea (`tasks.parent_task_id`), asi que crear uno es un
-- INSERT en `tasks`, que exigia `can_manage_plan`. Resultado: el alumno podia
-- MARCAR los puntos de su tarea desde la 0009, pero no escribirlos, que es lo
-- que se hace con una lista de comprobacion.
--
-- `t.work_id = work` NO SOBRA: sin esa comprobacion, quien tenga una tarea
-- asignada podria insertar una fila con el `work_id` de otro trabajo y el
-- `parent_task_id` de la suya, y la fila aparecerian en el plan ajeno. La
-- politica solo mira lo que se le pide que mire.
-- -----------------------------------------------------------------------------
create or replace function app.is_checklist_point_of_mine(parent uuid, work uuid)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select parent is not null
     and exists (
       select 1 from tasks t
        where t.id = parent
          and t.assignee_id = auth.uid()
          and t.work_id = work
          and t.deleted_at is null
     );
$$;
revoke all on function app.is_checklist_point_of_mine(uuid, uuid) from public;
revoke all on function app.is_checklist_point_of_mine(uuid, uuid) from anon;
grant execute on function app.is_checklist_point_of_mine(uuid, uuid) to authenticated;

alter policy tasks_insert on tasks
  with check (
    app.can_manage_plan(work_id)
    or app.is_checklist_point_of_mine(parent_task_id, work_id)
  );

-- `tasks_delete` NO se toca: el borrado definitivo sigue siendo de quien
-- planifica. Quitar un punto de la lista no pasa por ahi —se archiva, y la
-- papelera de la 0025 lo devuelve—, asi que lo decide el disparador de abajo.

-- -----------------------------------------------------------------------------
-- 5. Que puede cambiar cada cual de una tarea
--
-- Cuarta version de este disparador (0003, 0024, 0025, 0026). RLS decide SI se
-- puede tocar la fila; esto, QUE COLUMNAS. El reparto queda asi:
--
--   quien planifica          todo
--   el responsable           todo menos el responsable y archivar la tarea
--   un punto de MI tarea     lo mismo: escribirlo y corregirlo, no quitarlo
--   cualquier otro           el estado y su sitio en el tablero
--
-- La linea nueva es la segunda. Antes de la 0030 el responsable solo cambiaba
-- el estado, la fecha y el sitio en el tablero: el titulo, la descripcion, la
-- prioridad y el color eran del plan. Era defendible mientras el plan lo
-- escribiera la direccion de arriba abajo, pero la tarjeta es donde el alumno
-- cuenta lo que esta haciendo, y no poder corregir su propio titulo le obligaba
-- a pedirlo por correo.
--
-- El orden de las comprobaciones importa: lo que NUNCA cambia va primero y para
-- a todo el mundo, de modo que los permisos de abajo no pueden ensancharlo sin
-- querer.
--
-- POR QUE EL ALUMNO NO QUITA UN PUNTO DE SU PROPIA LISTA, que es lo que parecia
-- natural al escribir esto. Quitar un punto no lo borra: lo ARCHIVA (0025). Y
-- `tasks_select`, desde esa misma migracion, solo ensena lo archivado a quien
-- tiene `can_manage_plan`. O sea que un punto archivado por el alumno caeria en
-- una papelera que el alumno NO PUEDE ABRIR: una accion irreversible para quien
-- la hace, que es justo lo que la 0025 vino a quitar de en medio.
--
-- No es una conjetura: PostgreSQL lo rechaza por su cuenta. La fila resultante
-- deja de ser visible para quien la escribe y el UPDATE muere con «new row
-- violates row-level security policy». Lo destapo la prueba [45].
--
-- Las dos salidas serian ensenarle su papelera —pero la papelera es de quien
-- planifica, y eso lo decidio la 0025 a proposito— o darle un borrado de
-- verdad, irreversible, que es peor. Asi que un punto se escribe y se corrige,
-- y quitarlo lo hace quien planifica. Una errata se arregla renombrando.
-- -----------------------------------------------------------------------------
create or replace function app.enforce_task_update_scope()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if app.can_manage_plan(new.work_id) then
    return new;
  end if;

  -- De quien es la tarea y donde vive: de la direccion, para todos los demas.
  -- Asignarse trabajo a uno mismo, o mudar una tarea de trabajo, es planificar.
  if (new.assignee_id, new.work_id, new.parent_task_id)
     is distinct from
     (old.assignee_id, old.work_id, old.parent_task_id)
  then
    raise exception 'El responsable de una tarea y el trabajo al que pertenece los decide quien planifica';
  end if;

  -- Mi tarea, o un punto de la lista de una tarea mia: todo menos archivarlo.
  -- Lo de archivar se explica largo arriba; en corto: lo archivado solo lo ve
  -- quien planifica, asi que dejarlo aqui seria dar una accion sin vuelta
  -- atras a quien no puede deshacerla.
  if old.assignee_id = auth.uid() or app.is_parent_task_assignee(old.parent_task_id) then
    if new.deleted_at is distinct from old.deleted_at then
      raise exception 'Archivar una tarea o un punto de su lista es cosa de quien planifica';
    end if;
    return new;
  end if;

  -- Cualquier otro: el estado y su sitio en el tablero, como hasta ahora.
  if (new.title, new.description, new.priority, new.start_date, new.due_date,
      new.milestone_id, new.deleted_at, new.color)
     is distinct from
     (old.title, old.description, old.priority, old.start_date, old.due_date,
      old.milestone_id, old.deleted_at, old.color)
  then
    raise exception 'Solo puede actualizarse el estado de la tarea y su sitio en el tablero';
  end if;

  return new;
end;
$$;
revoke all on function app.enforce_task_update_scope() from public;

-- -----------------------------------------------------------------------------
-- 6. El contenido academico del trabajo
--
-- `works_update` admite ahora tambien al alumno, y un disparador limita a que
-- columnas. El reparto es el mismo que hace la pantalla: «Contenido academico»
-- —descripcion, objetivos, hipotesis, metodologia y palabras clave— es lo que
-- escribe quien hace el trabajo; el expediente —estado, fechas, tipo, programa,
-- curso y el progreso a juicio de la direccion— es de quien lo dirige.
--
-- SE COMPARA POR LISTA BLANCA, no por lista negra, y es a proposito. El
-- disparador de las tareas enumera las columnas PROTEGIDAS, y por eso la 0026
-- tuvo que anadir una autocomprobacion de que `color` seguia en la lista: una
-- columna nueva nace desprotegida y nadie se acuerda. Aqui se enumeran las
-- columnas LIBRES y se compara el resto con `to_jsonb(...) - array[...]`, de
-- modo que cualquier columna que se anada manana a `academic_works` nace
-- protegida. Es la unica diferencia de fondo entre los dos, y va en esta
-- direccion porque `academic_works` tiene veinticinco columnas y crece.
--
-- `updated_at` va en la lista de libres porque lo escribe el disparador
-- `academic_works_updated_at`, que es tambien `before update` y se ejecuta
-- ANTES que este (PostgreSQL los ordena por nombre, y «a» va antes que «e»).
-- Sin eso, cualquier edicion del alumno fallaria por una columna que no ha
-- tocado.
-- -----------------------------------------------------------------------------
alter policy works_update on academic_works
  using (
    app.is_org_admin(organization_id)
    or app.is_work_supervisor(id)
    or app.is_work_student(id)
  )
  with check (
    app.is_org_admin(organization_id)
    or app.is_work_supervisor(id)
    or app.is_work_student(id)
  );

create or replace function app.enforce_work_update_scope()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if app.is_org_admin(new.organization_id) or app.is_work_supervisor(new.id) then
    return new;
  end if;

  if (to_jsonb(new) - array['description','objectives','hypothesis','methodology','keywords','updated_at'])
     is distinct from
     (to_jsonb(old) - array['description','objectives','hypothesis','methodology','keywords','updated_at'])
  then
    raise exception 'De tu trabajo puedes cambiar el contenido academico: descripcion, objetivos, hipotesis, metodologia y palabras clave'
      using errcode = 'insufficient_privilege';
  end if;

  return new;
end;
$$;
revoke all on function app.enforce_work_update_scope() from public;

drop trigger if exists enforce_work_update_scope on academic_works;
create trigger enforce_work_update_scope
  before update on academic_works
  for each row execute function app.enforce_work_update_scope();

-- -----------------------------------------------------------------------------
-- 7. Autocomprobaciones
-- -----------------------------------------------------------------------------
do $$
declare v_def text;
begin
  -- Las funciones nuevas, ejecutables por quien debe y por nadie mas.
  if not has_function_privilege('authenticated', 'app.is_work_student(uuid)', 'execute')
  or not has_function_privilege('authenticated', 'app.can_manage_meetings(uuid)', 'execute')
  or not has_function_privilege('authenticated', 'app.is_checklist_point_of_mine(uuid,uuid)', 'execute') then
    raise exception '0030: authenticated no puede ejecutar las funciones nuevas';
  end if;
  if has_function_privilege('anon', 'app.is_work_student(uuid)', 'execute')
  or has_function_privilege('anon', 'app.can_manage_meetings(uuid)', 'execute')
  or has_function_privilege('anon', 'app.is_checklist_point_of_mine(uuid,uuid)', 'execute') then
    raise exception '0030: anon puede ejecutar una funcion de app';
  end if;

  -- El disparador del trabajo, puesto.
  if not exists (
    select 1 from pg_trigger
     where tgrelid = 'public.academic_works'::regclass
       and tgname = 'enforce_work_update_scope'
  ) then
    raise exception '0030: falta el disparador enforce_work_update_scope';
  end if;

  -- Y lo que esta migracion NO concede, que es lo que hay que vigilar: el
  -- progreso y el estado del trabajo siguen fuera de la lista blanca.
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = 'enforce_work_update_scope';
  if v_def like '%progress_override%' or v_def like '%status_id%' then
    raise exception '0030: el progreso o el estado del trabajo han entrado en la lista blanca';
  end if;

  -- El disparador de las tareas sigue protegiendo al responsable y el archivado.
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = 'enforce_task_update_scope';
  if v_def not like '%assignee_id%' or v_def not like '%deleted_at%' then
    raise exception '0030: enforce_task_update_scope ha perdido el responsable o el archivado';
  end if;

  raise notice '0030 OK: el alumno participa en su trabajo, y el expediente sigue siendo de la direccion.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0031_mover_una_tarea_de_trabajo.sql
-- #############################################################################

-- =============================================================================
-- 0031 · Mover una tarea de un trabajo a otro
--
-- EL CASO REAL: una tarjeta escrita en el trabajo equivocado, o un trabajo que
-- se parte en dos. Hasta ahora no habia forma de arreglarlo salvo volver a
-- escribir la tarea a mano y perder su historia.
--
-- QUIEN PUEDE: quien PLANIFICA LOS DOS trabajos, el de origen y el de destino.
-- No basta con dirigir uno. Dicho de otra forma: mover una tarea es sacarla de
-- un plan y meterla en otro, y las dos mitades son actos de planificacion.
--
-- Y ESO NO ES LO QUE PASABA ANTES DE ESTA MIGRACION, que es el motivo de que
-- haya migracion y no solo pantalla. `tasks_update` admite la fila por el
-- `using` si eres el RESPONSABLE de la tarea, y el `with check` se contenta con
-- `can_manage_plan` del destino. O sea que un alumno responsable de una tarea
-- en TFG-01 que ademas dirija TFG-02 -un doctorando que tutela un TFG, que es
-- una combinacion de lo mas normal en un grupo- podia sacar su tarea de un
-- plan que no dirige. No lo habria hecho queriendo; lo habria hecho arrastrando
-- algo en una pantalla que se lo ofreciera.
--
-- LO QUE SE LLEVA Y LO QUE SE SUELTA, que es casi todo el trabajo de esta
-- migracion. Una tarea no es una fila: es una fila con cosas colgando, y
-- cambiar `work_id` a secas deja medio trabajo apuntando al sitio equivocado
-- sin que nada se queje.
--
--   SE LLEVA   los puntos de su lista de comprobacion (son subtareas reales,
--              con su propio `work_id`: si no viajaran, quedarian en el
--              trabajo viejo colgando de un padre que ya no esta alli)
--   SE LLEVA   su hilo de comentarios (`comments` guarda `work_id`
--              desnormalizado para RLS; sin moverlo, la conversacion se
--              quedaria invisible en los dos sitios)
--   SE SUELTA  la columna del tablero: es de otro trabajo, y la 0024 lo
--              rechaza. La tarea cae en la primera columna del destino
--   SE SUELTA  el hito: tambien es del trabajo de origen
--   SE SUELTA  el responsable, SOLO si no participa en el destino: una tarjeta
--              a nombre de alguien que no esta en el trabajo no la puede
--              atender nadie, y a esa persona le aparecia en «mis tareas» un
--              trabajo que no puede abrir
--   SE BORRAN  las dependencias que cruzarian trabajos: «esta tarea espera a
--              aquella» solo significa algo dentro de un plan
--   SE SUELTA  el enlace desde un acuerdo de acta (`meeting_agreements.task_id`):
--              un acta del trabajo de origen no puede señalar una tarea que ya
--              esta en otro
--   SE SUELTA  el enlace de los documentos (`documents.task_id`). El documento
--              NO viaja: es la entrega de un trabajo concreto, con sus
--              permisos y su revision, y eso no cambia porque una tarjeta se
--              mude. La 0010 exige ademas que documento y tarea sean del mismo
--              trabajo, y su disparador solo mira al escribir el DOCUMENTO: una
--              tarea que se muda rompe ese invariante sin que nadie se entere
--
-- LOS COMENTARIOS VIAJAN, Y ESO HAY QUE DECIRLO EN VOZ ALTA. Significa que
-- quien participe en el trabajo de destino podra leer lo que se escribio en el
-- de origen. Se ha decidido que viajen porque la historia de una tarea es de la
-- tarea -moverla y dejar la conversacion atras produce dos mitades invisibles-,
-- y porque quien la mueve dirige los dos trabajos, asi que no hay nada que no
-- pudiera leer ya. Pero no es inocuo, y por eso la pantalla lo avisa antes.
--
-- POR QUE UNA FUNCION Y NO UNA POLITICA. Lo que hay que garantizar aqui no es
-- «quien puede escribir esta fila» sino «estas nueve escrituras ocurren todas o
-- no ocurre ninguna». Eso es una transaccion, y una politica no las hace. La
-- funcion es `security definer`, asi que se salta RLS: la comprobacion de
-- permisos de sus primeras lineas ES la seguridad, y por eso va antes que
-- cualquier escritura y no depende de ningun parametro que venga del cliente
-- mas que los dos identificadores.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Auxiliar: ¿participa esta persona en este trabajo?
--
-- No vale `app.is_work_member`, que responde por QUIEN EJECUTA la consulta;
-- aqui se pregunta por un tercero, el responsable de la tarea. Misma regla de
-- siempre: pertenencia ACTIVA y sin fecha de fin pasada.
-- -----------------------------------------------------------------------------
create or replace function app.es_participante_activo(persona uuid, trabajo uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
      from work_members wm
     where wm.work_id = trabajo
       and wm.user_id = persona
       and wm.status = 'ACTIVE'
       and (wm.end_date is null or wm.end_date >= current_date)
  );
$$;

revoke all on function app.es_participante_activo(uuid, uuid) from public;
revoke all on function app.es_participante_activo(uuid, uuid) from anon;
grant execute on function app.es_participante_activo(uuid, uuid) to authenticated;

create or replace function app.mover_tarea_de_trabajo(tarea uuid, destino uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_origen uuid;
  v_padre  uuid;
  v_responsable uuid;
begin
  select work_id, parent_task_id, assignee_id
    into v_origen, v_padre, v_responsable
    from tasks
   where id = tarea and deleted_at is null;

  if v_origen is null then
    raise exception 'La tarea no existe o esta en la papelera'
      using errcode = 'no_data_found';
  end if;

  -- UN PUNTO DE UNA LISTA NO SE MUEVE SUELTO. Viaja con su tarea, y moverlo
  -- aparte lo dejaria colgando de un padre de otro trabajo: `tasks_select` y el
  -- recuento de la lista irian cada uno por su lado.
  if v_padre is not null then
    raise exception 'Un punto de una lista de comprobacion se mueve con su tarea, no por separado'
      using errcode = 'invalid_parameter_value';
  end if;

  if not exists (select 1 from academic_works where id = destino and deleted_at is null) then
    raise exception 'El trabajo de destino no existe'
      using errcode = 'no_data_found';
  end if;

  if v_origen = destino then
    return;   -- nada que hacer, y no es un error
  end if;

  -- LA FRONTERA, antes de tocar nada.
  if not app.can_manage_plan(v_origen) or not app.can_manage_plan(destino) then
    raise exception 'Mover una tarea entre trabajos exige planificar los dos'
      using errcode = 'insufficient_privilege';
  end if;

  -- 1. Las dependencias que cruzarian de trabajo. Se miran las dos puntas: la
  --    tarea puede esperar a otra y otra puede estar esperandola a ella.
  delete from task_dependencies d
   where (d.task_id = tarea or d.depends_on_task_id = tarea)
     and exists (
       select 1 from tasks t
        where t.id = case when d.task_id = tarea then d.depends_on_task_id else d.task_id end
          and t.work_id <> destino
     );

  -- 2. Los acuerdos de acta que la señalaban, incluidos los de sus puntos.
  update meeting_agreements
     set task_id = null
   where task_id = tarea
      or task_id in (select id from tasks where parent_task_id = tarea);

  -- 3. Los documentos que la señalaban. Se quedan en su trabajo y pierden el
  --    vinculo: lo exige la 0010, y su disparador no se entera de esto porque
  --    solo mira al escribir el documento.
  update documents
     set task_id = null
   where task_id = tarea
      or task_id in (select id from tasks where parent_task_id = tarea);

  -- 4. Los puntos de la lista. Antes que la tarea para que ninguna fila quede
  --    ni un instante con el padre en otro trabajo.
  update tasks
     set work_id = destino,
         board_column_id = null,
         milestone_id = null,
         assignee_id = case
           when assignee_id is null then null
           when app.es_participante_activo(assignee_id, destino) then assignee_id
           else null
         end
   where parent_task_id = tarea;

  -- 5. Y la tarea.
  update tasks
     set work_id = destino,
         board_column_id = null,
         milestone_id = null,
         assignee_id = case
           when v_responsable is null then null
           when app.es_participante_activo(v_responsable, destino) then v_responsable
           else null
         end
   where id = tarea;

  -- 6. Y AL FINAL el hilo de comentarios, de la tarea y de sus puntos. Va el
  --    ultimo a proposito: la regla nueva de aqui abajo exige que un comentario
  --    este en el trabajo de aquello que comenta, asi que la tarea tiene que
  --    haberse mudado ya.
  update comments
     set work_id = destino
   where entity_type = 'TASK'
     and (entity_id = tarea
          or entity_id in (select id from tasks where parent_task_id = tarea));
end;
$$;

revoke all on function app.mover_tarea_de_trabajo(uuid, uuid) from public;
revoke all on function app.mover_tarea_de_trabajo(uuid, uuid) from anon;
grant execute on function app.mover_tarea_de_trabajo(uuid, uuid) to authenticated;


-- -----------------------------------------------------------------------------
-- Un comentario vive en el trabajo de aquello que comenta
--
-- LA 0029 DECIA OTRA COSA: que el `work_id` de un comentario NO CAMBIA NUNCA.
-- Lo escribi asi para tapar un agujero concreto -el `using` de
-- `comments_update` solo mira el autor, no la pertenencia al trabajo, de modo
-- que el autor podia mudar su comentario al hilo de un trabajo del que no es
-- miembro y plantarles alli un comentario de un desconocido-.
--
-- Pero «no cambia nunca» no era la regla; era UNA FORMA de cumplirla, y la mas
-- gruesa. Al mudar una tarea de trabajo hay que mudar su hilo con ella, y la
-- 0029 lo impedia. La regla de verdad es esta:
--
--   un comentario esta en el trabajo de la cosa sobre la que se comenta.
--
-- Cierra exactamente el mismo agujero -el autor no puede llevarselo a un
-- trabajo cualquiera, porque alli no esta la tarea- y ademas cubre un caso que
-- la version anterior NO cubria: un comentario cuyo `work_id` nunca cambio pero
-- que nacio apuntando al trabajo equivocado se quedaba asi para siempre.
--
-- Es `security definer` porque LEE OTRAS TABLAS para decidir. Sin eso, la
-- comprobacion se haria con los permisos de quien edita y podria no ver la
-- tarea; fallaria CERRADA -rechazaria una edicion legitima sin motivo visible-
-- que es el otro modo de que una pantalla no sirva (SECURITY.md §5.2).
-- -----------------------------------------------------------------------------
create or replace function app.trabajo_de_la_entidad(tipo text, entidad uuid)
returns uuid
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select case tipo
           when 'WORK'     then (select w.id      from academic_works w where w.id = entidad)
           when 'TASK'     then (select t.work_id from tasks          t where t.id = entidad)
           when 'DOCUMENT' then (select d.work_id from documents      d where d.id = entidad)
           when 'MEETING'  then (select m.work_id from meetings       m where m.id = entidad)
         end;
$$;
revoke all on function app.trabajo_de_la_entidad(text, uuid) from public;
revoke all on function app.trabajo_de_la_entidad(text, uuid) from anon;
grant execute on function app.trabajo_de_la_entidad(text, uuid) to authenticated;

create or replace function app.enforce_comment_immutable_columns()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  -- Esto no se toca nunca, y es lo que hace que un comentario siga siendo el
  -- mismo comentario: de quien es, sobre que es y cuando se dijo.
  if new.entity_type is distinct from old.entity_type
  or new.entity_id   is distinct from old.entity_id
  or new.author_id   is distinct from old.author_id
  or new.created_at  is distinct from old.created_at then
    raise exception 'De un comentario solo se puede cambiar el texto'
      using errcode = 'insufficient_privilege';
  end if;

  -- Y el trabajo puede cambiar, pero solo para seguir a su entidad.
  if new.work_id is distinct from old.work_id
     and new.work_id is distinct from app.trabajo_de_la_entidad(new.entity_type, new.entity_id) then
    raise exception 'Un comentario vive en el trabajo de aquello sobre lo que se comenta'
      using errcode = 'insufficient_privilege';
  end if;

  return new;
end;
$$;
revoke all on function app.enforce_comment_immutable_columns() from public;

-- -----------------------------------------------------------------------------
-- La envoltura en `public`, para que la pantalla pueda llamarla
--
-- Todo el esquema `app` esta fuera del alcance de PostgREST a proposito: ahi
-- viven los ayudantes de las politicas y no tendria ningun sentido que un
-- cliente los llamara. Pero eso significa que `supabase.rpc(...)` no
-- encontraria esta funcion. Misma envoltura de una linea que la `0012` hizo
-- para `apply_template`, y por lo mismo.
--
-- La envoltura NO lleva `security definer`: el que lo lleva es lo de dentro,
-- que es donde esta la comprobacion de permisos. Y como `public` SI lo ve
-- PostgREST -y con el, `anon`-, van los `revoke` de siempre.
-- -----------------------------------------------------------------------------
create or replace function public.mover_tarea_de_trabajo(p_tarea uuid, p_destino uuid)
returns void language sql
set search_path = public, pg_temp
as $$ select app.mover_tarea_de_trabajo(p_tarea, p_destino) $$;

revoke all on function public.mover_tarea_de_trabajo(uuid, uuid) from public;
revoke all on function public.mover_tarea_de_trabajo(uuid, uuid) from anon;
grant execute on function public.mover_tarea_de_trabajo(uuid, uuid) to authenticated;

-- -----------------------------------------------------------------------------
-- Autocomprobaciones
-- -----------------------------------------------------------------------------
do $$
declare v_def text;
begin
  if not has_function_privilege('authenticated', 'app.mover_tarea_de_trabajo(uuid,uuid)', 'execute') then
    raise exception '0031: authenticated no puede ejecutar mover_tarea_de_trabajo';
  end if;
  if has_function_privilege('anon', 'app.mover_tarea_de_trabajo(uuid,uuid)', 'execute') then
    raise exception '0031: anon puede ejecutar mover_tarea_de_trabajo';
  end if;
  if has_function_privilege('anon', 'app.es_participante_activo(uuid,uuid)', 'execute') then
    raise exception '0031: anon puede ejecutar es_participante_activo';
  end if;
  -- La envoltura vive en `public`, que es lo que PostgREST ve: si naciera
  -- abierta a `anon`, cualquiera sin cuenta podria llamarla. Dentro se le
  -- caeria por la comprobacion de permisos, pero no es sitio para confiarse.
  if not has_function_privilege('authenticated', 'public.mover_tarea_de_trabajo(uuid,uuid)', 'execute') then
    raise exception '0031: la pantalla no puede llamar a mover_tarea_de_trabajo';
  end if;
  if has_function_privilege('anon', 'public.mover_tarea_de_trabajo(uuid,uuid)', 'execute') then
    raise exception '0031: anon puede llamar a la envoltura de mover_tarea_de_trabajo';
  end if;

  -- La funcion es `security definer`: se salta RLS, de modo que si alguien le
  -- quitara la comprobacion de permisos quedaria un «mueve lo que quieras a
  -- donde quieras» para cualquiera que haya entrado. No da ningun error, asi
  -- que se comprueba que el texto siga ahi.
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = 'mover_tarea_de_trabajo';

  if v_def not like '%can_manage_plan(v_origen)%' or v_def not like '%can_manage_plan(destino)%' then
    raise exception '0031: mover_tarea_de_trabajo ya no comprueba los DOS trabajos';
  end if;
  if v_def not like '%board_column_id = null%' then
    raise exception '0031: mover_tarea_de_trabajo no suelta la columna del tablero (0024 lo rechazaria)';
  end if;

  raise notice '0031 OK: una tarea se muda de trabajo, con su lista y su historia';
end $$;


-- #############################################################################
-- ### supabase/migrations/0032_los_avisos_llegan_al_movil.sql
-- #############################################################################

-- =============================================================================
-- 0032 · Los avisos llegan al movil y al ordenador
--
-- EL CASO REAL: la campana de la aplicacion funciona desde la 0011, pero solo
-- la ve quien entra. Lo que de verdad se olvida -una fecha que vence, una
-- respuesta en un hilo- se olvida justamente porque nadie entra a mirarlo. Un
-- aviso que exige acordarse de ir a verlo no es un aviso.
--
-- ESTO NO ES UN SISTEMA DE AVISOS NUEVO, y es la decision de fondo. La
-- `notifications` de la 0011 sigue siendo el unico buzon y la unica verdad; lo
-- que se anade es el REPARTO a los dispositivos y DOS TIPOS DE AVISO que no
-- existian. Si manana se quita el reparto, no se pierde ningun aviso: siguen
-- todos en la campana. Un segundo buzon para el movil habria creado dos
-- versiones de lo mismo que se desincronizan a la primera.
--
-- LOS DOS AVISOS NUEVOS (decision de la direccion, 10-11-2026: «las dos cosas»)
--
--   FECHAS   Una tarea tuya que vence dentro de pocos dias, una que se te paso
--            y un hito del trabajo que se acerca. No lo puede hacer un
--            disparador: no ocurre nada en la base de datos el dia que una
--            fecha se acerca. Hace falta que alguien PREGUNTE cada dia, y de
--            eso se encarga `app.encolar_avisos_de_fechas()`.
--   HILOS    Alguien ha comentado en algo tuyo o en una conversacion en la que
--            ya habias escrito. Hasta ahora solo avisaba la MENCION explicita
--            (`@alguien`), asi que responder a alguien sin acordarse de
--            mencionarlo era hablarle a una pared.
--
-- POR QUE ESTOS DOS LLEVAN PREFERENCIA Y LOS DE LA 0011 NO. Los de la 0011 son
-- HECHOS que le pasan a una persona: te han asignado una tarea, te han
-- convocado a una reunion, te han mencionado. Eso no es ruido, es trabajo que
-- te acaba de caer. Los dos de aqui son RECORDATORIOS y CONVERSACION: pueden
-- sonar mucho, y a quien le sobren tiene que poder apagarlos. La preferencia
-- decide si el aviso EXISTE, no solo si suena: un recordatorio que has dicho
-- que no quieres tampoco pinta nada en la campana.
--
-- EL REPARTO, Y EL PROBLEMA DE QUIEN LO HACE
--
-- Mandar un «push» exige firmar con una clave privada (VAPID) y cifrar el
-- contenido para cada dispositivo. Eso no se puede hacer desde el navegador
-- -la clave privada estaria en el bundle, que es publico- ni desde un
-- disparador de PostgreSQL, que no sabe firmar ECDSA. Lo hace un workflow de
-- GitHub Actions cada hora, como el `keepalive.yml` de Supabase Free.
--
-- Y AHI ESTA LA DECISION DELICADA: ese workflow necesita leer avisos de OTRAS
-- personas para repartirlos. Con la clave `service_role` seria trivial, y es
-- exactamente lo que este proyecto tiene prohibido desde el primer dia
-- (keepalive.yml: «usa EXCLUSIVAMENTE la clave anon. Nunca service_role»), y
-- con razon: esa clave se salta RLS entera, o sea que una fuga no se queda en
-- los avisos, se lleva el expediente academico de todo el mundo.
--
-- Asi que el cartero NO tiene llave maestra: tiene UN TOKEN que solo abre tres
-- puertas muy estrechas -coger lo pendiente de enviar, marcar lo entregado, y
-- borrar la suscripcion de un dispositivo que ya no existe-. Del token se
-- guarda solo el `sha256`, como una contrasena: ni yo ni esta migracion lo
-- conocen. Se genera una vez con
--
--      select app.nuevo_token_del_cartero();
--
-- y lo que devuelve se copia a los secretos de GitHub. Si se filtrara, lo peor
-- que se puede hacer con el es leer el texto de los avisos pendientes de las
-- ultimas 72 horas; se revoca volviendo a ejecutar esa misma linea.
--
-- Las tres puertas viven en `public` y estan abiertas al rol `anon`, porque el
-- cartero llama con la clave anon igual que el keepalive. Quien tenga la clave
-- anon -que es publica, va en el bundle- y no tenga el token recibe un error y
-- nada mas. El token son 244 bits aleatorios: no se adivina.
--
-- LO QUE NO HACE, A PROPOSITO
--   · No manda correos. Decidido (direccion, 10-11-2026): «por ahora no quiero
--     correos».
--   · No avisa de notas privadas de direccion. Ya lo decia la 0011: avisar de
--     algo privado es filtrarlo, porque el aviso revela que existe.
--   · No avisa de trabajos terminados ni de los de la papelera: un trabajo
--     cerrado no tiene fechas que corran.
--   · No repite. Cada recordatorio lleva una `dedupe_key` y se inserta una sola
--     vez, aunque el cartero pase cada hora. Sin eso, una tarea que vence el
--     viernes avisaria 24 veces el jueves.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Dos columnas en el buzon que ya existe
--
-- `dedupe_key` es lo que convierte «avisa de las fechas» en algo que se puede
-- ejecutar cada hora sin consecuencias. El indice es PARCIAL porque los avisos
-- de la 0011 no llevan clave: un hecho ocurre una vez y no necesita idempotencia.
--
-- `pushed_at` es del cartero, no de la pantalla: distingue «esta en la campana»
-- de «ha sonado en el movil», que son dos cosas distintas y se confunden solas.
-- -----------------------------------------------------------------------------
alter table notifications add column if not exists dedupe_key text;
alter table notifications add column if not exists pushed_at  timestamptz;

create unique index if not exists notifications_dedupe_uidx
  on notifications (dedupe_key) where dedupe_key is not null;

-- Lo que el cartero busca: pendiente de enviar, reciente y sin leer.
create index if not exists notifications_por_enviar_idx
  on notifications (created_at) where pushed_at is null and read_at is null;

-- -----------------------------------------------------------------------------
-- 2. `push_subscriptions` — un dispositivo que ha dicho que si
--
-- UNA FILA POR DISPOSITIVO, no por persona: el movil y el portatil son dos
-- permisos distintos, dados en dos sitios distintos, y se revocan por separado
-- (desinstalar la aplicacion del movil no debe callar el ordenador).
--
-- El `endpoint` es la URL que da el navegador y es unica por dispositivo e
-- instalacion; es la clave natural y por eso lleva `unique`: reinstalar o dar
-- permiso otra vez actualiza la fila en vez de duplicarla.
--
-- `p256dh` y `auth_key` son las claves PUBLICAS del dispositivo, con las que se
-- cifra cada mensaje. No son secretos: sin ellas no se puede mandar nada, y con
-- ellas solo se puede mandar a ese dispositivo.
-- -----------------------------------------------------------------------------
create table if not exists push_subscriptions (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references profiles(id) on delete cascade,
  endpoint    text not null unique,
  p256dh      text not null,
  auth_key    text not null,
  user_agent  text,
  created_at  timestamptz not null default now(),
  -- Cuando llego el ultimo aviso a ESTE aparato. Se ensena en la pantalla de
  -- avisos, y es lo unico que distingue «configurado» de «funcionando»: dar
  -- permiso no garantiza que el reparto llegue, y sin esta fecha la unica forma
  -- de saberlo seria esperar a que pasara algo.
  last_ok_at  timestamptz
);
create index if not exists push_subscriptions_user_idx on push_subscriptions (user_id);

alter table push_subscriptions enable row level security;

-- Cada uno, lo suyo y nada mas. No hay excepcion para la administracion de la
-- organizacion, y es deliberado: la lista de dispositivos de una persona dice
-- donde esta y con que trabaja, no hace falta para gestionar nada academico, y
-- un administrador que pudiera escribir en ella podria hacer sonar el movil de
-- otro con el texto que quisiera.
drop policy if exists pushsubs_select on push_subscriptions;
create policy pushsubs_select on push_subscriptions
  for select using (user_id = app.uid());

drop policy if exists pushsubs_insert on push_subscriptions;
create policy pushsubs_insert on push_subscriptions
  for insert with check (user_id = app.uid());

drop policy if exists pushsubs_update on push_subscriptions;
create policy pushsubs_update on push_subscriptions
  for update using (user_id = app.uid()) with check (user_id = app.uid());

drop policy if exists pushsubs_delete on push_subscriptions;
create policy pushsubs_delete on push_subscriptions
  for delete using (user_id = app.uid());

-- -----------------------------------------------------------------------------
-- 3. `notification_prefs` — las dos casillas
--
-- Una fila por persona, que se crea sola la primera vez que se toca una
-- casilla. MIENTRAS NO EXISTA, TODO ESTA ENCENDIDO: la ausencia de fila
-- significa «no he dicho nada», y lo razonable por omision es avisar. Si
-- significara «no quiero», habria que crearle la fila a todo el mundo en esta
-- migracion y a cada usuario nuevo en un disparador, y el dia que uno de esos
-- dos fallara alguien se quedaria sin avisos sin que nada diera error.
--
-- `days_before` es por persona porque el tiempo de reaccion lo es: tres dias le
-- sobran a quien revisa el plan a diario y no le llegan a quien lo mira los
-- lunes.
-- -----------------------------------------------------------------------------
create table if not exists notification_prefs (
  user_id      uuid primary key references profiles(id) on delete cascade,
  on_dates     boolean not null default true,
  on_comments  boolean not null default true,
  days_before  int not null default 3 check (days_before between 1 and 30),
  updated_at   timestamptz not null default now()
);

drop trigger if exists notification_prefs_updated_at on notification_prefs;
create trigger notification_prefs_updated_at
  before update on notification_prefs
  for each row execute function app.set_updated_at();

alter table notification_prefs enable row level security;

drop policy if exists notifprefs_select on notification_prefs;
create policy notifprefs_select on notification_prefs
  for select using (user_id = app.uid());

drop policy if exists notifprefs_insert on notification_prefs;
create policy notifprefs_insert on notification_prefs
  for insert with check (user_id = app.uid());

drop policy if exists notifprefs_update on notification_prefs;
create policy notifprefs_update on notification_prefs
  for update using (user_id = app.uid()) with check (user_id = app.uid());

-- -----------------------------------------------------------------------------
-- 4. Aviso nuevo: alguien ha comentado en un hilo que es tuyo
--
-- A QUIEN SE AVISA, que es toda la sustancia de este disparador:
--   · al RESPONSABLE de la tarea comentada, aunque no haya escrito nunca en el
--     hilo: es su tarjeta;
--   · a quien YA HABIA ESCRITO en esa misma conversacion, porque dijo algo y
--     alguien le esta contestando.
--
-- Y A QUIEN NO:
--   · al autor, que ya sabe lo que acaba de escribir (lo filtra tambien
--     `app.notify`, pero mejor no llegar hasta alli);
--   · a los MENCIONADOS, porque `comments_notify_mentions` ya les avisa y si no
--     recibirian el mismo comentario dos veces;
--   · a quien ya no participa en el trabajo (`status <> 'ACTIVE'`): un
--     comentario no es motivo para reaparecer en la vida de alguien que se fue;
--   · al resto de la direccion que no ha intervenido en el hilo. Esto es una
--     decision, no un olvido: avisar a todo el equipo de cada comentario es la
--     forma mas rapida de que nadie mire los avisos.
-- -----------------------------------------------------------------------------
create or replace function app.notify_comment_reply()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_quien text;
  v_dest  uuid;
begin
  if new.deleted_at is not null then return new; end if;

  select p.full_name into v_quien from profiles p where p.id = new.author_id;

  for v_dest in
    select distinct u.user_id
      from (
        -- El responsable de la tarea comentada.
        select t.assignee_id as user_id
          from tasks t
         where new.entity_type = 'TASK'
           and t.id = new.entity_id
           and t.deleted_at is null
        union
        -- Quien ya habia escrito en el mismo hilo.
        select c.author_id
          from comments c
         where c.work_id = new.work_id
           and c.entity_type = new.entity_type
           and c.entity_id is not distinct from new.entity_id
           and c.id <> new.id
           and c.deleted_at is null
      ) u
     where u.user_id is not null
       and u.user_id <> new.author_id
       and not (u.user_id = any(new.mentions))
       and exists (
         select 1 from work_members m
          where m.work_id = new.work_id and m.user_id = u.user_id and m.status = 'ACTIVE'
       )
       and coalesce(
             (select pr.on_comments from notification_prefs pr where pr.user_id = u.user_id),
             true
           )
  loop
    perform app.notify(
      v_dest, new.work_id, 'COMMENT_REPLY',
      coalesce(v_quien, 'Alguien') || ' ha comentado',
      left(new.content, 140) || case when length(new.content) > 140 then '...' else '' end,
      '/trabajos/' || new.work_id
    );
  end loop;
  return new;
end;
$$;

-- Una funcion nueva en `app` nace con EXECUTE concedido al pseudo-rol PUBLIC
-- -ese es el comportamiento de PostgreSQL, y los privilegios por omision que
-- fija la 0007 no lo deshacen-, asi que hay que quitarselo a mano. Si no, el
-- rol `anon` puede ejecutarla, que es el invariante que vigila la 0015. Nadie
-- necesita llamarla: la llama su disparador, con los privilegios del dueno.
revoke all on function app.notify_comment_reply() from public;
revoke all on function app.notify_comment_reply() from anon;

-- `after insert` y solo insert, igual que el de las menciones: editar un
-- comentario no vuelve a avisar a nadie (0029).
drop trigger if exists comments_notify_reply on comments;
create trigger comments_notify_reply
  after insert on comments
  for each row execute function app.notify_comment_reply();

-- -----------------------------------------------------------------------------
-- 5. Aviso nuevo: las fechas que se acercan
--
-- Esta es la funcion que el cartero llama antes de repartir. Devuelve cuantos
-- avisos ha creado, que es lo unico que se registra en el log del workflow: un
-- numero, sin nombres ni contenido.
--
-- LAS TRES CONSULTAS Y SUS LIMITES:
--   · tarea que VENCE: dentro de los dias que haya pedido cada uno;
--   · tarea PASADA de fecha: solo las del ultimo mes. Sin ese limite, el primer
--     reparto resucitaria todas las tareas viejas sin cerrar del historico, que
--     es la peor presentacion posible de una funcion nueva;
--   · HITO que se acerca: a todas las personas activas del trabajo, porque un
--     hito es del trabajo y no de nadie en particular. `distinct` porque quien
--     tiene dos funciones academicas en el mismo trabajo tiene DOS FILAS en
--     `work_members`, y sin el se intentaria insertar dos veces la misma clave.
--
-- La `dedupe_key` lleva la FECHA dentro. No es un detalle: si una tarea se
-- mueve de fecha, el recordatorio vuelve a tener sentido y se manda otro; si no
-- se mueve, se manda uno y solo uno en toda su vida.
-- -----------------------------------------------------------------------------
create or replace function app.encolar_avisos_de_fechas()
returns int language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_total int := 0;
  v_n     int;
begin
  -- 5.1 Tareas que vencen ----------------------------------------------------
  insert into notifications (user_id, work_id, type, title, body, link, dedupe_key)
  select t.assignee_id, t.work_id, 'TASK_DUE',
         case when t.due_date = current_date then 'Una tarea vence hoy'
              when t.due_date = current_date + 1 then 'Una tarea vence manana'
              else 'Una tarea vence pronto' end,
         t.title || ' · ' || to_char(t.due_date, 'DD/MM/YYYY') || ' · ' || w.title,
         '/trabajos/' || t.work_id,
         'TASK_DUE:' || t.id || ':' || t.due_date || ':' || t.assignee_id
    from tasks t
    join academic_works w on w.id = t.work_id
    left join notification_prefs pr on pr.user_id = t.assignee_id
   where t.deleted_at is null
     and t.status <> 'COMPLETADA'
     and t.due_date is not null
     and t.assignee_id is not null
     and w.deleted_at is null
     and w.is_archived = false
     and coalesce(pr.on_dates, true)
     and t.due_date >= current_date
     and t.due_date <= current_date + coalesce(pr.days_before, 3)
  on conflict (dedupe_key) where dedupe_key is not null do nothing;
  get diagnostics v_n = row_count;
  v_total := v_total + v_n;

  -- 5.2 Tareas pasadas de fecha ----------------------------------------------
  insert into notifications (user_id, work_id, type, title, body, link, dedupe_key)
  select t.assignee_id, t.work_id, 'TASK_LATE',
         'Una tarea se ha pasado de fecha',
         t.title || ' · vencia el ' || to_char(t.due_date, 'DD/MM/YYYY') || ' · ' || w.title,
         '/trabajos/' || t.work_id,
         'TASK_LATE:' || t.id || ':' || t.due_date || ':' || t.assignee_id
    from tasks t
    join academic_works w on w.id = t.work_id
    left join notification_prefs pr on pr.user_id = t.assignee_id
   where t.deleted_at is null
     and t.status <> 'COMPLETADA'
     and t.due_date is not null
     and t.assignee_id is not null
     and w.deleted_at is null
     and w.is_archived = false
     and coalesce(pr.on_dates, true)
     and t.due_date < current_date
     and t.due_date >= current_date - 30
  on conflict (dedupe_key) where dedupe_key is not null do nothing;
  get diagnostics v_n = row_count;
  v_total := v_total + v_n;

  -- 5.3 Hitos que se acercan -------------------------------------------------
  insert into notifications (user_id, work_id, type, title, body, link, dedupe_key)
  select distinct m.user_id, h.work_id, 'MILESTONE_DUE',
         case when h.due_date = current_date then 'Un hito es hoy'
              else 'Se acerca un hito' end,
         h.name || ' · ' || to_char(h.due_date, 'DD/MM/YYYY') || ' · ' || w.title,
         '/trabajos/' || h.work_id,
         'MILESTONE_DUE:' || h.id || ':' || h.due_date || ':' || m.user_id
    from milestones h
    join academic_works w on w.id = h.work_id
    join work_members m on m.work_id = h.work_id and m.status = 'ACTIVE'
    left join notification_prefs pr on pr.user_id = m.user_id
   where h.is_met = false
     and w.deleted_at is null
     and w.is_archived = false
     and coalesce(pr.on_dates, true)
     and h.due_date >= current_date
     and h.due_date <= current_date + coalesce(pr.days_before, 3)
  on conflict (dedupe_key) where dedupe_key is not null do nothing;
  get diagnostics v_n = row_count;
  v_total := v_total + v_n;

  return v_total;
end;
$$;

revoke all on function app.encolar_avisos_de_fechas() from public;
revoke all on function app.encolar_avisos_de_fechas() from anon;
revoke all on function app.encolar_avisos_de_fechas() from authenticated;

-- -----------------------------------------------------------------------------
-- 6. El cartero
--
-- `app.secretos` guarda el `sha256` del token, nunca el token. Vive en el
-- esquema `app`, que PostgREST no publica, y ademas con RLS y SIN NINGUNA
-- POLITICA: eso significa «nadie, nunca», ni el administrador de la
-- organizacion. Solo lo leen las funciones `security definer` de aqui abajo,
-- que corren como su propietario y por eso se saltan RLS.
--
-- Se usa `sha256()`, que es una funcion del nucleo de PostgreSQL, y no `digest`
-- de pgcrypto: en Supabase pgcrypto puede estar instalado en el esquema
-- `extensions`, fuera del `search_path` fijado en estas funciones, y entonces
-- `digest` no se encuentra y la migracion falla al ejecutarse.
-- -----------------------------------------------------------------------------
create table if not exists app.secretos (
  nombre      text primary key,
  hash        text not null,
  created_at  timestamptz not null default now()
);
alter table app.secretos enable row level security;
revoke all on table app.secretos from public;
revoke all on table app.secretos from anon;
revoke all on table app.secretos from authenticated;

-- Genera el token, guarda solo su huella y lo devuelve UNA VEZ. Se ejecuta a
-- mano desde el editor SQL del panel de Supabase, que corre como propietario:
-- no esta concedida a nadie mas, ni hace falta que lo este.
create or replace function app.nuevo_token_del_cartero()
returns text language plpgsql security definer
set search_path = public, pg_temp
as $$
declare v_token text;
begin
  -- 244 bits de aleatoriedad sin depender de pgcrypto: `gen_random_uuid` es del
  -- nucleo y cada uuid v4 aporta 122 bits.
  v_token := replace(gen_random_uuid()::text, '-', '')
          || replace(gen_random_uuid()::text, '-', '');

  insert into app.secretos (nombre, hash)
  values ('cartero', encode(sha256(convert_to(v_token, 'utf8')), 'hex'))
  on conflict (nombre) do update
    set hash = excluded.hash, created_at = now();

  return v_token;
end;
$$;

revoke all on function app.nuevo_token_del_cartero() from public;
revoke all on function app.nuevo_token_del_cartero() from anon;
revoke all on function app.nuevo_token_del_cartero() from authenticated;

create or replace function app.es_el_cartero(p_token text)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from app.secretos s
     where s.nombre = 'cartero'
       and p_token is not null
       and length(p_token) >= 32
       and s.hash = encode(sha256(convert_to(p_token, 'utf8')), 'hex')
  )
$$;

revoke all on function app.es_el_cartero(text) from public;
revoke all on function app.es_el_cartero(text) from anon;
revoke all on function app.es_el_cartero(text) from authenticated;

-- 6.1 Lo que queda por repartir ------------------------------------------------
--
-- Devuelve una fila POR AVISO Y DISPOSITIVO: un mismo aviso sale tantas veces
-- como aparatos tenga esa persona, y se marca entregado una sola vez por aviso.
--
-- `read_at is null` es la regla que evita el ruido mas tonto de todos: si lo
-- has leido ya en la campana, no hace falta que te suene el movil.
--
-- La ventana de 72 horas acota el dano de un token filtrado y evita que un fallo
-- de varios dias acabe soltando una avalancha de avisos viejos de golpe.
create or replace function app.avisos_por_enviar(p_token text, p_limite int default 100)
returns table (
  aviso_id  uuid,
  titulo    text,
  cuerpo    text,
  enlace    text,
  endpoint  text,
  p256dh    text,
  auth_key  text
) language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if not app.es_el_cartero(p_token) then
    raise exception 'Token del cartero incorrecto' using errcode = 'insufficient_privilege';
  end if;

  return query
    select n.id, n.title, n.body, n.link, s.endpoint, s.p256dh, s.auth_key
      from notifications n
      join push_subscriptions s on s.user_id = n.user_id
     where n.pushed_at is null
       and n.read_at is null
       and n.created_at > now() - interval '72 hours'
     order by n.created_at
     limit greatest(1, least(coalesce(p_limite, 100), 500));
end;
$$;

-- 6.2 Marcar entregado ---------------------------------------------------------
create or replace function app.avisos_entregados(
  p_token text, p_ids uuid[], p_endpoints text[]
) returns int language plpgsql security definer
set search_path = public, pg_temp
as $$
declare v_n int;
begin
  if not app.es_el_cartero(p_token) then
    raise exception 'Token del cartero incorrecto' using errcode = 'insufficient_privilege';
  end if;

  update notifications
     set pushed_at = now()
   where id = any(coalesce(p_ids, '{}'::uuid[]))
     and pushed_at is null;
  get diagnostics v_n = row_count;

  -- Y se sella el aparato que lo ha recibido. Es lo que luego se ensena en
  -- pantalla: «este dispositivo recibio el ultimo aviso el...». Sin eso, dar
  -- permiso y que el reparto funcione se ven exactamente igual.
  update push_subscriptions
     set last_ok_at = now()
   where endpoint = any(coalesce(p_endpoints, '{}'::text[]));

  return v_n;
end;
$$;

-- 6.3 Un dispositivo que ya no existe -----------------------------------------
--
-- Cuando el servicio de push responde 404 o 410, esa suscripcion esta muerta
-- para siempre (aplicacion desinstalada, permiso revocado). Si no se borrara,
-- se intentaria en cada reparto hasta el fin de los tiempos.
create or replace function app.suscripcion_muerta(p_token text, p_endpoint text)
returns int language plpgsql security definer
set search_path = public, pg_temp
as $$
declare v_n int;
begin
  if not app.es_el_cartero(p_token) then
    raise exception 'Token del cartero incorrecto' using errcode = 'insufficient_privilege';
  end if;

  delete from push_subscriptions where endpoint = p_endpoint;
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;

-- 6.4 Encolar las fechas, de parte del cartero ---------------------------------
create or replace function app.encolar_avisos(p_token text)
returns int language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if not app.es_el_cartero(p_token) then
    raise exception 'Token del cartero incorrecto' using errcode = 'insufficient_privilege';
  end if;
  return app.encolar_avisos_de_fechas();
end;
$$;

revoke all on function app.avisos_por_enviar(text, int) from public;
revoke all on function app.avisos_por_enviar(text, int) from anon;
revoke all on function app.avisos_por_enviar(text, int) from authenticated;
revoke all on function app.avisos_entregados(text, uuid[], text[]) from public;
revoke all on function app.avisos_entregados(text, uuid[], text[]) from anon;
revoke all on function app.avisos_entregados(text, uuid[], text[]) from authenticated;
revoke all on function app.suscripcion_muerta(text, text) from public;
revoke all on function app.suscripcion_muerta(text, text) from anon;
revoke all on function app.suscripcion_muerta(text, text) from authenticated;
revoke all on function app.encolar_avisos(text) from public;
revoke all on function app.encolar_avisos(text) from anon;
revoke all on function app.encolar_avisos(text) from authenticated;

-- -----------------------------------------------------------------------------
-- 6.bis Las tres puertas, en `public`
--
-- PostgREST solo publica `public`, asi que el cartero necesita envolturas. Son
-- `security definer` a proposito: asi las funciones de `app` siguen cerradas a
-- `anon` -invariante que comprueba la 0015- y la unica forma de entrar es por
-- aqui, con el token.
-- -----------------------------------------------------------------------------
create or replace function public.avisos_por_enviar(p_token text, p_limite int default 100)
returns table (
  aviso_id uuid, titulo text, cuerpo text, enlace text,
  endpoint text, p256dh text, auth_key text
) language sql security definer
set search_path = public, pg_temp
as $$ select * from app.avisos_por_enviar(p_token, p_limite) $$;

create or replace function public.avisos_entregados(
  p_token text, p_ids uuid[], p_endpoints text[]
) returns int language sql security definer
set search_path = public, pg_temp
as $$ select app.avisos_entregados(p_token, p_ids, p_endpoints) $$;

create or replace function public.suscripcion_muerta(p_token text, p_endpoint text)
returns int language sql security definer
set search_path = public, pg_temp
as $$ select app.suscripcion_muerta(p_token, p_endpoint) $$;

create or replace function public.encolar_avisos(p_token text)
returns int language sql security definer
set search_path = public, pg_temp
as $$ select app.encolar_avisos(p_token) $$;

-- El cartero llama con la clave anon, como el keepalive. `authenticated` NO
-- entra: una persona con sesion no tiene nada que hacer aqui, y si alguna vez
-- se filtrara el token, al menos no serviria desde una sesion cualquiera.
--
-- Y HAY QUE REVOCAR A `authenticated` UNO A UNO, no vale con `from public`.
-- Tanto Supabase como el arnes de pruebas fijan privilegios por omision que
-- CONCEDEN todas las funciones de `public` a `anon` y a `authenticated`, asi
-- que estas nacen abiertas a los dos: `revoke ... from public` quita el
-- pseudo-rol PUBLIC y deja intacta la concesion explicita. Lo comprueba 7.5.
revoke all on function public.avisos_por_enviar(text, int) from public;
revoke all on function public.avisos_entregados(text, uuid[], text[]) from public;
revoke all on function public.suscripcion_muerta(text, text) from public;
revoke all on function public.encolar_avisos(text) from public;
revoke all on function public.avisos_por_enviar(text, int) from authenticated;
revoke all on function public.avisos_entregados(text, uuid[], text[]) from authenticated;
revoke all on function public.suscripcion_muerta(text, text) from authenticated;
revoke all on function public.encolar_avisos(text) from authenticated;
grant execute on function public.avisos_por_enviar(text, int) to anon;
grant execute on function public.avisos_entregados(text, uuid[], text[]) to anon;
grant execute on function public.suscripcion_muerta(text, text) to anon;
grant execute on function public.encolar_avisos(text) to anon;

-- -----------------------------------------------------------------------------
-- 7. Autocomprobaciones
-- -----------------------------------------------------------------------------
do $$
declare
  v_def       text;
  v_politicas int;
  v_abiertas  text;
begin
  -- 7.1 El buzon sigue siendo solo de disparadores (0011, 0015).
  if exists (
    select 1 from pg_policies where tablename = 'notifications' and cmd = 'INSERT'
  ) then
    raise exception '0032: notifications tiene politica de INSERT: se podrian escribir avisos en el buzon de otro';
  end if;

  -- 7.2 La idempotencia de los recordatorios.
  if not exists (
    select 1 from pg_indexes
     where tablename = 'notifications' and indexname = 'notifications_dedupe_uidx'
  ) then
    raise exception '0032: falta el indice unico de dedupe_key: los recordatorios se repetirian en cada reparto';
  end if;

  -- 7.3 Los dispositivos, de cada uno y de nadie mas.
  select count(*) into v_politicas from pg_policies where tablename = 'push_subscriptions';
  if v_politicas <> 4 then
    raise exception '0032: push_subscriptions deberia tener 4 politicas y tiene %', v_politicas;
  end if;
  if exists (
    select 1 from pg_policies
     where tablename = 'push_subscriptions'
       and coalesce(qual, '') || coalesce(with_check, '') not like '%app.uid()%'
  ) then
    raise exception '0032: alguna politica de push_subscriptions no mira a app.uid()';
  end if;
  if not exists (
    select 1 from pg_tables where tablename = 'push_subscriptions' and rowsecurity
  ) then
    raise exception '0032: push_subscriptions sin RLS: la lista de dispositivos de todos, a la vista';
  end if;

  -- 7.4 Los secretos: con RLS y SIN politicas, que es como se dice «nadie».
  if not exists (
    select 1 from pg_tables where schemaname = 'app' and tablename = 'secretos' and rowsecurity
  ) then
    raise exception '0032: app.secretos sin RLS';
  end if;
  if exists (select 1 from pg_policies where schemaname = 'app' and tablename = 'secretos') then
    raise exception '0032: app.secretos tiene politicas: deberia no tener ninguna';
  end if;

  -- 7.5 Las tres puertas estan abiertas al cartero y cerradas a todo lo demas.
  if not has_function_privilege('anon', 'public.avisos_por_enviar(text,int)', 'execute') then
    raise exception '0032: el cartero no puede leer lo que tiene que repartir';
  end if;
  if has_function_privilege('authenticated', 'public.avisos_por_enviar(text,int)', 'execute') then
    raise exception '0032: una sesion normal puede llamar a avisos_por_enviar';
  end if;
  if has_function_privilege('anon', 'public.encolar_avisos(text)', 'execute') is false then
    raise exception '0032: el cartero no puede encolar los avisos de fechas';
  end if;

  -- 7.6 Y la puerta sigue teniendo cerradura. Estas funciones son `security
  --     definer` y devuelven avisos de CUALQUIERA: sin la comprobacion del
  --     token, cualquiera con la clave anon -que es publica- leeria el buzon
  --     entero de todo el grupo. No da ningun error, asi que se comprueba que
  --     el texto siga ahi.
  for v_def in
    select pg_get_functiondef(p.oid)
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'app'
       and p.proname in ('avisos_por_enviar','avisos_entregados','suscripcion_muerta','encolar_avisos')
  loop
    if v_def not like '%es_el_cartero(p_token)%' then
      raise exception '0032: una funcion del cartero ya no comprueba el token';
    end if;
  end loop;

  -- 7.7 Ninguna funcion de `app` abierta a `anon` (invariante de la 0015).
  select string_agg(p.proname, ', ') into v_abiertas
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and has_function_privilege('anon', p.oid, 'execute');
  if v_abiertas is not null then
    raise exception '0032: anon puede ejecutar funciones de app: %', v_abiertas;
  end if;

  -- 7.8 El aviso de los hilos existe.
  if not exists (
    select 1 from pg_trigger
     where tgrelid = 'public.comments'::regclass and tgname = 'comments_notify_reply'
  ) then
    raise exception '0032: falta el disparador comments_notify_reply';
  end if;

  if not exists (select 1 from app.secretos where nombre = 'cartero') then
    raise notice '0032: FALTA EL TOKEN. Ejecuta ahora:  select app.nuevo_token_del_cartero();';
    raise notice '      y copia lo que devuelva al secreto AVISOS_TOKEN de GitHub.';
  end if;

  raise notice '0032 OK: los avisos de fechas y de hilos existen, y hay por donde repartirlos';
end $$;


-- #############################################################################
-- ### supabase/migrations/0033_el_alumno_apunta_sus_tareas.sql
-- #############################################################################

-- =============================================================================
-- 0033 · El alumno apunta sus propias tareas
--
-- EL CASO REAL: quien hace el trabajo sabe antes que nadie lo que le falta por
-- hacer. Desde la 0030 podia escribir su tarjeta entera, los puntos de su
-- lista, sus hitos y el contenido academico de su trabajo... pero no CREAR una
-- tarjeta: `tasks_insert` pedia `can_manage_plan`, y la unica rendija era
-- `app.is_checklist_point_of_mine`, o sea un punto colgado de una tarea que
-- alguien le hubiera asignado antes. Resultado: para apuntar «releer los tres
-- articulos de Smith» habia que pedirselo al director por otro canal, que es
-- justo el cuello de botella que la 0030 vino a quitar, y se dejo a medias.
--
-- LO QUE SE CONCEDE, Y SUS CUATRO LIMITES. El alumno de un trabajo puede
-- insertar en `tasks` si la fila dice:
--
--   1. SU trabajo            `app.is_work_student(work_id)` recibe el trabajo y
--                            mira la pertenencia activa con funcion de
--                            estudiante. Ser alumno de un trabajo no da nada en
--                            otro: el mismo limite que fija la prueba [185].
--   2. SUYA                  `assignee_id = app.uid()`. Apuntarse trabajo a uno
--                            mismo es hacer el trabajo; apuntarselo a OTRO es
--                            planificar, y eso sigue siendo de la direccion. Sin
--                            esta linea, un alumno podria crear tareas a nombre
--                            de su director -o dejarlas sin responsable, que en
--                            un tablero compartido es lo mismo que mandarselas a
--                            quien pase por alli-.
--   3. DE PRIMER NIVEL       `parent_task_id is null`. Colgar un punto de una
--                            tarea propia ya lo permite la rendija de la 0030,
--                            que ademas comprueba que el padre sea suyo; sin
--                            este limite, esta via nueva permitiria colgar
--                            puntos de la tarea de un tercero.
--   4. VIVA                  `deleted_at is null`. Una tarea que naciera
--                            archivada caeria en una papelera que el alumno no
--                            puede abrir (0025): invisible para quien la
--                            escribe, e imposible de recuperar sin pedirlo.
--
-- LO QUE NO SE CONCEDE, QUE ES LA PARTE QUE HAY QUE VIGILAR. Conceder es la
-- direccion peligrosa (SECURITY.md §5.2.tricies): un permiso de mas no da
-- ningun error y no se ve hasta que alguien ha cambiado lo que no debia.
--
--   · `tasks_delete` NO SE TOCA: el borrado definitivo sigue siendo de quien
--     planifica.
--   · ARCHIVAR TAMPOCO, y no por cautela: `app.enforce_task_update_scope`
--     protege `deleted_at`, y aunque no lo hiciera, `tasks_select` (0025) solo
--     ensena lo archivado a quien tiene `can_manage_plan`, de modo que
--     PostgreSQL rechaza el UPDATE porque la fila deja de ser visible para
--     quien la escribe. Es el mismo muro que encontro la 0030 con los puntos de
--     la lista, y la respuesta es la misma: SE CREA Y SE CORRIGE, Y QUITARLO LO
--     HACE QUIEN PLANIFICA. Una tarjeta sobrante se renombra o se completa; que
--     desaparezca lo decide el plan.
--   · EL RESPONSABLE, una vez creada, tampoco: el disparador de alcance lo
--     rechaza desde la 0003. Se crea suya y suya se queda hasta que la
--     direccion diga otra cosa.
--   · EL PROGRESO ACADEMICO sigue siendo el juicio del supervisor
--     (`progress_override`). Lo que si se mueve es el recuento mecanico de
--     tareas completadas, y eso es correcto: es un recuento, no una nota.
--
-- POR QUE NO HAY FUNCION NUEVA. Las tres condiciones de la rama nueva son
-- comprobaciones sobre la propia fila que se inserta -no hay que consultar
-- nada mas que `work_id` y el usuario-, asi que meterlas en una funcion solo
-- esconderia la politica en otro fichero. La 0030 creo `can_manage_meetings`
-- porque la MISMA condicion la necesitaban tres politicas distintas; aqui es
-- una sola.
-- =============================================================================

alter policy tasks_insert on tasks
  with check (
    app.can_manage_plan(work_id)
    or app.is_checklist_point_of_mine(parent_task_id, work_id)
    or (
      app.is_work_student(work_id)
      and parent_task_id is null
      and assignee_id = app.uid()
      and deleted_at is null
    )
  );

-- -----------------------------------------------------------------------------
-- Autocomprobaciones
--
-- Se mira el TEXTO de las politicas, que es lo unico que se puede mirar sin
-- usuarios de verdad; las pruebas [196]-[199] hacen el resto con sesiones
-- reales. Lo que se vigila no es que la rama nueva este -si no estuviera, la
-- pantalla fallaria y se veria el mismo dia-, sino que las dos condiciones que
-- la acotan no se caigan en un futuro `alter policy`.
-- -----------------------------------------------------------------------------
do $$
declare v_check text; v_del text; v_def text;
begin
  select with_check into v_check
    from pg_policies
   where schemaname = 'public' and tablename = 'tasks' and policyname = 'tasks_insert';

  if v_check is null or v_check not like '%is_work_student%' then
    raise exception '0033: el alumno no puede crear tareas en su trabajo';
  end if;
  if v_check not like '%assignee_id = app.uid()%' then
    raise exception '0033: el alta del alumno no exige que la tarea sea SUYA';
  end if;
  if v_check not like '%parent_task_id IS NULL%' then
    raise exception '0033: el alta del alumno no se limita a tareas de primer nivel';
  end if;
  if v_check not like '%deleted_at IS NULL%' then
    raise exception '0033: una tarea del alumno podria nacer en la papelera';
  end if;

  -- El borrado definitivo, donde estaba.
  select qual into v_del
    from pg_policies
   where schemaname = 'public' and tablename = 'tasks' and policyname = 'tasks_delete';
  if v_del is null or v_del like '%is_work_student%' then
    raise exception '0033: el borrado definitivo de tareas ha dejado de ser de quien planifica';
  end if;

  -- Y el disparador de alcance, con el responsable y el archivado protegidos.
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = 'enforce_task_update_scope';
  if v_def not like '%assignee_id%' or v_def not like '%deleted_at%' then
    raise exception '0033: enforce_task_update_scope ha perdido el responsable o el archivado';
  end if;

  raise notice '0033 OK: el alumno apunta sus tareas, y el plan sigue siendo del plan.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0034_quien_puede_crear_trabajos.sql
-- #############################################################################

-- =============================================================================
-- 0034 · Quien puede crear un trabajo
--
-- EL CASO REAL: se da de alta a una profesora y quiere crear el TFG que va a
-- dirigir. No puede: `works_insert` (0003) exige `app.is_org_admin`, de modo
-- que en un grupo entero solo crean trabajos quienes administran la aplicacion,
-- y toda la carga de dar de alta los trabajos de los demas cae en una persona.
--
-- Y LA SALIDA FACIL ERA MALA: hacerla administradora. Administrar no es dirigir
-- -lo dice la propia ficha de persona-, y un administrador VE TODOS LOS
-- TRABAJOS DEL GRUPO, notas privadas de supervision incluidas. Repartir la
-- carga de crear trabajos no puede costar la privacidad de las tutorias de los
-- demas.
--
-- LA DECISION (de la direccion del grupo): una casilla por persona. Nace
-- APAGADA para todo el mundo, asi que esta migracion no cambia por si sola lo
-- que puede nadie, y la enciende quien administra, desde la ficha de la
-- persona. Lo que se descarto a proposito: que pudiera cualquiera del grupo
-- -los alumnos tambien estan en el grupo, y un TFG creandose su propio trabajo
-- y dirigiendolo no es lo que se quiere-, y deducirlo de dirigir ya algun
-- trabajo, que deja a la recien llegada sin poder empezar.
--
-- POR QUE ADEMAS HACE FALTA UNA FUNCION, Y NO BASTA CON ABRIR LA POLITICA.
-- UN TRABAJO NO ES UNA FILA: es una fila MAS SU DIRECCION. `works_select` solo
-- ensena los trabajos de los que eres miembro (o todos, si administras), y
-- `wm_write` solo deja anadir participantes a quien ya administra ESE trabajo o
-- tiene en el `can_manage_members`. O sea que si se abriera `works_insert` a
-- secas, la profesora insertaria el trabajo y acto seguido NO PODRIA ANADIRSE
-- como directora -no es miembro todavia- y el trabajo quedaria invisible para
-- ella misma: una fila huerfana que solo un administrador podria rescatar. Por
-- eso crear un trabajo es UNA operacion transaccional: o entra con su
-- direccion, o no entra. De paso desaparece un defecto conocido del formulario,
-- que hacia el alta en dos pasos y, si el segundo fallaba, dejaba el trabajo
-- sin participantes (estaba escrito en el codigo: «hacerlo atomico exigiria una
-- funcion en la base de datos»).
--
-- `works_insert` NO SE ABRE, y es defensa en profundidad: el camino directo
-- sigue siendo solo de quien administra, y el camino nuevo es esta funcion, que
-- comprueba por dentro lo que tiene que comprobar.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. La casilla
--
-- Va en `organization_members` y no en `profiles` porque es un permiso DENTRO
-- DE UN GRUPO, no un rasgo de la persona: la misma cuenta podria pertenecer
-- manana a dos organizaciones y no tiene por que poder crear en las dos.
-- Quien la cambia lo decide `org_members_write` (0003), que es solo de la
-- administracion, asi que nadie se la puede poner a si mismo.
-- -----------------------------------------------------------------------------
alter table organization_members
  add column if not exists can_create_works boolean not null default false;

comment on column organization_members.can_create_works is
  'Puede crear trabajos academicos en este grupo sin ser administrador (0034). '
  'Quien administra no la necesita: la funcion pregunta por las dos cosas.';

-- -----------------------------------------------------------------------------
-- 2. Quien puede crear
--
-- Una funcion y no la condicion repetida: la usan la funcion de alta, la
-- autocomprobacion y, el dia que haga falta, cualquier politica. Quien
-- administra entra sin casilla, porque ya podia antes de esta migracion y
-- quitarselo seria una regresion.
-- -----------------------------------------------------------------------------
create or replace function app.puede_crear_trabajos(org uuid)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
      from organization_members m
     where m.user_id = auth.uid()
       and m.organization_id = org
       and m.is_active
       and (m.role in ('OWNER','ADMIN') or m.can_create_works)
  );
$$;
revoke all on function app.puede_crear_trabajos(uuid) from public;
revoke all on function app.puede_crear_trabajos(uuid) from anon;
grant execute on function app.puede_crear_trabajos(uuid) to authenticated;

-- -----------------------------------------------------------------------------
-- 3. Crear el trabajo con su direccion, de una vez
--
-- `security definer`, o sea que se salta RLS: la puerta es la comprobacion de
-- la primera linea, y de ahi que sea lo primero que hace.
--
-- QUIEN CREA, DIRIGE -salvo que administre el grupo-. Sin esa regla, cualquiera
-- con la casilla podria crear un trabajo a nombre de otra persona: se quedaria
-- sin verlo (no seria miembro) y le habria adjudicado la direccion de un
-- trabajo a un colega sin que este dijera nada. Quien administra si puede, por
-- lo mismo que puede todo lo demas, y es lo que permite seguir dando de alta
-- los trabajos de los demas cuando toca.
--
-- LAS FUNCIONES ACADEMICAS SE ELIGEN POR SUS PROPIEDADES Y NO POR SU CODIGO:
-- `work_roles` es un catalogo editable -se pueden renombrar y anadir funciones-,
-- asi que la direccion es «la supervisora que gestiona participantes» y el
-- alumno es «la que es de estudiante». Es la misma regla que usa el formulario,
-- y buscar por `code = 'PRIMARY_SUPERVISOR'` se habria roto el dia que alguien
-- editara el catalogo.
-- -----------------------------------------------------------------------------
create or replace function app.crear_trabajo(
  p_organization_id   uuid,
  p_title             text,
  p_work_type_id      uuid,
  p_status_id         uuid,
  p_program_id        uuid     default null,
  p_academic_year_id  uuid     default null,
  p_research_line_id  uuid     default null,
  p_start_date        date     default null,
  p_expected_end_date date     default null,
  p_actual_end_date   date     default null,
  p_defense_date      date     default null,
  p_progress_override smallint default null,
  p_description       text     default null,
  p_objectives        text     default null,
  p_hypothesis        text     default null,
  p_methodology       text     default null,
  p_keywords          text[]   default '{}',
  p_supervisor_id     uuid     default null,
  p_student_id        uuid     default null
) returns uuid
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_uid       uuid := auth.uid();
  v_admin     boolean;
  v_director  uuid;
  v_rol_dir   uuid;
  v_rol_alu   uuid;
  v_id        uuid;
begin
  if v_uid is null then
    raise exception 'Hay que haber entrado para crear un trabajo'
      using errcode = 'insufficient_privilege';
  end if;

  if not app.puede_crear_trabajos(p_organization_id) then
    raise exception 'No puedes crear trabajos en este grupo. Quien lo administra puede darte permiso desde tu ficha de persona'
      using errcode = 'insufficient_privilege';
  end if;

  v_admin    := app.is_org_admin(p_organization_id);
  v_director := coalesce(p_supervisor_id, v_uid);

  if not v_admin and v_director <> v_uid then
    raise exception 'El trabajo que creas lo diriges tu. Para ponerle otra direccion, anadela despues como codirectora, o que lo cree quien administra el grupo'
      using errcode = 'insufficient_privilege';
  end if;

  -- La direccion y el alumno, del grupo. Sin esto se podria meter en el
  -- trabajo a cualquier cuenta de la base de datos.
  if not exists (
    select 1 from organization_members m
     where m.organization_id = p_organization_id and m.user_id = v_director and m.is_active
  ) then
    raise exception 'La direccion elegida no pertenece a este grupo';
  end if;

  if p_student_id is not null and not exists (
    select 1 from organization_members m
     where m.organization_id = p_organization_id and m.user_id = p_student_id and m.is_active
  ) then
    raise exception 'El alumno elegido no pertenece a este grupo';
  end if;

  select id into v_rol_dir
    from work_roles
   where is_supervisory and can_manage_members and is_active
   order by display_order, name
   limit 1;
  if v_rol_dir is null then
    raise exception 'El catalogo de funciones no tiene ninguna direccion que pueda gestionar participantes';
  end if;

  insert into academic_works (
    organization_id, work_type_id, status_id, program_id, academic_year_id,
    research_line_id, title, description, objectives, hypothesis, methodology,
    keywords, start_date, expected_end_date, actual_end_date, defense_date,
    progress_override, created_by
  ) values (
    p_organization_id, p_work_type_id, p_status_id, p_program_id, p_academic_year_id,
    p_research_line_id, p_title, p_description, p_objectives, p_hypothesis, p_methodology,
    coalesce(p_keywords, '{}'), p_start_date, p_expected_end_date, p_actual_end_date,
    p_defense_date, p_progress_override, v_uid
  ) returning id into v_id;

  insert into work_members (work_id, user_id, work_role_id, is_primary, created_by)
  values (v_id, v_director, v_rol_dir, true, v_uid);

  if p_student_id is not null then
    select id into v_rol_alu
      from work_roles
     where is_student and is_active
     order by display_order, name
     limit 1;
    if v_rol_alu is null then
      raise exception 'El catalogo de funciones no tiene ninguna funcion de estudiante';
    end if;
    insert into work_members (work_id, user_id, work_role_id, is_primary, created_by)
    values (v_id, p_student_id, v_rol_alu, true, v_uid);
  end if;

  return v_id;
end;
$$;
revoke all on function app.crear_trabajo(uuid,text,uuid,uuid,uuid,uuid,uuid,date,date,date,date,smallint,text,text,text,text,text[],uuid,uuid) from public;
revoke all on function app.crear_trabajo(uuid,text,uuid,uuid,uuid,uuid,uuid,date,date,date,date,smallint,text,text,text,text,text[],uuid,uuid) from anon;
grant execute on function app.crear_trabajo(uuid,text,uuid,uuid,uuid,uuid,uuid,date,date,date,date,smallint,text,text,text,text,text[],uuid,uuid) to authenticated;

-- -----------------------------------------------------------------------------
-- 4. La puerta para la aplicacion
--
-- PostgREST solo publica `public`, asi que el esquema `app` no se puede llamar
-- desde el navegador. El envoltorio no decide nada: delega.
-- -----------------------------------------------------------------------------
create or replace function public.crear_trabajo(
  p_organization_id   uuid,
  p_title             text,
  p_work_type_id      uuid,
  p_status_id         uuid,
  p_program_id        uuid     default null,
  p_academic_year_id  uuid     default null,
  p_research_line_id  uuid     default null,
  p_start_date        date     default null,
  p_expected_end_date date     default null,
  p_actual_end_date   date     default null,
  p_defense_date      date     default null,
  p_progress_override smallint default null,
  p_description       text     default null,
  p_objectives        text     default null,
  p_hypothesis        text     default null,
  p_methodology       text     default null,
  p_keywords          text[]   default '{}',
  p_supervisor_id     uuid     default null,
  p_student_id        uuid     default null
) returns uuid
language sql security definer
set search_path = public, pg_temp
as $$
  select app.crear_trabajo(
    p_organization_id, p_title, p_work_type_id, p_status_id, p_program_id,
    p_academic_year_id, p_research_line_id, p_start_date, p_expected_end_date,
    p_actual_end_date, p_defense_date, p_progress_override, p_description,
    p_objectives, p_hypothesis, p_methodology, p_keywords, p_supervisor_id,
    p_student_id
  );
$$;
revoke all on function public.crear_trabajo(uuid,text,uuid,uuid,uuid,uuid,uuid,date,date,date,date,smallint,text,text,text,text,text[],uuid,uuid) from public;
revoke all on function public.crear_trabajo(uuid,text,uuid,uuid,uuid,uuid,uuid,date,date,date,date,smallint,text,text,text,text,text[],uuid,uuid) from anon;
grant execute on function public.crear_trabajo(uuid,text,uuid,uuid,uuid,uuid,uuid,date,date,date,date,smallint,text,text,text,text,text[],uuid,uuid) to authenticated;

-- -----------------------------------------------------------------------------
-- 5. Autocomprobaciones
-- -----------------------------------------------------------------------------
do $$
declare v_def text; v_n int;
begin
  -- La casilla nace apagada: esta migracion no concede nada por si sola.
  if exists (
    select 1 from organization_members where can_create_works
  ) then
    raise notice '0034 AVISO: ya hay % persona(s) con la casilla encendida',
      (select count(*) from organization_members where can_create_works);
  end if;

  if (select column_default from information_schema.columns
       where table_schema = 'public' and table_name = 'organization_members'
         and column_name = 'can_create_works') is distinct from 'false' then
    raise exception '0034: la casilla de crear trabajos no nace apagada';
  end if;

  -- Las dos funciones, ejecutables por quien debe y por nadie mas.
  if not has_function_privilege('authenticated', 'app.puede_crear_trabajos(uuid)', 'execute') then
    raise exception '0034: authenticated no puede preguntar quien crea trabajos';
  end if;
  if has_function_privilege('anon', 'app.puede_crear_trabajos(uuid)', 'execute') then
    raise exception '0034: anon puede ejecutar una funcion de app';
  end if;

  select count(*) into v_n
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where p.proname = 'crear_trabajo' and n.nspname in ('app','public');
  if v_n <> 2 then
    raise exception '0034: faltan la funcion de alta o su puerta publica (encontradas %)', v_n;
  end if;

  if has_function_privilege('anon',
       'public.crear_trabajo(uuid,text,uuid,uuid,uuid,uuid,uuid,date,date,date,date,smallint,text,text,text,text,text[],uuid,uuid)',
       'execute') then
    raise exception '0034: anon puede crear trabajos';
  end if;

  -- Y lo que esta migracion NO abre: el camino directo sigue siendo de quien
  -- administra, y el borrado tambien.
  if (select coalesce(with_check,'') from pg_policies
       where schemaname = 'public' and tablename = 'academic_works'
         and policyname = 'works_insert') not like '%is_org_admin%' then
    raise exception '0034: works_insert ha dejado de exigir administracion del grupo';
  end if;
  if (select coalesce(qual,'') from pg_policies
       where schemaname = 'public' and tablename = 'academic_works'
         and policyname = 'works_delete') not like '%is_org_admin%' then
    raise exception '0034: el borrado de trabajos ha dejado de ser de quien administra';
  end if;

  -- Quien crea, dirige: la regla vive dentro de la funcion.
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = 'crear_trabajo';
  if v_def not like '%v_director <> v_uid%' then
    raise exception '0034: la funcion de alta ya no exige que quien crea dirija';
  end if;
  if v_def not like '%work_members%' then
    raise exception '0034: la funcion de alta no anade la direccion: el trabajo naceria huerfano';
  end if;

  raise notice '0034 OK: crear un trabajo es un permiso propio, y nace con su direccion.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0035_una_tarea_cuelga_de_su_hito.sql
-- #############################################################################

-- =============================================================================
-- 0035 · Una tarea cuelga de su hito
--
-- `tasks.milestone_id` existe desde la 0002 y hasta hoy no la escribia nadie:
-- la columna estaba, la relacion no. Era uno de los huecos que el guarda
-- `check:columnas` cantaba en cada ejecucion -el que mas se echaba en falta-,
-- porque un hito es UNA FECHA QUE HAY QUE CUMPLIR y lo que de verdad se
-- pregunta ante esa fecha es «que me queda por hacer para llegar».
--
-- LO QUE HACE FALTA EN LA BASE NO ES UN PERMISO: ES INTEGRIDAD. Quien puede
-- escribir la columna ya estaba decidido desde la 0030 -quien planifica, y el
-- responsable en su tarea; para todos los demas `milestone_id` esta en la lista
-- de columnas protegidas del disparador de alcance-. Lo que no comprobaba nadie
-- es que el hito SEA DEL MISMO TRABAJO que la tarea.
--
-- Y la clave ajena no lo comprueba: `milestone_id references milestones(id)`
-- admite cualquier hito de cualquier trabajo. Sin esta migracion, una peticion
-- a PostgREST -no la pantalla: la pantalla ofrece solo los hitos del trabajo-
-- podia colgar una tarea del deposito de la tesis de otra persona. No da ningun
-- error, y lo que se ve despues es un hito con tareas que nadie de ese trabajo
-- reconoce. Es el mismo razonamiento que la 0031 ya habia aplicado al mudar una
-- tarea de trabajo: alli el `milestone_id` SE SUELTA, justamente porque el hito
-- se queda en el trabajo viejo.
--
-- SE PROTEGE CON UN DISPARADOR Y NO CON UN `check`: una restriccion de tabla no
-- puede consultar otra tabla. Y en los dos sentidos, insert y update, porque un
-- alta tambien puede traer la columna puesta.
-- =============================================================================

create or replace function app.enforce_task_milestone_same_work()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if new.milestone_id is not null and not exists (
    select 1 from milestones m
     where m.id = new.milestone_id
       and m.work_id = new.work_id
  ) then
    raise exception 'Una tarea solo puede colgar de un hito de su propio trabajo'
      using errcode = 'check_violation';
  end if;
  return new;
end;
$$;
revoke all on function app.enforce_task_milestone_same_work() from public;
revoke all on function app.enforce_task_milestone_same_work() from anon;

drop trigger if exists tasks_milestone_same_work on tasks;
create trigger tasks_milestone_same_work
  before insert or update on tasks
  for each row execute function app.enforce_task_milestone_same_work();

-- -----------------------------------------------------------------------------
-- Autocomprobaciones
-- -----------------------------------------------------------------------------
do $$
declare v_def text;
begin
  if not exists (
    select 1 from pg_trigger
     where tgrelid = 'public.tasks'::regclass
       and tgname = 'tasks_milestone_same_work'
  ) then
    raise exception '0035: falta el disparador que ata la tarea al hito de su trabajo';
  end if;

  -- El disparador de alcance sigue protegiendo la columna para quien no es ni
  -- responsable ni planifica. Es una lista escrita a mano (0026, §5.2.octovicies)
  -- y se comprueba que `milestone_id` siga en ella: si saliera, cualquier
  -- participante podria recolocar el plan de otro sin que nada fallara.
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = 'enforce_task_update_scope';
  if v_def not like '%milestone_id%' then
    raise exception '0035: enforce_task_update_scope ya no protege milestone_id';
  end if;

  -- Y mudar una tarea de trabajo sigue soltando el hito: si no, la tarea
  -- llegaria al trabajo nuevo colgada de un hito del viejo, que es exactamente
  -- lo que el disparador de arriba prohibe. Las dos reglas tienen que decir lo
  -- mismo o una de las dos es mentira.
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = 'mover_tarea_de_trabajo';
  if v_def not like '%milestone_id%' then
    raise exception '0035: mover_tarea_de_trabajo ya no suelta el hito del trabajo viejo';
  end if;

  raise notice '0035 OK: una tarea cuelga de un hito, y solo de uno de su trabajo.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0036_responder_a_un_comentario.sql
-- #############################################################################

-- =============================================================================
-- 0036 · Responder a un comentario
--
-- `comments.parent_comment_id` existe desde la 0005 y no la escribia nadie: en
-- pantalla el hilo era plano, de modo que en una tarjeta con quince comentarios
-- no habia forma de saber a cual contestaba cada uno. Era el otro hueco que el
-- guarda `check:columnas` cantaba en cada ejecucion.
--
-- DOS NIVELES, Y LO DICE LA BASE DE DATOS. Una respuesta cuelga de un
-- comentario raiz, y de una respuesta no cuelga nada: si se contesta a una
-- respuesta, la nueva se engancha a la misma raiz. No es una limitacion de la
-- pantalla que la base tolere, es la regla, y se escribe aqui por dos motivos:
--
--   · UNA CONVERSACION ANIDADA SIN FIN NO SE PUEDE DIBUJAR en la columna
--     estrecha de una ficha -al cuarto nivel el texto tiene tres palabras por
--     linea- y, peor, deja de decir a que contesta cada cosa, que es justo lo
--     que venia a arreglar.
--   · UNA CADENA DE PADRES ES UNA CADENA, y las cadenas tienen ciclos. Con un
--     solo nivel, el ciclo no se puede ni escribir: la raiz de una respuesta
--     tiene el padre a nulo por definicion.
--
-- Y LO QUE LA CLAVE AJENA NO COMPRUEBA, que es lo de siempre:
-- `parent_comment_id references comments(id)` admite como padre CUALQUIER
-- comentario de la base, incluido el de otro trabajo o el de otra tarea. Una
-- peticion a PostgREST podia colgar una respuesta del comentario de un trabajo
-- ajeno: no da error, y lo que pasa despues es que la respuesta aparece sola en
-- su hilo, huerfana, o se la lleva por delante el agrupamiento de la pantalla.
-- Asi que el padre tiene que ser del MISMO TRABAJO y de la MISMA ENTIDAD.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. De quien puede colgar una respuesta
--
-- `before insert or update`: un alta puede traer el padre puesto, y una edicion
-- podria cambiarlo. La 0031 ya congela `entity_type`, `entity_id` y `author_id`
-- en las ediciones, pero `parent_comment_id` no estaba en esa lista -no la
-- escribia nadie-, de modo que sin esto se podria mudar una respuesta de hilo
-- editandola.
-- -----------------------------------------------------------------------------
create or replace function app.enforce_comment_parent()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare v_padre record;
begin
  if new.parent_comment_id is null then
    return new;
  end if;

  if new.parent_comment_id = new.id then
    raise exception 'Un comentario no puede responderse a si mismo'
      using errcode = 'check_violation';
  end if;

  select c.work_id, c.entity_type, c.entity_id, c.parent_comment_id, c.deleted_at
    into v_padre
    from comments c
   where c.id = new.parent_comment_id;

  -- `not found` y no `v_padre is null`: un `record` al que el select no ha
  -- devuelto fila queda con todos sus campos nulos, de modo que las dos
  -- comprobaciones aciertan aqui por casualidad. `found` dice lo que se
  -- quiere decir.
  if not found then
    raise exception 'El comentario al que respondes no existe'
      using errcode = 'check_violation';
  end if;

  if v_padre.deleted_at is not null then
    raise exception 'No se puede responder a un comentario borrado'
      using errcode = 'check_violation';
  end if;

  if v_padre.work_id is distinct from new.work_id
  or v_padre.entity_type is distinct from new.entity_type
  or v_padre.entity_id is distinct from new.entity_id then
    raise exception 'Una respuesta vive en el mismo hilo que el comentario al que responde'
      using errcode = 'check_violation';
  end if;

  if v_padre.parent_comment_id is not null then
    raise exception 'El hilo tiene dos niveles: responde al comentario original, no a una respuesta'
      using errcode = 'check_violation';
  end if;

  return new;
end;
$$;
revoke all on function app.enforce_comment_parent() from public;
revoke all on function app.enforce_comment_parent() from anon;

drop trigger if exists comments_parent_valido on comments;
create trigger comments_parent_valido
  before insert or update on comments
  for each row execute function app.enforce_comment_parent();

-- -----------------------------------------------------------------------------
-- 2. El aviso dice que es una respuesta
--
-- La 0032 ya avisaba a «quien habia escrito en el mismo hilo», y eso ya incluia
-- al autor del comentario contestado. Lo que no se podia era DISTINGUIRLO: a
-- quien respondes y a quien le llega de rebote recibian el mismo «ha
-- comentado». Ahora el autor del comentario al que se responde recibe «ha
-- respondido a tu comentario», que es lo que hace que el aviso valga para algo
-- en un hilo largo.
--
-- A quien se avisa NO CAMBIA: los mismos destinatarios, las mismas exclusiones
-- (el autor, los ya mencionados, quien no sea miembro activo y quien tenga la
-- casilla de comentarios apagada). Cambia una linea de texto por destinatario.
-- -----------------------------------------------------------------------------
create or replace function app.notify_comment_reply()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_quien   text;
  v_dest    uuid;
  v_padre   uuid;
  v_titulo  text;
begin
  if new.deleted_at is not null then return new; end if;

  select p.full_name into v_quien from profiles p where p.id = new.author_id;

  -- A quien se responde, si se responde a alguien.
  if new.parent_comment_id is not null then
    select c.author_id into v_padre from comments c where c.id = new.parent_comment_id;
  end if;

  for v_dest in
    select distinct u.user_id
      from (
        -- El responsable de la tarea comentada.
        select t.assignee_id as user_id
          from tasks t
         where new.entity_type = 'TASK'
           and t.id = new.entity_id
           and t.deleted_at is null
        union
        -- Quien ya habia escrito en el mismo hilo.
        select c.author_id
          from comments c
         where c.work_id = new.work_id
           and c.entity_type = new.entity_type
           and c.entity_id is not distinct from new.entity_id
           and c.id <> new.id
           and c.deleted_at is null
      ) u
     where u.user_id is not null
       and u.user_id <> new.author_id
       and not (u.user_id = any(new.mentions))
       and exists (
         select 1 from work_members m
          where m.work_id = new.work_id and m.user_id = u.user_id and m.status = 'ACTIVE'
       )
       and coalesce(
             (select pr.on_comments from notification_prefs pr where pr.user_id = u.user_id),
             true
           )
  loop
    v_titulo := case
      when v_padre is not null and v_dest = v_padre
        then coalesce(v_quien, 'Alguien') || ' ha respondido a tu comentario'
      else coalesce(v_quien, 'Alguien') || ' ha comentado'
    end;

    perform app.notify(
      v_dest, new.work_id, 'COMMENT_REPLY',
      v_titulo,
      left(new.content, 140) || case when length(new.content) > 140 then '...' else '' end,
      '/trabajos/' || new.work_id
    );
  end loop;
  return new;
end;
$$;
revoke all on function app.notify_comment_reply() from public;
revoke all on function app.notify_comment_reply() from anon;

-- -----------------------------------------------------------------------------
-- 3. Autocomprobaciones
-- -----------------------------------------------------------------------------
do $$
declare v_def text;
begin
  if not exists (
    select 1 from pg_trigger
     where tgrelid = 'public.comments'::regclass
       and tgname = 'comments_parent_valido'
  ) then
    raise exception '0036: falta el disparador que valida de quien cuelga una respuesta';
  end if;

  -- El de los avisos sigue puesto despues de reescribir la funcion: se
  -- reemplaza el cuerpo, no el disparador, pero conviene no fiarse.
  if not exists (
    select 1 from pg_trigger
     where tgrelid = 'public.comments'::regclass
       and tgname = 'comments_notify_reply'
  ) then
    raise exception '0036: el disparador de avisos de comentarios ha desaparecido';
  end if;

  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = 'notify_comment_reply';

  -- Las tres exclusiones de la 0032, intactas: no avisarse a uno mismo, no
  -- avisar dos veces a quien ya va mencionado, y respetar la casilla. Al
  -- reescribir una funcion entera es justo lo que se pierde sin enterarse.
  if v_def not like '%u.user_id <> new.author_id%'
  or v_def not like '%new.mentions%'
  or v_def not like '%on_comments%' then
    raise exception '0036: el aviso de comentarios ha perdido alguna de sus exclusiones';
  end if;
  if v_def not like '%ha respondido a tu comentario%' then
    raise exception '0036: el aviso no distingue una respuesta de un comentario suelto';
  end if;

  raise notice '0036 OK: se responde a un comentario, el hilo tiene dos niveles y el aviso lo dice.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0037_el_aviso_lleva_a_su_sitio.sql
-- #############################################################################

-- =============================================================================
-- 0037 · El aviso lleva a donde hay algo que hacer
--
-- QUE ESTABA ROTO. Los ocho avisos de la aplicacion enlazaban a lo MISMO:
-- `/trabajos/<id>`. Da igual que el aviso fuera «tienes una tarea nueva», «hay
-- una entrega para revisar», «reunion movida de fecha» o «ha respondido a tu
-- comentario»: pulsarlo dejaba arriba de la ficha del trabajo, y encontrar de
-- que hablaba quedaba de tu cuenta —en un plan de treinta tarjetas, en un hilo
-- de quince comentarios, o dentro de un dialogo que ni estaba abierto—. Y si YA
-- estabas en esa ficha, no se movia nada en absoluto.
--
-- Eso no es un enlace flojo: es un enlace que no cumple. Un aviso dice que hay
-- algo que hacer, y el unico sitio al que puede llevar es a ese algo. Mientras
-- no lleve, el buzon es una lista de cosas que hay que ir a buscar a mano, que
-- es la forma habitual de que las notificaciones dejen de leerse.
--
-- QUE CAMBIA. El enlace lleva el identificador de la cosa en la cadena de
-- consulta, y cada tarjeta de la ficha lee la suya y se abre o se resalta:
--
--   tarea asignada / vence / pasada de fecha  ->  ?tarea=<id>       abre su ficha
--   hito que se acerca                        ->  ?hito=<id>        resalta su fila
--   reunion convocada o movida                ->  ?reunion=<id>     abre el acta
--   entrega para revisar / comentada          ->  ?documento=<id>   abre la ficha
--   mencion y respuesta en un hilo            ->  ?comentario=<id>  resalta el comentario
--
-- Y SE COMBINAN, que es lo que de verdad hacia falta: un comentario no vive en
-- la ficha del trabajo sino en el hilo de una tarea, de una reunion o de un
-- documento, asi que su aviso manda `?tarea=<t>&comentario=<c>` —abre esa tarea
-- y, dentro, senala ese comentario—.
--
-- POR QUE LA CADENA DE CONSULTA Y NO UN ANCLA (`#`). Un ancla solo desplaza
-- hasta algo que YA esta pintado, y la mitad de los destinos de un aviso viven
-- dentro de un dialogo que hay que abrir. Con un parametro el destino se puede
-- ABRIR; con un ancla, solo buscar.
--
-- DOS COSAS QUE NO CAMBIAN, y conviene decirlo:
--
--  · A QUIEN SE AVISA, NI UNA FILA. Esta migracion no toca un solo destinatario,
--    ni una sola condicion, ni un solo texto. Cambia el ultimo argumento de cada
--    llamada a `app.notify`. Se reescriben las funciones enteras porque
--    PostgreSQL no sabe reemplazar una linea, no porque haya nada mas que
--    cambiar.
--
--  · EL AVISO DEL MOVIL VIAJA POR EL MISMO SITIO. `app.pendientes_de_envio`
--    entrega `notifications.link` como `enlace`, el reparto lo manda como `url`
--    y el `notificationclick` del service worker lo resuelve contra el ambito de
--    la aplicacion. Arreglado el enlace en la base, queda arreglado tambien el
--    aviso que suena con la aplicacion cerrada, que es el que mas lo necesitaba.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Como se escribe un enlace de aviso
--
-- DOS FUNCIONES Y NO SIETE CONCATENACIONES SUELTAS. El nombre de cada parametro
-- —`tarea`, `hito`, `reunion`, `documento`, `comentario`— tiene que coincidir
-- EXACTAMENTE con lo que lee el navegador en `src/domain/avisos/foco.ts`. Si una
-- de las siete llamadas escribiera `?tareas=` o `?reunión=`, ese aviso volveria
-- a no llevar a ningun sitio y no fallaria nada: ni un error, ni un registro,
-- solo un enlace que no hace nada. Escrito una vez, o se equivocan todos o no se
-- equivoca ninguno; y la comprobacion 27 de `verify.sql` vigila los nombres.
--
-- `immutable` y sin tocar ninguna tabla: es formato de texto, no una consulta.
-- -----------------------------------------------------------------------------
create or replace function app.enlace_del_aviso(p_trabajo uuid, p_clave text, p_id uuid)
returns text language sql immutable
as $$
  select '/trabajos/' || p_trabajo ||
         case when p_id is null then '' else '?' || p_clave || '=' || p_id end;
$$;

revoke all on function app.enlace_del_aviso(uuid, text, uuid) from public;
revoke all on function app.enlace_del_aviso(uuid, text, uuid) from anon;

/*
 * El enlace de un comentario: el comentario SIEMPRE, y ademas lo que haya que
 * abrir para verlo.
 *
 * `comments.entity_type` dice en que hilo se escribio, y de ahi sale el segundo
 * parametro. Un comentario del trabajo no necesita abrir nada: su hilo esta en
 * la propia ficha, y basta con senalarlo.
 */
create or replace function app.enlace_del_comentario(
  p_trabajo uuid, p_tipo text, p_entidad uuid, p_comentario uuid
) returns text language sql immutable
as $$
  select '/trabajos/' || p_trabajo || '?comentario=' || p_comentario ||
         case p_tipo
           when 'TASK'     then '&tarea='     || p_entidad
           when 'MEETING'  then '&reunion='   || p_entidad
           when 'DOCUMENT' then '&documento=' || p_entidad
           else ''
         end;
$$;

revoke all on function app.enlace_del_comentario(uuid, text, uuid, uuid) from public;
revoke all on function app.enlace_del_comentario(uuid, text, uuid, uuid) from anon;

-- -----------------------------------------------------------------------------
-- 2. Tarea asignada (era de la 0011)
--
-- El aviso puede hablar de un PUNTO de una lista de comprobacion: una subtarea
-- es una fila de `tasks` como las demas y tambien tiene responsable. El enlace
-- manda el identificador del punto, tal cual; que la ficha que hay que abrir es
-- la de su tarea madre lo decide el navegador (`tarjetaDeLaTarea`, con sus
-- pruebas), porque es una regla de como se dibuja el tablero y no de la base.
-- -----------------------------------------------------------------------------
create or replace function app.notify_task_assigned()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare titulo text;
begin
  if new.assignee_id is null then return new; end if;
  if tg_op = 'UPDATE' and new.assignee_id is not distinct from old.assignee_id then
    return new;
  end if;

  select w.title into titulo from academic_works w where w.id = new.work_id;
  perform app.notify(
    new.assignee_id, new.work_id, 'TASK_ASSIGNED',
    'Tienes una tarea nueva',
    new.title || ' · ' || coalesce(titulo, 'trabajo'),
    app.enlace_del_aviso(new.work_id, 'tarea', new.id)
  );
  return new;
end;
$$;

-- -----------------------------------------------------------------------------
-- 3. Menciones en comentarios (era de la 0011)
--
-- Se avisa a quien ya tiene acceso al trabajo, igual que antes: mencionar a
-- alguien de fuera no le da acceso ni le dice que el trabajo existe.
-- -----------------------------------------------------------------------------
create or replace function app.notify_comment_mentions()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  destinatario uuid;
  titulo text;
  quien text;
begin
  if array_length(new.mentions, 1) is null then return new; end if;

  select w.title into titulo from academic_works w where w.id = new.work_id;
  select p.full_name into quien from profiles p where p.id = new.author_id;

  foreach destinatario in array new.mentions loop
    if exists (
      select 1 from work_members m
      where m.work_id = new.work_id and m.user_id = destinatario and m.status = 'ACTIVE'
    ) then
      perform app.notify(
        destinatario, new.work_id, 'MENTION',
        coalesce(quien, 'Alguien') || ' te ha mencionado',
        left(new.content, 140) || case when length(new.content) > 140 then '…' else '' end,
        app.enlace_del_comentario(new.work_id, new.entity_type, new.entity_id, new.id)
      );
    end if;
  end loop;
  return new;
end;
$$;

-- -----------------------------------------------------------------------------
-- 4. Entrega de una version de documento (era de la 0011)
--
-- Se enlaza el DOCUMENTO y no la version: la ficha del documento es la que
-- tiene todas sus versiones, y lo que hay que hacer —leer la ultima, marcarla
-- revisada, comentarla— se hace ahi dentro.
-- -----------------------------------------------------------------------------
create or replace function app.notify_document_version()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  destinatario uuid;
  nombre text;
begin
  select d.name into nombre from documents d where d.id = new.document_id;

  for destinatario in
    select m.user_id
    from work_members m
    join work_roles r on r.id = m.work_role_id
    where m.work_id = new.work_id
      and m.status = 'ACTIVE'
      and coalesce((m.permissions->>'can_validate_deliverables')::boolean,
                   r.can_validate_deliverables)
  loop
    perform app.notify(
      destinatario, new.work_id, 'DOCUMENT_SUBMITTED',
      'Hay una entrega para revisar',
      coalesce(nombre, 'Documento') || ' · ' || new.version_label,
      app.enlace_del_aviso(new.work_id, 'documento', new.document_id)
    );
  end loop;
  return new;
end;
$$;

-- -----------------------------------------------------------------------------
-- 5. Reunion convocada o movida (era de la 0011)
--
-- Es el aviso que peor acababa: la hora, el enlace de la videollamada y los
-- acuerdos viven DENTRO del acta, que es un dialogo. Un ancla no habria
-- servido de nada.
-- -----------------------------------------------------------------------------
create or replace function app.notify_meeting()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare destinatario uuid;
begin
  if tg_op = 'UPDATE' and new.scheduled_at is not distinct from old.scheduled_at then
    return new;
  end if;

  for destinatario in
    select m.user_id from work_members m
    where m.work_id = new.work_id and m.status = 'ACTIVE'
  loop
    perform app.notify(
      destinatario, new.work_id,
      case when tg_op = 'INSERT' then 'MEETING_SCHEDULED' else 'MEETING_MOVED' end,
      case when tg_op = 'INSERT' then 'Reunión convocada' else 'Reunión movida de fecha' end,
      new.title || ' · ' || to_char(new.scheduled_at, 'DD/MM/YYYY HH24:MI'),
      app.enlace_del_aviso(new.work_id, 'reunion', new.id)
    );
  end loop;
  return new;
end;
$$;

-- -----------------------------------------------------------------------------
-- 6. Comentario sobre un documento (era de la 0015)
--
-- `document_comments` cuelga de una VERSION, y la version de un documento: hay
-- que subir un salto para saber que ficha abrir. Los comentarios de la version
-- se leen dentro de esa ficha.
-- -----------------------------------------------------------------------------
create or replace function app.notify_doc_comment()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  destinatario uuid;
  nombre text;
  etiqueta text;
  quien text;
  v_documento uuid;
begin
  select d.id, d.name, v.version_label into v_documento, nombre, etiqueta
    from document_versions v
    join documents d on d.id = v.document_id
   where v.id = new.version_id;

  select p.full_name into quien from profiles p where p.id = new.author_id;

  for destinatario in
        select v.author_id as uid from document_versions v where v.id = new.version_id
    union
        select c.author_id from document_comments c
         where c.version_id = new.version_id and c.id <> new.id
    union
        select m.user_id
          from work_members m
          join work_roles r on r.id = m.work_role_id
         where m.work_id = new.work_id
           and m.status = 'ACTIVE'
           and coalesce((m.permissions->>'can_validate_deliverables')::boolean,
                        r.can_validate_deliverables)
  loop
    perform app.notify(
      destinatario, new.work_id, 'DOCUMENT_COMMENT',
      'Comentario sobre un documento',
      coalesce(quien, 'Alguien') || ' ha comentado ' ||
        coalesce(nombre, 'un documento') || ' · ' || coalesce(etiqueta, 'versión'),
      app.enlace_del_aviso(new.work_id, 'documento', v_documento)
    );
  end loop;
  return new;
end;
$$;

-- -----------------------------------------------------------------------------
-- 7. Respuesta y comentario en un hilo (era de la 0036)
--
-- Aqui el enlace es el que mas se notaba: «ha respondido a tu comentario» en un
-- hilo de quince comentarios dentro de la ficha de una tarea llevaba a la
-- cabecera del trabajo. Ahora abre la tarea y senala la respuesta.
-- -----------------------------------------------------------------------------
create or replace function app.notify_comment_reply()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_quien   text;
  v_dest    uuid;
  v_padre   uuid;
  v_titulo  text;
begin
  if new.deleted_at is not null then return new; end if;

  select p.full_name into v_quien from profiles p where p.id = new.author_id;

  if new.parent_comment_id is not null then
    select c.author_id into v_padre from comments c where c.id = new.parent_comment_id;
  end if;

  for v_dest in
    select distinct u.user_id
      from (
        select t.assignee_id as user_id
          from tasks t
         where new.entity_type = 'TASK'
           and t.id = new.entity_id
           and t.deleted_at is null
        union
        select c.author_id
          from comments c
         where c.work_id = new.work_id
           and c.entity_type = new.entity_type
           and c.entity_id is not distinct from new.entity_id
           and c.id <> new.id
           and c.deleted_at is null
      ) u
     where u.user_id is not null
       and u.user_id <> new.author_id
       and not (u.user_id = any(new.mentions))
       and exists (
         select 1 from work_members m
          where m.work_id = new.work_id and m.user_id = u.user_id and m.status = 'ACTIVE'
       )
       and coalesce(
             (select pr.on_comments from notification_prefs pr where pr.user_id = u.user_id),
             true
           )
  loop
    v_titulo := case
      when v_padre is not null and v_dest = v_padre
        then coalesce(v_quien, 'Alguien') || ' ha respondido a tu comentario'
      else coalesce(v_quien, 'Alguien') || ' ha comentado'
    end;

    perform app.notify(
      v_dest, new.work_id, 'COMMENT_REPLY',
      v_titulo,
      left(new.content, 140) || case when length(new.content) > 140 then '...' else '' end,
      app.enlace_del_comentario(new.work_id, new.entity_type, new.entity_id, new.id)
    );
  end loop;
  return new;
end;
$$;

-- -----------------------------------------------------------------------------
-- 8. Las fechas que se acercan (era de la 0032)
--
-- Se mantienen las `dedupe_key` EXACTAMENTE como estaban. No es un detalle: la
-- clave es lo que impide que una tarea que vence el viernes avise veinticuatro
-- veces el jueves, y cambiarla ahora resucitaria de golpe todos los
-- recordatorios ya enviados —seria el peor estreno posible de este arreglo—.
-- Lo unico que cambia en las tres consultas es la columna `link`.
-- -----------------------------------------------------------------------------
create or replace function app.encolar_avisos_de_fechas()
returns int language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_total int := 0;
  v_n     int;
begin
  -- 8.1 Tareas que vencen ----------------------------------------------------
  insert into notifications (user_id, work_id, type, title, body, link, dedupe_key)
  select t.assignee_id, t.work_id, 'TASK_DUE',
         case when t.due_date = current_date then 'Una tarea vence hoy'
              when t.due_date = current_date + 1 then 'Una tarea vence manana'
              else 'Una tarea vence pronto' end,
         t.title || ' · ' || to_char(t.due_date, 'DD/MM/YYYY') || ' · ' || w.title,
         app.enlace_del_aviso(t.work_id, 'tarea', t.id),
         'TASK_DUE:' || t.id || ':' || t.due_date || ':' || t.assignee_id
    from tasks t
    join academic_works w on w.id = t.work_id
    left join notification_prefs pr on pr.user_id = t.assignee_id
   where t.deleted_at is null
     and t.status <> 'COMPLETADA'
     and t.due_date is not null
     and t.assignee_id is not null
     and w.deleted_at is null
     and w.is_archived = false
     and coalesce(pr.on_dates, true)
     and t.due_date >= current_date
     and t.due_date <= current_date + coalesce(pr.days_before, 3)
  on conflict (dedupe_key) where dedupe_key is not null do nothing;
  get diagnostics v_n = row_count;
  v_total := v_total + v_n;

  -- 8.2 Tareas pasadas de fecha ----------------------------------------------
  insert into notifications (user_id, work_id, type, title, body, link, dedupe_key)
  select t.assignee_id, t.work_id, 'TASK_LATE',
         'Una tarea se ha pasado de fecha',
         t.title || ' · vencia el ' || to_char(t.due_date, 'DD/MM/YYYY') || ' · ' || w.title,
         app.enlace_del_aviso(t.work_id, 'tarea', t.id),
         'TASK_LATE:' || t.id || ':' || t.due_date || ':' || t.assignee_id
    from tasks t
    join academic_works w on w.id = t.work_id
    left join notification_prefs pr on pr.user_id = t.assignee_id
   where t.deleted_at is null
     and t.status <> 'COMPLETADA'
     and t.due_date is not null
     and t.assignee_id is not null
     and w.deleted_at is null
     and w.is_archived = false
     and coalesce(pr.on_dates, true)
     and t.due_date < current_date
     and t.due_date >= current_date - 30
  on conflict (dedupe_key) where dedupe_key is not null do nothing;
  get diagnostics v_n = row_count;
  v_total := v_total + v_n;

  -- 8.3 Hitos que se acercan -------------------------------------------------
  insert into notifications (user_id, work_id, type, title, body, link, dedupe_key)
  select distinct m.user_id, h.work_id, 'MILESTONE_DUE',
         case when h.due_date = current_date then 'Un hito es hoy'
              else 'Se acerca un hito' end,
         h.name || ' · ' || to_char(h.due_date, 'DD/MM/YYYY') || ' · ' || w.title,
         app.enlace_del_aviso(h.work_id, 'hito', h.id),
         'MILESTONE_DUE:' || h.id || ':' || h.due_date || ':' || m.user_id
    from milestones h
    join academic_works w on w.id = h.work_id
    join work_members m on m.work_id = h.work_id and m.status = 'ACTIVE'
    left join notification_prefs pr on pr.user_id = m.user_id
   where h.is_met = false
     and w.deleted_at is null
     and w.is_archived = false
     and coalesce(pr.on_dates, true)
     and h.due_date >= current_date
     and h.due_date <= current_date + coalesce(pr.days_before, 3)
  on conflict (dedupe_key) where dedupe_key is not null do nothing;
  get diagnostics v_n = row_count;
  v_total := v_total + v_n;

  return v_total;
end;
$$;

-- -----------------------------------------------------------------------------
-- 9. Los permisos, como en la 0011 y la 0032
--
-- Una funcion nueva en `app` nace con EXECUTE concedido al pseudo-rol PUBLIC:
-- es el comportamiento de PostgreSQL y los privilegios por omision de la 0007 no
-- lo deshacen. A las funciones de disparador no les hace falta —las llama su
-- disparador, con los privilegios del dueno— y a las de enlace tampoco.
-- -----------------------------------------------------------------------------
do $$
declare f text;
begin
  for f in
    select p.oid::regprocedure::text
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'app'
      and (p.proname like 'notify%' or p.proname like 'enlace%')
  loop
    execute format('revoke all on function %s from public', f);
    execute format('revoke all on function %s from anon', f);
  end loop;
end $$;

revoke all on function app.encolar_avisos_de_fechas() from public;
revoke all on function app.encolar_avisos_de_fechas() from anon;
revoke all on function app.encolar_avisos_de_fechas() from authenticated;

-- -----------------------------------------------------------------------------
-- 10. Los avisos que ya estaban en el buzon
--
-- Los recordatorios de fechas SI se pueden arreglar: su `dedupe_key` lleva
-- dentro el identificador de la tarea o del hito, que es justo lo que al enlace
-- le faltaba. Son tambien los que mas duran —se mandan dias antes y se quedan
-- sin leer hasta que llega la fecha—, asi que arreglarlos no es cosmetica.
--
-- Los demas avisos viejos (tarea asignada, reunion, entrega, mencion,
-- respuesta) se quedan apuntando a la ficha del trabajo, porque de ellos no
-- quedo guardado NINGUN rastro de la cosa concreta: inventarse un destino seria
-- peor que el destino flojo que ya tienen. Se iran apagando solos.
--
-- `link not like '%?%'` para no tocar los que ya nacieron bien, por si esta
-- migracion se aplica dos veces.
-- -----------------------------------------------------------------------------
update notifications
   set link = link || '?tarea=' || split_part(dedupe_key, ':', 2)
 where type in ('TASK_DUE', 'TASK_LATE')
   and dedupe_key is not null
   and link is not null
   and link not like '%?%';

update notifications
   set link = link || '?hito=' || split_part(dedupe_key, ':', 2)
 where type = 'MILESTONE_DUE'
   and dedupe_key is not null
   and link is not null
   and link not like '%?%';

-- -----------------------------------------------------------------------------
-- 11. Verificacion
--
-- Que las siete llamadas enlacen de verdad. Un enlace mal escrito no da ningun
-- error: el aviso se crea, se reparte, suena en el movil y al pulsarlo no pasa
-- nada. Esto es lo unico que lo canta.
-- -----------------------------------------------------------------------------
do $$
declare v_flojas text;
begin
  select string_agg(f.proname, ', ' order by f.proname) into v_flojas
    from pg_proc f join pg_namespace n on n.oid = f.pronamespace
   where n.nspname = 'app'
     and f.proname in ('notify_task_assigned', 'notify_comment_mentions',
                       'notify_document_version', 'notify_meeting',
                       'notify_doc_comment', 'notify_comment_reply',
                       'encolar_avisos_de_fechas')
     and pg_get_functiondef(f.oid) not like '%app.enlace_del%';
  if v_flojas is not null then
    raise exception '0037: % sigue(n) enlazando a la ficha del trabajo y no a su sitio', v_flojas;
  end if;

  if (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
       where n.nspname = 'app' and p.proname in ('enlace_del_aviso', 'enlace_del_comentario')) <> 2 then
    raise exception '0037: faltan las funciones de enlace';
  end if;

  -- Los nombres de los parametros son el contrato con el navegador
  -- (`src/domain/avisos/foco.ts`). Si dejan de coincidir, el aviso vuelve a no
  -- llevar a ningun sitio y nada falla.
  if app.enlace_del_aviso('bbbbbbbb-0000-0000-0000-000000000001', 'tarea',
                          'dddddddd-0000-0000-0000-000000000001')
     <> '/trabajos/bbbbbbbb-0000-0000-0000-000000000001?tarea=dddddddd-0000-0000-0000-000000000001' then
    raise exception '0037: el enlace de un aviso no se escribe como lo lee el navegador';
  end if;

  if app.enlace_del_comentario('bbbbbbbb-0000-0000-0000-000000000001', 'TASK',
                               'dddddddd-0000-0000-0000-000000000001',
                               'cccccccc-0000-0000-0000-000000000001')
     <> '/trabajos/bbbbbbbb-0000-0000-0000-000000000001'
        || '?comentario=cccccccc-0000-0000-0000-000000000001'
        || '&tarea=dddddddd-0000-0000-0000-000000000001' then
    raise exception '0037: el comentario de una tarea no abre su tarea';
  end if;

  if app.enlace_del_comentario('bbbbbbbb-0000-0000-0000-000000000001', 'WORK',
                               'bbbbbbbb-0000-0000-0000-000000000001',
                               'cccccccc-0000-0000-0000-000000000001')
     <> '/trabajos/bbbbbbbb-0000-0000-0000-000000000001'
        || '?comentario=cccccccc-0000-0000-0000-000000000001' then
    raise exception '0037: el comentario del trabajo no se senala solo';
  end if;

  raise notice 'CORRECTO: 0037 los siete avisos llevan a donde hay algo que hacer';
end $$;


-- #############################################################################
-- ### supabase/migrations/0038_el_ultimo_acceso.sql
-- #############################################################################

-- =============================================================================
-- 0038 · El ultimo acceso de cada persona
--
-- LO QUE SE PIDE (direccion del grupo, 15-12-2026): quien dirige un trabajo
-- quiere saber si su alumno ha entrado en la aplicacion. No para vigilarlo:
-- para saber si las tareas, los comentarios y las fechas que le ha dejado
-- puestas las ha llegado a ver alguien. Hoy no hay forma de distinguir «no ha
-- hecho nada» de «no ha entrado nunca», y son dos conversaciones distintas.
--
-- Y LA SIMETRIA NO SE CONCEDE: el alumno NO ve el ultimo acceso de su
-- direccion. Es una asimetria deliberada y conviene decir por que, porque en
-- todo lo demas este sistema es simetrico (quien ve tu nombre, ve tu foto). La
-- supervision academica es una relacion desigual por definicion: la direccion
-- responde del seguimiento del trabajo y el alumno no responde del de nadie.
-- Saber cuando entro tu director no ayuda a hacer tu TFG; saber si tu alumno ha
-- entrado si ayuda a dirigirlo. La administracion lo ve de cualquiera, por lo
-- mismo que ve todo lo demas.
--
-- -----------------------------------------------------------------------------
-- DECISION 1 · NO SALE DE `auth.users.last_sign_in_at`, QUE ERA LO FACIL
--
-- Supabase ya guarda esa columna y parece exactamente esto. No lo es. La sesion
-- del navegador se renueva sola con el token de refresco, y eso NO es un inicio
-- de sesion: `last_sign_in_at` se queda en el dia que esa persona tecleo su
-- contrasena por ultima vez. Alguien que entra cada manana desde el mismo
-- portatil tendria ahi una fecha de hace seis meses. Es el fallo de
-- `is_archived` otra vez (ver `scripts/check-columnas-huerfanas.sh`): una
-- columna que no da error, no falla ninguna prueba y CONTESTA OTRA PREGUNTA.
-- Y la peor version de ese fallo, porque la respuesta equivocada es ademas
-- acusatoria: «este alumno no entra desde junio» cuando entro ayer.
--
-- Asi que la marca la pone la aplicacion al abrirse, y significa lo que dice:
-- LA ULTIMA VEZ QUE ESA PERSONA ABRIO LA APLICACION.
--
-- -----------------------------------------------------------------------------
-- DECISION 2 · NO ES UNA COLUMNA DE `profiles`, Y ES LA DECISION IMPORTANTE
--
-- RLS filtra FILAS, no columnas. `profiles_select` (0016) ya deja a un alumno
-- leer la fila de su director —necesita su nombre y su correo—, de modo que una
-- columna `last_seen_at` en `profiles` seria visible para el alumno el mismo dia
-- que se anadiera, y no habria politica que lo impidiera: habria que esconderla
-- en la pantalla, que es justo lo que este proyecto no admite como frontera
-- (ARCHITECTURE.md §2). Una tabla aparte SI se puede proteger con su propia
-- politica, y eso es lo unico que hace que la asimetria de arriba sea real.
--
-- De paso evita dos efectos secundarios: `profiles` tiene disparador de
-- `updated_at` —escribir la visita movería la fecha de «perfil modificado»— y su
-- fila se lee en casi todas las pantallas, asi que escribir en ella cada vez que
-- alguien abre la aplicacion es escribir en la tabla mas leida del sistema.
--
-- -----------------------------------------------------------------------------
-- DECISION 3 · LA MARCA NO LA ESCRIBE EL CLIENTE, NI LA SUYA
--
-- La tabla NO TIENE politica de insert, update ni delete. Ninguna. Se escribe
-- solo por `public.registrar_acceso()`, que es `security definer` y pone
-- `auth.uid()` y `now()` sin aceptar un solo parametro. Con una politica de
-- escritura por permisiva que fuese —`user_id = app.uid()`—, cualquiera con
-- sesion podria fechar su propia visita en el futuro o en el pasado desde la
-- consola del navegador: la marca dejaria de significar nada justo para la
-- persona a la que se le mira. Es la regla de SECURITY.md §5.2.septdecies: una
-- columna que decide lo que otro ve de ti no la puede poner el cliente.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. La tabla
--
-- Una fila por persona y nada mas: no es un registro de actividad. Guardar cada
-- entrada permitiria reconstruir el horario de alguien —a que hora trabaja, que
-- dias no— y para dirigir un trabajo no hace falta. Lo que se pregunta es «¿ha
-- entrado?», y eso lo contesta una sola fecha.
-- -----------------------------------------------------------------------------
create table if not exists profile_access (
  user_id      uuid primary key references profiles(id) on delete cascade,
  last_seen_at timestamptz not null default now()
);

comment on table profile_access is
  'Ultima vez que cada persona abrio la aplicacion (0038). Tabla aparte de '
  '`profiles` porque RLS filtra filas y no columnas: en `profiles` la veria '
  'todo el que ve el nombre, y el alumno no ve el acceso de su direccion.';

comment on column profile_access.last_seen_at is
  'La pone `public.registrar_acceso()` con `now()`. NO es '
  '`auth.users.last_sign_in_at`: la sesion se renueva sola y esa columna se '
  'queda en el ultimo tecleo de contrasena.';

alter table profile_access enable row level security;

-- Defensa en profundidad. La 0006 ya dejo los privilegios por defecto sin
-- `anon`, asi que esto no deberia quitar nada; se escribe igual porque una
-- tabla nueva que naciera abierta no daria ningun sintoma.
revoke all on table profile_access from anon;

-- -----------------------------------------------------------------------------
-- 2. Quien puede ver el acceso de quien
--
-- Tres vias, y ninguna mas:
--   a) el propio. Que cada uno vea lo que se guarda de el no es una concesion,
--      es lo minimo: es un dato personal suyo y tiene que poder leerlo.
--   b) quien administra su organizacion (`app.administers_profile`, 0016). No
--      vale `is_any_org_admin()`: con dos grupos independientes eso diria
--      «administro algo, luego lo veo todo».
--   c) QUIEN LE DIRIGE UN TRABAJO. Y se define por las PROPIEDADES del
--      catalogo, no por el codigo del rol: `work_roles` es editable desde
--      Administracion -se renombran y se anaden funciones-, asi que preguntar
--      por `code = 'STUDENT'` se habria roto el dia que alguien lo tocara.
--
-- LAS DOS PARTES TIENEN QUE ESTAR ACTIVAS, y aqui si se filtra por la actividad
-- del OTRO, al reves que en `profiles_select` (0016). Alli no filtrarla es lo
-- correcto, porque un nombre tiene que seguir resolviendose en el historial; un
-- nombre que falta deja un hueco en un acta de hace dos anos. Esto no es
-- historial: es informacion viva sobre alguien. Cuando el alumno deja de
-- participar, su director deja de ver cuando entra. Y el trabajo en la papelera
-- tampoco cuenta: `works_select` (0008) ya no lo ensena, y lo que no se ve no
-- puede seguir autorizando nada.
-- -----------------------------------------------------------------------------
create or replace function app.puede_ver_el_acceso(target uuid)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select target = auth.uid()
      or app.administers_profile(target)
      or exists (
        select 1
          from work_members alumno
          join work_roles   r_alumno  on r_alumno.id = alumno.work_role_id
          join work_members direccion on direccion.work_id = alumno.work_id
          join work_roles   r_dir     on r_dir.id = direccion.work_role_id
          join academic_works w       on w.id = alumno.work_id
         where alumno.user_id = target
           and r_alumno.is_student
           and alumno.status = 'ACTIVE'
           and (alumno.end_date is null or alumno.end_date >= current_date)
           and direccion.user_id = auth.uid()
           and r_dir.is_supervisory
           and direccion.status = 'ACTIVE'
           and (direccion.end_date is null or direccion.end_date >= current_date)
           and w.deleted_at is null
      );
$$;
revoke all on function app.puede_ver_el_acceso(uuid) from public;
revoke all on function app.puede_ver_el_acceso(uuid) from anon;
grant execute on function app.puede_ver_el_acceso(uuid) to authenticated;

-- -----------------------------------------------------------------------------
-- 3. La unica politica: leer
--
-- No hay `for insert`, ni `for update`, ni `for delete`. No es un olvido, es la
-- decision 3 de la cabecera, y la autocomprobacion de abajo falla si alguien
-- anade una.
-- -----------------------------------------------------------------------------
drop policy if exists pacc_select on profile_access;
create policy pacc_select on profile_access for select to authenticated
  using (app.puede_ver_el_acceso(user_id));

-- -----------------------------------------------------------------------------
-- 4. Apuntar la visita
--
-- SIN PARAMETROS, a proposito: lo unico que puede escribir es «yo, ahora». Un
-- `p_user_id` convertiria esta funcion en la puerta de atras de la politica de
-- arriba, y un `p_fecha` dejaria elegir la respuesta a la pregunta que se le
-- hace a uno.
--
-- NO ESCRIBE EN CADA LLAMADA. La aplicacion la llama al abrirse, y abrir la
-- aplicacion es algo que pasa varias veces al dia por persona; el plan gratuito
-- se mide en peticiones y en escrituras, y la precision de esta fecha no mejora
-- nada por bajar de los diez minutos. El `where` del `on conflict` es lo que lo
-- convierte en «como mucho una escritura cada diez minutos por persona»: si la
-- marca es reciente, el UPDATE no afecta a ninguna fila y no se escribe nada.
--
-- SILENCIO SI NO HAY PERFIL. Una cuenta recien creada tiene su fila de
-- `profiles` por el disparador de la 0001, pero si por lo que sea no la tuviera,
-- la clave ajena daria un error al abrir la aplicacion. Apuntar una visita no
-- puede ser nunca el motivo de que alguien no pueda entrar.
-- -----------------------------------------------------------------------------
create or replace function public.registrar_acceso()
returns void language plpgsql security definer
set search_path = public, pg_temp
as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then return; end if;
  if not exists (select 1 from profiles where id = v_uid) then return; end if;

  insert into profile_access (user_id, last_seen_at)
  values (v_uid, now())
  on conflict (user_id) do update
     set last_seen_at = now()
   where profile_access.last_seen_at < now() - interval '10 minutes';
end;
$$;
revoke all on function public.registrar_acceso() from public;
revoke all on function public.registrar_acceso() from anon;
grant execute on function public.registrar_acceso() to authenticated;

-- -----------------------------------------------------------------------------
-- 5. Autocomprobaciones
-- -----------------------------------------------------------------------------
do $$
declare v_pol text; v_escritura text; v_using text;
begin
  -- RLS activa. Sin esto, la tabla estaria a la vista de cualquiera con sesion.
  if not (select relrowsecurity from pg_class c
           join pg_namespace n on n.oid = c.relnamespace
          where n.nspname = 'public' and c.relname = 'profile_access') then
    raise exception '0038: profile_access sin RLS';
  end if;

  -- UNA politica, y de lectura. Es la decision 3: si manana alguien anade una
  -- de escritura, la marca deja de significar nada y nadie se entera.
  select string_agg(polname::text || ':' || polcmd::text, ', ') into v_pol
    from pg_policy where polrelid = 'public.profile_access'::regclass;
  if v_pol is distinct from 'pacc_select:r' then
    raise exception '0038: las politicas de profile_access no son solo de lectura (%)', v_pol;
  end if;

  select string_agg(polname::text, ', ') into v_escritura
    from pg_policy
   where polrelid = 'public.profile_access'::regclass and polcmd <> 'r';
  if v_escritura is not null then
    raise exception '0038: alguien ha anadido escritura a profile_access: %', v_escritura;
  end if;

  -- Y que la lectura pase por la funcion, no por una condicion copiada.
  select pg_get_expr(polqual, polrelid) into v_using
    from pg_policy
   where polrelid = 'public.profile_access'::regclass and polname = 'pacc_select';
  if v_using not like '%puede_ver_el_acceso%' then
    raise exception '0038: pacc_select no usa app.puede_ver_el_acceso (%)', v_using;
  end if;

  -- La funcion de escritura: sin parametros y solo para quien ha entrado.
  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = 'registrar_acceso' and p.pronargs > 0
  ) then
    raise exception '0038: registrar_acceso acepta parametros: se podria apuntar la visita de otro';
  end if;
  if has_function_privilege('anon', 'public.registrar_acceso()', 'execute') then
    raise exception '0038: anon puede apuntar visitas';
  end if;
  if not has_function_privilege('authenticated', 'public.registrar_acceso()', 'execute') then
    raise exception '0038: authenticated no puede apuntar su visita';
  end if;
  if has_function_privilege('anon', 'app.puede_ver_el_acceso(uuid)', 'execute') then
    raise exception '0038: anon puede ejecutar una funcion de app';
  end if;

  -- Y que `anon` no tenga nada sobre la tabla, ni aunque RLS lo pare.
  if exists (
    select 1 from information_schema.role_table_grants
     where grantee = 'anon' and table_schema = 'public' and table_name = 'profile_access'
  ) then
    raise exception '0038: anon conserva privilegios sobre profile_access';
  end if;

  -- LO QUE ESTA MIGRACION NO HACE: tocar `profiles`. Si algun dia aparece ahi
  -- una columna de acceso, la asimetria se habra perdido sin que nadie lo diga.
  if exists (
    select 1 from information_schema.columns
     where table_schema = 'public' and table_name = 'profiles'
       and column_name in ('last_seen_at', 'last_access_at')
  ) then
    raise exception '0038: hay una columna de acceso en profiles, donde el alumno la veria';
  end if;

  raise notice '0038 OK: el acceso se apunta solo, y lo ve quien dirige y quien administra.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0039_la_historia_del_trabajo.sql
-- #############################################################################

-- =============================================================================
-- 0039 · La historia de cada trabajo
--
-- EL PROBLEMA, Y POR QUE CORRE PRISA
-- Esta base de datos guarda ESTADO ACTUAL. Cuando la direccion mueve el fin
-- previsto de un TFM de junio a septiembre, la fecha vieja NO SE GUARDA EN
-- NINGUN SITIO: se sobreescribe la columna y se acabo. Lo mismo con el estado
-- -cuanto estuvo «En revision» no se puede saber- y con el progreso academico.
--
-- Y esto no es un defecto cualquiera: es el unico que no se puede arreglar
-- despues. Una columna que falta se anade manana y se rellena; una serie
-- temporal que no se ha ido escribiendo NO SE RECONSTRUYE. Cada dia que pasa
-- sin esto es un dia de datos que no existira nunca.
--
-- PARA QUE: para dirigir mejor hoy -«este trabajo ya se ha retrasado dos veces»
-- es una conversacion distinta de «va con retraso»- y para poder estudiar en
-- unos anos como transcurren de verdad los TFG, TFM y tesis del grupo, que es
-- una pregunta de docencia que hoy nadie puede contestar con datos.
--
-- -----------------------------------------------------------------------------
-- DECISION 1 · NO ES `activity_logs`, Y CONVIENE SABER POR QUE
--
-- `activity_logs` existe desde la 0002, con `action`, `entity_type` y un `diff`
-- en jsonb. Y ESTA VACIA: no hay ni un disparador que escriba en ella. La
-- documentacion decia que la alimentaban disparadores y el guarda
-- `check-columnas-huerfanas.sh` disculpaba dos de sus columnas con el mismo
-- motivo. Las dos cosas eran falsas. (Corregidas en este mismo cambio: una
-- excepcion con un motivo equivocado es peor que una sin motivo, porque cierra
-- la pregunta.)
--
-- Se podria haber llenado con un disparador generico de auditoria. No se hace,
-- por tres razones: un `diff` en jsonb de CUALQUIER columna acaba guardando
-- tambien el texto libre -descripciones, metodologia, notas-, que es
-- exactamente lo que no debe multiplicarse por cada version; una tabla asi
-- crece sin techo en un plan gratuito; y para responder «cuantas veces se movio
-- la fecha» habria que escarbar en jsonb en vez de leer una fila. Esta tabla
-- guarda OCHO campos elegidos, sin texto libre, una fila por cambio.
-- `activity_logs` se queda como lo que es: una idea de auditoria sin
-- implementar, y ahora la documentacion lo dice.
--
-- -----------------------------------------------------------------------------
-- DECISION 2 · EL ESTADO SE GUARDA POR SU CODIGO, NO POR SU ID NI SU NOMBRE
--
-- `work_statuses` es un catalogo EDITABLE desde Administracion: los nombres se
-- cambian. Guardar el nombre dejaria una historia que miente sobre el pasado
-- -«Finalizado» ayer y «Cerrado» en la misma serie, como si fueran dos estados-
-- y guardar el `id` dejaria una historia ilegible que ademas se rompe si algun
-- dia se borra una fila del catalogo. El `code` es INMUTABLE por disparador
-- desde la 0020, asi que es lo unico que significa lo mismo dentro de tres
-- anos, que es cuando esto se va a leer.
--
-- -----------------------------------------------------------------------------
-- DECISION 3 · NI LA ESCRIBE NI LA BORRA NADIE: LA PONE UN DISPARADOR
--
-- Igual que el ultimo acceso (0038) y por el mismo motivo: una historia que el
-- interesado puede retocar no es una historia. La tabla no tiene politica de
-- `insert`, `update` ni `delete`; la escribe `app.registrar_historia_del_
-- trabajo()`, que es `security definer` JUSTAMENTE POR ESO -sin serlo, el
-- disparador correria con los permisos de quien edita el trabajo y su INSERT
-- chocaria contra la ausencia de politica, de modo que nadie podria ni cambiar
-- una fecha-.
--
-- Y NO SE PURGA. El indice de `activity_logs` lleva escrito «purga a 24 meses»
-- (0002); aqui no hay purga ninguna y es deliberado, porque una ventana de 24
-- meses se come justo la primera promocion. Si algun dia hace falta recortar,
-- que sea una decision escrita, no el efecto secundario de un comentario.
--
-- -----------------------------------------------------------------------------
-- QUIEN LA LEE: SOLO LA ADMINISTRACION DEL GRUPO
--
-- Decision de la direccion del grupo (15-12-2026). Es la opcion estrecha a
-- proposito: ensanchar una politica despues es facil, estrecharla cuando la
-- gente ya cuenta con ello, no. La historia no contiene texto libre ni datos
-- academicos, pero si dice QUIEN movio QUE y CUANDO, y eso, leido por el
-- trabajo entero, es material para discusiones que no ayudan a nadie a terminar
-- una tesis. El dia que haya una pantalla de «esta fecha se ha movido dos
-- veces» para la direccion, se ensancha con su propia migracion y su prueba.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. La tabla
--
-- Una fila por CAMBIO de uno de los ocho campos vigilados. Lo que no cambia no
-- escribe: un UPDATE que solo toca el titulo no deja rastro, porque una
-- historia llena de filas sin cambio no se puede leer.
-- -----------------------------------------------------------------------------
create table if not exists work_history (
  id         uuid primary key default gen_random_uuid(),
  work_id    uuid not null references academic_works(id) on delete cascade,
  -- El `check` cierra la lista a proposito. Sin el, un dia alguien amplia el
  -- disparador escribiendo `expected_end` en vez de `expected_end_date` y la
  -- serie se parte en dos sin que falle nada: la consulta sigue funcionando y
  -- contesta la mitad. Anadir un campo vigilado exige tocar las dos cosas, que
  -- es justo lo que se quiere.
  field      text not null check (field in (
               'status', 'start_date', 'expected_end_date', 'actual_end_date',
               'defense_date', 'progress', 'archived', 'deleted_at')),
  old_value  text,
  new_value  text,
  changed_by uuid references profiles(id) on delete set null,
  changed_at timestamptz not null default now()
);

create index if not exists work_history_work_idx on work_history (work_id, changed_at);
create index if not exists work_history_field_idx on work_history (field, changed_at);

comment on table work_history is
  'Una fila por cambio de estado, fecha prevista, progreso o cierre de un '
  'trabajo (0039). Es lo unico que no se puede reconstruir despues: la columna '
  'del trabajo guarda el valor de hoy y se sobreescribe. NO SE PURGA.';

comment on column work_history.field is
  'Campo que cambio. `status` guarda el CODE de work_statuses, que es inmutable '
  'por disparador (0020); el nombre es editable y mentiria sobre el pasado.';

alter table work_history enable row level security;
revoke all on table work_history from anon;

-- -----------------------------------------------------------------------------
-- 2. Quien la lee
--
-- Solo la administracion del grupo del trabajo. `app.is_admin_of_work` (0003)
-- ya cruza el trabajo con `organization_members`, que es lo que de verdad
-- autoriza: con dos grupos independientes, «administro algo» no vale.
-- -----------------------------------------------------------------------------
drop policy if exists wh_select on work_history;
create policy wh_select on work_history for select to authenticated
  using (app.is_admin_of_work(work_id));

-- -----------------------------------------------------------------------------
-- 3. Quien la escribe: el disparador, y nadie mas
--
-- `security definer` POR NECESIDAD, no por costumbre: la tabla no tiene
-- politica de insert, asi que un disparador que corriera con los permisos de
-- quien edita el trabajo no podria escribir y haria fallar la edicion entera.
--
-- AFTER y no BEFORE: lo que se apunta es un cambio que ya ha ocurrido. Con
-- BEFORE se apuntarian tambien los cambios que otro disparador posterior
-- rechaza -`enforce_work_update_scope` levanta excepcion-, y aunque la
-- transaccion los deshiciera, el razonamiento quedaria al reves.
--
-- EL ALTA TAMBIEN SE APUNTA. Sin la fila inicial, la serie empieza en el
-- primer cambio y no se sabe desde cuando: «paso a En revision el 3 de marzo»
-- no dice nada si no consta que nacio En desarrollo en octubre. Solo se apunta
-- lo que viene con valor, para no llenar el alta de filas vacias.
-- -----------------------------------------------------------------------------
create or replace function app.registrar_historia_del_trabajo()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_actor      uuid := auth.uid();
  v_old_status text;
  v_new_status text;
begin
  if tg_op = 'INSERT' then
    select code into v_new_status from work_statuses where id = new.status_id;

    insert into work_history (work_id, field, old_value, new_value, changed_by)
    select new.id, campo, null, valor, v_actor
      from (values
        ('status',            v_new_status),
        ('start_date',        new.start_date::text),
        ('expected_end_date', new.expected_end_date::text),
        ('actual_end_date',   new.actual_end_date::text),
        ('defense_date',      new.defense_date::text),
        ('progress',          new.progress_override::text)
      ) as t(campo, valor)
     where valor is not null;

    return new;
  end if;

  select code into v_old_status from work_statuses where id = old.status_id;
  select code into v_new_status from work_statuses where id = new.status_id;

  insert into work_history (work_id, field, old_value, new_value, changed_by)
  select new.id, campo, antes, ahora, v_actor
    from (values
      ('status',            v_old_status,                  v_new_status),
      ('start_date',        old.start_date::text,           new.start_date::text),
      ('expected_end_date', old.expected_end_date::text,    new.expected_end_date::text),
      ('actual_end_date',   old.actual_end_date::text,      new.actual_end_date::text),
      ('defense_date',      old.defense_date::text,         new.defense_date::text),
      ('progress',          old.progress_override::text,    new.progress_override::text),
      ('archived',          old.is_archived::text,          new.is_archived::text),
      ('deleted_at',        old.deleted_at::text,           new.deleted_at::text)
    ) as t(campo, antes, ahora)
   where antes is distinct from ahora;

  return new;
end;
$$;
revoke all on function app.registrar_historia_del_trabajo() from public;
revoke all on function app.registrar_historia_del_trabajo() from anon;
revoke all on function app.registrar_historia_del_trabajo() from authenticated;

drop trigger if exists academic_works_historia on academic_works;
create trigger academic_works_historia
  after insert or update on academic_works
  for each row execute function app.registrar_historia_del_trabajo();

-- -----------------------------------------------------------------------------
-- 4. Autocomprobaciones
-- -----------------------------------------------------------------------------
do $$
declare v_pol text; v_def text;
begin
  if not (select relrowsecurity from pg_class where oid = 'public.work_history'::regclass) then
    raise exception '0039: work_history sin RLS';
  end if;

  -- Una politica, y de lectura: la decision 3.
  select string_agg(polname::text || ':' || polcmd::text, ', ') into v_pol
    from pg_policy where polrelid = 'public.work_history'::regclass;
  if v_pol is distinct from 'wh_select:r' then
    raise exception '0039: las politicas de work_history no son solo de lectura (%)', v_pol;
  end if;

  -- El disparador, puesto, y en las DOS operaciones: sin el alta no hay punto
  -- de partida de la serie.
  if not exists (
    select 1 from pg_trigger
     where tgrelid = 'public.academic_works'::regclass
       and tgname = 'academic_works_historia'
       and tgtype & 4 = 4    -- INSERT
       and tgtype & 16 = 16  -- UPDATE
       and tgtype & 2 = 0    -- AFTER (el bit de BEFORE apagado)
  ) then
    raise exception '0039: falta el disparador de historia, o no es AFTER INSERT OR UPDATE';
  end if;

  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = 'registrar_historia_del_trabajo';

  -- La decision 2: el estado, por su codigo. Si alguien lo cambia por el id o
  -- por el nombre, la historia deja de significar lo mismo dentro de tres anos.
  if v_def not like '%code into v_new_status%' then
    raise exception '0039: la historia ya no guarda el estado por su codigo';
  end if;
  -- Y `security definer`, que es lo que le permite escribir en una tabla sin
  -- politica de insert. Sin esto, cambiar una fecha fallaria. Se pregunta por
  -- `prosecdef` y no por el texto de la funcion: `pg_get_functiondef` escribe
  -- esa clausula en mayusculas y un `like` en minusculas no la encontraria
  -- nunca, de modo que la comprobacion fallaria SIEMPRE, que es la peor forma
  -- de fallar -la que se arregla quitando la comprobacion-.
  if not (select p.prosecdef from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'app' and p.proname = 'registrar_historia_del_trabajo') then
    raise exception '0039: el disparador de historia no es security definer: bloquearia la edicion';
  end if;

  if exists (
    select 1 from information_schema.role_table_grants
     where grantee = 'anon' and table_schema = 'public' and table_name = 'work_history'
  ) then
    raise exception '0039: anon conserva privilegios sobre work_history';
  end if;

  raise notice '0039 OK: la historia se escribe sola, por codigo, y solo la lee quien administra.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0040_la_calificacion_y_el_desenlace.sql
-- #############################################################################

-- =============================================================================
-- 0040 · La calificacion y el desenlace
--
-- LAS DOS COSAS QUE FALTABAN PARA QUE ESTO SE PUEDA ESTUDIAR -y, antes que eso,
-- para poder contestar en una comision «como nos fue el curso pasado»-:
--
--   1. COMO ACABO: la calificacion. No habia ningun sitio donde ponerla, de
--      modo que la aplicacion sabia todo del proceso y nada del resultado.
--   2. POR QUE ACABO ASI: hoy un trabajo acaba en FINALIZADO o en CANCELADO y
--      NO CONSTA EL MOTIVO. «Cancelado» tapa en la misma palabra un abandono,
--      un cambio de tema, un cambio de direccion y una baja en la titulacion,
--      que son cuatro cosas distintas y la unica que se puede corregir es una.
--      Ese dato existe hoy en la cabeza de quien lo cancelo, y se va con ella.
--
-- -----------------------------------------------------------------------------
-- DECISION 1 · LA CALIFICACION ES DEL ALUMNO, NO DEL TRABAJO
--
-- Va en `work_members` y no en `academic_works`, y no es una preferencia: la
-- cabecera de `academic_works` (0002) dice «Sin student_id ni supervisor_id:
-- TODA participacion vive en work_members», y una nota es un atributo de quien
-- hace el trabajo. Ademas `work_types.allows_multiple_students` existe: en un
-- trabajo con dos alumnos, una sola nota en la cabecera del trabajo seria
-- directamente falsa para uno de los dos.
--
-- Y COMO ES UNA COLUMNA DE `work_members`, HEREDA SUS REGLAS, que resultan ser
-- justo las que hacen falta: `wm_write` (0003) solo deja escribir a quien
-- administra el trabajo o tiene `can_manage_members`, asi que UN ALUMNO NO SE
-- PUEDE PONER NOTA -no puede tocar ninguna fila de esa tabla-. No hace falta
-- nada nuevo para eso; lo que si hace falta es lo de abajo.
--
-- LO QUE SI HAY QUE VIGILAR: que la nota no acabe en una fila que no es de un
-- alumno. La clave ajena apunta a `work_roles` y admite cualquier funcion, de
-- modo que se le podria poner un 9,5 al codirector sin que nada fallara, y lo
-- que se veria despues es una media de calificaciones que mezcla a quien hizo
-- el trabajo con quien lo dirigio. Como la regla cruza dos tablas, tiene que
-- ser un disparador: un `check` de tabla no puede consultar otra tabla.
--
-- -----------------------------------------------------------------------------
-- DECISION 2 · UNA LISTA CERRADA DE MOTIVOS, NO UN CAMPO DE TEXTO
--
-- Un texto libre produce «abandono», «Abandonó», «lo dejó en marzo» y «no
-- sigue», que para una persona son lo mismo y para una consulta son cuatro
-- cosas. El motivo existe PARA PODER CONTARLO, asi que si no se puede agrupar
-- no sirve para nada. Va en un `check` y no en una tabla de catalogo porque son
-- ocho valores que no cambian con el curso -a diferencia de los estados o las
-- funciones academicas, que si son catalogo editable-. Para el matiz esta
-- `closure_note`, que es texto y NO se analiza.
--
-- OJO CON ESA NOTA: `academic_works` la ven todos los participantes del
-- trabajo, EL ALUMNO INCLUIDO. Lo que no se le pueda decir a la cara no va ahi;
-- para eso estan las notas privadas de reunion, que son otra tabla justamente
-- por esto (SECURITY.md §5.2). El formulario lo avisa con esas palabras.
--
-- QUIEN ESCRIBE LAS DOS COLUMNAS NUEVAS DEL TRABAJO: nadie nuevo. La lista
-- blanca de `app.enforce_work_update_scope` (0030) dice lo que puede tocar un
-- alumno -descripcion, objetivos, hipotesis, metodologia y palabras clave- y
-- TODO LO DEMAS QUEDA FUERA SIN QUE NADIE TENGA QUE ACORDARSE DE ANADIRLO. Es
-- exactamente lo que esa lista prometia, y esta migracion es la primera vez que
-- se cobra la promesa: dos columnas nuevas nacen protegidas. La prueba [234] lo
-- fija, porque una promesa sin prueba dura hasta la siguiente migracion.
--
-- -----------------------------------------------------------------------------
-- LO QUE NO SE MODELA, A PROPOSITO
--
-- La mencion internacional de una tesis, los miembros del tribunal y la nota
-- por apartados. No son calificacion -la primera es una caracteristica de la
-- tesis, el segundo es un acta y la tercera es rubrica-, y una columna que se
-- rellena en el 5 % de los casos es una columna que nadie mira. El dia que
-- haga falta, cada una es su propia migracion.
--
-- Tampoco entra en `work_history` (0039): el cambio de estado, que es lo que
-- lleva al cierre, ya queda fechado alli. Una nota se pone una vez.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. La calificacion, en la fila de quien hace el trabajo
--
-- `numeric(4,2)` y no entero: hay actas con 8,5 y con 9,75. El `check` la acota
-- a la escala espanola de 0 a 10; si algun dia hay un tipo de trabajo con otra
-- escala, eso es una columna de escala y una migracion, no un `check` mas
-- flojo que deje pasar un 47 por error de tecleo.
-- -----------------------------------------------------------------------------
alter table work_members
  add column if not exists grade numeric(4,2),
  add column if not exists grade_distinction text;

-- Los `check` se anaden aparte y con nombre para que sean idempotentes: con
-- `add column if not exists` una segunda pasada se saltaria la columna Y su
-- restriccion, y la tabla se quedaria sin ella sin que nadie lo notara.
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'work_members_grade_rango') then
    alter table work_members add constraint work_members_grade_rango
      check (grade is null or (grade >= 0 and grade <= 10));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'work_members_grade_distinction_valida') then
    alter table work_members add constraint work_members_grade_distinction_valida
      check (grade_distinction is null
             or grade_distinction in ('MATRICULA_HONOR', 'CUM_LAUDE'));
  end if;
end $$;

comment on column work_members.grade is
  'Calificacion de ESA PERSONA en ESE trabajo, 0 a 10 (0040). Va aqui y no en '
  'academic_works porque un trabajo puede tener dos alumnos y una sola nota en '
  'la cabecera seria falsa para uno de los dos.';

comment on column work_members.grade_distinction is
  'Matricula de honor (grado y master) o cum laude (tesis). Se admite sin nota: '
  'a veces se sabe la mencion antes que el numero exacto del acta.';

-- -----------------------------------------------------------------------------
-- 2. La nota es del alumno y de nadie mas
--
-- Disparador y no `check`, porque la regla cruza `work_roles`. Vigila LAS DOS
-- PUERTAS: el alta y la edicion. La segunda es la que se olvida y es la que mas
-- probablemente ocurra de verdad: la fila ya existe con su nota y alguien
-- cambia la FUNCION de esa persona a una de supervision, con lo que la nota se
-- quedaria colgada de un director.
-- -----------------------------------------------------------------------------
create or replace function app.enforce_grade_solo_al_alumno()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if new.grade is null and new.grade_distinction is null then
    return new;
  end if;

  if not exists (
    select 1 from work_roles r where r.id = new.work_role_id and r.is_student
  ) then
    raise exception 'La calificacion es de quien hace el trabajo: no se le pone a una funcion de supervision ni de colaboracion'
      using errcode = 'check_violation';
  end if;

  return new;
end;
$$;
revoke all on function app.enforce_grade_solo_al_alumno() from public;
revoke all on function app.enforce_grade_solo_al_alumno() from anon;
revoke all on function app.enforce_grade_solo_al_alumno() from authenticated;

drop trigger if exists work_members_grade_solo_al_alumno on work_members;
create trigger work_members_grade_solo_al_alumno
  before insert or update on work_members
  for each row execute function app.enforce_grade_solo_al_alumno();

-- -----------------------------------------------------------------------------
-- 3. El desenlace del trabajo
--
-- Los ocho motivos, en orden de lo que se quiere poder contar:
--   DEFENDIDO             se defendio y aprobo
--   ENTREGADO             termino sin acto de defensa (tipos sin requires_defense)
--   NO_PRESENTADO         no llego a entregar, sin baja formal
--   ABANDONO              lo dejo
--   CAMBIO_DE_TEMA        sigue, con otro tema: este trabajo se cierra
--   CAMBIO_DE_DIRECCION   sigue, con otra direccion
--   BAJA_ACADEMICA        dejo la titulacion
--   OTRO                  con `closure_note` al lado
--
-- Para un trabajo FINALIZADO el motivo suele ser evidente y es opcional; para
-- uno CANCELADO es TODO el dato, porque «cancelado» no distingue un abandono de
-- un cambio de director, y una de esas dos cosas se puede prevenir.
-- -----------------------------------------------------------------------------
alter table academic_works
  add column if not exists closure_reason text,
  add column if not exists closure_note text;

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'academic_works_closure_reason_valido') then
    alter table academic_works add constraint academic_works_closure_reason_valido
      check (closure_reason is null or closure_reason in (
        'DEFENDIDO', 'ENTREGADO', 'NO_PRESENTADO', 'ABANDONO',
        'CAMBIO_DE_TEMA', 'CAMBIO_DE_DIRECCION', 'BAJA_ACADEMICA', 'OTRO'));
  end if;
end $$;

comment on column academic_works.closure_reason is
  'Por que acabo (0040). Lista cerrada: existe para poder CONTARLO, y un texto '
  'libre produce cuatro formas de escribir «abandono» que no se agrupan.';

comment on column academic_works.closure_note is
  'El matiz, en texto, que NO se analiza. LO LEE TAMBIEN EL ALUMNO: lo que no '
  'se le pueda decir a la cara va en las notas privadas de reunion, no aqui.';

-- -----------------------------------------------------------------------------
-- 4. Autocomprobaciones
-- -----------------------------------------------------------------------------
do $$
declare v_colada boolean := false; v_def text; v_fila uuid;
begin
  -- Las restricciones, puestas. Sin ellas las columnas admitirian un 47 y un
  -- motivo inventado, y el recuento por motivo diria cualquier cosa.
  if not exists (select 1 from pg_constraint where conname = 'work_members_grade_rango') then
    raise exception '0040: falta el rango de la calificacion';
  end if;
  if not exists (select 1 from pg_constraint where conname = 'academic_works_closure_reason_valido') then
    raise exception '0040: falta la lista cerrada de motivos de cierre';
  end if;

  -- El disparador, en las dos puertas.
  if not exists (
    select 1 from pg_trigger
     where tgrelid = 'public.work_members'::regclass
       and tgname = 'work_members_grade_solo_al_alumno'
       and tgtype & 4 = 4 and tgtype & 16 = 16
  ) then
    raise exception '0040: el disparador de la calificacion no vigila el alta y la edicion';
  end if;

  -- LO QUE ESTA MIGRACION NO ABRE, que es lo que hay que vigilar: la lista
  -- blanca del alumno sigue siendo la misma cinco columnas. Si alguien anadiera
  -- ahi `closure_reason`, un alumno podria declarar su propio desenlace.
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = 'enforce_work_update_scope';
  if v_def like '%closure_reason%' or v_def like '%closure_note%' then
    raise exception '0040: el desenlace ha entrado en la lista blanca del alumno';
  end if;
  if v_def not like '%keywords%' then
    raise exception '0040: la lista blanca del alumno ya no es la que se supone';
  end if;

  -- Y que la nota de verdad no quepa en una fila de supervision. Se comprueba
  -- EJECUTANDOLO, no leyendo el codigo: una comprobacion que solo mira si el
  -- disparador existe no dice si hace lo que dice su nombre. No ensucia nada
  -- -el UPDATE que pasa por el bloque de excepciones se deshace con el, y si
  -- colara, la excepcion de abajo tumba la migracion entera y con ella el
  -- cambio-, y SOLO SE INTENTA SI HAY UNA FILA ASI: en una base recien
  -- instalada no hay participantes todavia, y un UPDATE de cero filas no
  -- levanta ninguna excepcion, con lo que la comprobacion fallaria sola.
  select wm.id into v_fila
    from work_members wm
    join work_roles r on r.id = wm.work_role_id
   where r.is_supervisory and not r.is_student
   limit 1;

  if v_fila is not null then
    begin
      update work_members set grade = 9.5 where id = v_fila;
      v_colada := true;
    exception when check_violation then null;
    end;
    if v_colada then
      raise exception '0040: se le ha podido poner nota a una funcion de supervision';
    end if;
  end if;

  raise notice '0040 OK: la nota es del alumno, y el desenlace se puede contar.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0041_la_encuesta_al_cerrar.sql
-- #############################################################################

-- =============================================================================
-- 0041 · La encuesta al cerrar un trabajo
--
-- QUE FALTABA. Las migraciones 0039 y 0040 dejaron la base sabiendo COMO
-- TRANSCURRE un trabajo y COMO ACABA. Lo que ninguna columna puede contestar es
-- si la plataforma SIRVIO DE ALGO, y esa es la unica variable que no se deduce
-- de los datos de proceso: un trabajo puede ir como un reloj con la plataforma
-- abierta en una pestana que nadie mira.
--
-- Se pregunta UNA VEZ, AL CERRAR, a quien hizo el trabajo y a quien lo dirigio.
--
-- -----------------------------------------------------------------------------
-- DECISION 1 · EL CUESTIONARIO ES UN INSTRUMENTO PUBLICADO, NO UNAS PREGUNTAS
--
-- Diez items del System Usability Scale (Brooke, 1996) en su traduccion al
-- espanol, sin tocar ni una palabra y sin quitar ni anadir ninguno, mas cinco
-- de utilidad percibida derivados de UTAUT y una pregunta abierta.
--
-- POR QUE IMPORTA NO TOCARLOS: el SUS tiene baremos publicados -media 68 sobre
-- 100, con escala de letras- contra los que comparar un resultado. Un
-- cuestionario propio solo se compara consigo mismo, y a la pregunta «¿y eso es
-- bueno o malo?» no tiene respuesta. Reescribir un item «para que se entienda
-- mejor» rompe exactamente eso: deja de ser el SUS y se queda sin baremo.
--
-- La polaridad alterna A PROPOSITO (los pares estan escritos en negativo), asi
-- que SE GUARDA LA RESPUESTA EN CRUDO, de 1 a 5, y la puntuacion se calcula
-- fuera. Guardar el item ya «corregido» haria irreversible un error de signo y
-- dejaria los datos sin forma de comprobarlo.
--
-- -----------------------------------------------------------------------------
-- DECISION 2 · QUINCE COLUMNAS Y NO UN `jsonb`
--
-- Un `jsonb` de respuestas admite cualquier cosa: una clave mal escrita, un 7
-- en una escala de 5, un item que falta. Quince `smallint` con su `check`
-- hacen imposible las tres, y ademas la consulta de analisis se escribe
-- `avg(sus_01)` en vez de hurgar en un documento. El precio es que un
-- cuestionario nuevo pide migracion, y es el precio correcto: cambiar de
-- instrumento a mitad de un estudio ES un acontecimiento, no un detalle de
-- implementacion. Por eso tambien se guarda `instrument`.
--
-- TODOS LOS ITEMS SON OBLIGATORIOS. No es rigidez: una respuesta a la que le
-- falta un item del SUS no tiene puntuacion -la formula necesita los diez-, asi
-- que una fila incompleta seria una fila que hay que descartar en el analisis.
-- Quien no quiera contestar algo no contesta la encuesta, que es voluntaria y
-- lo dice; lo que no puede pasar es que se guarde algo inservible.
--
-- -----------------------------------------------------------------------------
-- DECISION 3 · SE CONTESTA UNA VEZ Y NO SE PUEDE REESCRIBIR
--
-- No hay politica de `update` ni de `delete`: PARA NADIE, tampoco para quien
-- administra. Una encuesta que su autor puede retocar despues de ver el
-- resultado no es un dato; una que la administracion puede corregir no es una
-- encuesta. El formulario lo avisa antes de enviar.
--
-- Esto tiene una consecuencia incomoda que se acepta a sabiendas: una respuesta
-- enviada por error se queda. La alternativa -una ventana de edicion de cinco
-- minutos- es codigo que hay que escribir, probar y defender, y lo que
-- protegeria es el caso raro a cambio de debilitar la garantia en todos los
-- demas.
--
-- -----------------------------------------------------------------------------
-- DECISION 4 · QUIEN LA LEE, Y LO QUE ESO OBLIGA A ESCRIBIR EN EL ARTICULO
--
-- La lee quien administra el grupo (`app.is_admin_of_work`) y quien la
-- contesto, su propia respuesta. LA DIRECCION DEL TRABAJO NO VE NADA: ni las
-- respuestas de su alumno ni si las ha contestado. Es la misma asimetria de la
-- 0038 y por el mismo motivo.
--
-- Lo que NO resuelve esta decision, y hay que decirlo donde quede escrito:
-- quien administra el grupo dirige ademas muchos de esos trabajos, de modo que
-- para sus propios alumnos «lo lee la administracion» significa «lo lee su
-- director». Se asume a conciencia porque los diez items del SUS preguntan por
-- el sistema y no por las personas, y porque se contestan con la calificacion
-- ya puesta. El formulario lo dice con esas palabras -quien contesta tiene
-- derecho a saber quien lee- y una publicacion que use estos datos tiene que
-- declararlo en sus limitaciones. El consentimiento se guarda en una columna
-- con `check (consentimiento)`: una fila sin consentimiento no se puede ni
-- escribir.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. La tabla
-- -----------------------------------------------------------------------------
create table if not exists survey_responses (
  id                uuid primary key default gen_random_uuid(),
  work_id           uuid not null references academic_works(id) on delete cascade,
  respondent_id     uuid not null references profiles(id) on delete cascade,

  -- Que papel tenia quien contesta EN ESE TRABAJO. Se guarda aunque se pueda
  -- deducir de `work_members`, porque la redaccion de los cinco items de
  -- utilidad cambia segun el papel («con mi direccion» / «con el estudiante»)
  -- y dentro de tres anos hay que poder saber que texto se leyo.
  respondent_role   text not null check (respondent_role in ('STUDENT', 'SUPERVISOR')),

  -- La version del instrumento. Si algun dia se reescribe un item, las
  -- respuestas viejas siguen siendo analizables porque se sabe cuales son.
  instrument        text not null default 'SUS10+UTIL5-es-v1',

  -- Los diez del SUS, EN CRUDO y en su orden original. Los pares estan
  -- escritos en negativo a proposito: la correccion de signo se hace al
  -- calcular, nunca al guardar.
  sus_01            smallint not null check (sus_01 between 1 and 5),
  sus_02            smallint not null check (sus_02 between 1 and 5),
  sus_03            smallint not null check (sus_03 between 1 and 5),
  sus_04            smallint not null check (sus_04 between 1 and 5),
  sus_05            smallint not null check (sus_05 between 1 and 5),
  sus_06            smallint not null check (sus_06 between 1 and 5),
  sus_07            smallint not null check (sus_07 between 1 and 5),
  sus_08            smallint not null check (sus_08 between 1 and 5),
  sus_09            smallint not null check (sus_09 between 1 and 5),
  sus_10            smallint not null check (sus_10 between 1 and 5),

  -- Los cinco de utilidad percibida, todos en positivo.
  util_seguimiento  smallint not null check (util_seguimiento between 1 and 5),
  util_plazos       smallint not null check (util_plazos between 1 and 5),
  util_comunicacion smallint not null check (util_comunicacion between 1 and 5),
  util_autonomia    smallint not null check (util_autonomia between 1 and 5),
  util_recomendaria smallint not null check (util_recomendaria between 1 and 5),

  comentario        text check (comentario is null or length(comentario) <= 2000),

  -- `check (consentimiento)` y no `default true`: el valor tiene que venir de
  -- una casilla que alguien marco. Una fila sin consentimiento no entra.
  consentimiento    boolean not null check (consentimiento),

  submitted_at      timestamptz not null default now(),

  -- Una respuesta por persona y trabajo. Es lo que impide contestar dos veces
  -- y lo que permite calcular la tasa de respuesta, que es el dato que un
  -- revisor pide primero y el que mas estudios de este tipo no declaran.
  unique (work_id, respondent_id)
);

create index if not exists survey_responses_work_idx on survey_responses (work_id);
create index if not exists survey_responses_rol_idx   on survey_responses (respondent_role, submitted_at);

alter table survey_responses enable row level security;
revoke all on table survey_responses from anon;

comment on table survey_responses is
  'Encuesta de utilidad al cerrar un trabajo (0041). SUS de diez items mas cinco '
  'de utilidad percibida, en crudo. Se contesta una vez y NO se puede reescribir: '
  'no hay politica de update ni de delete para nadie.';

-- -----------------------------------------------------------------------------
-- 2. Quien puede contestar
--
-- Tres condiciones, y la tercera es la que tiene trampa:
--   · el trabajo existe y no esta en la papelera;
--   · su estado es TERMINAL -no se pregunta por una herramienta que todavia se
--     esta usando, y ademas asi se contesta con la calificacion ya puesta;
--   · quien contesta participo en ese trabajo con el papel que dice.
--
-- LA TRAMPA: aqui NO se filtra por `end_date`, al reves que
-- `app.puede_ver_el_acceso` (0038). Alli se preguntaba por una supervision EN
-- CURSO; aqui se pregunta por un trabajo que ACABO, y la fecha de fin de la
-- participacion es justo la de quien lo termino. Filtrar por fecha habria
-- dejado fuera precisamente a todos los que tienen algo que contar, y el fallo
-- no se habria visto: la encuesta sencillamente no le habria salido a nadie.
-- -----------------------------------------------------------------------------
create or replace function app.puede_contestar_la_encuesta(work uuid, rol text)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
      from academic_works w
      join work_statuses  s on s.id = w.status_id
      join work_members   m on m.work_id = w.id
      join work_roles     r on r.id = m.work_role_id
     where w.id = work
       and w.deleted_at is null
       and s.is_terminal
       and m.user_id = auth.uid()
       and m.status = 'ACTIVE'
       and ((rol = 'STUDENT' and r.is_student)
         or (rol = 'SUPERVISOR' and r.is_supervisory))
  );
$$;
revoke all on function app.puede_contestar_la_encuesta(uuid, text) from public;
revoke all on function app.puede_contestar_la_encuesta(uuid, text) from anon;
grant execute on function app.puede_contestar_la_encuesta(uuid, text) to authenticated;

-- Envoltorio en `public` para que la pantalla pueda preguntar antes de pintar
-- el formulario: PostgREST solo expone `public` (SECURITY.md §5.1).
create or replace function public.puedo_contestar_la_encuesta(work uuid, rol text)
returns boolean language sql stable security definer
set search_path = public, pg_temp
as $$ select app.puede_contestar_la_encuesta(work, rol); $$;
revoke all on function public.puedo_contestar_la_encuesta(uuid, text) from public;
revoke all on function public.puedo_contestar_la_encuesta(uuid, text) from anon;
grant execute on function public.puedo_contestar_la_encuesta(uuid, text) to authenticated;

-- Y la que usa la pantalla: CON QUE PAPEL contesta esta persona, si es que
-- puede. Existe para no preguntar dos veces -«¿puedo como alumno?», «¿puedo
-- como direccion?»- cada vez que se abre la ficha de un trabajo cerrado, que
-- son cuatro peticiones para pintar un aviso de una linea. Devuelve NULL si no
-- le toca, y 'STUDENT' antes que 'SUPERVISOR' cuando alguien es las dos cosas
-- en el mismo trabajo (un doctorando que codirige un TFG): se le pregunta por
-- el papel desde el que se le pregunta primero, y una sola vez.
create or replace function public.mi_papel_en_la_encuesta(work uuid)
returns text language sql stable security definer
set search_path = public, pg_temp
as $$
  select case
    when app.puede_contestar_la_encuesta(work, 'STUDENT')    then 'STUDENT'
    when app.puede_contestar_la_encuesta(work, 'SUPERVISOR') then 'SUPERVISOR'
  end;
$$;
revoke all on function public.mi_papel_en_la_encuesta(uuid) from public;
revoke all on function public.mi_papel_en_la_encuesta(uuid) from anon;
grant execute on function public.mi_papel_en_la_encuesta(uuid) to authenticated;

-- -----------------------------------------------------------------------------
-- 3. Las politicas: escribir la propia, leer la propia o todas si administras
-- -----------------------------------------------------------------------------
drop policy if exists enc_insert on survey_responses;
create policy enc_insert on survey_responses for insert to authenticated
  with check (
    respondent_id = auth.uid()
    and app.puede_contestar_la_encuesta(work_id, respondent_role)
  );

drop policy if exists enc_select on survey_responses;
create policy enc_select on survey_responses for select to authenticated
  using (respondent_id = auth.uid() or app.is_admin_of_work(work_id));

-- NO hay politica de update ni de delete. A proposito, y para todo el mundo.

-- -----------------------------------------------------------------------------
-- 4. El aviso: al cerrar el trabajo, a quien lo hizo y a quien lo dirigio
--
-- Sin esto la encuesta no existe. Nadie vuelve a abrir la ficha de un trabajo
-- que ya acabo, de modo que un formulario que solo se encuentra entrando ahi
-- tendria una tasa de respuesta que haria el estudio impublicable.
--
-- Dos detalles que decidieron la forma:
--   · `app.notify` NO avisa a quien hace la accion («nadie se notifica a si
--     mismo», 0011). Quien cierra el trabajo suele ser su direccion, asi que
--     esa persona no recibe nada y por eso la ficha enseña ademas un aviso en
--     pantalla: el disparador cubre a los demas, la pantalla cubre a quien
--     estaba ahi.
--   · No se avisa dos veces. Reabrir y volver a cerrar un trabajo es normal, y
--     el segundo aviso haria que el primero pareciera un error del sistema.
-- -----------------------------------------------------------------------------
create or replace function app.notify_encuesta_abierta()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
declare v_era_terminal boolean; v_es_terminal boolean; v_fila record;
begin
  select s.is_terminal into v_es_terminal from work_statuses s where s.id = new.status_id;
  if not coalesce(v_es_terminal, false) then return new; end if;

  select s.is_terminal into v_era_terminal from work_statuses s where s.id = old.status_id;
  if coalesce(v_era_terminal, false) then return new; end if;

  for v_fila in
    select distinct m.user_id
      from work_members m
      join work_roles   r on r.id = m.work_role_id
     where m.work_id = new.id
       and m.status = 'ACTIVE'
       and (r.is_student or r.is_supervisory)
       and not exists (
         select 1 from notifications n
          where n.user_id = m.user_id and n.work_id = new.id and n.type = 'SURVEY_OPEN')
  loop
    perform app.notify(
      v_fila.user_id, new.id, 'SURVEY_OPEN',
      'Cuentanos que tal fue',
      'Cuatro minutos sobre «' || new.title || '». Las respuestas no las ve la direccion del trabajo.',
      '/trabajos/' || new.id || '/encuesta'
    );
  end loop;

  return new;
end;
$$;
revoke all on function app.notify_encuesta_abierta() from public;
revoke all on function app.notify_encuesta_abierta() from anon;
revoke all on function app.notify_encuesta_abierta() from authenticated;

drop trigger if exists academic_works_encuesta on academic_works;
create trigger academic_works_encuesta
  after update of status_id on academic_works
  for each row execute function app.notify_encuesta_abierta();

-- -----------------------------------------------------------------------------
-- 5. Autocomprobaciones
-- -----------------------------------------------------------------------------
do $$
declare v_pol text;
begin
  if not exists (select 1 from pg_class where relname = 'survey_responses' and relrowsecurity) then
    raise exception '0041: survey_responses sin RLS';
  end if;

  -- LAS POLITICAS, EXACTAMENTE DOS Y NINGUNA DE ESCRITURA MAS. Si algun dia
  -- aparece aqui un `update`, la encuesta deja de ser un dato: su autor podria
  -- reescribirla y quien administra, corregirla.
  select string_agg(polname::text || ':' || polcmd::text, ', ' order by polname)
    into v_pol
    from pg_policy where polrelid = 'public.survey_responses'::regclass;
  if v_pol is distinct from 'enc_insert:a, enc_select:r' then
    raise exception '0041: las politicas de survey_responses son «%» y deberian ser «enc_insert:a, enc_select:r»',
      coalesce(v_pol, 'ninguna');
  end if;

  -- Una respuesta por persona y trabajo.
  if not exists (
    select 1 from pg_constraint
     where conrelid = 'public.survey_responses'::regclass and contype = 'u'
       and conkey @> array[
         (select attnum from pg_attribute where attrelid = 'public.survey_responses'::regclass and attname = 'work_id'),
         (select attnum from pg_attribute where attrelid = 'public.survey_responses'::regclass and attname = 'respondent_id')]
  ) then
    raise exception '0041: falta la unicidad (work_id, respondent_id): se podria contestar dos veces';
  end if;

  -- El consentimiento no puede ser falso.
  if not exists (
    select 1 from pg_constraint
     where conrelid = 'public.survey_responses'::regclass
       and pg_get_constraintdef(oid) like '%consentimiento%'
       and contype = 'c'
  ) then
    raise exception '0041: el consentimiento no esta comprobado por la base';
  end if;

  -- Los dieciseis items, todos obligatorios y todos acotados a la escala.
  if (select count(*) from information_schema.columns
       where table_schema = 'public' and table_name = 'survey_responses'
         and column_name ~ '^(sus_|util_)' and is_nullable = 'NO') <> 15 then
    raise exception '0041: los quince items tienen que ser obligatorios y no lo son';
  end if;

  -- El aviso, que es lo que hace que la encuesta exista.
  if not exists (
    select 1 from pg_trigger
     where tgrelid = 'public.academic_works'::regclass
       and tgname = 'academic_works_encuesta'
       and tgtype & 16 = 16 and tgtype & 2 = 0
  ) then
    raise exception '0041: falta el disparador del aviso: nadie se enteraria de la encuesta';
  end if;

  -- Y LA TRAMPA DE LA FECHA, fijada aqui para que no la «arregle» nadie: si
  -- alguien copia el filtro de `end_date` de la 0038 a esta funcion, la
  -- encuesta deja de salirle justo a quien acaba de terminar, y no falla nada.
  if (select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
       where n.nspname = 'app' and p.proname = 'puede_contestar_la_encuesta') like '%end_date%' then
    raise exception '0041: la condicion de contestar filtra por end_date y dejaria fuera a quien termino';
  end if;

  -- Las dos puertas de la pantalla, abiertas a `authenticated` y cerradas a
  -- `anon`: si `mi_papel_en_la_encuesta` no estuviera expuesta, la ficha de un
  -- trabajo cerrado no enseñaria el aviso y nadie contestaria.
  if not has_function_privilege('authenticated', 'public.mi_papel_en_la_encuesta(uuid)', 'execute') then
    raise exception '0041: authenticated no puede preguntar su papel en la encuesta';
  end if;
  if has_function_privilege('anon', 'public.puedo_contestar_la_encuesta(uuid, text)', 'execute')
     or has_function_privilege('anon', 'public.mi_papel_en_la_encuesta(uuid)', 'execute') then
    raise exception '0041: anon llega a las funciones de la encuesta';
  end if;

  raise notice '0041 OK: se contesta una vez, al cerrar, y la direccion no lo ve.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0042_el_resumen_de_la_encuesta.sql
-- #############################################################################

-- =============================================================================
-- 0042 · El resumen de la encuesta
--
-- POR QUE ESTO ES UNA MIGRACION Y NO UNA CONSULTA EN LA PANTALLA. Porque lo que
-- hace falta no es «enseñar las respuestas»: es enseñar SOLO EL AGREGADO, y eso
-- no lo puede garantizar el cliente. La 0041 deja a quien administra leer las
-- filas una a una -hace falta para poder analizarlas-, y SECURITY.md dejo
-- escrito el motivo de no construir con ellas una pantalla: «una pantalla que
-- enseñe respuestas por persona es la que un dia alguien deja abierta en una
-- reunion». Pero sin ninguna pantalla, lo que pasa es que nadie mira nunca el
-- resultado, y una encuesta que nadie lee deja de contestarse.
--
-- La salida de esta funcion es la respuesta a las dos cosas: devuelve CIFRAS Y
-- NUNCA FILAS. No hay forma de sacar de aqui una respuesta individual, ni un
-- comentario, ni un trabajo. Para el analisis de verdad estan las consultas de
-- docs/EXPORTACION.md §9, que se ejecutan a mano y a conciencia, que es como
-- hay que mirar datos de personas.
--
-- -----------------------------------------------------------------------------
-- LA CIFRA QUE DE VERDAD IMPORTA, Y QUE SOLO SE PUEDE CALCULAR AQUI
--
-- La TASA DE RESPUESTA. Es lo primero que pregunta un revisor y lo que mas
-- estudios de este tipo no declaran, y no se puede calcular desde la tabla de
-- respuestas: hace falta el DENOMINADOR, o sea quien podria haber contestado y
-- no lo hizo. Eso vive en `work_members` cruzado con los trabajos cerrados, y
-- por eso la funcion es `security definer`: una consulta del cliente veria solo
-- los trabajos que administra quien pregunta, que es casi lo mismo pero no
-- exactamente, y la diferencia saldria como una tasa inflada.
--
-- Y se declara aunque sea mala. Una tasa del 30 % se escribe en el articulo y
-- se discute; una tasa que no se mide convierte todo lo demas en anecdota.
--
-- -----------------------------------------------------------------------------
-- LA PUERTA
--
-- Solo quien administra alguna organizacion. No basta con dirigir trabajos: un
-- resumen de dos respuestas en un grupo pequeño, con el papel al lado, puede
-- apuntar a una persona concreta, y quien dirige sabe a quien. La 0041 ya le
-- niega las respuestas a la direccion; seria absurdo devolverselas sumadas.
-- =============================================================================

create or replace function public.resumen_de_la_encuesta()
returns table (
  papel         text,
  elegibles     bigint,
  contestadas   bigint,
  sus_medio     numeric,
  sus_desv      numeric,
  util_media    numeric,
  seguimiento   numeric,
  plazos        numeric,
  comunicacion  numeric,
  autonomia     numeric,
  recomendaria  numeric
)
language sql stable security definer
set search_path = public, pg_temp
as $$
  with permiso as (
    -- La puerta, con la columna que esa tabla tiene de verdad (`is_active`, no
    -- `status`: eso es de `work_members`). Se escribe aqui en vez de llamar a
    -- `app.is_org_admin(org)` porque aquel pregunta por UNA organizacion y esto
    -- es un resumen de todo lo que uno administre; el criterio -OWNER o ADMIN
    -- activo- es el mismo, y la autocomprobacion vigila que siga estando.
    select exists (
      select 1 from organization_members om
       where om.user_id = auth.uid()
         and om.is_active
         and om.role in ('OWNER', 'ADMIN')
    ) as puede
  ),
  -- Quien PODRIA contestar: participacion activa, con papel de estudiante o de
  -- supervision, en un trabajo cerrado y no borrado. Es el denominador, y
  -- tiene que salir de aqui dentro porque el cliente no ve todos los trabajos.
  elegibles as (
    select distinct
      m.user_id,
      m.work_id,
      case when r.is_student then 'STUDENT' else 'SUPERVISOR' end as papel
    from work_members m
    join work_roles     r on r.id = m.work_role_id
    join academic_works w on w.id = m.work_id
    join work_statuses  s on s.id = w.status_id
    where m.status = 'ACTIVE'
      and w.deleted_at is null
      and s.is_terminal
      and (r.is_student or r.is_supervisory)
  ),
  -- La puntuacion SUS, con la correccion de signo de los items negativos. La
  -- formula esta escrita TRES veces en este proyecto -aqui, en
  -- docs/EXPORTACION.md §9 y en src/domain/surveys/instrumento.ts- y las tres
  -- tienen que decir lo mismo; la de TypeScript es la unica con pruebas, asi
  -- que es la que manda si alguna vez discrepan.
  puntuadas as (
    select
      r.respondent_role as papel,
      ((r.sus_01 - 1) + (5 - r.sus_02) + (r.sus_03 - 1) + (5 - r.sus_04) + (r.sus_05 - 1)
     + (5 - r.sus_06) + (r.sus_07 - 1) + (5 - r.sus_08) + (r.sus_09 - 1) + (5 - r.sus_10)
      ) * 2.5 as sus,
      (r.util_seguimiento + r.util_plazos + r.util_comunicacion
     + r.util_autonomia + r.util_recomendaria) / 5.0 as util,
      r.util_seguimiento, r.util_plazos, r.util_comunicacion,
      r.util_autonomia, r.util_recomendaria
    from survey_responses r
  )
  select
    e.papel::text,
    count(distinct (e.user_id::text || e.work_id::text))              as elegibles,
    (select count(*) from puntuadas p where p.papel = e.papel)        as contestadas,
    (select round(avg(p.sus), 1) from puntuadas p where p.papel = e.papel),
    (select round(stddev_samp(p.sus), 1) from puntuadas p where p.papel = e.papel),
    (select round(avg(p.util), 2) from puntuadas p where p.papel = e.papel),
    (select round(avg(p.util_seguimiento), 2) from puntuadas p where p.papel = e.papel),
    (select round(avg(p.util_plazos), 2) from puntuadas p where p.papel = e.papel),
    (select round(avg(p.util_comunicacion), 2) from puntuadas p where p.papel = e.papel),
    (select round(avg(p.util_autonomia), 2) from puntuadas p where p.papel = e.papel),
    (select round(avg(p.util_recomendaria), 2) from puntuadas p where p.papel = e.papel)
  from elegibles e, permiso
  where permiso.puede
  group by e.papel
  order by e.papel;
$$;

revoke all on function public.resumen_de_la_encuesta() from public;
revoke all on function public.resumen_de_la_encuesta() from anon;
grant execute on function public.resumen_de_la_encuesta() to authenticated;

comment on function public.resumen_de_la_encuesta() is
  'Resumen AGREGADO de la encuesta (0042): elegibles, contestadas y medias por '
  'papel. Devuelve cifras y nunca filas: de aqui no sale una respuesta '
  'individual ni un comentario. Solo para ADMIN/OWNER.';

-- -----------------------------------------------------------------------------
-- Autocomprobaciones
-- -----------------------------------------------------------------------------
do $$
declare v_def text; v_filas int;
begin
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'resumen_de_la_encuesta';
  if v_def is null then
    raise exception '0042: la funcion no existe';
  end if;

  -- LA PUERTA, leida en el cuerpo: sin ella, `security definer` convierte esto
  -- en un agujero por el que la direccion de un trabajo ve sumadas justo las
  -- respuestas que la 0041 le niega.
  if v_def not like '%ADMIN%' or v_def not like '%organization_members%' then
    raise exception '0042: la funcion no comprueba que quien pregunta administre';
  end if;

  -- Y QUE NO DEVUELVA TEXTO LIBRE. Es la garantia que justifica que esto exista
  -- con una pantalla detras: si algun dia alguien le añade el comentario, deja
  -- de ser un resumen y pasa a ser una lista de lo que dijo cada cual.
  if v_def like '%comentario%' then
    raise exception '0042: el resumen devuelve comentarios y deja de ser un resumen';
  end if;

  if has_function_privilege('anon', 'public.resumen_de_la_encuesta()', 'execute') then
    raise exception '0042: anon puede pedir el resumen';
  end if;
  if not has_function_privilege('authenticated', 'public.resumen_de_la_encuesta()', 'execute') then
    raise exception '0042: authenticated no puede pedir el resumen';
  end if;

  -- Que corra sin error con la base como este. Sin sesion no hay permiso, asi
  -- que lo que tiene que devolver es CERO FILAS y no una excepcion: una
  -- comprobacion que confunde «no te toca» con «esta roto» no sirve.
  select count(*) into v_filas from public.resumen_de_la_encuesta();
  if v_filas <> 0 then
    raise exception '0042: sin sesion devuelve % filas y deberia devolver ninguna', v_filas;
  end if;

  raise notice '0042 OK: cifras y nunca filas, y solo a quien administra.';
end $$;


-- #############################################################################
-- ### supabase/migrations/0043_un_aviso_de_prueba_de_verdad.sql
-- #############################################################################

-- =============================================================================
-- 0043 · Un aviso de prueba DE VERDAD
--
-- EL CASO REAL (28-12-2026). Un comentario del 23 de diciembre aparecio en la
-- campana y no sono en ningun aparato. Para averiguar por que hubo que leer los
-- registros de GitHub Actions, y la respuesta estaba repartida en tres sitios
-- que nadie puede mirar desde la aplicacion. Esa es la carencia que arregla
-- esta migracion: no habia forma de preguntar «¿funciona esto?» y que
-- contestara la cadena entera.
--
-- LO QUE YA SE PODIA COMPROBAR, Y LO QUE NO. Un aviso pasa por tres manos:
--
--   1. la base lo encola                   · se veia: esta en la campana
--   2. el reparto lo firma y lo entrega    · solo en el log de Actions
--   3. el aparato lo ensena                · «Probar aqui mismo», que NO SALE
--                                            del aparato: lo lanza el propio
--                                            navegador con showNotification
--
-- O sea que habia prueba del primer tramo y del tercero, y del segundo -el
-- unico que de verdad se rompe- solo un numero en un registro publico. Y, peor,
-- las dos pruebas que habia pueden salir bien mientras el aviso no llega: el
-- 23 de diciembre el aparato sabia ensenar avisos Y la campana tenia el
-- mensaje, y aun asi no sono nada, porque el movil no estaba dado de alta.
--
-- ESTO ES LO CONTRARIO DE «Probar aqui mismo». Mete un aviso de verdad en el
-- buzon y lo deja ahi, para que lo recoja el cartero y lo entregue por el
-- camino de siempre. Si suena, funciona TODO: la fila, el token del cartero,
-- la clave VAPID, la suscripcion de este aparato y el service worker. Si no
-- suena pero aparece en la campana, el fallo esta entre la fila y el aparato,
-- que es exactamente lo que antes no se podia acotar.
--
-- -----------------------------------------------------------------------------
-- Y AHORA LA PARTE DELICADA: `notifications` NO TIENE POLITICA DE INSERT
--
-- Es una invariante del proyecto desde la 0011, la vigila la 0015 y la vuelve a
-- comprobar la 0032 (su autocomprobacion 7.1). El motivo es que una politica de
-- INSERT en el buzon permitiria escribir avisos en el buzon de OTRO: hacer
-- sonar el movil de cualquiera con el texto que uno quiera, que es suplantacion
-- pura. La 0032 renuncia a ello incluso para la administracion de la
-- organizacion, y con razon.
--
-- Esta funcion NO rompe esa invariante, y conviene ver por que:
--
--   · No se anade ninguna politica. `notifications` sigue sin INSERT para
--     todo el mundo, y la autocomprobacion 7.1 de la 0032 sigue pasando.
--   · El destinatario NO ES UN PARAMETRO. No lo es, no puede serlo y no debe
--     llegar a serlo: se calcula dentro con `app.uid()`. No hay nada que
--     mandar en la llamada, asi que no hay nada que falsificar. El unico buzon
--     al que esta funcion sabe escribir es el de quien la llama.
--   · El texto tampoco es un parametro, y es la segunda mitad de lo mismo. Un
--     `aviso_de_prueba(p_texto text)` seria un generador de notificaciones con
--     el texto que uno quiera; como no se puede elegir el destinatario, lo
--     peor que se podria hacer con el es mentirse a uno mismo, pero el dia que
--     alguien le anadiera el destinatario ya estaria medio camino hecho. Mejor
--     que no haya ni la mitad.
--
-- Dicho de otro modo: es `security definer` por lo mismo que lo son los
-- disparadores que llenan el buzon -escribir ahi solo lo hace el servidor-, y
-- lo que la hace segura no es un permiso sino que NO ACEPTA ARGUMENTOS.
--
-- UNO POR MINUTO. La `dedupe_key` lleva el minuto dentro, asi que pulsar el
-- boton cinco veces seguidas deja un aviso, no cinco. No es por proteger al
-- servidor -es un insert-: es que un boton que suena no invita a pulsarlo una
-- vez, y quince avisos iguales en la campana son quince cosas que borrar a
-- mano. Devuelve cuantos ha creado, para que la pantalla pueda decir «ya te
-- mande uno hace un momento» en vez de fingir que ha hecho algo.
--
-- NO MIRA `notification_prefs`, a proposito. Las dos casillas deciden si un
-- RECORDATORIO existe, y esto no es un recordatorio: es una pregunta directa.
-- Quien pulsa el boton esta pidiendo este aviso ahora.
-- =============================================================================

create or replace function app.aviso_de_prueba()
returns int language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_yo uuid;
  v_n  int;
begin
  v_yo := app.uid();
  if v_yo is null then
    raise exception 'Hay que haber entrado para pedir un aviso de prueba'
      using errcode = 'insufficient_privilege';
  end if;

  insert into notifications (user_id, work_id, type, title, body, link, dedupe_key)
  values (
    v_yo,
    null,
    'PRUEBA',
    'Aviso de prueba de Thesis Manager',
    'Si esto te ha sonado en el movil, la cadena entera funciona: el servidor lo '
      || 'encolo, el reparto lo firmo y este aparato lo ha ensenado.',
    '/perfil#avisos',
    -- El minuto dentro de la clave: uno por minuto y por persona.
    'PRUEBA:' || v_yo || ':' || to_char(date_trunc('minute', now()), 'YYYY-MM-DD"T"HH24:MI')
  )
  on conflict (dedupe_key) where dedupe_key is not null do nothing;

  get diagnostics v_n = row_count;
  return v_n;
end;
$$;

revoke all on function app.aviso_de_prueba() from public;
revoke all on function app.aviso_de_prueba() from anon;
revoke all on function app.aviso_de_prueba() from authenticated;

-- -----------------------------------------------------------------------------
-- La puerta en `public`, que es lo unico que publica PostgREST
--
-- `anon` NO entra: sin sesion no hay `app.uid()` y la funcion ya levantaria una
-- excepcion, pero una puerta abierta a `anon` que solo da errores es una puerta
-- que alguien acabara intentando abrir. Mejor que no este.
-- -----------------------------------------------------------------------------
create or replace function public.aviso_de_prueba()
returns int language sql security definer
set search_path = public, pg_temp
as $$ select app.aviso_de_prueba() $$;

revoke all on function public.aviso_de_prueba() from public;
revoke all on function public.aviso_de_prueba() from anon;
grant execute on function public.aviso_de_prueba() to authenticated;

-- -----------------------------------------------------------------------------
-- Autocomprobaciones
-- -----------------------------------------------------------------------------
do $$
declare v_def text;
begin
  -- 1. El buzon sigue sin politica de INSERT. Es LA invariante que esta
  --    migracion roza, asi que se vuelve a comprobar aqui: si algun dia alguien
  --    decide que «ya que hay una funcion que escribe, pongamos la politica»,
  --    que se entere en el momento de pegarlo.
  if exists (
    select 1 from pg_policies where tablename = 'notifications' and cmd = 'INSERT'
  ) then
    raise exception '0043: notifications tiene politica de INSERT: se podrian escribir avisos en el buzon de otro';
  end if;

  -- 2. Y la funcion sigue sin argumentos, que es lo que la hace segura. No es
  --    una formalidad: el dia que alguien le anada `p_user_id` para «mandar una
  --    prueba a fulano», esto deja de ser un boton de diagnostico y pasa a ser
  --    suplantacion. Que no se pueda hacer sin borrar esta linea.
  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'app' and p.proname = 'aviso_de_prueba' and p.pronargs > 0
  ) then
    raise exception '0043: app.aviso_de_prueba acepta argumentos: el destinatario o el texto han dejado de ser fijos';
  end if;

  -- 3. El destinatario se calcula dentro.
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = 'aviso_de_prueba';
  if v_def not like '%app.uid()%' then
    raise exception '0043: app.aviso_de_prueba ya no mira a app.uid(): podria escribir en el buzon de otro';
  end if;

  -- 4. La puerta, abierta a quien tiene sesion y a nadie mas.
  if not has_function_privilege('authenticated', 'public.aviso_de_prueba()', 'execute') then
    raise exception '0043: quien ha entrado no puede pedirse un aviso de prueba';
  end if;
  if has_function_privilege('anon', 'public.aviso_de_prueba()', 'execute') then
    raise exception '0043: anon puede llamar a aviso_de_prueba';
  end if;

  -- 5. Y la invariante de la 0015: nada de `app` abierto a `anon`.
  if has_function_privilege('anon', 'app.aviso_de_prueba()', 'execute') then
    raise exception '0043: anon puede ejecutar app.aviso_de_prueba';
  end if;

  raise notice '0043 OK: hay un aviso de prueba que recorre la cadena entera, y solo llega a quien lo pide';
end $$;


-- #############################################################################
-- ### supabase/seed/0001_catalogs.sql
-- #############################################################################

-- =============================================================================
-- seed/0001_catalogs.sql
-- Catálogos iniciales. Ningún dato personal: solo configuración.
-- Todo lo de aquí es editable después desde la interfaz de administración.
-- =============================================================================

insert into academic_levels (code, name, display_order) values
  ('GRADO',     'Grado',     1),
  ('MASTER',    'Máster',    2),
  ('DOCTORADO', 'Doctorado', 3),
  ('OTRO',      'Otro',      4)
on conflict (code) do nothing;

-- -----------------------------------------------------------------------------
-- Tipos de trabajo. Catálogo GLOBAL (organization_id = NULL).
-- Añadir "Prácticas de empresa", "Estancia de investigación", "Beca de
-- colaboración"… es un INSERT desde la UI: ninguna migración, ningún despliegue.
-- -----------------------------------------------------------------------------
insert into work_types (
  organization_id, code, name, short_name, academic_level, color, icon, display_order,
  default_duration_months, requires_defense, requires_deposit, requires_program,
  allows_multiple_students, max_supervisors, counts_toward_workload
) values
  (null, 'TFG',      'Trabajo de Fin de Grado',        'TFG',      'GRADO',     'blue',   'graduation-cap', 1,  9, true,  true,  true,  false, 3, true),
  (null, 'TFM',      'Trabajo de Fin de Máster',       'TFM',      'MASTER',    'violet', 'scroll-text',    2,  9, true,  true,  true,  false, 3, true),
  (null, 'TESIS',    'Tesis doctoral',                 'Tesis',    'DOCTORADO', 'amber',  'book-open',      3, 48, true,  true,  true,  false, 3, true),
  -- Academia de Alumnos Internos (reglas confirmadas por el responsable del
  -- grupo): sin acto de defensa ni depósito oficial, sin titulación asociada,
  -- duración igual que un TFG (9 meses) y una memoria final como entregable
  -- principal, además de entregables opcionales.
  (null, 'ACADEMIA', 'Academia de Alumnos Internos',   'Academia', 'GRADO',     'emerald','users',          4,  9, false, false, false, false, 2, true)
on conflict do nothing;

-- -----------------------------------------------------------------------------
-- Estados del trabajo
-- -----------------------------------------------------------------------------
insert into work_statuses (code, name, color, display_order, is_terminal) values
  ('PROPUESTA',          'Propuesta',             'slate',   1, false),
  ('ASIGNADO',           'Asignado',              'sky',     2, false),
  ('EN_PLANIFICACION',   'En planificación',      'cyan',    3, false),
  ('EN_DESARROLLO',      'En desarrollo',         'blue',    4, false),
  ('EN_REVISION',        'En revisión',           'amber',   5, false),
  ('PENDIENTE_DEPOSITO', 'Pendiente de depósito', 'orange',  6, false),
  ('DEFENDIDO',          'Defendido',             'emerald', 7, false),
  ('FINALIZADO',         'Finalizado',            'green',   8, true),
  ('CANCELADO',          'Cancelado',             'red',     9, true)
on conflict (code) do nothing;

-- Ciclo de vida restringido SOLO para ACADEMIA (sin depósito ni defensa).
-- Los tipos sin filas aquí admiten todos los estados activos.
insert into work_type_statuses (work_type_id, status_id, display_order)
select wt.id, ws.id, ws.display_order
from work_types wt
join work_statuses ws on ws.code in (
  'PROPUESTA','ASIGNADO','EN_PLANIFICACION','EN_DESARROLLO','EN_REVISION','FINALIZADO','CANCELADO'
)
where wt.code = 'ACADEMIA' and wt.organization_id is null
on conflict do nothing;

-- -----------------------------------------------------------------------------
-- Funciones académicas. Las políticas RLS leen los FLAGS, no el `code`:
-- un rol nuevo funciona correctamente sin reescribir seguridad.
-- -----------------------------------------------------------------------------
insert into work_roles (
  code, name, is_student, is_supervisory,
  can_manage_plan, can_see_private_notes, can_validate_deliverables, can_manage_members,
  display_order
) values
  ('PRIMARY_SUPERVISOR', 'Director',          false, true,  true,  true,  true,  true,  1),
  ('CO_SUPERVISOR',      'Codirector',         false, true,  true,  true,  true,  false, 2),
  ('COLLABORATOR',       'Colaborador',        false, true,  false, false, false, false, 3),
  ('STUDENT',            'Estudiante',         true,  false, false, false, false, false, 4)
on conflict (code) do nothing;

-- -----------------------------------------------------------------------------
-- Tipos de documento (catálogo global)
-- -----------------------------------------------------------------------------
insert into document_types (organization_id, code, name, display_order) values
  (null, 'PROPUESTA',      'Propuesta inicial',            1),
  (null, 'PLAN',           'Plan de trabajo',              2),
  (null, 'ESTADO_ARTE',    'Estado del arte',              3),
  (null, 'MEMORIA',        'Memoria',                      4),
  (null, 'ARTICULO',       'Artículo científico',          5),
  (null, 'PRESENTACION',   'Presentación',                 6),
  (null, 'DATOS',          'Datos y resultados',           7),
  (null, 'ADMINISTRATIVO', 'Documentación administrativa', 8),
  (null, 'OTRO',           'Otros',                        9)
on conflict do nothing;
