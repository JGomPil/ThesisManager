-- =============================================================================
-- El aviso lleva a donde hay algo que hacer (migracion 0037)
--
-- QUE SE JUEGA AQUI. Un enlace mal escrito NO DA NINGUN ERROR en ninguna parte:
-- el aviso se crea, el cartero lo reparte, el movil suena, y al pulsarlo no
-- pasa nada. No hay excepcion, no hay registro, no hay fila roja. Asi estuvo
-- desde la 0011: los ocho avisos enlazaban a `/trabajos/<id>` y ninguna prueba
-- lo miraba, porque todas comprobaban A QUIEN se avisa —que es lo que puede
-- filtrar datos— y ninguna comprobaba A DONDE lleva.
--
-- Lo que se fija aqui es el CONTRATO CON EL NAVEGADOR: los nombres `tarea`,
-- `hito`, `reunion`, `documento` y `comentario` tienen que ser exactamente los
-- que lee `src/domain/avisos/foco.ts`. Si alguien renombra uno en el SQL, estas
-- pruebas lo cantan; si lo renombra en el navegador, lo canta su prueba
-- unitaria. Las dos mitades del contrato tienen a quien las vigile.
--
--   1111... administracion de la organizacion
--   2222... dirige TFG-01   ·   3333... estudiante de TFG-01
--   bbbb...0001 = TFG-01
-- =============================================================================

\echo '================ EL AVISO LLEVA A SU SITIO ================'

\echo '[210] La tarea asignada enlaza LA TAREA, no la cabecera del trabajo'
do $$
declare
  v_tarea  uuid := 'dddddddd-0037-0000-0000-000000000210';
  v_enlace text;
begin
  delete from notifications;
  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);
  insert into tasks (id, work_id, title, assignee_id)
  values (v_tarea, 'bbbbbbbb-0000-0000-0000-000000000001',
          'Tarea con enlace propio', '33333333-3333-3333-3333-333333333333');
  reset role;

  select link into v_enlace from notifications
   where user_id = '33333333-3333-3333-3333-333333333333' and type = 'TASK_ASSIGNED';

  if v_enlace is distinct from
     '/trabajos/bbbbbbbb-0000-0000-0000-000000000001?tarea=' || v_tarea then
    raise exception 'FALLO [210]: el aviso de la tarea lleva a «%»', coalesce(v_enlace, 'NADA');
  end if;
  raise notice 'CORRECTO [210]';
end $$;
reset role;

\echo '[211] El comentario de una tarea ABRE la tarea; el del trabajo se senala solo'
do $$
declare
  v_tarea     uuid := 'dddddddd-0037-0000-0000-000000000211';
  v_en_tarea  uuid;
  v_en_trabajo uuid;
  v_enlace    text;
begin
  delete from notifications;
  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);
  insert into tasks (id, work_id, title, assignee_id)
  values (v_tarea, 'bbbbbbbb-0000-0000-0000-000000000001',
          'Tarea comentada', '33333333-3333-3333-3333-333333333333');

  -- Una mencion en el hilo de LA TAREA: el comentario no vive en la ficha del
  -- trabajo, asi que el aviso tiene que abrir la tarea Y senalar el comentario.
  insert into comments (work_id, entity_type, entity_id, author_id, content, mentions)
  values ('bbbbbbbb-0000-0000-0000-000000000001','TASK', v_tarea,
          '22222222-2222-2222-2222-222222222222','Mirate esto 211',
          array['33333333-3333-3333-3333-333333333333']::uuid[])
  returning id into v_en_tarea;

  -- Y una mencion en el hilo DEL TRABAJO, que si esta en la propia ficha.
  insert into comments (work_id, entity_type, entity_id, author_id, content, mentions)
  values ('bbbbbbbb-0000-0000-0000-000000000001','WORK','bbbbbbbb-0000-0000-0000-000000000001',
          '22222222-2222-2222-2222-222222222222','Y esto tambien 211',
          array['33333333-3333-3333-3333-333333333333']::uuid[])
  returning id into v_en_trabajo;
  reset role;

  select link into v_enlace from notifications
   where type = 'MENTION' and body like '%Mirate esto 211%';
  if v_enlace is distinct from
     '/trabajos/bbbbbbbb-0000-0000-0000-000000000001?comentario=' || v_en_tarea
     || '&tarea=' || v_tarea then
    raise exception 'FALLO [211]: la mencion en una tarea lleva a «%»', coalesce(v_enlace, 'NADA');
  end if;

  select link into v_enlace from notifications
   where type = 'MENTION' and body like '%Y esto tambien 211%';
  if v_enlace is distinct from
     '/trabajos/bbbbbbbb-0000-0000-0000-000000000001?comentario=' || v_en_trabajo then
    raise exception 'FALLO [211]: la mencion en el trabajo lleva a «%»', coalesce(v_enlace, 'NADA');
  end if;
  raise notice 'CORRECTO [211]';
end $$;
reset role;

\echo '[212] La entrega enlaza su DOCUMENTO y la reunion su ACTA'
do $$
declare
  v_doc     uuid;
  v_reunion uuid;
  v_enlace  text;
