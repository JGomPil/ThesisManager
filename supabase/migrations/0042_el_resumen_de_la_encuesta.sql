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
