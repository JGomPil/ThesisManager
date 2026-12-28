-- =============================================================================
-- 0043 · Un aviso de prueba DE VERDAD
--
-- EL CASO REAL (28-12-2026). Un comentario del 23 de diciembre aparecio en la
-- campana y no sono en ningun aparato. Para averiguar por que hubo que leer los
-- registros de GitHub Actions, y la respuesta estaba repartida en tres sitios
-- que nadie puede mirar desde la aplicacion. Esa es la carencia que arregla
-- esta migracion: no habia forma de preguntar «¿funciona esto?» y que
-- contestara la cadena entera.
--
-- LO QUE YA SE PODIA COMPROBAR, Y LO QUE NO. Un aviso pasa por tres manos:
--
--   1. la base lo encola                   · se veia: esta en la campana
--   2. el reparto lo firma y lo entrega    · solo en el log de Actions
--   3. el aparato lo ensena                · «Probar aqui mismo», que NO SALE
--                                            del aparato: lo lanza el propio
--                                            navegador con showNotification
--
-- O sea que habia prueba del primer tramo y del tercero, y del segundo -el
-- unico que de verdad se rompe- solo un numero en un registro publico. Y, peor,
-- las dos pruebas que habia pueden salir bien mientras el aviso no llega: el
-- 23 de diciembre el aparato sabia ensenar avisos Y la campana tenia el
-- mensaje, y aun asi no sono nada, porque el movil no estaba dado de alta.
--
-- ESTO ES LO CONTRARIO DE «Probar aqui mismo». Mete un aviso de verdad en el
-- buzon y lo deja ahi, para que lo recoja el cartero y lo entregue por el
-- camino de siempre. Si suena, funciona TODO: la fila, el token del cartero,
-- la clave VAPID, la suscripcion de este aparato y el service worker. Si no
-- suena pero aparece en la campana, el fallo esta entre la fila y el aparato,
-- que es exactamente lo que antes no se podia acotar.
--
-- -----------------------------------------------------------------------------
-- Y AHORA LA PARTE DELICADA: `notifications` NO TIENE POLITICA DE INSERT
--
-- Es una invariante del proyecto desde la 0011, la vigila la 0015 y la vuelve a
-- comprobar la 0032 (su autocomprobacion 7.1). El motivo es que una politica de
-- INSERT en el buzon permitiria escribir avisos en el buzon de OTRO: hacer
-- sonar el movil de cualquiera con el texto que uno quiera, que es suplantacion
-- pura. La 0032 renuncia a ello incluso para la administracion de la
-- organizacion, y con razon.
--
-- Esta funcion NO rompe esa invariante, y conviene ver por que:
--
--   · No se anade ninguna politica. `notifications` sigue sin INSERT para
--     todo el mundo, y la autocomprobacion 7.1 de la 0032 sigue pasando.
--   · El destinatario NO ES UN PARAMETRO. No lo es, no puede serlo y no debe
--     llegar a serlo: se calcula dentro con `app.uid()`. No hay nada que
--     mandar en la llamada, asi que no hay nada que falsificar. El unico buzon
--     al que esta funcion sabe escribir es el de quien la llama.
--   · El texto tampoco es un parametro, y es la segunda mitad de lo mismo. Un
--     `aviso_de_prueba(p_texto text)` seria un generador de notificaciones con
--     el texto que uno quiera; como no se puede elegir el destinatario, lo
--     peor que se podria hacer con el es mentirse a uno mismo, pero el dia que
--     alguien le anadiera el destinatario ya estaria medio camino hecho. Mejor
--     que no haya ni la mitad.
--
-- Dicho de otro modo: es `security definer` por lo mismo que lo son los
-- disparadores que llenan el buzon -escribir ahi solo lo hace el servidor-, y
-- lo que la hace segura no es un permiso sino que NO ACEPTA ARGUMENTOS.
--
-- UNO POR MINUTO. La `dedupe_key` lleva el minuto dentro, asi que pulsar el
-- boton cinco veces seguidas deja un aviso, no cinco. No es por proteger al
-- servidor -es un insert-: es que un boton que suena no invita a pulsarlo una
-- vez, y quince avisos iguales en la campana son quince cosas que borrar a
-- mano. Devuelve cuantos ha creado, para que la pantalla pueda decir «ya te
-- mande uno hace un momento» en vez de fingir que ha hecho algo.
--
-- NO MIRA `notification_prefs`, a proposito. Las dos casillas deciden si un
-- RECORDATORIO existe, y esto no es un recordatorio: es una pregunta directa.
-- Quien pulsa el boton esta pidiendo este aviso ahora.
-- =============================================================================

