-- =============================================================================
-- 0040 · La calificacion y el desenlace
--
-- LAS DOS COSAS QUE FALTABAN PARA QUE ESTO SE PUEDA ESTUDIAR -y, antes que eso,
-- para poder contestar en una comision «como nos fue el curso pasado»-:
--
--   1. COMO ACABO: la calificacion. No habia ningun sitio donde ponerla, de
--      modo que la aplicacion sabia todo del proceso y nada del resultado.
--   2. POR QUE ACABO ASI: hoy un trabajo acaba en FINALIZADO o en CANCELADO y
--      NO CONSTA EL MOTIVO. «Cancelado» tapa en la misma palabra un abandono,
--      un cambio de tema, un cambio de direccion y una baja en la titulacion,
--      que son cuatro cosas distintas y la unica que se puede corregir es una.
--      Ese dato existe hoy en la cabeza de quien lo cancelo, y se va con ella.
--
-- -----------------------------------------------------------------------------
-- DECISION 1 · LA CALIFICACION ES DEL ALUMNO, NO DEL TRABAJO
--
-- Va en `work_members` y no en `academic_works`, y no es una preferencia: la
-- cabecera de `academic_works` (0002) dice «Sin student_id ni supervisor_id:
-- TODA participacion vive en work_members», y una nota es un atributo de quien
-- hace el trabajo. Ademas `work_types.allows_multiple_students` existe: en un
-- trabajo con dos alumnos, una sola nota en la cabecera del trabajo seria
-- directamente falsa para uno de los dos.
--
-- Y COMO ES UNA COLUMNA DE `work_members`, HEREDA SUS REGLAS, que resultan ser
-- justo las que hacen falta: `wm_write` (0003) solo deja escribir a quien
-- administra el trabajo o tiene `can_manage_members`, asi que UN ALUMNO NO SE
-- PUEDE PONER NOTA -no puede tocar ninguna fila de esa tabla-. No hace falta
-- nada nuevo para eso; lo que si hace falta es lo de abajo.
--
-- LO QUE SI HAY QUE VIGILAR: que la nota no acabe en una fila que no es de un
-- alumno. La clave ajena apunta a `work_roles` y admite cualquier funcion, de
-- modo que se le podria poner un 9,5 al codirector sin que nada fallara, y lo
-- que se veria despues es una media de calificaciones que mezcla a quien hizo
-- el trabajo con quien lo dirigio. Como la regla cruza dos tablas, tiene que
-- ser un disparador: un `check` de tabla no puede consultar otra tabla.
--
-- -----------------------------------------------------------------------------
-- DECISION 2 · UNA LISTA CERRADA DE MOTIVOS, NO UN CAMPO DE TEXTO
--
-- Un texto libre produce «abandono», «Abandonó», «lo dejó en marzo» y «no
-- sigue», que para una persona son lo mismo y para una consulta son cuatro
-- cosas. El motivo existe PARA PODER CONTARLO, asi que si no se puede agrupar
-- no sirve para nada. Va en un `check` y no en una tabla de catalogo porque son
-- ocho valores que no cambian con el curso -a diferencia de los estados o las
-- funciones academicas, que si son catalogo editable-. Para el matiz esta
-- `closure_note`, que es texto y NO se analiza.
--
-- OJO CON ESA NOTA: `academic_works` la ven todos los participantes del
-- trabajo, EL ALUMNO INCLUIDO. Lo que no se le pueda decir a la cara no va ahi;
-- para eso estan las notas privadas de reunion, que son otra tabla justamente
-- por esto (SECURITY.md §5.2). El formulario lo avisa con esas palabras.
--
-- QUIEN ESCRIBE LAS DOS COLUMNAS NUEVAS DEL TRABAJO: nadie nuevo. La lista
-- blanca de `app.enforce_work_update_scope` (0030) dice lo que puede tocar un
-- alumno -descripcion, objetivos, hipotesis, metodologia y palabras clave- y
-- TODO LO DEMAS QUEDA FUERA SIN QUE NADIE TENGA QUE ACORDARSE DE ANADIRLO. Es
-- exactamente lo que esa lista prometia, y esta migracion es la primera vez que
-- se cobra la promesa: dos columnas nuevas nacen protegidas. La prueba [234] lo
-- fija, porque una promesa sin prueba dura hasta la siguiente migracion.
--
-- -----------------------------------------------------------------------------
-- LO QUE NO SE MODELA, A PROPOSITO
--
-- La mencion internacional de una tesis, los miembros del tribunal y la nota
-- por apartados. No son calificacion -la primera es una caracteristica de la
-- tesis, el segundo es un acta y la tercera es rubrica-, y una columna que se
-- rellena en el 5 % de los casos es una columna que nadie mira. El dia que
-- haga falta, cada una es su propia migracion.
--
-- Tampoco entra en `work_history` (0039): el cambio de estado, que es lo que
-- lleva al cierre, ya queda fechado alli. Una nota se pone una vez.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. La calificacion, en la fila de quien hace el trabajo
--
-- `numeric(4,2)` y no entero: hay actas con 8,5 y con 9,75. El `check` la acota
-- a la escala espanola de 0 a 10; si algun dia hay un tipo de trabajo con otra
-- escala, eso es una columna de escala y una migracion, no un `check` mas
-- flojo que deje pasar un 47 por error de tecleo.
-- -----------------------------------------------------------------------------
alter table work_members
  add column if not exists grade numeric(4,2),
  add column if not exists grade_distinction text;

