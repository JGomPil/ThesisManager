-- =============================================================================
-- El ultimo acceso de cada persona (migracion 0038)
--
-- QUE SE JUEGA AQUI. Es la primera vez que este sistema ensena a unos lo que no
-- ensena a otros DE LA MISMA FILA de persona: la direccion ve cuando entro su
-- alumno y el alumno no ve cuando entro su direccion. Una asimetria asi no se
-- puede sostener en la pantalla —el dato viajaria igual a cualquiera que
-- preguntara a PostgREST— y por eso vive en una tabla aparte con su politica.
-- Si alguna vez alguien «simplifica» metiendola en `profiles`, la [217] es la
-- que lo canta.
--
-- Y LA SEGUNDA MITAD, que se olvida mas: una fecha que puede escribir el
-- interesado no vale para nada. La tabla no tiene politica de escritura y la
-- unica puerta es una funcion sin parametros; la [221] ataca las tres puertas
-- (alta, modificacion y borrado) porque un UPDATE que RLS filtra no da error,
-- solo devuelve cero filas (SECURITY.md §5.2.quatervicies).
--
-- Estado de los datos a estas alturas de la tanda:
--   1111... administracion del grupo (y CO_SUPERVISOR de TFG-01 desde la [208])
--   2222... dirige TFG-01   ·   doctorando y codirector de TESIS-02
--   3333... alumno de TFG-01
--   4444... colaborador INACTIVO de TFG-01 (lo desactivo la [128])
--   5555... miembro del grupo sin ningun trabajo
--   bbbb...0001 = TFG-01
-- =============================================================================

\echo '================ EL ULTIMO ACCESO ================'

-- Marcas conocidas, puestas como `postgres` para no depender de la funcion en
-- las pruebas que miran QUIEN LAS VE. La [215] es la que comprueba la funcion.
insert into profile_access (user_id, last_seen_at) values
  ('22222222-2222-2222-2222-222222222222', now() - interval '2 hours'),
  ('33333333-3333-3333-3333-333333333333', now() - interval '3 days'),
  ('11111111-1111-1111-1111-111111111111', now() - interval '1 day')
  on conflict (user_id) do update set last_seen_at = excluded.last_seen_at;

\echo '[215] Apuntar la visita apunta LA PROPIA, y nada mas'
do $$
declare v_mia timestamptz; v_otra timestamptz; v_filas int;
begin
  delete from profile_access where user_id = '55555555-5555-5555-5555-555555555555';
  -- La marca del director, para comprobar despues que no se ha movido.
  select last_seen_at into v_otra from profile_access
   where user_id = '22222222-2222-2222-2222-222222222222';

  set local role authenticated;
  perform set_config('test.uid','55555555-5555-5555-5555-555555555555', true);
  perform public.registrar_acceso();
  reset role;

  select last_seen_at into v_mia from profile_access
   where user_id = '55555555-5555-5555-5555-555555555555';
  if v_mia is null then
    raise exception 'FALLO [215]: registrar_acceso no ha apuntado la visita';
  end if;
  if v_mia < now() - interval '1 minute' then
    raise exception 'FALLO [215]: la visita se ha apuntado con fecha vieja (%)', v_mia;
  end if;

  if (select last_seen_at from profile_access
       where user_id = '22222222-2222-2222-2222-222222222222') <> v_otra then
    raise exception 'FALLO [215]: apuntar la visita propia ha tocado la de otra persona';
  end if;

  -- Y la segunda llamada seguida NO escribe: el plan gratuito se mide en
  -- escrituras y la fecha no mejora por bajar de los diez minutos.
  set local role authenticated;
  perform set_config('test.uid','55555555-5555-5555-5555-555555555555', true);
  perform public.registrar_acceso();
  reset role;
  select count(*) into v_filas from profile_access
   where user_id = '55555555-5555-5555-5555-555555555555' and last_seen_at <> v_mia;
  if v_filas <> 0 then
    raise exception 'FALLO [215]: la segunda visita seguida ha vuelto a escribir';
  end if;

  raise notice 'CORRECTO [215]: cada uno apunta la suya, y como mucho una vez cada diez minutos';
