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
