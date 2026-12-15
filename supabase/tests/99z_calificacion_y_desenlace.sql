-- =============================================================================
-- La calificacion y el desenlace (migracion 0040)
--
-- QUE SE JUEGA AQUI. Dos columnas nuevas en tablas que ya existian, que es la
-- situacion en la que mas facil es abrir algo sin querer: `work_members` y
-- `academic_works` ya tienen politicas y disparadores escritos para OTRAS
-- columnas, y una columna nueva hereda lo que haya. Estas pruebas comprueban
-- que lo heredado es lo que se cree:
--
--   · que un alumno NO SE PUEDE PONER NOTA (lo impide `wm_write`, de la 0003);
--   · que un alumno NO PUEDE DECLARAR SU PROPIO DESENLACE (lo impide la lista
--     blanca de `app.enforce_work_update_scope`, de la 0030, que promete que
--     toda columna nueva nace fuera: [234] es la primera vez que se cobra esa
--     promesa);
--   · y que la nota no acaba en la fila de un director, que es lo unico que si
--     necesitaba codigo nuevo.
--
--   1111... administracion    ·   2222... dirige TFG-01   ·   3333... alumno
--   bbbb...0001 = TFG-01
-- =============================================================================

\echo '================ CALIFICACION Y DESENLACE ================'

\echo '[232] La direccion califica a su alumno'
do $$
declare v_nota numeric; v_mencion text;
begin
  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);
  update work_members set grade = 9.5, grade_distinction = 'MATRICULA_HONOR'
   where work_id = 'bbbbbbbb-0000-0000-0000-000000000001'
     and user_id = '33333333-3333-3333-3333-333333333333';
  reset role;

  select grade, grade_distinction into v_nota, v_mencion from work_members
   where work_id = 'bbbbbbbb-0000-0000-0000-000000000001'
     and user_id = '33333333-3333-3333-3333-333333333333';

  -- Se mira EL DATO y no la ausencia de excepcion: un UPDATE que la politica
  -- filtra devuelve cero filas sin quejarse (SECURITY.md §5.2.quatervicies).
  if v_nota is distinct from 9.5 or v_mencion is distinct from 'MATRICULA_HONOR' then
    raise exception 'FALLO [232]: la direccion no ha podido calificar (nota %, mencion %)',
      coalesce(v_nota::text, 'NADA'), coalesce(v_mencion, 'NADA');
  end if;
  raise notice 'CORRECTO [232]';
end $$;
reset role;

\echo '[233] El alumno NO se pone nota a si mismo'
do $$
declare v_nota numeric;
begin
  set local role authenticated;
  perform set_config('test.uid','33333333-3333-3333-3333-333333333333', true);
  -- No da error: `wm_write` no le deja ninguna fila y el UPDATE afecta a cero.
  update work_members set grade = 10
   where work_id = 'bbbbbbbb-0000-0000-0000-000000000001'
     and user_id = '33333333-3333-3333-3333-333333333333';
  reset role;

  select grade into v_nota from work_members
   where work_id = 'bbbbbbbb-0000-0000-0000-000000000001'
     and user_id = '33333333-3333-3333-3333-333333333333';

  if v_nota is distinct from 9.5 then
    raise exception 'FALLO DE SEGURIDAD [233]: el alumno se ha subido la nota a %', v_nota;
  end if;
  raise notice 'CORRECTO [233]: la nota la pone quien dirige, no quien la recibe';
end $$;
reset role;

\echo '[234] La nota es del alumno: no cabe en una funcion de supervision'
do $$
declare v_alta boolean := false; v_cambio boolean := false; v_nota numeric;
begin
  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);

  -- Puerta 1: ponersela al director del propio trabajo.
  begin
    update work_members set grade = 9.0
     where work_id = 'bbbbbbbb-0000-0000-0000-000000000001'
       and user_id = '22222222-2222-2222-2222-222222222222';
    v_alta := true;
  exception when check_violation then null;
  end;
  reset role;

  -- Puerta 2, LA QUE SE OLVIDA: la fila ya tiene nota y se le cambia la
  -- FUNCION a una de supervision. Sin vigilar la edicion, la nota se quedaria
  -- colgada de un director y la media del curso mezclaria a quien hace el
  -- trabajo con quien lo dirige.
  set local role authenticated;
  perform set_config('test.uid','11111111-1111-1111-1111-111111111111', true);
  begin
    update work_members
       set work_role_id = (select id from work_roles where code = 'CO_SUPERVISOR')
     where work_id = 'bbbbbbbb-0000-0000-0000-000000000001'
       and user_id = '33333333-3333-3333-3333-333333333333';
    v_cambio := true;
  exception when check_violation then null;
  end;
  reset role;

  if v_alta then
    raise exception 'FALLO [234]: se le ha puesto nota a la direccion';
  end if;
  if v_cambio then
    raise exception 'FALLO [234]: una fila calificada ha pasado a ser de supervision';
  end if;

  select grade into v_nota from work_members
   where work_id = 'bbbbbbbb-0000-0000-0000-000000000001'
     and user_id = '33333333-3333-3333-3333-333333333333';
  if v_nota is distinct from 9.5 then
    raise exception 'FALLO [234]: la nota del alumno se ha perdido por el camino';
  end if;
  raise notice 'CORRECTO [234]: las dos puertas, el alta y la edicion';