-- Los `check` se anaden aparte y con nombre para que sean idempotentes: con
-- `add column if not exists` una segunda pasada se saltaria la columna Y su
-- restriccion, y la tabla se quedaria sin ella sin que nadie lo notara.
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'work_members_grade_rango') then
    alter table work_members add constraint work_members_grade_rango
      check (grade is null or (grade >= 0 and grade <= 10));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'work_members_grade_distinction_valida') then
    alter table work_members add constraint work_members_grade_distinction_valida
      check (grade_distinction is null
             or grade_distinction in ('MATRICULA_HONOR', 'CUM_LAUDE'));
  end if;
end $$;

comment on column work_members.grade is
  'Calificacion de ESA PERSONA en ESE trabajo, 0 a 10 (0040). Va aqui y no en '
  'academic_works porque un trabajo puede tener dos alumnos y una sola nota en '
  'la cabecera seria falsa para uno de los dos.';

comment on column work_members.grade_distinction is
  'Matricula de honor (grado y master) o cum laude (tesis). Se admite sin nota: '
  'a veces se sabe la mencion antes que el numero exacto del acta.';

-- -----------------------------------------------------------------------------
-- 2. La nota es del alumno y de nadie mas
--
-- Disparador y no `check`, porque la regla cruza `work_roles`. Vigila LAS DOS
-- PUERTAS: el alta y la edicion. La segunda es la que se olvida y es la que mas
-- probablemente ocurra de verdad: la fila ya existe con su nota y alguien
-- cambia la FUNCION de esa persona a una de supervision, con lo que la nota se
-- quedaria colgada de un director.
-- -----------------------------------------------------------------------------
create or replace function app.enforce_grade_solo_al_alumno()
returns trigger language plpgsql security definer
set search_path = public, pg_temp
as $$
begin
  if new.grade is null and new.grade_distinction is null then
    return new;
  end if;

  if not exists (
    select 1 from work_roles r where r.id = new.work_role_id and r.is_student
  ) then
    raise exception 'La calificacion es de quien hace el trabajo: no se le pone a una funcion de supervision ni de colaboracion'
      using errcode = 'check_violation';
  end if;

  return new;
end;
$$;
revoke all on function app.enforce_grade_solo_al_alumno() from public;
revoke all on function app.enforce_grade_solo_al_alumno() from anon;
revoke all on function app.enforce_grade_solo_al_alumno() from authenticated;

drop trigger if exists work_members_grade_solo_al_alumno on work_members;
create trigger work_members_grade_solo_al_alumno
  before insert or update on work_members
  for each row execute function app.enforce_grade_solo_al_alumno();