end $$;
reset role;

\echo '[216] La direccion SI ve el ultimo acceso de su alumno'
do $$
declare v int;
begin
  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);
  select count(*) into v from profile_access
   where user_id = '33333333-3333-3333-3333-333333333333';
  reset role;

  if v <> 1 then
    raise exception 'FALLO [216]: quien dirige el TFG no ve el acceso de su alumno (% filas)', v;
  end if;
  raise notice 'CORRECTO [216]';
end $$;
reset role;

\echo '[217] El alumno NO ve el de su direccion (la asimetria, que es el punto)'
do $$
declare v_director int; v_yo int;
begin
  set local role authenticated;
  perform set_config('test.uid','33333333-3333-3333-3333-333333333333', true);
  select count(*) into v_director from profile_access
   where user_id = '22222222-2222-2222-2222-222222222222';
  select count(*) into v_yo from profile_access
   where user_id = '33333333-3333-3333-3333-333333333333';
  reset role;

  if v_director <> 0 then
    raise exception 'FALLO DE SEGURIDAD [217]: el alumno ve cuando entro su director';
  end if;
  -- Lo suyo si: es un dato personal suyo y tiene que poder leerlo.
  if v_yo <> 1 then
    raise exception 'FALLO [217]: el alumno no ve su propio acceso';
  end if;
  raise notice 'CORRECTO [217]: mira hacia abajo, no hacia arriba';
end $$;
reset role;

\echo '[218] Dirigir no es ver a todos: un codirector no es «su alumno»'
do $$
declare v_codirector int; v_ajeno int;
begin
  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);
  -- 1111 comparte TFG-01 con el como CO_SUPERVISOR (lo anadio la [208]): se ven
  -- el nombre y el correo, y aun asi el acceso no.
  select count(*) into v_codirector from profile_access
   where user_id = '11111111-1111-1111-1111-111111111111';
  select count(*) into v_ajeno from profile_access
   where user_id = '55555555-5555-5555-5555-555555555555';
  reset role;

  if v_codirector <> 0 then
    raise exception 'FALLO [218]: ve el acceso de quien codirige con el, no de un alumno suyo';
  end if;
  if v_ajeno <> 0 then
    raise exception 'FALLO [218]: ve el acceso de alguien sin relacion alguna';
  end if;
  raise notice 'CORRECTO [218]: solo el de los alumnos de sus trabajos';
end $$;
reset role;

\echo '[219] Quien no dirige nada solo se ve a si mismo'
do $$
declare v_total int; v_yo int;
begin
  set local role authenticated;
  perform set_config('test.uid','55555555-5555-5555-5555-555555555555', true);
  select count(*) into v_total from profile_access;
  select count(*) into v_yo from profile_access
   where user_id = '55555555-5555-5555-5555-555555555555';
  reset role;

  if v_yo <> 1 or v_total <> 1 then
    raise exception 'FALLO [219]: ve % filas (deberia ver solo la suya)', v_total;
  end if;
  raise notice 'CORRECTO [219]';
end $$;
reset role;

\echo '[220] La administracion ve el de cualquiera de su grupo'
do $$
declare v_visibles int; v_hay int;
begin
  select count(*) into v_hay from profile_access;

  set local role authenticated;
  perform set_config('test.uid','11111111-1111-1111-1111-111111111111', true);
  select count(*) into v_visibles from profile_access;
  reset role;

  if v_visibles <> v_hay then
    raise exception 'FALLO [220]: la administracion ve % de % marcas', v_visibles, v_hay;
  end if;
  raise notice 'CORRECTO [220]: ve las % marcas que hay', v_hay;
end $$;
reset role;

\echo '[221] La marca no la escribe nadie a mano: ni la ajena NI LA PROPIA'
do $$
declare
  v_alta boolean := false; v_mia timestamptz; v_suya timestamptz; v_borradas int;
