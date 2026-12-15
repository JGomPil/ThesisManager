-- =============================================================================
-- La encuesta al cerrar un trabajo (migracion 0041)
--
-- QUE SE JUEGA AQUI, y es mas de lo que parece para una tabla con dos
-- politicas: esta encuesta recoge datos que van a sostener una publicacion. Si
-- las garantias que el formulario promete no son ciertas, lo que hay no es un
-- defecto de permisos: son datos recogidos bajo una promesa falsa, que no se
-- arreglan borrando una politica.
--
-- Las cuatro promesas, cada una con su prueba:
--   · solo se contesta cuando el trabajo esta CERRADO ([238]);
--   · se contesta UNA VEZ y no se puede reescribir, ni su autor ni quien
--     administra ([240]);
--   · LA DIRECCION NO VE la respuesta de su alumno, ni que la haya contestado
--     ([241]);
--   · y el aviso existe, porque sin el nadie se entera y la tasa de respuesta
--     hace el estudio impublicable ([244]).
--
--   1111... administracion (y codirectora de TFG-01)
--   2222... dirige TFG-01   ·   3333... alumno de TFG-01
--   bbbb...0001 = TFG-01
-- =============================================================================

\echo '================ LA ENCUESTA AL CERRAR ================'

\echo '[238] Un trabajo abierto no tiene encuesta'
do $$
declare v_papel text;
begin
  -- Punto de partida: TFG-01 esta en marcha (lo dejaron asi las pruebas
  -- anteriores). A quien lo hace no se le pregunta todavia.
  set local role authenticated;
  perform set_config('test.uid','33333333-3333-3333-3333-333333333333', true);
  select public.mi_papel_en_la_encuesta('bbbbbbbb-0000-0000-0000-000000000001') into v_papel;
  reset role;

  if v_papel is not null then
    raise exception 'FALLO [238]: se pregunta por un trabajo que sigue abierto (papel %)', v_papel;
  end if;
  raise notice 'CORRECTO [238]';
end $$;
reset role;

\echo '[239] Al cerrarlo, el alumno contesta'
do $$
declare v_papel text; v_notas int; v_propia int;
begin
  -- Lo cierra la direccion, que es como ocurre.
  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);
  update academic_works
     set status_id = (select id from work_statuses where code = 'FINALIZADO'),
         closure_reason = 'DEFENDIDO'
   where id = 'bbbbbbbb-0000-0000-0000-000000000001';
  reset role;

  set local role authenticated;
  perform set_config('test.uid','33333333-3333-3333-3333-333333333333', true);
  select public.mi_papel_en_la_encuesta('bbbbbbbb-0000-0000-0000-000000000001') into v_papel;
  if v_papel is distinct from 'STUDENT' then
    raise exception 'FALLO [239]: al alumno no se le pregunta como alumno (papel %)',
      coalesce(v_papel, 'NINGUNO');
  end if;

  insert into survey_responses (
    work_id, respondent_id, respondent_role,
    sus_01, sus_02, sus_03, sus_04, sus_05, sus_06, sus_07, sus_08, sus_09, sus_10,
    util_seguimiento, util_plazos, util_comunicacion, util_autonomia, util_recomendaria,
    comentario, consentimiento
  ) values (
    'bbbbbbbb-0000-0000-0000-000000000001',
    '33333333-3333-3333-3333-333333333333', 'STUDENT',
    5, 1, 5, 1, 4, 2, 5, 1, 4, 2,
    4, 4, 5, 3, 5,
    'Echaba en falta avisos por correo.', true
  );

  -- Y puede releer la suya: es suya.
  select count(*) into v_propia from survey_responses
   where work_id = 'bbbbbbbb-0000-0000-0000-000000000001';
  reset role;

  if v_propia <> 1 then
    raise exception 'FALLO [239]: quien contesta no puede releer su respuesta (% filas)', v_propia;
  end if;

  select count(*) into v_notas from survey_responses
   where respondent_id = '33333333-3333-3333-3333-333333333333';
  if v_notas <> 1 then
    raise exception 'FALLO [239]: la respuesta no se ha guardado';
  end if;
  raise notice 'CORRECTO [239]';
end $$;
reset role;

