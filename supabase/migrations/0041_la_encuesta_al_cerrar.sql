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
