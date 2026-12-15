-- =============================================================================
-- La historia de cada trabajo (migracion 0039)
--
-- QUE SE JUEGA AQUI. Es la unica tabla del sistema cuyo fallo NO SE PUEDE
-- ARREGLAR DESPUES. Si el disparador no escribe, no pasa nada visible: la
-- aplicacion funciona igual, nadie ve un error y dentro de tres anos la serie
-- simplemente no existe. No hay forma de reconstruirla, porque el dato viejo se
-- sobreescribio el dia que alguien movio la fecha. Por eso estas pruebas miran
-- FILAS ESCRITAS y no ausencia de excepciones.
--
-- Y la segunda mitad: una historia que el interesado puede retocar no es una
-- historia. La [228] ataca las tres puertas, como la [221] del ultimo acceso.
--
--   1111... administracion del grupo    ·    2222... dirige TFG-01
--   3333... alumno de TFG-01            ·    bbbb...0001 = TFG-01
--   bbbb...0039 = un trabajo que se crea aqui, para no ensuciar los de nadie
-- =============================================================================

\echo '================ LA HISTORIA DEL TRABAJO ================'

\echo '[224] Un trabajo nace con su historia: el estado de partida y lo prometido'
do $$
declare v_estado text; v_fecha text; v_sobra int;
begin
  insert into academic_works (id, organization_id, work_type_id, status_id, title,
                              start_date, expected_end_date)
  select 'bbbbbbbb-0039-0000-0000-000000000224',
         'aaaaaaaa-0000-0000-0000-000000000001',
         (select id from work_types    where code = 'TFM'),
         (select id from work_statuses where code = 'EN_DESARROLLO'),
         'TFM de la historia', date '2026-10-01', date '2027-06-30';

  select new_value into v_estado from work_history
   where work_id = 'bbbbbbbb-0039-0000-0000-000000000224' and field = 'status';
  select new_value into v_fecha from work_history
   where work_id = 'bbbbbbbb-0039-0000-0000-000000000224' and field = 'expected_end_date';
  -- Lo que NO trae valor no escribe fila: un alta llena de huecos no se lee.
  select count(*) into v_sobra from work_history
   where work_id = 'bbbbbbbb-0039-0000-0000-000000000224'
     and field in ('actual_end_date', 'defense_date', 'progress');

  if v_estado is distinct from 'EN_DESARROLLO' then
    raise exception 'FALLO [224]: el alta no deja el estado de partida (%)', coalesce(v_estado, 'NADA');
  end if;
  if v_fecha is distinct from '2027-06-30' then
    raise exception 'FALLO [224]: el alta no deja la fecha prometida (%)', coalesce(v_fecha, 'NADA');
  end if;
  if v_sobra <> 0 then
    raise exception 'FALLO [224]: el alta ha escrito % filas de campos vacios', v_sobra;
  end if;
  raise notice 'CORRECTO [224]: la serie tiene punto de partida';
end $$;
reset role;

\echo '[225] Mover el fin previsto deja LAS DOS fechas: la vieja ya no se pierde'
do $$
declare v_antes text; v_ahora text; v_quien uuid;
begin
  -- Como administracion, que es quien puede tocar las fechas de un trabajo que
  -- no dirige. Y ademas asi se comprueba que queda apuntado QUIEN lo movio.
  set local role authenticated;
  perform set_config('test.uid','11111111-1111-1111-1111-111111111111', true);
  update academic_works set expected_end_date = date '2027-09-15'
   where id = 'bbbbbbbb-0039-0000-0000-000000000224';
  reset role;

  select old_value, new_value, changed_by into v_antes, v_ahora, v_quien
    from work_history
   where work_id = 'bbbbbbbb-0039-0000-0000-000000000224'
     and field = 'expected_end_date' and old_value is not null;

  if v_antes is distinct from '2027-06-30' or v_ahora is distinct from '2027-09-15' then
    raise exception 'FALLO [225]: el desplazamiento no queda registrado (% -> %)',
      coalesce(v_antes, 'NADA'), coalesce(v_ahora, 'NADA');
  end if;
  if v_quien is distinct from '11111111-1111-1111-1111-111111111111' then
    raise exception 'FALLO [225]: no consta quien movio la fecha';
  end if;
  raise notice 'CORRECTO [225]: el retraso de dos meses y medio queda escrito, con su autor';
end $$;
reset role;