\echo '[240] Una vez y para siempre: ni dos respuestas, ni reescribirla'
do $$
declare v_dos boolean := false; v_sus smallint; v_borradas int;
begin
  set local role authenticated;
  perform set_config('test.uid','33333333-3333-3333-3333-333333333333', true);

  -- Dos veces, no.
  begin
    insert into survey_responses (
      work_id, respondent_id, respondent_role,
      sus_01, sus_02, sus_03, sus_04, sus_05, sus_06, sus_07, sus_08, sus_09, sus_10,
      util_seguimiento, util_plazos, util_comunicacion, util_autonomia, util_recomendaria,
      consentimiento
    ) values (
      'bbbbbbbb-0000-0000-0000-000000000001',
      '33333333-3333-3333-3333-333333333333', 'STUDENT',
      1, 5, 1, 5, 1, 5, 1, 5, 1, 5,
      1, 1, 1, 1, 1, true
    );
    v_dos := true;
  exception when unique_violation then null;
  end;

  -- Reescribirla, tampoco: no hay politica de update, asi que el UPDATE no
  -- da error y afecta a CERO filas. Por eso se mira el dato y no la excepcion.
  update survey_responses set sus_01 = 1
   where work_id = 'bbbbbbbb-0000-0000-0000-000000000001';
  delete from survey_responses
   where work_id = 'bbbbbbbb-0000-0000-0000-000000000001';
  get diagnostics v_borradas = row_count;
  reset role;

  select sus_01 into v_sus from survey_responses
   where work_id = 'bbbbbbbb-0000-0000-0000-000000000001'
     and respondent_id = '33333333-3333-3333-3333-333333333333';

  if v_dos then
    raise exception 'FALLO [240]: se ha podido contestar dos veces';
  end if;
  if v_sus is distinct from 5 then
    raise exception 'FALLO [240]: la respuesta se ha podido reescribir (sus_01 = %)', v_sus;
  end if;
  if v_borradas <> 0 then
    raise exception 'FALLO [240]: la respuesta se ha podido borrar';
  end if;
  raise notice 'CORRECTO [240]: su autor tampoco la puede tocar';
end $$;
reset role;

\echo '[241] La direccion contesta lo suyo y NO ve lo del alumno'
do $$
declare v_papel text; v_ve int; v_suyas int;
begin
  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);

  select public.mi_papel_en_la_encuesta('bbbbbbbb-0000-0000-0000-000000000001') into v_papel;
  if v_papel is distinct from 'SUPERVISOR' then
    raise exception 'FALLO [241]: a la direccion no se le pregunta como direccion (papel %)',
      coalesce(v_papel, 'NINGUNO');
  end if;

  -- Lo que ve ANTES de contestar: nada. Ni la respuesta de su alumno ni
  -- cuantas hay. Esta es la promesa que hace el formulario.
  select count(*) into v_ve from survey_responses
   where work_id = 'bbbbbbbb-0000-0000-0000-000000000001';

  insert into survey_responses (
    work_id, respondent_id, respondent_role,
    sus_01, sus_02, sus_03, sus_04, sus_05, sus_06, sus_07, sus_08, sus_09, sus_10,
    util_seguimiento, util_plazos, util_comunicacion, util_autonomia, util_recomendaria,
    consentimiento
  ) values (
    'bbbbbbbb-0000-0000-0000-000000000001',
    '22222222-2222-2222-2222-222222222222', 'SUPERVISOR',
    4, 2, 4, 2, 4, 2, 4, 2, 4, 2,
    5, 4, 4, 5, 5, true
  );

  -- Y despues de contestar: solo la suya.
  select count(*) into v_suyas from survey_responses
   where work_id = 'bbbbbbbb-0000-0000-0000-000000000001';
  reset role;

  if v_ve <> 0 then
    raise exception 'FALLO DE SEGURIDAD [241]: la direccion veia % respuesta(s) de su alumno', v_ve;
  end if;
  if v_suyas <> 1 then
    raise exception 'FALLO DE SEGURIDAD [241]: la direccion ve % respuestas y solo deberia ver la suya', v_suyas;
  end if;
  raise notice 'CORRECTO [241]: ni la respuesta ni el hecho de haber contestado';
end $$;
reset role;

