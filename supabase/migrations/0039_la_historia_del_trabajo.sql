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