\echo '[226] El estado se guarda por su CODIGO: renombrarlo no reescribe el pasado'
do $$
declare v_antes text; v_ahora text; v_tras_renombrar text; v_nombre text;
begin
  set local role authenticated;
  perform set_config('test.uid','11111111-1111-1111-1111-111111111111', true);
  update academic_works
     set status_id = (select id from work_statuses where code = 'EN_REVISION')
   where id = 'bbbbbbbb-0039-0000-0000-000000000224';
  reset role;

  select old_value, new_value into v_antes, v_ahora from work_history
   where work_id = 'bbbbbbbb-0039-0000-0000-000000000224'
     and field = 'status' and old_value is not null;

  if v_antes is distinct from 'EN_DESARROLLO' or v_ahora is distinct from 'EN_REVISION' then
    raise exception 'FALLO [226]: el cambio de estado no se guarda por codigo (% -> %)',
      coalesce(v_antes, 'NADA'), coalesce(v_ahora, 'NADA');
  end if;

  -- Y ahora lo que de verdad se prueba: alguien renombra el estado desde
  -- Administracion -> Catalogos, como esta permitido, y la historia NO cambia.
  -- Con el nombre guardado en vez del codigo, la misma serie diria dos cosas
  -- distintas para el mismo estado y nadie podria notarlo.
  update work_statuses set name = 'En revision por el tribunal' where code = 'EN_REVISION';
  select new_value into v_tras_renombrar from work_history
   where work_id = 'bbbbbbbb-0039-0000-0000-000000000224'
     and field = 'status' and old_value is not null;
  select name into v_nombre from work_statuses where code = 'EN_REVISION';
  update work_statuses set name = 'En revisión' where code = 'EN_REVISION';

  if v_nombre is distinct from 'En revision por el tribunal' then
    raise exception 'FALLO [226]: la prueba no comprueba nada, el renombrado no se ha aplicado';
  end if;
  if v_tras_renombrar is distinct from 'EN_REVISION' then
    raise exception 'FALLO [226]: renombrar el estado ha reescrito el pasado (%)', v_tras_renombrar;
  end if;
  raise notice 'CORRECTO [226]: el codigo es inmutable y la serie sigue significando lo mismo';
end $$;
reset role;

\echo '[227] Lo que no cambia no escribe: editar el titulo no deja rastro'
do $$
declare v_antes int; v_despues int;
begin
  select count(*) into v_antes from work_history
   where work_id = 'bbbbbbbb-0039-0000-0000-000000000224';

  set local role authenticated;
  perform set_config('test.uid','11111111-1111-1111-1111-111111111111', true);
  update academic_works set title = 'TFM de la historia (titulo retocado)'
   where id = 'bbbbbbbb-0039-0000-0000-000000000224';
  -- Y tampoco escribe un UPDATE que pone la MISMA fecha que ya habia.
  update academic_works set expected_end_date = date '2027-09-15'
   where id = 'bbbbbbbb-0039-0000-0000-000000000224';
  reset role;

  select count(*) into v_despues from work_history
   where work_id = 'bbbbbbbb-0039-0000-0000-000000000224';

  if v_despues <> v_antes then
    raise exception 'FALLO [227]: % filas de ruido en la historia', v_despues - v_antes;
  end if;
  raise notice 'CORRECTO [227]: solo se apunta lo que de verdad cambio';
end $$;
reset role;