-- -----------------------------------------------------------------------------
-- 3. El desenlace del trabajo
--
-- Los ocho motivos, en orden de lo que se quiere poder contar:
--   DEFENDIDO             se defendio y aprobo
--   ENTREGADO             termino sin acto de defensa (tipos sin requires_defense)
--   NO_PRESENTADO         no llego a entregar, sin baja formal
--   ABANDONO              lo dejo
--   CAMBIO_DE_TEMA        sigue, con otro tema: este trabajo se cierra
--   CAMBIO_DE_DIRECCION   sigue, con otra direccion
--   BAJA_ACADEMICA        dejo la titulacion
--   OTRO                  con `closure_note` al lado
--
-- Para un trabajo FINALIZADO el motivo suele ser evidente y es opcional; para
-- uno CANCELADO es TODO el dato, porque «cancelado» no distingue un abandono de
-- un cambio de director, y una de esas dos cosas se puede prevenir.
-- -----------------------------------------------------------------------------
alter table academic_works
  add column if not exists closure_reason text,
  add column if not exists closure_note text;

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'academic_works_closure_reason_valido') then
    alter table academic_works add constraint academic_works_closure_reason_valido
      check (closure_reason is null or closure_reason in (
        'DEFENDIDO', 'ENTREGADO', 'NO_PRESENTADO', 'ABANDONO',
        'CAMBIO_DE_TEMA', 'CAMBIO_DE_DIRECCION', 'BAJA_ACADEMICA', 'OTRO'));
  end if;
end $$;

comment on column academic_works.closure_reason is
  'Por que acabo (0040). Lista cerrada: existe para poder CONTARLO, y un texto '
  'libre produce cuatro formas de escribir «abandono» que no se agrupan.';

comment on column academic_works.closure_note is
  'El matiz, en texto, que NO se analiza. LO LEE TAMBIEN EL ALUMNO: lo que no '
  'se le pueda decir a la cara va en las notas privadas de reunion, no aqui.';

-- -----------------------------------------------------------------------------
-- 4. Autocomprobaciones
-- -----------------------------------------------------------------------------
do $$
declare v_colada boolean := false; v_def text; v_fila uuid;
begin
  -- Las restricciones, puestas. Sin ellas las columnas admitirian un 47 y un
  -- motivo inventado, y el recuento por motivo diria cualquier cosa.
  if not exists (select 1 from pg_constraint where conname = 'work_members_grade_rango') then
    raise exception '0040: falta el rango de la calificacion';
  end if;
  if not exists (select 1 from pg_constraint where conname = 'academic_works_closure_reason_valido') then
    raise exception '0040: falta la lista cerrada de motivos de cierre';
  end if;

  -- El disparador, en las dos puertas.
  if not exists (
    select 1 from pg_trigger
     where tgrelid = 'public.work_members'::regclass
       and tgname = 'work_members_grade_solo_al_alumno'
       and tgtype & 4 = 4 and tgtype & 16 = 16
  ) then
    raise exception '0040: el disparador de la calificacion no vigila el alta y la edicion';
  end if;

  -- LO QUE ESTA MIGRACION NO ABRE, que es lo que hay que vigilar: la lista
  -- blanca del alumno sigue siendo la misma cinco columnas. Si alguien anadiera
  -- ahi `closure_reason`, un alumno podria declarar su propio desenlace.
  select pg_get_functiondef(p.oid) into v_def
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'app' and p.proname = 'enforce_work_update_scope';
  if v_def like '%closure_reason%' or v_def like '%closure_note%' then
    raise exception '0040: el desenlace ha entrado en la lista blanca del alumno';
  end if;
  if v_def not like '%keywords%' then
    raise exception '0040: la lista blanca del alumno ya no es la que se supone';
  end if;

  -- Y que la nota de verdad no quepa en una fila de supervision. Se comprueba
  -- EJECUTANDOLO, no leyendo el codigo: una comprobacion que solo mira si el
  -- disparador existe no dice si hace lo que dice su nombre. No ensucia nada
  -- -el UPDATE que pasa por el bloque de excepciones se deshace con el, y si
  -- colara, la excepcion de abajo tumba la migracion entera y con ella el
  -- cambio-, y SOLO SE INTENTA SI HAY UNA FILA ASI: en una base recien
  -- instalada no hay participantes todavia, y un UPDATE de cero filas no
  -- levanta ninguna excepcion, con lo que la comprobacion fallaria sola.
  select wm.id into v_fila
    from work_members wm
    join work_roles r on r.id = wm.work_role_id
   where r.is_supervisory and not r.is_student
   limit 1;

  if v_fila is not null then
    begin
      update work_members set grade = 9.5 where id = v_fila;
      v_colada := true;
    exception when check_violation then null;
    end;
    if v_colada then
      raise exception '0040: se le ha podido poner nota a una funcion de supervision';
    end if;
  end if;

  raise notice '0040 OK: la nota es del alumno, y el desenlace se puede contar.';
end $$;