\echo '[242] Las dos las lee quien administra, y anon no llega'
do $$
declare v_admin int; v_anon boolean := false;
begin
  set local role authenticated;
  perform set_config('test.uid','11111111-1111-1111-1111-111111111111', true);
  select count(*) into v_admin from survey_responses
   where work_id = 'bbbbbbbb-0000-0000-0000-000000000001';
  reset role;

  if v_admin <> 2 then
    raise exception 'FALLO [242]: quien administra ve % de las 2 respuestas', v_admin;
  end if;

  set local role anon;
  begin
    perform 1 from survey_responses limit 1;
    v_anon := true;
  exception when insufficient_privilege then null;
  end;
  reset role;

  if v_anon then
    raise exception 'FALLO DE SEGURIDAD [242]: anon llega a las respuestas';
  end if;
  raise notice 'CORRECTO [242]';
end $$;
reset role;

\echo '[243] Ni un 7 en una escala de 5, ni una fila sin consentimiento'
do $$
declare v_escala boolean := false; v_sin boolean := false;
begin
  set local role authenticated;
  perform set_config('test.uid','11111111-1111-1111-1111-111111111111', true);

  begin
    insert into survey_responses (
      work_id, respondent_id, respondent_role,
      sus_01, sus_02, sus_03, sus_04, sus_05, sus_06, sus_07, sus_08, sus_09, sus_10,
      util_seguimiento, util_plazos, util_comunicacion, util_autonomia, util_recomendaria,
      consentimiento
    ) values (
      'bbbbbbbb-0000-0000-0000-000000000001',
      '11111111-1111-1111-1111-111111111111', 'SUPERVISOR',
      7, 1, 5, 1, 5, 1, 5, 1, 5, 1,
      5, 5, 5, 5, 5, true
    );
    v_escala := true;
  exception when check_violation then null;
  end;

  begin
    insert into survey_responses (
      work_id, respondent_id, respondent_role,
      sus_01, sus_02, sus_03, sus_04, sus_05, sus_06, sus_07, sus_08, sus_09, sus_10,
      util_seguimiento, util_plazos, util_comunicacion, util_autonomia, util_recomendaria,
      consentimiento
    ) values (
      'bbbbbbbb-0000-0000-0000-000000000001',
      '11111111-1111-1111-1111-111111111111', 'SUPERVISOR',
      5, 1, 5, 1, 5, 1, 5, 1, 5, 1,
      5, 5, 5, 5, 5, false
    );
    v_sin := true;
  exception when check_violation then null;
  end;
  reset role;

  if v_escala then
    raise exception 'FALLO [243]: un 7 entra en una escala de 1 a 5 y la puntuacion mentiria';
  end if;
  if v_sin then
    raise exception 'FALLO [243]: se ha guardado una respuesta sin consentimiento';
  end if;
  raise notice 'CORRECTO [243]';
end $$;
reset role;

\echo '[244] El aviso: a quien no cerro el trabajo, y una sola vez'
do $$
declare v_alumno int; v_quien_cerro int; v_enlace text;
begin
  -- El disparador corrio en [239], cuando la direccion cerro el trabajo.
  select count(*) into v_alumno from notifications
   where user_id = '33333333-3333-3333-3333-333333333333'
     and work_id = 'bbbbbbbb-0000-0000-0000-000000000001'
     and type = 'SURVEY_OPEN';

  select count(*) into v_quien_cerro from notifications
   where user_id = '22222222-2222-2222-2222-222222222222'
     and work_id = 'bbbbbbbb-0000-0000-0000-000000000001'
     and type = 'SURVEY_OPEN';

  select link into v_enlace from notifications
   where user_id = '33333333-3333-3333-3333-333333333333'
     and type = 'SURVEY_OPEN' limit 1;

  if v_alumno <> 1 then
    raise exception 'FALLO [244]: el alumno tiene % avisos de encuesta y deberia tener 1', v_alumno;
  end if;
  -- Quien cerro el trabajo no recibe aviso («nadie se notifica a si mismo»,
  -- 0011): por eso la ficha del trabajo enseña ademas el aviso en pantalla.
  if v_quien_cerro <> 0 then
    raise exception 'FALLO [244]: se avisa a quien acaba de cerrar el trabajo';
  end if;
  if v_enlace is distinct from '/trabajos/bbbbbbbb-0000-0000-0000-000000000001/encuesta' then
    raise exception 'FALLO [244]: el aviso no lleva a la encuesta sino a «%»', coalesce(v_enlace, 'ningun sitio');
  end if;

  -- Y no se avisa dos veces: reabrir y volver a cerrar es normal, y el segundo
  -- aviso haria que el primero pareciese un error.
  set local role authenticated;
  perform set_config('test.uid','11111111-1111-1111-1111-111111111111', true);
  update academic_works set status_id = (select id from work_statuses where code = 'EN_DESARROLLO')
   where id = 'bbbbbbbb-0000-0000-0000-000000000001';
  update academic_works set status_id = (select id from work_statuses where code = 'FINALIZADO')
   where id = 'bbbbbbbb-0000-0000-0000-000000000001';
  reset role;

  select count(*) into v_alumno from notifications
   where user_id = '33333333-3333-3333-3333-333333333333'
     and work_id = 'bbbbbbbb-0000-0000-0000-000000000001'
     and type = 'SURVEY_OPEN';
  if v_alumno <> 1 then
    raise exception 'FALLO [244]: al reabrir y cerrar otra vez se avisa de nuevo (% avisos)', v_alumno;
  end if;
  raise notice 'CORRECTO [244]';