\echo '[228] La historia no la escribe nadie a mano, ni quien puede leerla'
do $$
declare v_alta boolean := false; v_filas int; v_texto text;
begin
  select count(*) into v_filas from work_history
   where work_id = 'bbbbbbbb-0039-0000-0000-000000000224';
  select old_value into v_texto from work_history
   where work_id = 'bbbbbbbb-0039-0000-0000-000000000224'
     and field = 'expected_end_date' and old_value is not null;

  -- 1111 administra el grupo: es quien SI puede leer la tabla, y aun asi no
  -- puede tocarla. Es el caso que importa; el del desconocido no prueba nada.
  set local role authenticated;
  perform set_config('test.uid','11111111-1111-1111-1111-111111111111', true);

  begin
    insert into work_history (work_id, field, old_value, new_value)
    values ('bbbbbbbb-0039-0000-0000-000000000224', 'progress', '10', '90');
    v_alta := true;
  exception when insufficient_privilege then null;
  end;

  -- Sin politica, estos dos no dan error: devuelven cero filas.
  update work_history set old_value = '2027-12-31'
   where work_id = 'bbbbbbbb-0039-0000-0000-000000000224' and field = 'expected_end_date';
  delete from work_history where work_id = 'bbbbbbbb-0039-0000-0000-000000000224';
  reset role;

  if v_alta then
    raise exception 'FALLO DE SEGURIDAD [228]: se ha podido inventar una fila de historia';
  end if;
  if (select count(*) from work_history
       where work_id = 'bbbbbbbb-0039-0000-0000-000000000224') <> v_filas then
    raise exception 'FALLO DE SEGURIDAD [228]: se ha podido borrar la historia';
  end if;
  if (select old_value from work_history
       where work_id = 'bbbbbbbb-0039-0000-0000-000000000224'
         and field = 'expected_end_date' and old_value is not null) is distinct from v_texto then
    raise exception 'FALLO DE SEGURIDAD [228]: se ha podido reescribir una fecha del pasado';
  end if;
  raise notice 'CORRECTO [228]: solo la escribe el disparador';
end $$;
reset role;

\echo '[229] Solo la administracion la lee: ni la direccion del trabajo ni el alumno'
do $$
declare v_admin int; v_director int; v_alumno int;
begin
  -- Se mueve una fecha de TFG-01, que es el trabajo de 2222 (direccion) y de
  -- 3333 (alumno): si alguno viera la historia, la veria de SU trabajo. Y la
  -- mueve la propia direccion, que es como pasa en la realidad.
  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);
  update academic_works set expected_end_date = date '2027-07-15'
   where id = 'bbbbbbbb-0000-0000-0000-000000000001';
  reset role;

  if not exists (select 1 from work_history
                  where work_id = 'bbbbbbbb-0000-0000-0000-000000000001') then
    raise exception 'FALLO [229]: la prueba no comprueba nada, no hay historia que ver';
  end if;

  set local role authenticated;
  perform set_config('test.uid','11111111-1111-1111-1111-111111111111', true);
  select count(*) into v_admin from work_history
   where work_id = 'bbbbbbbb-0000-0000-0000-000000000001';
  reset role;

  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);
  select count(*) into v_director from work_history
   where work_id = 'bbbbbbbb-0000-0000-0000-000000000001';
  reset role;

  set local role authenticated;
  perform set_config('test.uid','33333333-3333-3333-3333-333333333333', true);
  select count(*) into v_alumno from work_history
   where work_id = 'bbbbbbbb-0000-0000-0000-000000000001';
  reset role;

  if v_admin = 0 then
    raise exception 'FALLO [229]: la administracion no ve la historia de su grupo';
  end if;
  if v_director <> 0 or v_alumno <> 0 then
    raise exception 'FALLO [229]: la lee quien no debe (direccion: %, alumno: %)',
      v_director, v_alumno;
  end if;
  raise notice 'CORRECTO [229]: la ve la administracion y nadie mas (% filas)', v_admin;
end $$;
reset role;

\echo '[230] anon no llega a la historia'
do $$
declare v int; v_denegado boolean := false;
begin
  set local role anon;
  perform set_config('test.uid','', true);
  begin
    select count(*) into v from work_history;
  exception when insufficient_privilege then v_denegado := true;
  end;
  reset role;

  if not v_denegado and v <> 0 then
    raise exception 'FALLO [230]: anon ve % filas de historia', v;
  end if;
  raise notice 'CORRECTO [230]';
end $$;
reset role;

\echo '[231] Borrar el trabajo se lo lleva todo: la historia no sobrevive al trabajo'
do $$
declare v_quedan int;
begin
  -- Borrado DEFINITIVO (no la papelera), que es lo que hace la administracion
  -- al limpiar un trabajo de prueba. Sin `on delete cascade` quedarian filas
  -- huerfanas apuntando a un trabajo que ya no existe, y una serie temporal de
  -- algo que no se puede identificar no sirve para nada y aun asi ocupa.
  delete from academic_works where id = 'bbbbbbbb-0039-0000-0000-000000000224';
  select count(*) into v_quedan from work_history
   where work_id = 'bbbbbbbb-0039-0000-0000-000000000224';

  if v_quedan <> 0 then
    raise exception 'FALLO [231]: quedan % filas de historia sin trabajo', v_quedan;
  end if;
  raise notice 'CORRECTO [231]';
end $$;
reset role;