begin
  select last_seen_at into v_mia  from profile_access
   where user_id = '33333333-3333-3333-3333-333333333333';
  select last_seen_at into v_suya from profile_access
   where user_id = '22222222-2222-2222-2222-222222222222';

  set local role authenticated;
  perform set_config('test.uid','33333333-3333-3333-3333-333333333333', true);

  -- a) Alta de una marca ajena. Sin politica de insert, PostgreSQL SI da error.
  begin
    insert into profile_access (user_id, last_seen_at)
    values ('66666666-6666-6666-6666-666666666666', now());
    v_alta := true;
  exception when insufficient_privilege then null;
  end;

  -- b) Modificar la PROPIA, para parecer mas aplicado de lo que se es. No da
  --    error: devuelve cero filas, que es la trampa de siempre.
  update profile_access set last_seen_at = now()
   where user_id = '33333333-3333-3333-3333-333333333333';

  -- c) Modificar la de su director, para parecer el menos aplicado.
  update profile_access set last_seen_at = now() - interval '1 year'
   where user_id = '22222222-2222-2222-2222-222222222222';

  -- d) Y borrar la suya, que es la forma elegante de no haber entrado nunca.
  delete from profile_access where user_id = '33333333-3333-3333-3333-333333333333';
  reset role;

  if v_alta then
    raise exception 'FALLO DE SEGURIDAD [221]: ha dado de alta la marca de otra persona';
  end if;
  select count(*) into v_borradas from profile_access
   where user_id = '33333333-3333-3333-3333-333333333333';
  if v_borradas <> 1 then
    raise exception 'FALLO DE SEGURIDAD [221]: ha borrado su propia marca';
  end if;
  if (select last_seen_at from profile_access
       where user_id = '33333333-3333-3333-3333-333333333333') <> v_mia then
    raise exception 'FALLO DE SEGURIDAD [221]: se ha retocado su propia marca';
  end if;
  if (select last_seen_at from profile_access
       where user_id = '22222222-2222-2222-2222-222222222222') <> v_suya then
    raise exception 'FALLO DE SEGURIDAD [221]: ha retocado la marca de su director';
  end if;
  raise notice 'CORRECTO [221]: la tabla solo se escribe por la funcion';
end $$;
reset role;

\echo '[222] anon no llega ni a la tabla ni a la funcion'
do $$
declare v int; v_tabla boolean := false; v_funcion boolean := false;
begin
  set local role anon;
  perform set_config('test.uid','', true);
  begin
    select count(*) into v from profile_access;
  exception when insufficient_privilege then v_tabla := true;
  end;
  begin
    perform public.registrar_acceso();
  exception when insufficient_privilege then v_funcion := true;
  end;
  reset role;

  if not v_tabla and v <> 0 then
    raise exception 'FALLO [222]: anon ve % marcas', v;
  end if;
  if not v_funcion then
    raise exception 'FALLO [222]: anon puede apuntar visitas';
  end if;
  raise notice 'CORRECTO [222]';
end $$;
reset role;

\echo '[223] Si el alumno deja de participar, su direccion deja de ver cuando entra'
do $$
declare v_antes int; v_despues int;
begin
  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);
  select count(*) into v_antes from profile_access
   where user_id = '33333333-3333-3333-3333-333333333333';
  reset role;

  update work_members set status = 'INACTIVE'
   where work_id = 'bbbbbbbb-0000-0000-0000-000000000001'
     and user_id = '33333333-3333-3333-3333-333333333333';

  set local role authenticated;
  perform set_config('test.uid','22222222-2222-2222-2222-222222222222', true);
  select count(*) into v_despues from profile_access
   where user_id = '33333333-3333-3333-3333-333333333333';
  reset role;

  -- Se deshace antes de comprobar nada: una prueba que se va a quejar no puede
  -- dejar el mundo cambiado para las que vengan detras.
  update work_members set status = 'ACTIVE'
   where work_id = 'bbbbbbbb-0000-0000-0000-000000000001'
     and user_id = '33333333-3333-3333-3333-333333333333';

  if v_antes <> 1 then
    raise exception 'FALLO [223]: la prueba no comprueba nada, no lo veia ni antes';
  end if;
  if v_despues <> 0 then
    raise exception 'FALLO [223]: sigue viendo el acceso de quien ya no participa';
  end if;
  raise notice 'CORRECTO [223]: es informacion viva, no historial';
end $$;
reset role;