end $$;
reset role;

\echo '[245] El resumen: cifras y nunca filas, y solo a quien administra'
do $$
declare v_filas int; v_tasa numeric; v_sus numeric; v_elegibles bigint; v_contestadas bigint;
begin
  -- Quien DIRIGE no ve el resumen. Devolverselo sumado seria absurdo habiendo
  -- decidido en la 0041 que no ve las respuestas: con dos respuestas y el
  -- papel al lado, una media apunta a una persona, y quien dirige sabe a cual.
  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);
  select count(*) into v_filas from public.resumen_de_la_encuesta();
  reset role;
  if v_filas <> 0 then
    raise exception 'FALLO DE SEGURIDAD [245]: la direccion ve el resumen (% filas)', v_filas;
  end if;

  -- El alumno, tampoco.
  set local role authenticated;
  perform set_config('test.uid','33333333-3333-3333-3333-333333333333', true);
  select count(*) into v_filas from public.resumen_de_la_encuesta();
  reset role;
  if v_filas <> 0 then
    raise exception 'FALLO DE SEGURIDAD [245]: el alumno ve el resumen';
  end if;

  -- Y quien administra ve las cifras de los dos papeles, con la tasa de
  -- respuesta calculada sobre el denominador de verdad: en TFG-01 hay un
  -- alumno y dos funciones de supervision (2222 dirige, 1111 codirige), y han
  -- contestado uno y uno.
  set local role authenticated;
  perform set_config('test.uid','11111111-1111-1111-1111-111111111111', true);
  select count(*) into v_filas from public.resumen_de_la_encuesta();

  select elegibles, contestadas, sus_medio into v_elegibles, v_contestadas, v_sus
    from public.resumen_de_la_encuesta() where papel = 'STUDENT';
  reset role;

  if v_filas < 2 then
    raise exception 'FALLO [245]: quien administra ve % filas y deberia ver los dos papeles', v_filas;
  end if;
  if v_elegibles < 1 or v_contestadas <> 1 then
    raise exception 'FALLO [245]: la tasa de respuesta de los alumnos sale % de %', v_contestadas, v_elegibles;
  end if;
  -- La respuesta de [239] fue 5,1,5,1,4,2,5,1,4,2 → impares 4+4+3+4+3 = 18,
  -- pares 4+4+3+4+3 = 18 → 36 · 2,5 = 90. Se comprueba el NUMERO y no que
  -- «haya un numero»: la formula del SUS esta escrita en tres sitios de este
  -- proyecto y esta prueba es el unico punto donde se comprueba que la de SQL
  -- dice lo mismo que la de TypeScript, que es la que tiene pruebas propias.
  if v_sus is distinct from 90.0 then
    raise exception 'FALLO [245]: el SUS medio de los alumnos sale % y deberia ser 90', v_sus;
  end if;
  raise notice 'CORRECTO [245]: la formula del SUS dice lo mismo en SQL que en el dominio';
end $$;
reset role;