begin
  delete from notifications;
  set local role authenticated;
  perform set_config('test.uid','33333333-3333-3333-3333-333333333333', true);
  insert into documents (work_id, name, created_by)
  values ('bbbbbbbb-0000-0000-0000-000000000001','Memoria con enlace',
          '33333333-3333-3333-3333-333333333333')
  returning id into v_doc;
  -- Se enlaza el DOCUMENTO y no la version: la ficha del documento es la que
  -- tiene todas sus versiones y donde se marca la revision.
  insert into document_versions (document_id, work_id, version_label, storage_path, author_id)
  values (v_doc,'bbbbbbbb-0000-0000-0000-000000000001','v1',
          'bbbbbbbb-0000-0000-0000-000000000001/' || v_doc || '/m.pdf',
          '33333333-3333-3333-3333-333333333333');
  reset role;

  select link into v_enlace from notifications
   where type = 'DOCUMENT_SUBMITTED'
     and user_id = '22222222-2222-2222-2222-222222222222';
  if v_enlace is distinct from
     '/trabajos/bbbbbbbb-0000-0000-0000-000000000001?documento=' || v_doc then
    raise exception 'FALLO [212]: la entrega lleva a «%»', coalesce(v_enlace, 'NADA');
  end if;

  -- Un comentario sobre la version lleva al mismo sitio: la ficha del
  -- documento, que es donde se lee y se contesta.
  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);
  insert into document_comments (version_id, work_id, author_id, content)
  select v.id, 'bbbbbbbb-0000-0000-0000-000000000001',
         '22222222-2222-2222-2222-222222222222','Falta el resumen 212'
    from document_versions v where v.document_id = v_doc;
  reset role;

  select link into v_enlace from notifications
   where type = 'DOCUMENT_COMMENT'
     and user_id = '33333333-3333-3333-3333-333333333333';
  if v_enlace is distinct from
     '/trabajos/bbbbbbbb-0000-0000-0000-000000000001?documento=' || v_doc then
    raise exception 'FALLO [212]: el comentario del documento lleva a «%»', coalesce(v_enlace, 'NADA');
  end if;

  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);
  insert into meetings (work_id, title, scheduled_at, created_by)
  values ('bbbbbbbb-0000-0000-0000-000000000001','Reunion con enlace',
          now() + interval '5 days','22222222-2222-2222-2222-222222222222')
  returning id into v_reunion;
  reset role;

  select link into v_enlace from notifications
   where type = 'MEETING_SCHEDULED'
     and user_id = '33333333-3333-3333-3333-333333333333';
  if v_enlace is distinct from
     '/trabajos/bbbbbbbb-0000-0000-0000-000000000001?reunion=' || v_reunion then
    raise exception 'FALLO [212]: la reunion lleva a «%»', coalesce(v_enlace, 'NADA');
  end if;
  raise notice 'CORRECTO [212]';
end $$;
reset role;

\echo '[213] Los recordatorios de fechas enlazan su tarea y su hito'
do $$
declare
  v_tarea  uuid := 'dddddddd-0037-0000-0000-000000000213';
  v_hito   uuid;
  v_enlace text;
begin
  delete from notifications;
  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);
  -- A NOMBRE DE LA DIRECCION, no del estudiante: la prueba [194] apaga para
  -- siempre los avisos de fechas de 3333, y un recordatorio que no llega no se
  -- distingue de un enlace mal escrito.
  insert into tasks (id, work_id, title, assignee_id, due_date, status)
  values (v_tarea,'bbbbbbbb-0000-0000-0000-000000000001','Vence manana con enlace',
          '22222222-2222-2222-2222-222222222222', current_date + 1, 'EN_CURSO');
  insert into milestones (work_id, name, due_date)
  values ('bbbbbbbb-0000-0000-0000-000000000001','Deposito con enlace', current_date + 1)
  returning id into v_hito;
  reset role;

  -- El aviso del alta se descarta: lo que se mira aqui es el del cartero.
  delete from notifications;
  perform app.encolar_avisos_de_fechas();

  select link into v_enlace from notifications
   where type = 'TASK_DUE' and dedupe_key like 'TASK_DUE:' || v_tarea || '%';
  if v_enlace is distinct from
     '/trabajos/bbbbbbbb-0000-0000-0000-000000000001?tarea=' || v_tarea then
    raise exception 'FALLO [213]: el recordatorio de la tarea lleva a «%»', coalesce(v_enlace, 'NADA');
  end if;

  select link into v_enlace from notifications
   where type = 'MILESTONE_DUE' and dedupe_key like 'MILESTONE_DUE:' || v_hito || '%' limit 1;
  if v_enlace is distinct from
     '/trabajos/bbbbbbbb-0000-0000-0000-000000000001?hito=' || v_hito then
    raise exception 'FALLO [213]: el recordatorio del hito lleva a «%»', coalesce(v_enlace, 'NADA');
  end if;
  raise notice 'CORRECTO [213]';
end $$;
reset role;

\echo '[214] Y ningun aviso se queda enlazando solo al trabajo'
do $$
declare v_flojos text;
begin
  -- Barrido final sobre TODO lo que estas pruebas han creado: si manana se
  -- anade un aviso nuevo y su enlace se olvida, esta fila lo canta sin que
  -- haya que escribir otra prueba.
  select string_agg(distinct type, ', ') into v_flojos
    from notifications
   where link is not null and link not like '%?%';
  if v_flojos is not null then
    raise exception 'FALLO [214]: estos avisos llevan a la cabecera del trabajo: %', v_flojos;
  end if;
  raise notice 'CORRECTO [214]';
end $$;
reset role;