create or replace function app.aviso_de_prueba()
returns int language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_yo uuid;
  v_n  int;
begin
  v_yo := app.uid();
  if v_yo is null then
    raise exception 'Hay que haber entrado para pedir un aviso de prueba'
      using errcode = 'insufficient_privilege';
  end if;

  insert into notifications (user_id, work_id, type, title, body, link, dedupe_key)
  values (
    v_yo,
    null,
    'PRUEBA',
    'Aviso de prueba de Thesis Manager',
    'Si esto te ha sonado en el movil, la cadena entera funciona: el servidor lo '
      || 'encolo, el reparto lo firmo y este aparato lo ha ensenado.',
    '/perfil#avisos',
    -- El minuto dentro de la clave: uno por minuto y por persona.
    'PRUEBA:' || v_yo || ':' || to_char(date_trunc('minute', now()), 'YYYY-MM-DD"T"HH24:MI')
  )
  on conflict (dedupe_key) where dedupe_key is not null do nothing;

  get diagnostics v_n = row_count;
  return v_n;
end;
$$;

revoke all on function app.aviso_de_prueba() from public;
revoke all on function app.aviso_de_prueba() from anon;
revoke all on function app.aviso_de_prueba() from authenticated;

-- -----------------------------------------------------------------------------
-- La puerta en `public`, que es lo unico que publica PostgREST
--
-- `anon` NO entra: sin sesion no hay `app.uid()` y la funcion ya levantaria una
-- excepcion, pero una puerta abierta a `anon` que solo da errores es una puerta
-- que alguien acabara intentando abrir. Mejor que no este.
-- -----------------------------------------------------------------------------
create or replace function public.aviso_de_prueba()
returns int language sql security definer
set search_path = public, pg_temp
as $$ select app.aviso_de_prueba() $$;

revoke all on function public.aviso_de_prueba() from public;
revoke all on function public.aviso_de_prueba() from anon;
grant execute on function public.aviso_de_prueba() to authenticated;

-- -----------------------------------------------------------------------------
-- Autocomprobaciones
-- -----------------------------------------------------------------------------
do $$
declare v_def text;
begin
  -- 1. El buzon sigue sin politica de INSERT. Es LA invariante que esta
  --    migracion roza, asi que se vuelve a comprobar aqui: si algun dia alguien
  --    decide que «ya que hay una funcion que escribe, pongamos la politica»,
  --    que se entere en el momento de pegarlo.
  if exists (
    select 1 from pg_policies where tablename = 'notifications' and cmd = 'INSERT'
  ) then
    raise exception '0043: notifications tiene politica de INSERT: se podrian escribir avisos en el buzon de otro';
  end if;

  -- 2. Y la funcion sigue sin argumentos, que es lo que la hace segura. No es
  --    una formalidad: el dia que alguien le anada `p_user_id` para «mandar una
  --    prueba a fulano», esto deja de ser un boton de diagnostico y pasa a ser
  --    suplantacion. Que no se pueda hacer sin borrar esta linea.
  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'app' and p.proname = 'aviso_de_prueba' and p.pronargs > 0
  ) then
    raise exception '0043: app.aviso_de_prueba acepta argumentos: el destinatario o el texto han dejado de ser fijos';
  end if;

  -- 3. El destinatario se calcula dentro.
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = 'aviso_de_prueba';
  if v_def not like '%app.uid()%' then
    raise exception '0043: app.aviso_de_prueba ya no mira a app.uid(): podria escribir en el buzon de otro';
  end if;

  -- 4. La puerta, abierta a quien tiene sesion y a nadie mas.
  if not has_function_privilege('authenticated', 'public.aviso_de_prueba()', 'execute') then
    raise exception '0043: quien ha entrado no puede pedirse un aviso de prueba';
  end if;
  if has_function_privilege('anon', 'public.aviso_de_prueba()', 'execute') then
    raise exception '0043: anon puede llamar a aviso_de_prueba';
  end if;

  -- 5. Y la invariante de la 0015: nada de `app` abierto a `anon`.
  if has_function_privilege('anon', 'app.aviso_de_prueba()', 'execute') then
    raise exception '0043: anon puede ejecutar app.aviso_de_prueba';
  end if;

  raise notice '0043 OK: hay un aviso de prueba que recorre la cadena entera, y solo llega a quien lo pide';
end $$;