end $$;
reset role;

\echo '[235] Ni una nota de 47 ni una mencion inventada'
do $$
declare v_rango boolean := false; v_mencion boolean := false;
begin
  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);
  begin
    update work_members set grade = 47
     where work_id = 'bbbbbbbb-0000-0000-0000-000000000001'
       and user_id = '33333333-3333-3333-3333-333333333333';
    v_rango := true;
  exception when check_violation then null;
  end;
  begin
    update work_members set grade_distinction = 'PREMIO_EXTRAORDINARIO'
     where work_id = 'bbbbbbbb-0000-0000-0000-000000000001'
       and user_id = '33333333-3333-3333-3333-333333333333';
    v_mencion := true;
  exception when check_violation then null;
  end;
  reset role;

  if v_rango then
    raise exception 'FALLO [235]: un error de tecleo entra como calificacion';
  end if;
  if v_mencion then
    raise exception 'FALLO [235]: la mencion no esta acotada y el recuento mentiria';
  end if;
  raise notice 'CORRECTO [235]';
end $$;
reset role;

\echo '[236] El desenlace lo escribe quien dirige, y el alumno NO (lista blanca de la 0030)'
do $$
declare v_motivo text; v_alumno_colado boolean := false;
begin
  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);
  update academic_works
     set closure_reason = 'ABANDONO', closure_note = 'Deja el master por trabajo'
   where id = 'bbbbbbbb-0000-0000-0000-000000000001';
  reset role;

  select closure_reason into v_motivo from academic_works
   where id = 'bbbbbbbb-0000-0000-0000-000000000001';
  if v_motivo is distinct from 'ABANDONO' then
    raise exception 'FALLO [236]: la direccion no ha podido escribir el desenlace (%)',
      coalesce(v_motivo, 'NADA');
  end if;

  -- Y AHORA LO QUE DE VERDAD SE PRUEBA: el alumno no declara su propio
  -- desenlace. No hizo falta tocar nada para esto -la lista blanca de la 0030
  -- deja fuera toda columna que no nombre-, y por eso justamente hay que
  -- comprobarlo: una promesa sin prueba dura hasta la siguiente migracion.
  set local role authenticated;
  perform set_config('test.uid','33333333-3333-3333-3333-333333333333', true);
  begin
    update academic_works set closure_reason = 'DEFENDIDO'
     where id = 'bbbbbbbb-0000-0000-0000-000000000001';
    v_alumno_colado := true;
  exception when insufficient_privilege then null;
  end;
  reset role;

  if v_alumno_colado and (select closure_reason from academic_works
                           where id = 'bbbbbbbb-0000-0000-0000-000000000001') = 'DEFENDIDO' then
    raise exception 'FALLO DE SEGURIDAD [236]: el alumno ha declarado su propio desenlace';
  end if;
  raise notice 'CORRECTO [236]: el desenlace es de quien dirige';
end $$;
reset role;

\echo '[237] Un motivo de cierre inventado no entra'
do $$
declare v_colado boolean := false;
begin
  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);
  begin
    update academic_works set closure_reason = 'SE_LO_DEJO'
     where id = 'bbbbbbbb-0000-0000-0000-000000000001';
    v_colado := true;
  exception when check_violation then null;
  end;
  reset role;

  if v_colado then
    raise exception 'FALLO [237]: la lista de motivos no esta cerrada, y existe para poder contarla';
  end if;

  -- Se deja el trabajo como estaba: las pruebas que vengan detras no tienen
  -- por que heredar un TFG-01 abandonado. Y se deshace COMO LA DIRECCION, no
  -- como `postgres`: el disparador de alcance de la 0030 corre tambien para el
  -- superusuario, y sin sesion no es ni administracion ni supervision, asi que
  -- un UPDATE «de limpieza» hecho a pelo levantaria excepcion y tumbaria la
  -- prueba por su propio montaje.
  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);
  update academic_works set closure_reason = null, closure_note = null
   where id = 'bbbbbbbb-0000-0000-0000-000000000001';
  reset role;
  raise notice 'CORRECTO [237]';
end $$;
reset role;
