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
