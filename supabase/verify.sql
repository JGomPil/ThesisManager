-- =============================================================================
-- Verificación del estado de la base de datos. SE PEGA EN EL EDITOR SQL.
--
-- POR QUÉ EXISTE
-- Todas las migraciones de este proyecto terminan con comprobaciones que
-- escriben `raise notice 'CORRECTO: …'`. En `psql` y en el arnés de pruebas se
-- leen; en el **editor SQL del panel de Supabase, no**: ese editor descarta los
-- avisos y responde «Success. No rows returned». Así que quien aplica una
-- migración desde el panel —que es como se aplican aquí— no ve ninguna de las
-- comprobaciones que acaba de ejecutar.
--
-- Eso no es tan grave como parece, porque un `raise exception` SÍ sale en rojo:
-- «Success» ya significa que ninguna comprobación falló. Pero deja sin respuesta
-- la otra pregunta, la que de verdad se hace quien está delante del panel: «¿y
-- qué estado tengo ahora?».
--
-- Esta consulta la contesta DEVOLVIENDO FILAS, que es lo único que ese editor
-- muestra. No cambia nada: solo lee catálogos del sistema.
--
-- CÓMO SE LEE: si alguna fila dice FALLO, ahí está el problema. Las filas de
-- migración que digan «falta» indican que esa migración no se ha aplicado.
--
-- Se comprueba a sí misma en `scripts/test-rls.sh`, que exige que todas las
-- filas salgan OK sobre una base recién construida.
-- =============================================================================
with comprobaciones as (

  -- 1. RLS activada en todas las tablas de `public`. Si falla esto, no importa
  --    nada de lo demás: los datos están a la vista.
  select 1 as n, 'RLS en todas las tablas de public' as comprobacion,
         case when count(*) = 0 then 'OK' else 'FALLO' end as estado,
         case when count(*) = 0 then 'ninguna tabla sin RLS'
              else 'sin RLS: ' || string_agg(c.relname, ', ') end as detalle
    from pg_class c
    join pg_namespace ns on ns.oid = c.relnamespace
   where ns.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity

  union all
  -- 2. `anon` no ejecuta ninguna función del esquema `app`. Es la prueba [33].
  select 2, 'anon no ejecuta funciones de app',
         case when count(*) = 0 then 'OK' else 'FALLO' end,
         case when count(*) = 0 then 'ninguna abierta a anon'
              else 'abiertas: ' || string_agg(p.proname, ', ') end
    from pg_proc p
    join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'app' and has_function_privilege('anon', p.oid, 'execute')

  union all
  -- 3. Las 18 tablas del núcleo académico.
  select 3, 'tablas del nucleo academico',
         case when count(*) = 18 then 'OK' else 'FALLO' end,
         count(*) || ' de 18'
    from unnest(array[
      'organizations','organization_members','profiles','work_types','work_statuses',
      'work_roles','academic_works','work_members','tasks','milestones','meetings',
      'meeting_participants','documents','document_versions','comments','notifications',
      'templates','template_tasks'
    ]) t
   where to_regclass('public.' || t) is not null

  union all
  -- 4. Migraciones que se pueden reconocer por lo que dejan.
  select 4, 'migracion 0011 (notificaciones)',
         case when to_regclass('public.notifications') is not null then 'OK' else 'FALLO' end,
         case when to_regclass('public.notifications') is not null then 'tabla presente' else 'falta' end
  union all
  select 5, 'migracion 0015 (comentarios de version)',
         case when exists (select 1 from pg_policies
                            where tablename = 'document_comments' and policyname like '%version%')
                or to_regclass('public.document_comments') is not null then 'OK' else 'FALLO' end,
         case when to_regclass('public.document_comments') is not null then 'tabla presente' else 'falta' end
  union all
  select 6, 'migracion 0017 (fotos de perfil)',
         case when exists (select 1 from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
                            where ns.nspname = 'app' and p.proname = 'can_see_profile')
              then 'OK' else 'FALLO' end,
         case when exists (select 1 from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
                            where ns.nspname = 'app' and p.proname = 'can_see_profile')
              then 'app.can_see_profile presente' else 'falta' end
  union all
  select 7, 'migracion 0019 (documentos de plantilla)',
         case when to_regclass('public.template_documents') is not null then 'OK' else 'FALLO' end,
         case when to_regclass('public.template_documents') is not null then 'tabla presente' else 'falta' end

  union all
  -- 5. La 0020, que es la que acaba de aplicarse: sus tres politicas y sus dos
  --    disparadores. Los disparadores son lo que impide cambiar el codigo de un
  --    estado y las capacidades de un rol, asi que su ausencia es grave.
  select 8, 'migracion 0020: politicas de escritura',
         case when count(*) = 4 then 'OK' else 'FALLO' end,
         count(*) || ' de 4 (' || coalesce(string_agg(policyname, ', ' order by policyname), 'ninguna') || ')'
    from pg_policies
   where schemaname = 'public'
     and policyname in ('statuses_write','roles_insert','roles_update','roles_delete')

  union all
  select 9, 'migracion 0020: disparadores que cierran los permisos',
         case when count(*) = 2 then 'OK' else 'FALLO' end,
         count(*) || ' de 2 (' || coalesce(string_agg(tgname, ', ' order by tgname), 'ninguno') || ')'
    from pg_trigger
   where not tgisinternal
     and tgname in ('work_statuses_code_inmutable','work_roles_solo_descriptivo')

  union all
  -- 5.bis La 0021: las tres politicas y el disparador que hace inmutable la
  --       organizacion de un tipo de documento. Ese disparador no es un adorno:
  --       con dos politicas permisivas, el WITH CHECK no puede impedirlo.
  select 11, 'migracion 0021: politicas de tipos de documento y ciclo de vida',
         case when count(*) = 3 then 'OK' else 'FALLO' end,
         count(*) || ' de 3 (' || coalesce(string_agg(policyname, ', ' order by policyname), 'ninguna') || ')'
    from pg_policies
   where schemaname = 'public'
     and policyname in ('doctypes_write','doctypes_update_global','wtstatuses_write')

  union all
  select 12, 'migracion 0021: la organizacion de un tipo de documento es inmutable',
         case when count(*) = 1 then 'OK' else 'FALLO' end,
         case when count(*) = 1 then 'disparador presente' else 'falta' end
    from pg_trigger
   where not tgisinternal and tgname = 'doctypes_org_inmutable'

  union all
  -- 5.ter La 0022: la politica que hace editables los tipos de trabajo GLOBALES
  --       y el disparador que, al abrir esa puerta, cierra las otras dos (la
  --       organizacion y el codigo de un tipo). Sin la politica, editar un TFG
  --       devuelve «PGRST116 · 0 rows» y no cambia nada.
  select 13, 'migracion 0022: los tipos de trabajo globales son administrables',
         case when (select count(*) from pg_policies
                     where schemaname = 'public'
                       and policyname = 'work_types_update_global') = 1
                   and (select count(*) from pg_trigger
                         where not tgisinternal and tgname = 'work_types_inmutables') = 1
              then 'OK' else 'FALLO' end,
         (select case when count(*) = 1 then 'politica presente' else 'FALTA LA POLITICA' end
            from pg_policies
           where schemaname = 'public' and policyname = 'work_types_update_global')
         || ' · ' ||
         (select case when count(*) = 1 then 'disparador presente' else 'falta el disparador' end
            from pg_trigger
           where not tgisinternal and tgname = 'work_types_inmutables')

  union all
  -- 5.quater La 0023: el disparador que impide que el grupo se quede sin
  --          administradores. Sin el, el ultimo administrador puede degradarse
  --          y nadie —ni el— puede devolver el papel desde la aplicacion.
  select 14, 'migracion 0023: el grupo no se queda sin administradores',
         case when count(*) = 1 then 'OK' else 'FALLO' end,
         case when count(*) = 1 then 'disparador presente' else 'falta' end
    from pg_trigger
   where not tgisinternal and tgname = 'org_members_last_admin'

  union all
  -- 6.bis Y que de verdad quede alguien administrando: un grupo sin
  --       administracion no se arregla desde la aplicacion.
  select 15, 'cada organizacion tiene al menos un administrador activo',
         case when count(*) = 0 then 'OK' else 'FALLO' end,
         case when count(*) = 0 then 'todas tienen administracion'
              else 'SIN ADMINISTRACION: ' || string_agg(name, ', ') end
    from organizations o
   where not exists (
     select 1 from organization_members m
      where m.organization_id = o.id and m.is_active and m.role in ('OWNER','ADMIN')
   )

  union all
  -- 5.quinquies La 0024: las columnas del tablero. Se mira que sean DEL TRABAJO
  --             —de ahi sale que las administre la direccion y no la
  --             administracion del grupo—, que no hayan vuelto a tener
  --             significado, y que el disparador que comprueba «la columna es
  --             de este trabajo» sea SECURITY DEFINER: si no lo fuera, RLS le
  --             esconderia la columna de otro trabajo y la comprobacion
  --             FALLARIA ABIERTA (SECURITY.md §5.2).
  select 16, 'migracion 0024: columnas del tablero, del trabajo y con nombre libre',
         case when (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
                     where n.nspname = 'public' and c.relname = 'board_columns'
                       and c.relrowsecurity) = 1
                   and (select count(*) from information_schema.columns
                         where table_schema = 'public' and table_name = 'board_columns'
                           and column_name = 'work_id') = 1
                   and (select count(*) from information_schema.columns
                         where table_schema = 'public' and table_name = 'board_columns'
                           and column_name = 'maps_to') = 0
                   and (select count(*) from pg_proc pr join pg_namespace n on n.oid = pr.pronamespace
                         where n.nspname = 'app' and pr.proname = 'assert_task_board_column_same_work'
                           and pr.prosecdef) = 1
                   and (select count(*) from information_schema.columns
                         where table_schema = 'public' and table_name = 'tasks'
                           and column_name = 'board_column_id') = 1
              then 'OK' else 'FALLO' end,
         (select case when count(*) = 1 then 'tabla con RLS' else 'FALTA LA TABLA O SU RLS' end
            from pg_class c join pg_namespace n on n.oid = c.relnamespace
           where n.nspname = 'public' and c.relname = 'board_columns' and c.relrowsecurity)
         || ' · ' ||
         (select case when count(*) = 1 then 'del trabajo' else 'NO SON DEL TRABAJO (falta work_id)' end
            from information_schema.columns
           where table_schema = 'public' and table_name = 'board_columns' and column_name = 'work_id')
         || ' · ' ||
         (select case when count(*) = 0 then 'sin significado' else 'maps_to SIGUE AHI' end
            from information_schema.columns
           where table_schema = 'public' and table_name = 'board_columns' and column_name = 'maps_to')
         || ' · ' ||
         (select case when count(*) = 1 then 'disparador security definer'
                      else 'EL DISPARADOR FALLA ABIERTO O FALTA' end
            from pg_proc pr join pg_namespace n on n.oid = pr.pronamespace
           where n.nspname = 'app' and pr.proname = 'assert_task_board_column_same_work' and pr.prosecdef)
         || ' · ' ||
         (select case when count(*) = 1 then 'tasks.board_column_id' else 'FALTA LA COLUMNA EN tasks' end
            from information_schema.columns
           where table_schema = 'public' and table_name = 'tasks' and column_name = 'board_column_id')

  union all
  -- 5.sexies La 0025: la papelera de tareas. Lo que hay que comprobar no es
  --          solo que exista la columna, sino que la politica de SELECT mire
  --          `deleted_at`: si no, o archivar falla, o lo archivado no lo ve
  --          nadie —ni quien lo archivo— y es un borrado con otro nombre.
  select 17, 'migracion 0025: borrar una tarea tiene vuelta atras',
         case when (select count(*) from information_schema.columns
                     where table_schema = 'public' and table_name = 'tasks'
                       and column_name = 'deleted_at') = 1
                   and (select count(*) from pg_policies
                         where schemaname = 'public' and tablename = 'tasks'
                           and policyname = 'tasks_select' and qual like '%deleted_at%') = 1
                   and (select count(*) from pg_proc pr join pg_namespace n on n.oid = pr.pronamespace
                         where n.nspname = 'app' and pr.proname = 'cascade_task_soft_delete'
                           and pr.prosecdef) = 1
              then 'OK' else 'FALLO' end,
         (select case when count(*) = 1 then 'tasks.deleted_at' else 'FALTA LA COLUMNA' end
            from information_schema.columns
           where table_schema = 'public' and table_name = 'tasks' and column_name = 'deleted_at')
         || ' · ' ||
         (select case when count(*) = 1 then 'quien planifica ve la papelera'
                      else 'LA POLITICA NO MIRA deleted_at (archivado irreversible)' end
            from pg_policies
           where schemaname = 'public' and tablename = 'tasks'
             and policyname = 'tasks_select' and qual like '%deleted_at%')
         || ' · ' ||
         (select case when count(*) = 1 then 'arrastra las subtareas'
                      else 'FALTA LA CASCADA O NO ES SECURITY DEFINER' end
            from pg_proc pr join pg_namespace n on n.oid = pr.pronamespace
           where n.nspname = 'app' and pr.proname = 'cascade_task_soft_delete' and pr.prosecdef)

  union all
  -- 5.septies La 0026: el color de una tarea. Lo que se comprueba no es la
  --           columna, que no tiene misterio, sino que `color` siga en la lista
  --           de campos que protege `enforce_task_update_scope`: esa funcion se
  --           reescribe entera en cada migracion que la toca, y perder un campo
  --           por el camino no da ningun error. Solo deja que cualquiera repinte
  --           el plan.
  --           Desde la 0030 el responsable pinta la SUYA, porque sale antes del
  --           disparador; esta comprobacion sigue valiendo para todos los demas,
  --           que es donde estaba el riesgo.
  select 18, 'migracion 0026: el color de una tarea no lo pinta un tercero',
         case when (select count(*) from information_schema.columns
                     where table_schema = 'public' and table_name = 'tasks'
                       and column_name = 'color') = 1
                   and (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                         where n.nspname = 'app' and p.proname = 'enforce_task_update_scope'
                           and pg_get_functiondef(p.oid) like '%new.color%') = 1
              then 'OK' else 'FALLO' end,
         (select case when count(*) = 1 then 'tasks.color' else 'FALTA LA COLUMNA' end
            from information_schema.columns
           where table_schema = 'public' and table_name = 'tasks' and column_name = 'color')
         || ' · ' ||
         (select case when count(*) = 1 then 'protegido en el alcance de edicion'
                      else 'CUALQUIERA PUEDE REPINTAR EL PLAN' end
            from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'app' and p.proname = 'enforce_task_update_scope'
             and pg_get_functiondef(p.oid) like '%new.color%')

  union all
  -- 5.octies La 0027: cambiar de correo sin cambiar de perfil. Las dos mitades
  --          que, si faltan, no dan ningun error: que el perfil siga a la
  --          cuenta, y que no pueda decir un correo que no es el de la cuenta.
  select 19, 'migracion 0027: el correo se cambia y el perfil lo sigue',
         case when (select count(*) from pg_trigger t join pg_proc p on p.oid = t.tgfoid
                     where t.tgname = 'on_auth_user_email_changed' and p.prosecdef) = 1
                   and (select count(*) from pg_trigger t join pg_proc p on p.oid = t.tgfoid
                         where t.tgname = 'enforce_profile_email' and p.prosecdef) = 1
              then 'OK' else 'FALLO' end,
         (select case when count(*) = 1 then 'el perfil sigue a la cuenta'
                      else 'EL PERFIL SE QUEDARIA CON EL CORREO VIEJO' end
            from pg_trigger t join pg_proc p on p.oid = t.tgfoid
           where t.tgname = 'on_auth_user_email_changed' and p.prosecdef)
         || ' · ' ||
         (select case when count(*) = 1 then 'el perfil no se desvia'
                      else 'CUALQUIERA PODRIA PONERSE EL CORREO DE OTRO' end
            from pg_trigger t join pg_proc p on p.oid = t.tgfoid
           where t.tgname = 'enforce_profile_email' and p.prosecdef)

  union all
  -- 5.nonies La 0029: un comentario lo edita su autor, y solo en su texto. Si
  --          faltara, editar seguiria funcionando —la politica es de la 0003—
  --          pero sin dejar rastro y sin impedir que el comentario se mude al
  --          hilo de otro trabajo. Las dos cosas se callan.
  select 20, 'migracion 0029: los comentarios se editan, y solo en su texto',
         case when (select count(*) from pg_trigger
                     where tgrelid = 'public.comments'::regclass
                       and tgname in ('comments_updated_at', 'enforce_comment_immutable')) = 2
              then 'OK' else 'FALLO' end,
         (select case when count(*) = 1 then 'la fecha de edicion es verdad'
                      else 'SE PODRIA EDITAR SIN DEJAR RASTRO' end
            from pg_trigger where tgrelid = 'public.comments'::regclass
             and tgname = 'comments_updated_at')
         || ' · ' ||
         (select case when count(*) = 1 then 'no se muda de sitio ni de autor'
                      else 'UN COMENTARIO PODRIA APARECER EN OTRO TRABAJO' end
            from pg_trigger where tgrelid = 'public.comments'::regclass
             and tgname = 'enforce_comment_immutable')

  union all
  -- 5.decies La 0030: lo que el alumno puede hacer en su trabajo. Si faltara,
  --          `works_update` dejaria entrar al alumno sin que nada limitara
  --          QUE COLUMNAS toca, y el progreso «a juicio de la direccion» y el
  --          estado del trabajo quedarian a su alcance. Se calla.
  select 21, 'migracion 0030: el alumno participa, y el expediente no',
         case when (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                     where n.nspname = 'app'
                       and p.proname in ('is_work_student','can_manage_meetings',
                                         'is_checklist_point_of_mine','enforce_work_update_scope')) = 4
                   and (select count(*) from pg_trigger
                         where tgrelid = 'public.academic_works'::regclass
                           and tgname = 'enforce_work_update_scope') = 1
              then 'OK' else 'FALLO' end,
         (select case when count(*) = 1 then 'el contenido academico esta acotado'
                      else 'EL ALUMNO PODRIA TOCAR EL EXPEDIENTE ENTERO' end
            from pg_trigger where tgrelid = 'public.academic_works'::regclass
             and tgname = 'enforce_work_update_scope')
         || ' · ' ||
         (select case when count(*) = 3 then 'las tres funciones de alcance, puestas'
                      else 'FALTA ALGUNA FUNCION DE LA 0030' end
            from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'app'
             and p.proname in ('is_work_student','can_manage_meetings','is_checklist_point_of_mine'))

  union all
  -- 5.undecies La 0031: mover una tarea de trabajo. Lo que se comprueba es que
  --            la funcion exista y que siga exigiendo LOS DOS trabajos: es
  --            `security definer`, o sea que se salta RLS, y sin esa linea
  --            seria un «mueve lo que quieras a donde quieras» para cualquiera
  --            que haya entrado. Y de paso, que el disparador de los
  --            comentarios siga puesto despues de que la 0031 lo reescribiera.
  select 22, 'migracion 0031: una tarea se muda, y solo entre trabajos que diriges',
         case when (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                     where n.nspname = 'app'
                       and p.proname in ('mover_tarea_de_trabajo','es_participante_activo',
                                         'trabajo_de_la_entidad')) = 3
                   and (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                         where n.nspname = 'app' and p.proname = 'mover_tarea_de_trabajo'
                           and pg_get_functiondef(p.oid) like '%can_manage_plan(v_origen)%'
                           and pg_get_functiondef(p.oid) like '%can_manage_plan(destino)%') = 1
                   and (select count(*) from pg_trigger
                         where tgrelid = 'public.comments'::regclass
                           and tgname = 'enforce_comment_immutable') = 1
              then 'OK' else 'FALLO' end,
         (select case when count(*) = 1 then 'exige planificar origen y destino'
                      else 'CUALQUIERA PODRIA MOVER UNA TAREA A CUALQUIER TRABAJO' end
            from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'app' and p.proname = 'mover_tarea_de_trabajo'
             and pg_get_functiondef(p.oid) like '%can_manage_plan(v_origen)%'
             and pg_get_functiondef(p.oid) like '%can_manage_plan(destino)%')
         || ' · ' ||
         (select case when count(*) = 1 then 'el comentario sigue a su entidad'
                      else 'FALTA EL DISPARADOR DE LOS COMENTARIOS' end
            from pg_trigger where tgrelid = 'public.comments'::regclass
             and tgname = 'enforce_comment_immutable')

  union all
  -- 5.duodecies La 0032: los avisos llegan al movil. Tres cosas que se rompen
  --             sin dar error. Que la lista de dispositivos siga siendo privada
  --             (dice donde esta cada persona). Que las cuatro puertas del
  --             cartero -abiertas al rol `anon`, o sea a cualquiera con la
  --             clave publica- sigan pidiendo el token: sin esa linea se leeria
  --             el buzon entero del grupo. Y que EXISTA el token, porque sin el
  --             el reparto no falla: simplemente no reparte, y nadie se entera.
  select 23, 'migracion 0032: los avisos salen al movil, y solo con el token del cartero',
         case when (select count(*) from pg_policies where tablename = 'push_subscriptions') = 4
                   and (select count(*) from pg_policies
                         where tablename = 'push_subscriptions'
                           and coalesce(qual,'') || coalesce(with_check,'') like '%app.uid()%') = 4
                   and (select count(*) from pg_indexes
                         where tablename = 'notifications'
                           and indexname = 'notifications_dedupe_uidx') = 1
                   and (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                         where n.nspname = 'app'
                           and p.proname in ('avisos_por_enviar','avisos_entregados',
                                             'suscripcion_muerta','encolar_avisos')
                           and pg_get_functiondef(p.oid) like '%es_el_cartero(p_token)%') = 4
                   and (select count(*) from pg_trigger
                         where tgrelid = 'public.comments'::regclass
                           and tgname = 'comments_notify_reply') = 1
                   and not exists (select 1 from pg_policies
                                    where schemaname = 'app' and tablename = 'secretos')
                   and exists (select 1 from app.secretos where nombre = 'cartero')
              then 'OK' else 'FALLO' end,
         (select case when count(*) = 4 then 'las cuatro puertas piden el token'
                      else 'UNA PUERTA DEL CARTERO NO PIDE EL TOKEN: EL BUZON DEL GRUPO ESTA ABIERTO' end
            from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'app'
             and p.proname in ('avisos_por_enviar','avisos_entregados',
                               'suscripcion_muerta','encolar_avisos')
             and pg_get_functiondef(p.oid) like '%es_el_cartero(p_token)%')
         || ' · ' ||
         (select case when count(*) = 4 then 'los dispositivos, de cada uno'
                      else 'LA LISTA DE DISPOSITIVOS NO ESTA PROTEGIDA' end
            from pg_policies
           where tablename = 'push_subscriptions'
             and coalesce(qual,'') || coalesce(with_check,'') like '%app.uid()%')
         || ' · ' ||
         (select case when count(*) = 1 then 'el token esta puesto'
                      else 'FALTA EL TOKEN: ejecuta select app.nuevo_token_del_cartero()' end
            from app.secretos where nombre = 'cartero')

  union all
  -- 5.quaterdecies La 0033: el alumno apunta sus propias tareas. Un INSERT es
  --            la operacion mas ancha que hay -no hay fila anterior, asi que
  --            no hay disparador de alcance que lo acote: el de las tareas es
  --            `before update`-, y TODO lo que limita esta concesion vive en el
  --            `with check` de la politica. Se mira que las dos condiciones que
  --            la acotan sigan ahi: que la tarea sea SUYA y que sea de primer
  --            nivel. Sin la primera, cualquier alumno apuntaria trabajo a
  --            nombre de su director; sin la segunda, escribiria en la lista de
  --            comprobacion de un tercero. Y que el borrado siga siendo de
  --            quien planifica. Nada de esto da error en ninguna pantalla.
  select 24, 'migracion 0033: el alumno apunta tareas SUYAS, y nada mas',
         case when (select coalesce(with_check,'') from pg_policies
                     where schemaname = 'public' and tablename = 'tasks'
                       and policyname = 'tasks_insert') like '%is_work_student%'
                   and (select coalesce(with_check,'') from pg_policies
                         where schemaname = 'public' and tablename = 'tasks'
                           and policyname = 'tasks_insert') like '%assignee_id = app.uid()%'
                   and (select coalesce(with_check,'') from pg_policies
                         where schemaname = 'public' and tablename = 'tasks'
                           and policyname = 'tasks_insert') like '%parent_task_id IS NULL%'
                   and (select coalesce(qual,'') from pg_policies
                         where schemaname = 'public' and tablename = 'tasks'
                           and policyname = 'tasks_delete') not like '%is_work_student%'
              then 'OK' else 'FALLO' end,
         (select case when coalesce(with_check,'') like '%assignee_id = app.uid()%'
                           and coalesce(with_check,'') like '%parent_task_id IS NULL%'
                      then 'lo que apunta el alumno es suyo y de primer nivel'
                      when coalesce(with_check,'') like '%is_work_student%'
                      then 'EL ALTA DEL ALUMNO HA PERDIDO UN LIMITE: PODRIA APUNTAR TRABAJO A OTROS'
                      else 'el alumno no puede apuntar tareas: revisa la 0033' end
            from pg_policies
           where schemaname = 'public' and tablename = 'tasks' and policyname = 'tasks_insert')
         || ' · ' ||
         (select case when coalesce(qual,'') not like '%is_work_student%'
                      then 'quitar una tarea sigue siendo del plan'
                      else 'EL BORRADO DEFINITIVO DE TAREAS SE HA ABIERTO AL ALUMNO' end
            from pg_policies
           where schemaname = 'public' and tablename = 'tasks' and policyname = 'tasks_delete')

  union all
  -- 5.quindecies La 0034: crear un trabajo es un permiso propio. Se comprueba
  --            que la puerta exista -sin ella, la casilla no sirve de nada y
  --            solo crean trabajos los administradores-, que `anon` no la
  --            pueda empujar, y las dos cosas que NO se han abierto: el alta
  --            directa en `academic_works` y el borrado siguen siendo de quien
  --            administra. Y de paso cuantas personas tienen la casilla, que
  --            es un dato que conviene mirar de vez en cuando.
  select 25, 'migracion 0034: crear un trabajo es un permiso propio, y nace con su direccion',
         case when (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                     where p.proname = 'crear_trabajo' and n.nspname in ('app','public')) = 2
                   and (select count(*) from information_schema.columns
                         where table_schema = 'public' and table_name = 'organization_members'
                           and column_name = 'can_create_works') = 1
                   and (select coalesce(with_check,'') from pg_policies
                         where schemaname = 'public' and tablename = 'academic_works'
                           and policyname = 'works_insert') like '%is_org_admin%'
                   and (select coalesce(qual,'') from pg_policies
                         where schemaname = 'public' and tablename = 'academic_works'
                           and policyname = 'works_delete') like '%is_org_admin%'
                   and (select pg_get_functiondef(p.oid) from pg_proc p
                         join pg_namespace n on n.oid = p.pronamespace
                        where n.nspname = 'app' and p.proname = 'crear_trabajo')
                       like '%work_members%'
              then 'OK' else 'FALLO' end,
         (select case when count(*) = 2 then 'la puerta de crear trabajos esta puesta'
                      else 'FALTA LA FUNCION DE ALTA: solo crearan trabajos los administradores' end
            from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where p.proname = 'crear_trabajo' and n.nspname in ('app','public'))
         || ' · ' ||
         (select case when count(*) = 0 then 'nadie mas que la administracion, por ahora'
                      else count(*) || ' persona(s) pueden crear trabajos sin administrar' end
            from organization_members where can_create_works)
         || ' · ' ||
         (select case when coalesce(with_check,'') like '%is_org_admin%'
                      then 'el alta directa sigue siendo de quien administra'
                      else 'WORKS_INSERT SE HA ABIERTO: UN TRABAJO PUEDE NACER SIN DIRECCION' end
            from pg_policies
           where schemaname = 'public' and tablename = 'academic_works'
             and policyname = 'works_insert')

  union all
  -- 5.sedecies Las 0035 y 0036: las dos columnas que existian desde el
  --            principio y no escribia nadie. Lo que se vigila es lo mismo en
  --            las dos, y es lo que una clave ajena NO comprueba: que el hito
  --            sea del trabajo de la tarea, y que la respuesta viva en el hilo
  --            de su padre. Sin los disparadores, las dos cosas se pueden
  --            escribir desde PostgREST sin que nada falle.
  select 26, 'migraciones 0035 y 0036: el hito y la respuesta, atados a su sitio',
         case when (select count(*) from pg_trigger
                     where tgrelid = 'public.tasks'::regclass
                       and tgname = 'tasks_milestone_same_work') = 1
                   and (select count(*) from pg_trigger
                         where tgrelid = 'public.comments'::regclass
                           and tgname = 'comments_parent_valido') = 1
                   and (select pg_get_functiondef(p.oid) from pg_proc p
                         join pg_namespace n on n.oid = p.pronamespace
                        where n.nspname = 'app' and p.proname = 'notify_comment_reply')
                       like '%ha respondido a tu comentario%'
              then 'OK' else 'FALLO' end,
         (select case when count(*) = 1 then 'la tarea cuelga de un hito de su trabajo'
                      else 'FALTA EL DISPARADOR DEL HITO: una tarea puede colgar del hito de otro trabajo' end
            from pg_trigger
           where tgrelid = 'public.tasks'::regclass and tgname = 'tasks_milestone_same_work')
         || ' · ' ||
         (select case when count(*) = 1 then 'la respuesta, en el hilo de su padre'
                      else 'FALTA EL DISPARADOR DE LAS RESPUESTAS: una respuesta puede colgar de otro hilo' end
            from pg_trigger
           where tgrelid = 'public.comments'::regclass and tgname = 'comments_parent_valido')

  union all
  -- 5.septdecies La 0037: el aviso lleva a donde hay algo que hacer. Lo que se
  --              vigila es que las siete funciones que crean avisos escriban el
  --              enlace con `app.enlace_del...` y que esas funciones escriban los
  --              nombres que lee el navegador (`src/domain/avisos/foco.ts`). Un
  --              enlace mal escrito NO DA NINGUN ERROR: el aviso se crea, se
  --              reparte, suena en el movil y al pulsarlo no pasa nada, que es
  --              exactamente el fallo que la 0037 vino a arreglar.
  select 27, 'migracion 0037: el aviso lleva a su sitio, no a la cabecera del trabajo',
         case when (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                     where n.nspname = 'app'
                       and p.proname in ('enlace_del_aviso', 'enlace_del_comentario')) = 2
                   and (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                         where n.nspname = 'app'
                           and p.proname in ('notify_task_assigned', 'notify_comment_mentions',
                                             'notify_document_version', 'notify_meeting',
                                             'notify_doc_comment', 'notify_comment_reply',
                                             'encolar_avisos_de_fechas')
                           and pg_get_functiondef(p.oid) like '%app.enlace_del%') = 7
                   -- Los nombres, por el catalogo y NO ejecutando la funcion:
                   -- si la 0037 no esta aplicada, llamarla rompe la consulta
                   -- entera en vez de contestar «falta».
                   and coalesce((select pg_get_functiondef(p.oid) from pg_proc p
                                   join pg_namespace n on n.oid = p.pronamespace
                                  where n.nspname = 'app'
                                    and p.proname = 'enlace_del_comentario'), '')
                       like '%?comentario=%&tarea=%'
              then 'OK' else 'FALLO' end,
         (select case when count(*) = 7 then 'los siete avisos llevan a su sitio'
                      else 'AVISOS QUE SIGUEN LLEVANDO A LA CABECERA: '
                           || coalesce((select string_agg(q.proname, ', ' order by q.proname)
                                          from pg_proc q join pg_namespace m on m.oid = q.pronamespace
                                         where m.nspname = 'app'
                                           and q.proname in ('notify_task_assigned', 'notify_comment_mentions',
                                                             'notify_document_version', 'notify_meeting',
                                                             'notify_doc_comment', 'notify_comment_reply',
                                                             'encolar_avisos_de_fechas')
                                           and pg_get_functiondef(q.oid) not like '%app.enlace_del%'),
                                       'falta la 0037') end
            from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'app'
             and p.proname in ('notify_task_assigned', 'notify_comment_mentions',
                               'notify_document_version', 'notify_meeting',
                               'notify_doc_comment', 'notify_comment_reply',
                               'encolar_avisos_de_fechas')
             and pg_get_functiondef(p.oid) like '%app.enlace_del%')

  union all
  -- 5.octodecies La 0038: el ultimo acceso. Se vigilan las dos mitades de esa
  --              migracion, que son las dos que se pueden perder sin ruido:
  --              que `profile_access` NO tenga ninguna politica de escritura
  --              —con una, el interesado podria fechar su propia visita y la
  --              marca dejaria de significar nada— y que no haya aparecido una
  --              columna de acceso en `profiles`, donde la veria cualquiera que
  --              ve el nombre, el alumno incluido. RLS filtra filas, no
  --              columnas: esa es toda la razon de que la tabla exista aparte.
  select 28, 'migracion 0038: el ultimo acceso lo ve quien dirige, y nadie lo escribe a mano',
         case when to_regclass('public.profile_access') is not null
                   and (select relrowsecurity from pg_class
                         where oid = to_regclass('public.profile_access'))
                   and (select coalesce(string_agg(polcmd::text, ''), '') from pg_policy
                         where polrelid = to_regclass('public.profile_access')) = 'r'
                   and exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                                where n.nspname = 'public' and p.proname = 'registrar_acceso'
                                  and p.pronargs = 0)
                   and not exists (select 1 from information_schema.columns
                                    where table_schema = 'public' and table_name = 'profiles'
                                      and column_name in ('last_seen_at', 'last_access_at'))
              then 'OK' else 'FALLO' end,
         case when to_regclass('public.profile_access') is null then 'falta la 0038'
              when exists (select 1 from pg_policy
                            where polrelid = to_regclass('public.profile_access')
                              and polcmd <> 'r')
                then 'HAY POLITICA DE ESCRITURA EN profile_access: el interesado puede retocar su marca'
              when not exists (select 1 from pg_policy
                                where polrelid = to_regclass('public.profile_access'))
                then 'profile_access NO TIENE POLITICA DE LECTURA: no la ve nadie'
              when exists (select 1 from information_schema.columns
                            where table_schema = 'public' and table_name = 'profiles'
                              and column_name in ('last_seen_at', 'last_access_at'))
                then 'HAY UNA COLUMNA DE ACCESO EN profiles: el alumno ve el de su direccion'
              when not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                                where n.nspname = 'public' and p.proname = 'registrar_acceso'
                                  and p.pronargs = 0)
                then 'FALTA registrar_acceso() SIN PARAMETROS: no se apunta la visita, o se apunta la de otro'
              else 'una sola politica, de lectura, y la marca la pone registrar_acceso()' end

  union all
  -- 5.novodecies La 0039: la historia del trabajo. ES LA COMPROBACION MAS
  --              IMPORTANTE DE ESTA LISTA, porque es el unico fallo que no se
  --              puede arreglar despues: si el disparador no esta, la
  --              aplicacion funciona igual, nadie ve ningun error y dentro de
  --              tres anos la serie temporal simplemente no existe —el valor
  --              viejo se sobreescribio el dia que alguien movio la fecha—.
  --              Se mira tambien que siga siendo `security definer`: sin eso no
  --              podria escribir en una tabla sin politica de insert y lo que
  --              fallaria seria la edicion del trabajo.
  select 29, 'migracion 0039: la historia del trabajo se escribe sola',
         case when to_regclass('public.work_history') is not null
                   and (select relrowsecurity from pg_class
                         where oid = to_regclass('public.work_history'))
                   and (select coalesce(string_agg(polcmd::text, ''), '') from pg_policy
                         where polrelid = to_regclass('public.work_history')) = 'r'
                   and exists (select 1 from pg_trigger
                                where tgrelid = 'public.academic_works'::regclass
                                  and tgname = 'academic_works_historia'
                                  and tgtype & 4 = 4 and tgtype & 16 = 16 and tgtype & 2 = 0)
                   and coalesce((select p.prosecdef from pg_proc p
                                   join pg_namespace n on n.oid = p.pronamespace
                                  where n.nspname = 'app'
                                    and p.proname = 'registrar_historia_del_trabajo'), false)
              then 'OK' else 'FALLO' end,
         case when to_regclass('public.work_history') is null then 'falta la 0039'
              when not exists (select 1 from pg_trigger
                                where tgrelid = 'public.academic_works'::regclass
                                  and tgname = 'academic_works_historia')
                then 'FALTA EL DISPARADOR: no se esta guardando ninguna historia, y no se recupera'
              when not exists (select 1 from pg_trigger
                                where tgrelid = 'public.academic_works'::regclass
                                  and tgname = 'academic_works_historia'
                                  and tgtype & 4 = 4 and tgtype & 16 = 16 and tgtype & 2 = 0)
                then 'EL DISPARADOR NO ES AFTER INSERT OR UPDATE: faltan altas o faltan cambios'
              when exists (select 1 from pg_policy
                            where polrelid = to_regclass('public.work_history') and polcmd <> 'r')
                then 'HAY POLITICA DE ESCRITURA EN work_history: la historia se puede retocar'
              else (select count(*)::text || ' cambios guardados' from work_history) end

  union all
  -- 5.vicies La 0040: la calificacion y el desenlace. Lo que se vigila no es
  --          que las columnas existan -eso se ve en cualquier pantalla- sino
  --          las dos reglas que las hacen fiables y que se pueden perder sin
  --          ruido: que la nota no quepa en una fila de supervision (si se
  --          pierde, la media del curso mezcla a quien hace el trabajo con
  --          quien lo dirige) y que el desenlace NO haya entrado en la lista
  --          blanca del alumno (si entra, cada cual declara como acabo lo suyo).
  select 30, 'migracion 0040: la nota es del alumno y el desenlace de quien dirige',
         case when to_regclass('public.work_members') is not null
                   and exists (select 1 from information_schema.columns
                                where table_schema = 'public' and table_name = 'work_members'
                                  and column_name = 'grade')
                   and exists (select 1 from pg_constraint
                                where conname = 'work_members_grade_rango')
                   and exists (select 1 from pg_constraint
                                where conname = 'academic_works_closure_reason_valido')
                   and exists (select 1 from pg_trigger
                                where tgrelid = 'public.work_members'::regclass
                                  and tgname = 'work_members_grade_solo_al_alumno'
                                  and tgtype & 4 = 4 and tgtype & 16 = 16)
                   and coalesce((select pg_get_functiondef(p.oid) from pg_proc p
                                   join pg_namespace n on n.oid = p.pronamespace
                                  where n.nspname = 'app'
                                    and p.proname = 'enforce_work_update_scope'), '')
                       not like '%closure_reason%'
              then 'OK' else 'FALLO' end,
         case when not exists (select 1 from information_schema.columns
                                where table_schema = 'public' and table_name = 'work_members'
                                  and column_name = 'grade') then 'falta la 0040'
              when not exists (select 1 from pg_trigger
                                where tgrelid = 'public.work_members'::regclass
                                  and tgname = 'work_members_grade_solo_al_alumno')
                then 'FALTA EL DISPARADOR: se le puede poner nota a un director'
              when coalesce((select pg_get_functiondef(p.oid) from pg_proc p
                               join pg_namespace n on n.oid = p.pronamespace
                              where n.nspname = 'app'
                                and p.proname = 'enforce_work_update_scope'), '')
                   like '%closure_reason%'
                then 'EL DESENLACE HA ENTRADO EN LA LISTA BLANCA DEL ALUMNO'
              when not exists (select 1 from pg_constraint
                                where conname = 'academic_works_closure_reason_valido')
                then 'FALTA LA LISTA CERRADA DE MOTIVOS: el recuento por motivo no se puede agrupar'
              else (select count(*)::text || ' trabajos con desenlace escrito'
                      from academic_works where closure_reason is not null) end

  union all
  -- 5.unvicies La 0041: la encuesta al cerrar. Dos cosas que se pueden perder
  --            sin ruido y que son PROMESAS HECHAS A QUIEN CONTESTA, no
  --            comodidades: que la respuesta no se pueda reescribir -ni su
  --            autor ni quien administra- y que exista el aviso, porque sin el
  --            nadie se entera y lo recogido no sirve para nada.
  select 31, 'migracion 0041: la encuesta se contesta una vez y nadie la reescribe',
         case when to_regclass('public.survey_responses') is not null
                   and exists (select 1 from pg_class
                                where relname = 'survey_responses' and relrowsecurity)
                   and (select string_agg(polname::text || ':' || polcmd::text, ', ' order by polname)
                          from pg_policy where polrelid = 'public.survey_responses'::regclass)
                       = 'enc_insert:a, enc_select:r'
                   and exists (select 1 from pg_trigger
                                where tgrelid = 'public.academic_works'::regclass
                                  and tgname = 'academic_works_encuesta')
                   and coalesce((select pg_get_functiondef(p.oid) from pg_proc p
                                   join pg_namespace n on n.oid = p.pronamespace
                                  where n.nspname = 'app'
                                    and p.proname = 'puede_contestar_la_encuesta'), '')
                       not like '%end_date%'
              then 'OK' else 'FALLO' end,
         case when to_regclass('public.survey_responses') is null then 'falta la 0041'
              when (select string_agg(polname::text || ':' || polcmd::text, ', ' order by polname)
                      from pg_policy where polrelid = 'public.survey_responses'::regclass)
                   <> 'enc_insert:a, enc_select:r'
                then 'LAS POLITICAS NO SON LAS DOS DE SIEMPRE: la respuesta se puede reescribir'
              when not exists (select 1 from pg_trigger
                                where tgrelid = 'public.academic_works'::regclass
                                  and tgname = 'academic_works_encuesta')
                then 'FALTA EL AVISO: nadie se entera de la encuesta'
              when coalesce((select pg_get_functiondef(p.oid) from pg_proc p
                               join pg_namespace n on n.oid = p.pronamespace
                              where n.nspname = 'app'
                                and p.proname = 'puede_contestar_la_encuesta'), '') like '%end_date%'
                then 'FILTRA POR end_date: no le saldria a quien acaba de terminar'
              else (select count(*)::text || ' respuesta(s), '
                           || count(*) filter (where respondent_role = 'STUDENT')::text
                           || ' de estudiantes'
                      from survey_responses) end

  union all
  -- 5.duovicies La 0042: el resumen agregado. Lo que se vigila es LA PUERTA y
  --             lo que NO devuelve. Es `security definer`, asi que sin la
  --             puerta la direccion de un trabajo veria sumadas justo las
  --             respuestas que la 0041 le niega; y si algun dia alguien le
  --             añade el comentario, deja de ser un resumen y pasa a ser la
  --             lista de lo que dijo cada cual.
  select 32, 'migracion 0042: el resumen da cifras, y solo a quien administra',
         case when coalesce((select pg_get_functiondef(p.oid) from pg_proc p
                               join pg_namespace n on n.oid = p.pronamespace
                              where n.nspname = 'public'
                                and p.proname = 'resumen_de_la_encuesta'), '') like '%ADMIN%'
                   and coalesce((select pg_get_functiondef(p.oid) from pg_proc p
                                   join pg_namespace n on n.oid = p.pronamespace
                                  where n.nspname = 'public'
                                    and p.proname = 'resumen_de_la_encuesta'), '')
                       not like '%comentario%'
                   and not has_function_privilege('anon', 'public.resumen_de_la_encuesta()', 'execute')
              then 'OK' else 'FALLO' end,
         case when not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                                where n.nspname = 'public' and p.proname = 'resumen_de_la_encuesta')
                then 'falta la 0042'
              when coalesce((select pg_get_functiondef(p.oid) from pg_proc p
                               join pg_namespace n on n.oid = p.pronamespace
                              where n.nspname = 'public'
                                and p.proname = 'resumen_de_la_encuesta'), '') like '%comentario%'
                then 'EL RESUMEN DEVUELVE COMENTARIOS: ya no es un resumen'
              when coalesce((select pg_get_functiondef(p.oid) from pg_proc p
                               join pg_namespace n on n.oid = p.pronamespace
                              where n.nspname = 'public'
                                and p.proname = 'resumen_de_la_encuesta'), '') not like '%ADMIN%'
                then 'SIN PUERTA: lo veria la direccion de cualquier trabajo'
              else 'cifras agregadas, solo ADMIN/OWNER' end

  union all
  -- 5.tervicies La 0043: el aviso de prueba que recorre la cadena entera. Lo
  --             que se vigila NO es que exista, sino que siga SIN ARGUMENTOS:
  --             ahi esta toda su seguridad. El destinatario se calcula dentro
  --             con `app.uid()`, asi que no hay nada que falsificar en la
  --             llamada; el dia que alguien le anada un `p_user_id` para
  --             «mandarle una prueba a fulano», pasa de ser un boton de
  --             diagnostico a ser un generador de avisos en el buzon de otro,
  --             que es justo lo que `notifications` lleva prohibiendo desde la
  --             0011. Y se comprueba tambien que el buzon siga sin politica de
  --             INSERT, porque es la invariante que esta funcion roza.
  select 33, 'migracion 0043: el aviso de prueba solo puede llegar a quien lo pide',
         case when exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                            where n.nspname = 'app' and p.proname = 'aviso_de_prueba')
                   and not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                                    where n.nspname = 'app' and p.proname = 'aviso_de_prueba'
                                      and p.pronargs > 0)
                   and coalesce((select pg_get_functiondef(p.oid) from pg_proc p
                                   join pg_namespace n on n.oid = p.pronamespace
                                  where n.nspname = 'app'
                                    and p.proname = 'aviso_de_prueba'), '') like '%app.uid()%'
                   and not exists (select 1 from pg_policies
                                    where tablename = 'notifications' and cmd = 'INSERT')
                   and not has_function_privilege('anon', 'public.aviso_de_prueba()', 'execute')
              then 'OK' else 'FALLO' end,
         case when not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                                where n.nspname = 'app' and p.proname = 'aviso_de_prueba')
                then 'falta la 0043'
              when exists (select 1 from pg_policies
                            where tablename = 'notifications' and cmd = 'INSERT')
                then 'EL BUZON TIENE POLITICA DE INSERT: se podrian escribir avisos en el de otro'
              when exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                            where n.nspname = 'app' and p.proname = 'aviso_de_prueba'
                              and p.pronargs > 0)
                then 'LA PRUEBA ACEPTA ARGUMENTOS: el destinatario ha dejado de ser fijo'
              when coalesce((select pg_get_functiondef(p.oid) from pg_proc p
                               join pg_namespace n on n.oid = p.pronamespace
                              where n.nspname = 'app'
                                and p.proname = 'aviso_de_prueba'), '') not like '%app.uid()%'
                then 'YA NO MIRA A app.uid(): podria escribir en el buzon de otro'
              when has_function_privilege('anon', 'public.aviso_de_prueba()', 'execute')
                then 'ABIERTA A anon'
              else 'sin argumentos, al buzon de quien la llama' end

  union all
  -- 6. Y que ningun rol tenga capacidades que no deba: el estudiante, ninguna.
  --    SIGUE SIENDO VERDAD despues de la 0030: lo que esa migracion concede no
  --    pasa por los flags del catalogo de roles, sino por ser EL ALUMNO DE ESE
  --    TRABAJO. El rol en si no gana ninguna capacidad, que es lo que permite
  --    que esta comprobacion siga teniendo sentido.
  select 10, 'el rol de estudiante no tiene capacidades',
         case when count(*) = 0 then 'OK' else 'FALLO' end,
         case when count(*) = 0 then 'correcto'
              else 'EL ROL DE ESTUDIANTE TIENE CAPACIDADES: ' || string_agg(code, ', ') end
    from work_roles
   where is_student
     and (can_manage_plan or can_see_private_notes
          or can_validate_deliverables or can_manage_members)
)
select estado, comprobacion, detalle
  from comprobaciones
 order by case estado when 'FALLO' then 0 else 1 end, n;
