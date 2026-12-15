# SECURITY.md — Roles, permisos y protección de datos

## 1. Modelo de amenaza

El frontend es **código público** servido desde un repositorio **público** (requisito de GitHub
Pages gratuito, ver `docs/FASE_0.md` D1). Cualquiera puede leer el JavaScript, obtener la clave
`anon` y lanzar peticiones arbitrarias a la API REST de Supabase.

Por tanto:

> **RLS es la única frontera de seguridad real.** Toda política de acceso debe ser cierta en
> PostgreSQL con la clave `anon` en manos de un atacante.

Lo que el frontend aporta es usabilidad: no mostrar lo que no se puede usar. Nunca protección.

## 2. Los dos ejes de permisos

### 2.1. Permisos administrativos — `organization_members.role`

| Rol | Puede |
|---|---|
`OWNER` | **Hoy, exactamente lo mismo que `ADMIN`**: todas las comprobaciones del sistema preguntan `role in ('OWNER','ADMIN')`, de principio a fin. Es una etiqueta reservada para el día que haya una diferencia, no una diferencia |
`ADMIN` | Gestionar usuarios, invitar, **nombrar y retirar administradores** (`org_members_write`), gestionar grupos y **catálogos** (incluidos los tipos de trabajo), crear y configurar trabajos, asignar participantes, ver todos los trabajos de la organización, estadísticas globales, plantillas |
`MEMBER` | Pertenecer a la organización; acceso solo a los trabajos donde tenga relación académica |

Pueden ser varios a la vez, y **nunca cero**: un *trigger* de la `0023` rechaza cualquier cambio
que dejase la organización sin ningún administrador activo. El motivo está en la tabla de arriba:
el papel de administrador solo lo concede un administrador, así que un grupo sin ninguno no tiene
forma de recuperarlo desde la aplicación. Ver §5.2.quatervicies.bis.

El rol administrativo **no concede** funciones académicas. Un `ADMIN` ve los trabajos para
gestionarlos, pero no es director de nada salvo que exista su fila en `work_members`.

Excepción documentada: un `ADMIN` **sí** puede leer `meeting_private_notes`, por responsabilidad de
gestión del grupo. Queda registrado en `activity_logs`. Si prefieres lo contrario, es un cambio de
una sola política.

### 2.2. Permisos académicos — `work_members`, por trabajo

| Rol (`work_roles.code`) | `is_student` | `is_supervisory` | plan | notas privadas | validar | miembros |
|---|:-:|:-:|:-:|:-:|:-:|:-:|
`PRIMARY_SUPERVISOR` | no | **sí** | sí | sí | sí | sí |
`CO_SUPERVISOR` | no | **sí** | sí | sí | sí | no |
`COLLABORATOR` | no | **sí** | no | no | no | no |
`STUDENT` | **sí** | no | no | **no** | no | no |

El estudiante puede: consultar su trabajo, ver tareas y fechas, **actualizar el estado de sus
propias tareas**, subir o enlazar documentos y versiones, leer y responder comentarios, ver
reuniones y acuerdos compartidos, y ver su progreso. No puede crear ni reasignar tareas, cambiar
fechas límite, modificar el estado del trabajo, ni ver nada de otro trabajo.

## 3. Roles no excluyentes: el caso que valida el diseño

Una sola cuenta, una sola fila en `profiles`, varias filas en `work_members`:

```
profiles: "Investigador X"
├─ work_members(TFG-01, PRIMARY_SUPERVISOR)   → gestiona plan, ve notas privadas de TFG-01
├─ work_members(TFM-03, CO_SUPERVISOR)        → supervisa TFM-03
└─ work_members(TESIS-02, STUDENT)            → es el DOCTORANDO de su propia tesis
                                                 NO ve las notas privadas de TESIS-02
```

Ninguna de las tres relaciones filtra permisos hacia las otras. Es el escenario 5 del prompt y la
prueba de aceptación obligatoria.

## 4. Resolución de conflictos (definida para evitar ambigüedad)

1. Las capacidades son la **unión** de las filas activas de `work_members` del usuario en ese
   trabajo. Tener más funciones nunca resta.
2. `work_members.permissions` (`jsonb`) puede conceder o denegar una capacidad concreta y tiene
   precedencia sobre los *flags* del rol.
3. **Regla de protección del estudiante**: si el usuario tiene alguna función activa con
   `is_student = true` en ese trabajo, `can_see_private_notes` se fuerza a falso para ese trabajo,
   sea cual sea el resto. Evita que alguien lea las notas de supervisión *sobre sí mismo*.
4. Un rol administrativo nunca se deduce de una relación académica, ni al contrario.
5. `status = 'INACTIVE'` o `end_date` pasada ⇒ la fila no concede nada (conserva el histórico).

## 5. Políticas RLS previstas (entregable 9)

### 5.1. Funciones auxiliares `SECURITY DEFINER`

Son necesarias por dos razones, no por comodidad:

1. **Recursión**: una política sobre `work_members` que consulte `work_members` provoca
   recursión infinita. Una función `SECURITY DEFINER` rompe el ciclo.
2. **Rendimiento**: marcadas `STABLE`, el planificador las evalúa una vez por consulta en lugar de
   una vez por fila.

```sql
app.uid()                         -- (select auth.uid()), envuelto para que sea InitPlan
app.is_org_admin(org uuid)        -- OWNER o ADMIN en organization_members
app.is_work_member(work uuid)     -- cualquier relación activa
app.is_work_supervisor(work uuid) -- relación activa con work_roles.is_supervisory
app.can_manage_plan(work uuid)
app.can_see_private_notes(work uuid)  -- incluye la regla 3 de §4
app.accessible_work_ids()         -- SETOF uuid: trabajos propios + todos si es ADMIN
app.puede_ver_el_acceso(target uuid)  -- (0038) uno mismo, sus alumnos activos, o lo que administre
app.enforce_grade_solo_al_alumno()     -- (0040) disparador: la nota no cabe en una fila de supervision
app.puede_contestar_la_encuesta(work uuid, rol text)  -- (0041) trabajo cerrado + participacion con ese papel
```

Se definen en el esquema `app`, con `search_path` fijado explícitamente
(`SET search_path = public, pg_temp`) para que no puedan ser secuestradas.

### 5.2. Patrón de política

| Tabla | SELECT | INSERT / UPDATE / DELETE |
|---|---|---|
`academic_works` | `id IN (SELECT app.accessible_work_ids())` | `app.is_org_admin(organization_id)` o `app.is_work_supervisor(id)` (UPDATE) |
`work_members` | `app.is_work_member(work_id)` o admin | solo admin o `can_manage_members` |
`tasks` | `work_id IN (SELECT app.accessible_work_ids())` | INSERT/DELETE: `app.can_manage_plan(work_id)`. UPDATE: `can_manage_plan` **o** (`assignee_id = app.uid()` y solo cambia `status`) |
`meetings`, `meeting_participants`, `meeting_agreements` | miembro del trabajo | solo supervisores |
**`meeting_private_notes`** | **`app.can_see_private_notes(work_id)`** | solo supervisores con ese *flag* |
`documents`, `document_versions` | miembro del trabajo | miembro; `review_status` solo supervisores |
`comments` | miembro del trabajo | INSERT: miembro; UPDATE/DELETE: solo autor |
`notifications` | `user_id = app.uid()` | UPDATE solo del propio `read_at` |
`profiles` | uno mismo + quien participa en un trabajo visible + lo que administre un admin (0016) | UPDATE: solo el propio perfil (o admin) |
`template_documents` (0019) | cualquier autenticado de la organización (material común, sin datos de nadie) | **solo `ADMIN`/`OWNER`** de la organización de la plantilla |
Catálogos (`work_types`…) | cualquier autenticado de la organización | **solo `ADMIN`/`OWNER`** |
`work_statuses` (0020) | cualquier autenticado | **solo `ADMIN`/`OWNER` de alguna organización**; el `code` es inmutable (*trigger*) |
`work_roles` (0020) | cualquier autenticado | **solo `ADMIN`/`OWNER`**, y **nunca las capacidades**: un rol nuevo nace sin ellas (política `roles_insert`) y las de un rol existente no se pueden cambiar (*trigger*) |
`document_types` (0021) | autenticado de la organización, o los globales | **`ADMIN`/`OWNER`**: los propios por completo, los globales **solo UPDATE** (renombrar y retirar, no borrar); `organization_id` inmutable (*trigger*) |
`work_type_statuses` (0021) | cualquier autenticado | **`ADMIN`/`OWNER`** de la organización del tipo de trabajo, o de cualquiera si el tipo es global (`app.can_manage_work_type`) |
`profile_access` (0038) | `app.puede_ver_el_acceso(user_id)`: uno mismo, los **alumnos activos** de los trabajos que uno dirige, y lo que administre un admin | **nadie**: no hay política de escritura. La marca la pone `public.registrar_acceso()`, sin parámetros |
`work_history` (0039) | `app.is_admin_of_work(work_id)`: solo la administración del grupo | **nadie**: la escribe un disparador `security definer`, que es lo que le permite escribir en una tabla sin política de `insert` |
`work_members.grade` (0040) | lo que deja `wm_select`: quien participa en el trabajo | `wm_write`, **sin nada nuevo**: quien administra el trabajo o tiene `can_manage_members`, de modo que un estudiante no se puede poner nota. Un *trigger* impide además que la nota caiga en una fila que no es de estudiante |
`academic_works.closure_reason` (0040) | quien ve el trabajo | quien lo edita; el estudiante **no**, porque la lista blanca de `app.enforce_work_update_scope` (0030) deja fuera toda columna que no nombra |
`survey_responses` (0041) | quien contestó, la suya; quien administra el grupo, todas. **La dirección del trabajo, nada**: ni la respuesta de su estudiante ni que exista | solo `insert`, y solo la propia (`respondent_id = auth.uid()` y `app.puede_contestar_la_encuesta`). **No hay `update` ni `delete` para nadie** |
`keepalive` | **`anon` y `authenticated`: `USING (true)`** | nadie |

La restricción del UPDATE de tareas por parte del estudiante (solo `status`) se implementa con un
*trigger* `BEFORE UPDATE` que rechaza cambios en otras columnas cuando el usuario no tiene
`can_manage_plan`: RLS decide *si* se puede actualizar la fila, pero no *qué columnas*.

### 5.2.bis. Privilegios de tabla del rol `anon`: una capa por debajo de RLS

RLS decide **qué filas** ve un rol; los privilegios de tabla de PostgreSQL deciden si ese rol
puede **tocar la tabla en absoluto**. Son dos capas, y aquí se usan las dos.

Supabase define privilegios por defecto (`ALTER DEFAULT PRIVILEGES`) que conceden a `anon`
permisos sobre cada tabla nueva del esquema `public`. Por eso un `revoke all ... from anon` solo
protege las tablas que existían cuando se ejecutó: las posteriores vuelven a heredarlos.

Ocurrió realmente en este proyecto: `keepalive` (migración 0004) e `invitations` (0005) se crearon
después del `revoke` de 0003 y heredaron privilegios de escritura. **No hubo fuga de datos** —RLS
devolvía 0 filas y rechazaba las escrituras, comprobado contra el proyecto real con la clave
pública— pero la seguridad quedaba dependiendo de una sola capa, y en una tabla con correos de
personas que aún no son usuarias eso no es aceptable.

La migración `0006_harden_anon_grants.sql` lo corrige y, sobre todo, lo hace irrepetible:

1. Revoca los privilegios de `anon` sobre **todas** las tablas, sin excepciones.
2. Concede luego, de forma mínima y explícita, lo único que `anon` necesita: `SELECT` sobre
   `keepalive` y `EXECUTE` sobre `keepalive_ping()`.
3. Cambia los **privilegios por defecto** del esquema para que ninguna tabla futura los herede.
4. Termina con dos comprobaciones que **hacen fallar la migración** si queda algún privilegio
   indebido o alguna tabla sin RLS. Al aplicarse en el conjunto de pruebas, cualquier migración
   futura que reintroduzca el problema lo detecta sola.

Estado garantizado desde entonces: el rol `anon` solo puede hacer `SELECT` sobre `keepalive`.

### 5.3. Reglas transversales

- `ALTER TABLE ... ENABLE ROW LEVEL SECURITY` **y** `FORCE ROW LEVEL SECURITY` donde aplique, en
  todas las tablas sin excepción. Una tabla sin RLS en Supabase es una tabla pública.
- Sin políticas `USING (true)` salvo `keepalive`.
- `REVOKE ALL ON SCHEMA public FROM anon` excepto lo estrictamente necesario.
- Las vistas usadas por el dashboard se crean con `security_invoker = true` para que hereden RLS.
- Los permisos nunca se heredan entre trabajos: todas las políticas se anclan en `work_id`.

### 5.2.ter · El EXECUTE que faltaba en `app.has_work_capability`

Encontrado en producción el 6 de noviembre de 2026, con la aplicación ya en
funcionamiento. La migración `0003` terminaba con una línea suelta:

```sql
revoke all on function app.has_work_capability(uuid, text) from public;
```

que quitaba el permiso de ejecución al pseudo-rol `public` **sin concedérselo a
`authenticated`**. La política `wm_write` de `work_members` invoca esa función
directamente, y como el resumen y la ficha de trabajo embeben `work_members`,
ambas pantallas abortaban con `permission denied for function
has_work_capability`. No era un problema de datos ni de RLS: la consulta entera
fallaba antes de evaluar nada.

Lo corrige `0007_grant_app_functions.sql`, que no se limita a deshacer aquel
`revoke`: adopta la postura contraria y la aplica a todas las funciones del
esquema `app`. Revoca `public` y `anon` en todas, concede `execute` a
`authenticated` una por una, y fija los `alter default privileges` para que las
futuras nazcan igual. Esto cerró además un segundo hueco que nadie había
mirado: antes de la 0007, **`anon` podía ejecutar 14 funciones del esquema
`app`**, entre ellas `app.can_see_private_notes` y `app.accessible_work_ids`.
No era explotable, porque PostgREST solo expone el esquema `public` y estas
viven en `app`, pero era una protección que dependía de una configuración
ajena en lugar de un privilegio nuestro.

#### Por qué 31 pruebas no lo vieron

Esta es la parte incómoda, y la que más ha cambiado:

1. **Los ficheros de prueba concedían el permiso que debían verificar.**
   `10_roles_and_privacy.sql` y `40_invitations.sql` hacían
   `grant execute on all functions in schema app to authenticated`. Retirado.

2. **El arnés no emulaba los privilegios por defecto de Supabase.** Supabase
   fija `alter default privileges` sobre `public` para `anon` y `authenticated`;
   sin eso, `authenticated` corría sin privilegios de tabla y las pruebas eran
   ciegas a cualquier `revoke` mal puesto. Añadido a `00_harness.sql`.

3. **Ninguna prueba leía ni escribía `work_members` como `authenticated`.** Las
   llamadas a `has_work_capability` desde dentro de otra función `SECURITY
   DEFINER` se ejecutan con los privilegios de su propietario y por tanto no
   fallan: el error solo aparece cuando una política la invoca directamente.

4. **El runner devolvía 0 aunque hubiera errores.** `psql` no aborta sin
   `ON_ERROR_STOP`, así que una tanda con tres `permission denied` seguía dando
   el visto bueno. Ahora analiza la salida, cuenta los fallos y sale con 1.

La prueba `[32]` de `50_policy_function_privileges.sql` es la que impide que
vuelva a pasar, y no por el caso concreto: lee las políticas reales de
`pg_policy`, extrae cada función de `app` que invocan y exige que
`authenticated` pueda ejecutarla. Cubre así las políticas de las fases
siguientes sin tener que acordarse de nada. `document_versions` ya depende de
ella. Verificado apartando la 0007: la suite pasa de 36 correctas a señalar
5 fallos y salir con código 1.

### 5.2.quater · Archivar un trabajo: dos fallos que solo aparecieron al probarlo

Al implementar el botón de archivar (pedido por el usuario el 6 de noviembre de
2026, al no encontrar cómo borrar un trabajo de pruebas) salieron dos problemas
que la lectura del código no revelaba.

**Uno, las dos vías de borrado no coincidían.** `works_delete` (borrado físico)
estaba reservada a la administración, pero el archivado se implementa como
`update academic_works set deleted_at = now()`, y `works_update` permite
actualizar también a los directores del trabajo. Es decir: un director podía
hacer desaparecer un trabajo de todos los listados. Lo corrige el disparador
`app.enforce_soft_delete_scope()` de la migración `0008`, que exige ser
administrador para tocar esa columna y no toca nada más: la prueba `[38]`
comprueba que el director conserva la edición del trabajo.

Se usa un disparador y no una política porque **una política no puede
distinguir qué columna ha cambiado**: restringir `works_update` habría quitado
a los directores la edición legítima. Es el mismo patrón que
`app.enforce_task_update_scope()`, que limita al estudiante a la columna
`status` de sus tareas.

**Dos, archivar era imposible, y además habría sido irreversible.** La política
de `SELECT` llevaba `deleted_at is null`, y PostgreSQL exige que la fila
resultante de un `UPDATE` siga siendo visible para quien lo ejecuta.
Comprobado en PostgreSQL 16.15: el `update` fallaba con *new row violates
row-level security policy*, y bastaba quitar `deleted_at is null` de la
política de `SELECT` para que pasara.

Lo segundo es lo grave: si se hubiera conseguido archivar, el trabajo habría
quedado invisible para **todo el mundo**, también para la administración, y por
tanto irrecuperable desde la aplicación. Un archivado del que no se puede
volver no es un archivado, es un borrado con otro nombre. La política pasa a
dejar ver lo archivado a la administración y solo a ella (prueba `[41]`: ni los
propios directores del trabajo lo ven), y hay una pantalla
`/admin/archivados` para restaurar.

### 5.2.quinquies · La casilla que no hacía nada

Las listas de comprobación se implementaron como subtareas reales
(`tasks.parent_task_id`) y no como un campo de texto o un `jsonb`, para que
heredaran la seguridad de `tasks` sin añadir ni una política. La herencia
funcionó, pero con un efecto que no estaba previsto: `tasks_update` exige
`assignee_id = app.uid()`, y **los puntos de una lista no llevan
responsable** — el responsable es el de la tarea que los contiene.

El estudiante veía su lista, pulsaba una casilla y la sentencia no afectaba a
ninguna fila. **Sin error de permisos y sin mensaje**: RLS no lanza excepción
cuando simplemente no hay filas que tocar. Una casilla que parecía funcionar
sin hacer nada es peor que un botón deshabilitado, porque el estudiante creería
haber informado de su avance. Lo detectó la prueba `[43]` antes de llegar a la
aplicación.

Lo corrige la migración `0009` con `app.is_parent_task_assignee()`. No se
resuelve copiando el responsable al crear el punto, que sería más simple:
quedaría desincronizado en cuanto se reasignara la tarea, y volvería el mismo
fallo silencioso. La pertenencia de un punto es la de su tarea, así que la
política mira ahí y no un dato duplicado.

El reparto resultante queda fijado por las pruebas `[43]`–`[45]`: la dirección
**define** los puntos (INSERT y DELETE sobre `tasks`), y quien tiene la tarea
solo **informa** de su avance (UPDATE de `status`, lo único que le permite el
disparador `app.enforce_task_update_scope`). Si alguna vez se relajara la
política de `tasks`, esas tres pruebas fallarían.

#### Nota sobre cómo se escriben estas pruebas

La primera versión de `[45]` daba por bueno que no saltara una excepción. Era
un falso positivo: la sentencia no afectaba a ninguna fila y por eso no había
error. Una prueba de RLS **no puede conformarse con la ausencia de excepción**;
tiene que comprobar el estado resultante. Es el mismo descuido, en pequeño, que
hacía que el runner devolviera 0 con tres `permission denied` en la salida.

### 5.2.sexies · Ficheros: una frontera distinta de la de las filas

`storage.objects` tiene **su propia RLS**, independiente de las tablas. Una fila
de `document_versions` perfectamente protegida que apunte a un objeto mal
protegido no protege nada: el fichero se descarga igual. Y lo que hay dentro de
esos ficheros son memorias y borradores con datos de alumnos, así que es la
parte del sistema donde un error se paga más caro.

La llave de autorización es **el primer segmento de la ruta**:
`<work_id>/<document_id>/<fichero>`. De ahí se deduce a qué trabajo pertenece el
objeto, y con eso se reutiliza `app.accessible_work_ids()` sin duplicar ninguna
regla. Si la ruta no empieza por un uuid válido, se deniega: una ruta así no la
ha generado la aplicación. Cambiar esa convención en el código sin cambiar las
políticas abriría el cubo, y por eso está advertido en `documentsRepo.upload`.

El cubo es **privado**. No hay URL pública: las descargas usan URL firmadas de
120 segundos que Storage solo emite si estas políticas dejan leer el objeto.

Para poder probarlo, `00_harness.sql` emula `storage.buckets` y
`storage.objects` con los privilegios que Supabase concede de serie —`anon`
incluido, que los necesita para los cubos públicos— de modo que la prueba `[49]`
(«`anon` no ve ningún fichero») sea una prueba de verdad y no un artefacto del
emulador. Pruebas `[47]`–`[53]`.

### 5.2.septies · La regla del borrado lógico, aprendida tres veces

PostgreSQL exige que la fila resultante de un `UPDATE` siga siendo visible para
quien lo ejecuta. Combinado con el patrón «política de `SELECT` que filtra por
`deleted_at`», eso produce un fallo que no se ve leyendo el código:

| Dónde | Síntoma |
|---|---|
| `academic_works` (§5.2.quater) | Archivar un trabajo fallaba siempre |
| `documents` | Archivar un documento fallaba siempre |
| `documents`, segunda vuelta (prueba `[57]`) | El autor no podía retirar el suyo |

**La regla, para no volver a tropezar:** *toda política de `SELECT` que filtre
por `deleted_at` debe dejar ver lo archivado a **todos** los que puedan
archivarlo.* Si no, el borrado lógico falla; y si por algún camino llegara a
ejecutarse, lo archivado sería irrecuperable desde la aplicación, que es peor
que el propio fallo. Está escrita como comentario en la migración `0010`, junto
a la política que la cumple.

### 5.2.octies · Borrado definitivo, y los ficheros que no se van con él

La política `works_delete` reservaba el borrado físico a la administración desde
la migración `0003`, pero **ninguna pantalla la usaba y ninguna prueba la
cubría**. Al añadir la opción (Administración → Trabajos archivados, a petición
del usuario el 6 de noviembre de 2026) llegaron las pruebas `[61]`–`[63]`, y con
ellas un detalle que no era evidente.

El borrado arrastra en cascada todo lo del trabajo: participantes, fases, hitos,
tareas, reuniones con sus actas y notas privadas, documentos con sus versiones,
comentarios, notificaciones y el registro de actividad. **Los ficheros del cubo,
no.** `storage.objects` no tiene clave ajena hacia `academic_works`, así que
sobreviven al borrado de la fila (prueba `[63]`).

Y no sobreviven de forma inocua: una vez borrado el trabajo, su uuid ya no está
en `app.accessible_work_ids()`, de modo que **las políticas del cubo dejan de
autorizar a cualquiera**, también a la administración. Los ficheros quedarían
ocupando sitio del gigabyte gratuito sin que nadie pueda verlos ni borrarlos
desde la aplicación. Por eso `worksRepo.destroy()` los borra **antes** de la
fila, y aborta sin borrar el trabajo si esa limpieza falla: es preferible un
trabajo que sigue ahí a unos ficheros inalcanzables.

La interfaz exige **escribir el título** del trabajo para confirmar. No es
ceremonia: el plan gratuito no tiene copias de seguridad automáticas
(`BACKUP.md`), así que un clic en la fila equivocada borraría el trabajo de un
alumno sin vuelta atrás. El flujo es de dos pasos a propósito —archivar y
después borrar— para que ningún borrado definitivo esté a un solo clic desde un
listado.

### 5.2.nonies · Notificaciones: por qué las escribe la base de datos y no el cliente

Al llegar la Fase 2, `notifications` tenía políticas de `SELECT`, `UPDATE` y
nada más. No era un descuido a medias: faltaba la de `INSERT`, así que **no
había manera de crear una notificación**. La solución evidente —añadir una
política de `INSERT` para `authenticated`— es la equivocada, y conviene dejar
escrito por qué.

Una política de `INSERT` en una tabla cuya clave es `user_id` solo puede decir
una de dos cosas. O exige `user_id = app.uid()`, y entonces cada cual solo
puede escribir en su propio buzón, que es inútil (la notificación nace de un
acto ajeno: alguien te asigna una tarea). O permite escribir con otro
`user_id`, y entonces **cualquier usuario puede meter avisos en el buzón de
cualquier otro**. Un aviso inventado en el buzón de un miembro del tribunal, con
el aspecto de venir del sistema, no es una molestia: es una suplantación. No hay
tercera redacción, porque el cliente no puede demostrar que el hecho notificado
ha ocurrido.

Quien sí puede demostrarlo es la propia transacción que lo produce. De ahí la
migración `0011`: cuatro disparadores `after insert` sobre `tasks`, `comments`,
`document_versions` y `meetings`, que llaman a `app.notify(...)` —`SECURITY
DEFINER`, sin `EXECUTE` para nadie— y escriben el aviso al lado del hecho, en el
mismo `COMMIT`. Si el hecho se deshace, el aviso también. La tabla sigue sin
política de `INSERT`, y la prueba `[68]` lo verifica intentando escribir en un
buzón ajeno; la condición *estructural* de que no exista tal política se
comprueba en el bloque de aserciones de la propia migración.

Tres detalles del diseño que no son adorno:

- **`app.notify` sale sin hacer nada si el destinatario es `auth.uid()`.** Nadie
  necesita que le avisen de lo que acaba de hacer, y un buzón lleno de ecos
  propios es un buzón que se deja de mirar (pruebas `[64]` y `[67]`).
- **Las menciones se comprueban contra `work_members` antes de avisar.** Un
  comentario puede mencionar un uuid cualquiera; el disparador solo notifica a
  quien es miembro activo del trabajo. Mencionar a un ajeno no le abre ninguna
  puerta ni le llega nada (prueba `[65]`). En el cliente, además, las menciones
  **se eligen de una lista**, no se escriben: `comments.mentions` guarda
  identificadores, no texto. Buscar «@Nombre» dentro del contenido falla en
  silencio con dos personas del mismo nombre, con un nombre con espacios y con
  cualquier errata, y el autor creería haber avisado a alguien que nunca recibió
  nada.
- **No hay disparador sobre `meeting_private_notes`, y es deliberado.** Avisar
  de que existe una nota privada revela justo lo que la nota privada existe para
  no revelar. La prueba `[70]` comprueba que escribir una nota de dirección
  genera **cero** notificaciones; es una de las pocas pruebas del proyecto cuya
  condición de éxito es que no ocurra nada.

Las notificaciones tampoco se consultan por *Realtime*. El recuento de no
leídas se pide una vez por minuto con una petición `head` que no devuelve filas.
Una suscripción por websocket y pestaña sería el primer límite del plan gratuito
en tocarse (`FREE_TIER.md`), a cambio de ganar segundos en un aviso que no es
urgente.

### 5.2.decies · El `alter default privileges` que no protegía nada

La migración `0007` termina así:

    alter default privileges in schema app revoke all on functions from public;
    alter default privileges in schema app revoke all on functions from anon;

Se lee como «y las funciones que se creen a partir de ahora, también quedan
cerradas». **No hace eso.** Comprobado contra PostgreSQL 16 en un contenedor
limpio: tras ejecutar esa sentencia, `pg_default_acl` no tiene ni una fila para
el esquema `app`, y una función creada después sigue siendo ejecutable por
`anon`, que es miembro de `PUBLIC`. La sentencia no da error ni aviso; no hace
nada.

Las tres funciones de disparador de la migración `0012`
(`assert_no_dependency_cycle`, `enforce_dependency_same_work`,
`set_milestone_met_at`) nacieron por tanto abiertas a `anon`.

**Lo encontró la prueba `[33]`**, que recorre `pg_proc` y exige que `anon` no
pueda ejecutar ninguna función del esquema. Es el segundo agujero de privilegios
que encuentra una prueba estructural y que la lectura del SQL no veía; el
primero fue §5.2.ter. El patrón se repite: los permisos son un estado
acumulado, no una línea de código, así que la única forma fiable de comprobarlos
es preguntarle a la base de datos cómo ha quedado, no leer lo que se le pidió.

La regla para las migraciones siguientes, escrita también en la cabecera de la
`0012`:

> Toda migración que cree funciones en `app` termina con
> `revoke all on all functions in schema app from public;` (y de `anon`), y
> concede después, una por una, solo las que hagan falta.

El `revoke` en bloque es inmediato y no toca lo concedido a `authenticated`, así
que no deshace nada de la `0007`. La `0012` añade además una aserción propia que
recorre el esquema entero y falla si quedara alguna función abierta: si la
próxima migración olvida el `revoke`, salta al aplicarla y no a las semanas.

### 5.2.undecies · `apply_template`: una comodidad que no podía ser un atajo

Aplicar una plantilla crea N tareas. Hacerlo con N inserciones desde el
navegador deja medio plan creado si la quinta falla, y obliga al cliente a
resolver la jerarquía interna de la plantilla descubriendo identificadores a
mitad de la secuencia (`template_tasks.parent_index` apunta al `order_index` del
padre **dentro de la plantilla**, no a un uuid que todavía no existe). De ahí
`app.apply_template(...)`: una llamada, una transacción, o el plan entero o
nada (prueba `[87]`).

Lo que importa aquí es lo que esa función **no** lleva: `security definer`. Es
la tentación obvia —«que la función se encargue»— y habría convertido una
comodidad en un agujero: cualquiera habría podido llenar de tareas el trabajo de
cualquiera. Sin `definer`, la función se ejecuta con los privilegios de quien
llama y las políticas de `tasks` siguen decidiendo; un estudiante que la invoque
sobre su propio trabajo es rechazado exactamente igual que si insertara a mano
(prueba `[85]`). Que no sea `definer` se comprueba en la aserción de la propia
migración, para que nadie se lo añada «para que funcione» sin que salte nada.

Hay una segunda función, `public.apply_template`, que solo reenvía a la
anterior. Existe porque PostgREST expone únicamente los esquemas configurados
—en Supabase, `public`, `graphql_public` y `storage`—, de modo que `app` no es
invocable desde el navegador, y eso es deliberado: ahí viven los ayudantes de
las políticas. La envoltura tampoco es `definer`, y la prueba `[89]` comprueba
las dos cosas que importan: que funciona y que el estudiante sigue sin poder
usarla. Todo lo que vive en `public` lo ve PostgREST, y por tanto también el rol
`anon`; de ahí que la migración revoque explícitamente y conceda solo a
`authenticated` (prueba `[88]`).

### 5.2.duodecies · Los ciclos «se validan en aplicación»

La migración `0002` creó `task_dependencies` con este comentario:

    check (task_id <> depends_on_task_id)   -- los ciclos se validan en aplicación

Impide que A dependa de A, y nada más. A→B→A pasaba sin problema. Y un ciclo en
este grafo no es un dato feo: es un dato que **cuelga a quien lo lea**. El
recorrido para ordenar el cronograma, para calcular qué tarea está esperando a
otra o para propagar una fecha entra en bucle infinito. Validarlo «en
aplicación» no vale, por la razón de siempre en este proyecto: la aplicación no
es el único cliente, y dos peticiones REST seguidas —o dos personas
planificando a la vez— crean el ciclo igual.

La `0012` lo valida con un CTE recursivo en un disparador, usando la cláusula
`CYCLE` del estándar, que deja de expandir un nodo en cuanto se repite. Esa
cláusula no es un adorno: sin ella, la comprobación de si existe un ciclo se
colgaría justo en el caso en que ya hubiera uno.

El mismo repaso descubrió un segundo hueco en la política: `taskdeps_write`
comprobaba el permiso sobre el trabajo de `task_id` y no miraba
`depends_on_task_id`, así que con dirigir un trabajo bastaba para colgar una
dependencia de una tarea de **otro** trabajo, posiblemente invisible para quien
la creaba. El cronograma mostraría un vínculo hacia una fila que RLS no deja
ver, y el estado «esperando» de una tarea dependería de algo que su equipo no
puede resolver. Se cierra por los dos lados, y son dos cosas distintas: la
política dice **quién** puede escribir (ahora exige permiso en ambos extremos) y
un disparador dice **qué es un dato válido** (los dos extremos, el mismo
trabajo). Por eso la administración, que pasa la política para dos trabajos
suyos, sigue sin poder cruzarlos (prueba `[79]`).

### 5.2.terdecies · La cuenta que nadie podía ver, ni quien la acababa de crear

`profiles_select` dice: «veo mi perfil, y veo los perfiles de quien comparte
organización conmigo». Es la invariante correcta y sigue intacta. Pero tenía una
consecuencia que no se había pensado.

Al crear un usuario a mano en Authentication → Users del panel de Supabase, el
disparador `on_auth_user_created` le crea su fila en `profiles` y nada más,
porque la pertenencia a la organización es un acto administrativo explícito y no
se deduce del registro (§6). Esa cuenta, por tanto, **no comparte organización
con nadie**, y no la ve nadie: ni el directorio de Personas, ni el
administrador que acaba de crearla. El único camino que quedaba era escribir a
mano en `organization_members` desde el panel de Supabase. La cola de
invitaciones cubre el camino previsto —invitar, y el alta se hace sola al
aceptar—, pero no este.

**Lo que no se hizo:** añadir a `profiles_select` un «...o soy administrador y
el perfil no tiene organización». Habría funcionado, y habría ensanchado la
lectura general de `profiles` para siempre y en todas las consultas de la
aplicación. Cualquier `select` de perfiles de cualquier pantalla empezaría a
poder devolver cuentas ajenas, y el día que alguien escriba un filtro de menos
no se notaría.

**Lo que se hizo:** una única función, `public.pending_accounts()`, que devuelve
exactamente las cuentas sin pertenencia activa y solo si quien pregunta
administra alguna organización. La comprobación va **dentro** de la función
porque es `security definer`: sin ella, el `grant` a `authenticated` dejaría la
lista de correos de las cuentas nuevas al alcance de cualquier usuario. A quien
no administra nada se le devuelve una lista vacía y no un error, porque un error
ya informa de que hay algo que no se puede ver.

La prueba `[97]` es la que da sentido a la decisión: comprueba que el
administrador, **por la vía normal**, sigue sin ver ese perfil. Si alguien
ensanchara la política en el futuro, esa prueba falla. La migración `0013`
añade además una aserción que comprueba que `profiles_select` sigue mencionando
`shares_organization`.

Autorizar la cuenta no necesitó ninguna política nueva: `org_members_write` ya
permitía a la administración escribir filas de su organización. Lo que faltaba
era poder **ver** a quién autorizar.

**Limitación conocida.** Si este despliegue alojara varias organizaciones
independientes, cualquier administrador vería las cuentas pendientes de todas,
porque una cuenta sin organización no tiene nada que la vincule a una. Hoy es un
solo grupo. La forma de acotarlo, si llega el caso, es cruzar con `invitations`
por correo; queda escrito en la cabecera de la migración para no tener que
volver a razonarlo.

### 5.2.quaterdecies · La primera información que se comparte a propósito entre trabajos

Hasta la migración `0014`, **todo** lo protegido pertenecía a un trabajo, y por
eso casi todas las políticas acababan en `app.accessible_work_ids()`. El
material de plantilla —el guion de la memoria, la rúbrica de evaluación, el
formato de portada— es lo primero que no pertenece a ninguno: es común a todos
los trabajos de un tipo y está escrito precisamente para que lo lean todos los
estudiantes de ese perfil.

Eso obliga a decir la frontera desde cero, y la respuesta es **la organización**:
`template_files` se lee como `templates` (cualquier miembro activo) y se escribe
como `templates` (solo la administración). Las pruebas `[102]` y `[103]` fijan
los dos extremos: un director no puede adjuntar material común, y un estudiante
sí puede leerlo. La prueba `[103]` es la que no es obvia: parece una fuga y es el
objetivo.

**El cubo tiene que decir lo mismo que la tabla.** `template-files` es privado y
sus cuatro políticas usan `app.can_access_template_object` /
`app.can_write_template_object`, que deducen la plantilla del primer segmento de
la ruta —igual que `work-documents` deduce el trabajo (§5.2 de la `0010`)—. Una
fila bien protegida que apunte a un objeto mal protegido no protege nada.

**Por qué no se copian los ficheros al aplicar la plantilla.** La tarea creada
guarda `tasks.template_task_id` y lee el material de la plantilla. Con copias,
corregir una rúbrica obligaría a repasar los trabajos en curso uno a uno y nadie
lo haría: cada estudiante leería una versión distinta sin saberlo. Además, el
plan gratuito da 1 GB de Storage y treinta copias del mismo PDF lo gastan sin
añadir nada. Lo que sí es propio de cada trabajo —el entregable del estudiante—
ya tenía su sitio desde la `0010`.

**El precio de esa decisión, escrito.** `on delete set null` en
`tasks.template_task_id` significa que borrar una tarea de plantilla **no falla**
y deja sin material a las tareas ya creadas desde ella, sin rastro. Es el mismo
peligro que borrar una línea de investigación en uso (prueba `[92]`) y se trata
igual: la base de datos lo permite, la prueba `[108]` lo documenta para que salte
si alguien cambia el comportamiento, y la interfaz avisa con el recuento de
adjuntos antes de borrar.

**Y una regla nueva que conviene recordar:** el material de plantilla no debe
contener datos de ninguna persona concreta. No es una recomendación de estilo:
es lo único que lo hace compartible con toda la organización sin contradecir el
§8. El aviso está en el formulario de subida, junto al límite de tamaño.

### 5.2.quindecies · El `revoke` por defecto de la `0006` sí funciona (y por qué, a diferencia del de funciones)

La prueba `[104]` dejó una lección que corrige a medias la de §5.2.decies. Allí se
documentó que `alter default privileges ... revoke all on functions from public`
**no hace nada**. Pero el `alter default privileges ... revoke all on tables from
anon` de la `0006` **sí** funciona: `template_files`, creada ocho migraciones
después, nace sin ningún privilegio para `anon`.

La diferencia no es el tipo de objeto, es **qué hay debajo cuando se quita la
concesión**. Comprobado en un PostgreSQL 16 limpio: el `grant` por defecto deja
una fila en `pg_default_acl`, y el `revoke` posterior **la borra** (vuelve a cero
filas, no guarda ninguna prohibición). Lo que queda es el comportamiento base de
PostgreSQL, y ahí está toda la diferencia:

- **Tablas**: el comportamiento base es «ningún privilegio para nadie». Quitar la
  concesión de Supabase deja la tabla cerrada, que es lo que se quería. Por eso
  `template_files` nace cerrada a `anon` sin tocar la `0006`.
- **Funciones**: el comportamiento base es `EXECUTE` **para `PUBLIC`**, concedido
  por PostgreSQL y no por Supabase. No hay ninguna fila de concesión que borrar,
  y una vez borrada la que hubiera, PUBLIC sigue ahí. De ahí que el `revoke` por
  defecto sobre funciones no cierre nada (§5.2.decies).

De ahí que las dos reglas convivan sin contradecirse: para tablas basta el
`revoke` por defecto de la `0006`; para funciones hace falta el `revoke` en
bloque inmediato al final de cada migración que cree alguna.

### 5.2.sexdecies · Un informe se imprime, y lo impreso circula

Los informes de la Fase 4 no añaden ni una política: se calculan sobre lo que RLS
ya devuelve. Pero son la primera pantalla pensada para salir de la aplicación —a
una impresora, a un PDF, a un correo— y eso obliga a dos decisiones que no son
de permisos sino de qué se pone en un papel.

**1. La ficha de seguimiento de un trabajo NO incluye notas privadas de reunión.**
La política `notes_select` ya se las niega a quien no debe verlas, así que esto no
corrige un agujero: se las niega también a quien SÍ puede leerlas. Un documento
hecho para circular no es sitio para lo que se escribió para no circular, y la
diferencia entre «leerlo en pantalla» y «llevarlo impreso a una comisión» es
precisamente la que la nota privada existe para mantener. El informe lleva las
actas compartidas, que el estudiante también ve, y lo dice en el pie del
apartado.

**2. Los informes no están reservados a la administración.** Habría sido lo
cómodo, y habría sido peor: un director no podría ver el seguimiento de los
trabajos que dirige. La ruta no lleva `RequireAdmin` porque no hace falta —las
cifras se calculan sobre las filas que RLS entrega—, de modo que cada cual ve un
panel de sus propios trabajos y la administración ve el del grupo. Lo que sí hace
la pantalla es **decirlo**: sin esa frase, un panel de indicadores se lee como un
total institucional, y una regla de permisos se convertiría en un error de dato.

**3. El CSV no exporta nada que no esté en la pantalla.** Sale de las mismas filas
ya cargadas, no de una consulta nueva y más ancha, que es la forma habitual de
que una exportación acabe conteniendo más de lo que la pantalla mostraba.

### 5.2.septdecies · Una columna que decide quién ve algo no la puede poner el cliente

`document_comments` existía desde la 0002 con dos claves ajenas INDEPENDIENTES:
`version_id` y `work_id`. Nada impedía una fila cuya versión perteneciera a un
trabajo y cuyo `work_id` dijera otro, y `work_id` no es un campo cualquiera: es
exactamente la columna por la que `doccomments_select` decide **quién ve el
comentario**. Un `work_id` descolocado es un comentario sobre la entrega de
alguien mostrado al grupo de personas equivocado.

**La solución no es validar, es derivar.** El disparador
`app.enforce_doc_comment_scope()` (migración `0015`) no comprueba que los dos
campos cuadren: sobrescribe `work_id` con el de la versión. Y como PostgreSQL
aplica el `WITH CHECK` de RLS **después** de los disparadores BEFORE, la política
acaba decidiendo sobre el trabajo de verdad. El efecto se ve en la prueba
`[112]`: quien manda la versión de un trabajo ajeno con el `work_id` del suyo no
obtiene un comentario mal colocado, obtiene un rechazo por no ser miembro del
trabajo que la versión delata.

Es una forma general que conviene recordar para lo que venga: **cuando una
columna determina la visibilidad de la fila y se puede deducir de otra, se
deduce en un disparador BEFORE y la política decide sobre el resultado.** Validar
y devolver un error es más débil, porque deja la puerta abierta a la siguiente
ruta de inserción que alguien añada sin acordarse de la comprobación.

Lo mismo valía para `documents.task_id` (0010) y para `template_files`
(0014), pero allí la columna cruzada no decidía la visibilidad —el `work_id` o
el `template_id` venían del propio objeto— y bastó con comprobar y fallar.

### 5.2.duodevicies · Compartir organización no es tener relación

`profiles_select` decía, desde la `0003`: «veo mi perfil y el de cualquiera que
comparta organización conmigo». Leída sobre el papel parece estrecha. En este
despliegue no lo era en absoluto: **la organización es el grupo entero**, así que
la política autorizaba a cualquiera con cuenta a leer el nombre, el correo, el
departamento y el puesto de las cuarenta personas del grupo. Un estudiante de
TFG cuya única relación real es su director tenía el padrón completo a una
petición de distancia, y no hacía falta ninguna pantalla para pedirlo: basta la
clave `anon` pública y una sesión válida.

El error de razonamiento es identificable y se repetirá en otros sitios:
**«pertenece a mi organización» se usó como sinónimo de «tiene relación
conmigo»**, y solo lo es en un despliegue con muchas organizaciones pequeñas.
Con una sola, ese predicado es `true` para todos.

La regla nueva (migración `0016`) tiene tres ramas y ninguna menciona la
organización salvo para administrarla:

1. mi propio perfil;
2. quien participa en alguno de los trabajos de `app.accessible_work_ids()`
   —los míos, y todos los de la organización si la administro—;
3. quien pertenece a una organización de la que soy `OWNER`/`ADMIN`.

**Por qué la rama 2 se define sobre los trabajos accesibles y no sobre «trabajos
donde soy miembro»:** `wm_select` ya permite leer las filas de `work_members` de
esos trabajos. Si `profiles` fuera más estrecho que `work_members`, las
pantallas no mostrarían menos información: mostrarían participantes **sin
nombre**, huecos que parecen un error de datos. Dos políticas que hablan del
mismo conjunto deben compartir la expresión que lo define, y ahora las dos dicen
`accessible_work_ids()`. La prueba `[123]` comprueba exactamente eso: ningún
participante legible sin perfil legible.

**Lo que NO se filtra, a propósito:** el `status` de la membresía de la otra
persona. Un director que dejó el trabajo el año pasado sigue siendo alguien con
quien se ha trabajado, y su nombre tiene que seguir resolviéndose en las actas,
los comentarios y las versiones que firmó (prueba `[128]`). Quien sí se filtra
por actividad es quien mira, dentro de `accessible_work_ids()`: a quien le dan
de baja de un trabajo, ese trabajo deja de darle acceso a nadie.

**Lo que esto rompía, y por qué la salida no es ensanchar la política.** Añadir
un participante exige elegir de una lista, y la lista salía de `profiles`: un
director que no administra el grupo dejaba de ver a los codirectores con los que
nunca ha coincidido. La tentación era devolverle el directorio completo a quien
tiene `can_manage_members`. En su lugar hay `public.find_person_by_email`, que
resuelve **un correo exacto**: igualdad, nunca `like`, con la cadena vacía y
`null` descartados, y solo contesta a quien puede añadir participantes en algún
trabajo (pruebas `[124]`–`[126]`). Hay que saber a quién se busca; no se puede
pasear la lista. Fuga conocida y asumida: quien puede añadir participantes puede
confirmar si una dirección concreta tiene cuenta. Es inevitable para poder
buscar, y es muchísimo menos que el padrón.

`app.shares_organization` sigue existiendo, pero ya **no** es la regla de
visibilidad de nadie: solo acota esa búsqueda al propio grupo.

### 5.2.undevicies · Una foto se ve exactamente como el nombre

Las fotos de perfil (`0017`) no traen una regla de visibilidad nueva: traen el
riesgo de tener **dos** reglas donde debe haber una. La fila de `profiles` la
protegía `profiles_select`; el fichero del cubo lo protege una política de
`storage.objects`. Si las dos expresan el mismo criterio con dos textos
distintos, el día que se afine una se olvidará la otra, y entonces proteger la
fila no protegerá nada: se vería la cara con la URL. Una foto es un dato
personal más revelador que un nombre.

Así que la `0017` extrae la regla de la `0016` a **una sola función**,
`app.can_see_profile(uuid)` —uno mismo, quien participa en un trabajo visible, y
los miembros de una organización que uno administre—, reescribe
`profiles_select` para llamarla y la usa también en la política del cubo. Mismo
criterio, un solo sitio donde cambiarlo. La prueba `[131]` no comprueba cada
frontera por separado: comprueba que **coinciden** —del compañero de trabajo se
ve nombre y foto; del ajeno, ninguna de las dos—, que es la invariante que
importa.

El resto son decisiones de alcance, todas probadas:

- **El cubo es privado.** Público en Supabase significa legible por internet sin
  sesión: serían las caras del grupo en una URL abierta e indexable. La
  migración lo comprueba y se niega a terminar si alguien lo pone en público
  desde el panel (`[129]`).
- **La ruta es `<user_id>/<fichero>` y el primer segmento es la llave**, como en
  los otros dos cubos. Si no es un uuid, `app.avatar_owner` devuelve nulo y se
  deniega: una ruta con formato desconocido no la ha generado esta aplicación
  (`[133]`).
- **Nadie le cambia la foto a nadie** (`[130]`). La administración **puede
  retirar** una foto inapropiada pero **no subir** una en nombre de otro
  (`[134]`): moderar es retirar, no suplantar. Es una asimetría deliberada y
  tiene su propia prueba porque es fácil conceder «todo» a quien administra sin
  pensar para qué lo necesita.
- **La URL firmada caduca, así que no se guarda.** `profiles.avatar_url` guarda
  la ruta en el cubo, no una URL; se firma al pintar, con vigencia de una hora y
  caché de cincuenta minutos para no entregar nunca una a punto de vencer.

### 5.2.vicies · «No puedes verlo» y «no existe» tienen que verse igual

La ficha de persona (`/personas/:id`) abre una dirección que acepta un
identificador cualquiera, y ahí aparece una tentación razonable: distinguir el
«no tienes acceso a esta persona» del «esa ficha no existe», porque son dos
situaciones distintas y el usuario agradece saber cuál le ha tocado. No se hace,
y conviene dejar escrito por qué: con mensajes distintos, la dirección se
convierte en un **comprobador de existencia de cuentas**. Se prueba un uuid y la
respuesta ya dice si hay alguien detrás. Para un despliegue de un grupo de
investigación eso no es catastrófico, pero es información que no hay ninguna
necesidad de regalar, y el precio de no darla es un mensaje algo más vago.

Por eso `peopleRepo.byId` usa `maybeSingle` y la pantalla trata `null` como un
único caso. **La pantalla no filtra nada**: no comprueba si quien mira tiene
relación con esa persona, porque `profiles_select` (§5.2.duodevicies) ya
devuelve 0 filas cuando no la tiene. Tampoco lleva guarda de ruta: una guarda en
TypeScript tendría que repetir el criterio de la política, y dos textos del
mismo criterio se separan en el primer cambio —es la lección de la `0017`
(§5.2.undevicies) aplicada al cliente.

Lo mismo vale para lo que la ficha **lista**: las relaciones académicas salen de
los trabajos que ve quien pregunta, no de todos los de esa persona. No hay nada
que ocultar ahí, pero el pie de la tarjeta lo dice en voz alta, porque una lista
corta que parece completa es peor que una lista corta que se declara parcial.

### 5.2.unvicies · Una ficha vacía que antes solo podía ser un error

La `0010` dejó escrito que un documento sin ninguna versión «no significa nada y
ensucia el listado», y el formulario de alta llega a **borrar la ficha** si falla
la subida del fichero, para no dejar una vacía. La `0019` le da a esa misma fila
un significado: «previsto en el plan, todavía sin entregar». Los documentos que
la plantilla da por previstos nacen así, a propósito.

No es una contradicción, pero sí un cambio que obliga a dos cosas:

- **Decirlo con palabras.** La ficha vacía lleva la insignia «pendiente de
  entregar». Sin ella, un documento en blanco sigue pareciendo un fallo de la
  aplicación, que es exactamente lo que era antes.
- **Dar la salida.** Hasta ahora no había forma de subir una versión a un
  documento existente —el alta creaba documento y v1 juntos, y ahí se acababa—,
  así que una ficha vacía habría sido un callejón. De paso queda arreglado algo
  que faltaba desde el principio: **no se podía subir una v2.**

Lo que NO cambia es quién puede hacer qué. La versión la inserta
`versions_insert`, que exige ser participante del trabajo y firmar con el propio
`author_id`; el estado de revisión sigue siendo cosa de quien valida
entregables. Y los documentos previstos los crea `app.apply_template`, que
**sigue sin ser `security definer`** (prueba `[138]`): pasan por `docs_insert`,
así que los crea quien podría crearlos a mano. La migración se niega a aplicarse
si alguien le pone `security definer` —y esa comprobación nació fallando contra
una función correcta, porque buscaba el texto «security definer» en el cuerpo de
la función, donde aparece en un comentario que explica justo que NO lo es; se
mira `pg_proc.prosecdef`, que es el dato y no su mención.

El contenido de la plantilla no es personal —nombres de entregables— y por eso
lo lee cualquier miembro de la organización, igual que el material de la `0014`:
saber qué hay que entregar no es un secreto. Escribirlo sigue siendo solo de la
administración (prueba `[136]`: un director de un trabajo **no** puede).

### 5.2.duovicies · Un formulario que edita permisos es un formulario que edita RLS

La `0020` abre a la administración dos catálogos que hasta entonces solo se podían cambiar con una
migración: los estados de los trabajos y los roles académicos. El motivo es prosaico —cambiar
«Director principal» por «Director» exigió la migración `0018`, o sea un portátil con Docker y un
despliegue para corregir una palabra— pero al abrirlos aparece algo que no es prosaico en absoluto.

`work_roles` tiene cuatro columnas que **no describen nada**: `can_manage_plan`,
`can_see_private_notes`, `can_validate_deliverables` y `can_manage_members`. Las lee
`app.has_work_capability`, que es a su vez lo que invocan las políticas de `tasks`, `milestones`,
`documents`, `meetings`, `document_comments` y `profiles`. **Son el modelo de permisos.** Un
interruptor en una pantalla de administración sería un interruptor que edita Row Level Security en
caliente: marcar «ve notas privadas» en el rol «Estudiante» publicaría, en ese mismo instante y en
todos los trabajos, lo que la dirección escribió creyéndolo privado. Y no habría aviso ni rastro,
porque no es un fallo: la siguiente consulta simplemente devolvería más filas.

Así que la frontera se trazó por lo que una columna **es**, no por lo que cuesta editarla:

| | Se puede cambiar | No se puede |
|---|---|---|
| `work_statuses` | nombre, color, orden, `is_terminal`, retirar, crear, borrar si nadie lo usa | el **`code`**: el cronograma colorea por código y el dominio casa por código, así que renombrarlo rompe pantallas **sin dar error** |
| `work_roles` | nombre, orden, retirar, crear (sin capacidades), borrar si nadie lo usa | las **capacidades** y la clasificación de un rol existente |

**Y la prohibición no está en el formulario.** No pintar los interruptores no protege de nada:
cualquiera con sesión puede llamar a PostgREST directamente, que es la misma razón por la que
`work-capabilities.ts` no protege nada en el cliente (§5.2.quater). Lo impiden dos *triggers* y la
política `roles_insert`, y lo comprueban las pruebas [143]–[149].

Un detalle del reparto entre política y *trigger* que vale para la próxima vez: «un rol nuevo nace
sin capacidades» **tiene** que ser una política y no un *trigger*, porque el catálogo inicial sí
crea los cuatro roles con las suyas. El propietario de la tabla no sufre RLS y quien entra por la
API nunca es el propietario: la política distingue esos dos casos y un *trigger* no. La primera
versión lo puso en un *trigger* y bloqueó el `seed`, es decir, habría roto toda instalación nueva.

Queda una limitación dicha en voz alta, en la migración y en la propia pantalla: estos dos
catálogos son **globales**, sin `organization_id`, a diferencia de `work_types` o `research_lines`.
Sus nombres los comparten todas las organizaciones. Hoy hay una sola —el grupo— y por eso es
aceptable que su administración los renombre; el día que haya una segunda, esto tiene que
convertirse en catálogos por organización.

### 5.2.tervicies · Con dos políticas permisivas, `USING` y `WITH CHECK` no se emparejan

La `0021` abre los dos últimos catálogos sin pantalla: los tipos de documento y el ciclo de vida
por tipo de trabajo. Los tipos de documento tienen dos clases de fila —las globales, del catálogo
inicial, y las de cada organización— y por eso llevan **dos** políticas de escritura: una para las
propias (todo) y otra para las globales (solo UPDATE, porque borrar una dejaría sin tipo, y sin
rastro de cuál era, los documentos de todas las organizaciones).

Y ahí apareció un error de razonamiento que conviene dejar escrito, porque es fácil de creer al
revés. En un UPDATE, PostgreSQL evalúa el `USING` sobre la fila **vieja** y el `WITH CHECK` sobre
la **nueva**. Con **una** política cuyas dos condiciones piden lo mismo, eso basta para que una fila
no pueda salirse de su propio ámbito: cambiar `organization_id` incumpliría una de las dos. Pero
con **varias** políticas permisivas, el motor combina con OR los `USING` entre sí y los `WITH CHECK`
entre sí, **por separado**. No empareja las dos condiciones de la misma política. De modo que un
tipo propio que pasa a global cumple el `USING` de `doctypes_write` (era propio) y el `WITH CHECK`
de `doctypes_update_global` (ahora es global), y el cambio pasa.

Lo descubrió la prueba [152], que fue escrita porque el comentario de la migración afirmaba —mal—
que no hacía falta un *trigger*. Ahora lo hay: `doctypes_org_inmutable`, que es lo único que de
verdad impide mover una fila de organización.

**La regla práctica**: si una tabla tiene más de una política permisiva de escritura, no se puede
razonar «el `USING` mira lo viejo y el `WITH CHECK` lo nuevo, luego la transición está cerrada».
Las transiciones entre ámbitos se cierran con un *trigger*, que sí ve `OLD` y `NEW` a la vez.

El otro catálogo, `work_type_statuses`, no necesita nada de esto: una fila suya no concede acceso a
nada, solo decide qué opciones salen en un desplegable. Y la regla del modelo —**un tipo sin filas
admite todos los estados activos**— hace que un error en esa pantalla sea reversible quitando las
filas, que es lo que comprueba la prueba [154].

### 5.2.quatervicies · Un `UPDATE` sin filas no es un error, y por eso se veía un código en pantalla

La `0022` nace de un aviso que un usuario leyó en su pantalla al editar un TFG:

```
Cannot coerce the result to a single JSON object [PGRST116]
The result contains 0 rows
```

Debajo no había ningún fallo de la interfaz. La política `work_types_write` de la `0003` exige
`organization_id is not null`, y los tipos precargados —TFG, TFM, TESIS, ACADEMIA— son **globales**:
`organization_id` nulo. El `UPDATE` salía, PostgreSQL le descartaba todas las filas y **no daba
error**, porque una política que no deja ver una fila para escribirla no provoca un fallo: provoca
que no se escriba. El cliente pedía la fila de vuelta (`.single()`) y recibía cero.

Esto es la misma clase de fallo silencioso que cerró la `0009` con las casillas de la lista de
comprobación, y conviene tenerlo escrito como regla: **un `UPDATE` que no afecta a ninguna fila es
indistinguible de uno que ha funcionado, salvo que alguien lo mire.** Con `.single()` se mira, pero
lo que se dice es un código de PostgREST; con `.maybeSingle()` se puede decir en castellano qué ha
pasado, que es lo que hace ahora `unwrapUpdated` en `catalogs.repo.ts` para los ocho catálogos, no
solo para el que falló.

Y la pantalla afirmaba dos cosas falsas, que es lo que hizo difícil el diagnóstico: el aviso del
diálogo decía «si lo editas, el cambio afecta a todas las organizaciones» —no se podía editar— y el
pie decía que esos datos «solo pueden editarse si se copian a tu organización», un camino que no
existía en ninguna parte del código. Una interfaz que explica una limitación que no es la real
cuesta más que una que no explica nada.

La decisión es la de la `0020` y la `0021`: la administración edita las filas globales, porque hoy
hay **una** organización. Solo `UPDATE`, nunca `DELETE` —un tipo global sin trabajos no lo protege
`on delete restrict`, y retirar es reversible mientras borrar no lo es—, y al abrir esa puerta se
cierran dos: la organización de un tipo y su **código**, los dos con el *trigger*
`work_types_inmutables`, por lo dicho en §5.2.tervicies. El código, además, porque el catálogo
inicial y la `0021` buscan `code = 'ACADEMIA'` y el `on conflict` del `seed` casa por código: un TFG
renombrado a mano haría que una reinstalación creara un segundo TFG sin avisar. La interfaz ya lo
trataba como inmutable; ahora lo trata la base de datos, que es donde las prohibiciones se cumplen.

Lo comprueban las pruebas [156]–[159], y `verify.sql` responde en su comprobación 13 si la política
y el *trigger* están en el proyecto real.

### 5.2.quatervicies.bis · Una comprobación que lee tablas y no es `security definer` falla ABIERTO

La `0023` impide que una organización se quede sin administradores. Hace falta porque el papel de
administrador solo lo puede conceder un administrador (`org_members_write` → `app.is_org_admin`):
si el último se degrada, se desactiva o borra su fila, no queda nadie —ni él— que pueda devolverlo,
y la única salida es un `UPDATE` a mano en el panel de Supabase. Es la misma trampa que el botón
«Retirar» de los tipos de trabajo, con la diferencia de que allí se pudo añadir la vuelta atrás y
aquí no: quien tendría que deshacerlo es justo el que se ha quedado sin permiso.

**No puede ser una política de RLS**, y eso merece quedar escrito: una política decide si una fila
se deja tocar mirando esa fila, mientras que esto es una condición sobre el CONJUNTO —cuántos
administradores quedan—, que solo se puede evaluar cuando el cambio ya está hecho. De ahí un
*trigger* `AFTER`. Y `AFTER` a propósito: un `BEFORE` tendría que simular el resultado, que es
donde se cuelan los errores. PostgreSQL además encola los `AFTER ... FOR EACH ROW` hasta el final
de la sentencia, así que un solo `UPDATE` que degrade a los dos administradores de golpe también
queda cazado.

**Y ahora la parte que de verdad hay que recordar.** La primera versión del *trigger* no era
`security definer`, copiando el estilo de los de la `0020` y la `0021`. Pero aquellos solo comparan
`OLD` y `NEW`, y este **lee la tabla para contar**: sin `security definer`, esa consulta pasa por
RLS con los permisos de quien hizo el cambio. El último administrador que se desactivaba a sí mismo
dejaba de ver su propia organización en ese mismo instante —`app.my_org_ids()` solo devuelve las
pertenencias activas—, así que la guarda «si la organización ya no existe, no hay nada que
proteger», puesta para no impedir el borrado de una organización, se cumplía por el motivo
equivocado y el *trigger* se apartaba.

Es decir: la comprobación se desactivaba sola exactamente en el caso que venía a impedir, y en
silencio. **Fallaba abierto.** Una comprobación de seguridad que se anula en el único caso que
importa es peor que no tenerla, porque ocupa su sitio y tranquiliza. Lo cazó la prueba [161], que
estaba escrita para el dato —¿sigue siendo administrador?— y no para la ausencia de excepción; con
una prueba que solo comprobara que «salta un error», este fallo habría pasado. La regla, entonces:
**un *trigger* que lee tablas para validar algo va con los privilegios del propietario**, como el
resto de `app.*`, y la propia migración comprueba `prosecdef` antes de terminar.

### 5.2.quinvicies · Una capacidad que la política ya daba y la interfaz no usaba

No todo lo que falta es un permiso que falta. La ficha del trabajo mostraba «Progreso académico ·
a juicio de la dirección» y «Fin real», los dos campos existen en la tabla desde la `0002`, y
`works_update` admite desde la `0003` a la administración **y** a los directores del trabajo
(`app.is_work_supervisor`). Lo único que faltaba era un sitio donde escribirlos: la dirección leía
su propio juicio sin poder emitirlo, y para poner la fecha real de fin había que hacer un `UPDATE`
en el panel de Supabase.

Por eso este cambio no lleva migración: la frontera ya estaba donde tenía que estar. Lo que sí
lleva son dos pruebas, `[164]` y `[165]`, que fijan la promesa de la que dependen los dos campos
nuevos de la ficha:

- `[164]` un director que **no** es administrador del grupo registra el progreso y el fin real, y
  puede volver a dejar el progreso «sin valorar» (`null`, que no es un 0 %). La prueba comprueba
  antes que ese director sea `MEMBER`: si fuese administrador pasaría por la otra rama de la
  política y no comprobaría nada de lo que dice comprobar.
- `[165]` el **estudiante** del trabajo no los puede tocar —y se comprueba el dato, no la ausencia
  de excepción, porque a un `UPDATE` sin permiso la política le descarta las filas y no falla
  (§5.2.quatervicies)—, y el rango 0–100 lo rechaza la base de datos aunque lo escriba quien tiene
  permiso.

Si alguien estrechara `works_update` a `is_org_admin`, los dos botones de la ficha dejarían de
guardar **sin decir nada**. Ahora eso sale en rojo en la suite.

Lo que **no** impone la base de datos, y se dice para que no se dé por supuesto: que el fin real no
sea anterior al inicio. El único `check` de fechas de `academic_works` es el del fin *previsto*. La
comprobación vive en el formulario y en la ficha, como el máximo de directores: no es una regla de
seguridad —quien puede escribir esa fecha puede escribir el trabajo entero—, es evitar un dato
absurdo escrito sin querer.

### 5.2.sexvicies · Quién manda en una columna, y lo que una columna no significa

La `0024` hace que el tablero de tareas de cada trabajo tenga las columnas que quiera quien lo
dirige: «Papers», «Estudios», «Enviado a revista». Tres decisiones de seguridad, y las tres se
pueden leer en la migración:

- **Las columnas son del TRABAJO, y por tanto de su dirección.** `board_columns.work_id` y
  `board_columns_write` con `app.can_manage_plan(work_id)`: la misma frase que los hitos y las
  fases de la `0003`. La primera versión de esta migración las puso por organización y las dejó en
  manos de la administración del grupo, que es una frontera equivocada: quien dirige una tesis no
  tiene por qué pedir permiso para renombrar una columna de su tablero, y la administración del
  grupo no tiene nada que decir sobre cómo se organiza ese trabajo. Lo que es peor, el error no se
  habría visto: a un `UPDATE` sin permiso la política le descarta las filas y **no da error**
  (§5.2.quatervicies), así que la dirección habría renombrado una columna, se habría quedado
  igual, y no habría ningún mensaje que explicara por qué. La prueba `[166]` la hace un director
  que **no** es administrador del grupo, que es la única sesión que distingue las dos cosas.
- **El *trigger* es `security definer`**, por lo de §5.2.quinvicies:
  `app.assert_task_board_column_same_work()` comprueba que la columna elegida sea del mismo
  trabajo que la tarea, y para eso tiene que leer `board_columns`. Con los privilegios de quien
  escribe, RLS le esconde la columna de otro trabajo —la que hay que rechazar—, el `select` no
  devuelve fila y la comprobación **se aparta sola**: fallaría abierta justo en el caso que viene a
  impedir, y la tarjeta acabaría en el tablero de otro trabajo. La migración comprueba `prosecdef`
  antes de terminar, y la prueba `[168]` lo intenta desde una sesión que **sí** puede escribir la
  tarea, que es la única que distingue el fallo.
- **Mover una tarjeta, y colocarla, se le permite a quien no planifica.**
  `app.enforce_task_update_scope()` ya dejaba pasar `status`; ahora deja pasar también
  `board_column_id` y `order_index`. Lo segundo es un cambio de criterio y conviene decir por qué:
  `order_index` estaba prohibido con el argumento de que ordenar el tablero es planificar, pero
  con un tablero que se arrastra, soltar una tarjeta **escribe una posición, siempre**. Permitir
  la columna y prohibir la posición deja el gesto fallando con «Solo puede actualizarse el estado
  de la tarea», que no le dice nada a quien acaba de arrastrar su propia tarea. Y el daño está
  acotado por RLS, no por el *trigger*: `tasks_update` solo le deja escribir las filas donde es
  responsable, así que mueve **sus** tarjetas y ninguna otra. Lo que sigue prohibido es lo que
  cambia el plan: título, descripción, responsable, prioridad, fechas, trabajo, tarea padre e
  hito. Prueba `[169]`, con las dos mitades.

Y una que no es de permisos pero vive de la misma honestidad: **una columna no significa nada**.
No hay ningún campo de significado, a propósito. La primera versión hacía que cada columna
declarase a qué estado correspondía y derivaba `tasks.status` de ella, y eso obligaba a elegir un
significado para cada nombre que se inventara —«¿y “Papers” qué es, en curso?»— para sostener algo
que ya estaba resuelto: el estado es un dato de la tarea, se ve y se cambia en su tarjeta, y es lo
que leen el progreso del trabajo, el cronograma, los bloqueos por dependencia y los informes.
Separadas, no hay nada que pueda mentir: renombrar una columna no cambia ningún cálculo, y mover
una tarjeta no cambia ningún estado. La prueba `[167]` fija las dos direcciones.

De paso, la marca de completado pasa a la base de datos (`sync_task_completed_at`): la escribía el
cliente al cambiar el estado desde el desplegable, y cualquier otra vía —la lista de comprobación,
el tablero, una petición a PostgREST— dejaba tareas `COMPLETADA` sin `completed_at`. No da ningún
error: simplemente faltan de todos los recuentos por fechas. Prueba `[170]`.

### 5.2.septvicies · Un icono que no se puede deshacer

El 8 de noviembre de 2026 un usuario borró una tarea sin querer y no pudo recuperarla. No era un
fallo de permisos: era exactamente lo que la aplicación hacía. El icono de papelera de la tarjeta
llamaba a `delete from tasks` —borrado real, en cascada sobre las subtareas, de un clic y sin
preguntar—, y no había de dónde recuperarla: `tasks` no tenía `deleted_at` y ningún *trigger*
registraba en `activity_logs` el contenido de lo borrado.

Y era una incoherencia dentro del propio modelo. Los trabajos se archivan desde la `0008`
(§5.2.quinquies), los documentos y los comentarios también. Lo más frágil del plan de trabajo
—una tarea, que se borra con un icono que está al lado de todos los demás— era lo único sin vuelta
atrás.

La `0025` lo convierte en archivado, y las dos decisiones que la sostienen son las de la `0008`,
aprendidas allí a base de que fallara:

- **La política de SELECT tiene que dejar ver lo archivado a quien archiva.** `tasks_select` pasa a
  ser `deleted_at is null or app.can_manage_plan(work_id)`. Sin eso no es que la papelera quede
  incompleta: PostgreSQL exige que la fila resultante de un `UPDATE` siga siendo visible para quien
  lo ejecuta, así que **archivar fallaría**; y si no fallara, la tarea quedaría invisible para todo
  el mundo, que es un borrado con otro nombre. Lo fija la prueba `[172]`, que después de archivar
  comprueba que quien archivó la sigue viendo.
- **La cascada es `security definer`.** `app.cascade_task_soft_delete()` archiva las subtareas de la
  tarea archivada y las devuelve al restaurarla. Con los privilegios de quien escribe, la política
  de `UPDATE` podría descartarle alguna fila —y un `UPDATE` con filas descartadas no da error—,
  dejando media lista de comprobación archivada y la otra media no, en silencio. La recursión
  termina sola: el `where` exige que la subtarea tenga un `deleted_at` distinto del que se le va a
  poner.

`deleted_at` entra además en la lista de campos que protege `app.enforce_task_update_scope`: quien
solo informa de lo suyo mueve su tarjeta y cambia su estado, pero no hace desaparecer una tarea del
plan. Prueba `[173]`, que comprueba el dato y no la ausencia de excepción, y que además verifica que
el estudiante **no ve** lo archivado, para que no le aparezcan tareas fantasma.

El borrado definitivo sigue existiendo (`tasks_delete`, para quien planifica, prueba `[174]`), pero
ahora es una segunda decisión que se toma mirando la papelera, con su confirmación. La diferencia no
es el aviso: es que lo que se pulsa sin leer sea reversible.

### 5.2.octovicies · Una lista escrita a mano que se reescribe en cada migración

El color de una tarea (`0026`) no tiene nada que proteger: no significa nada, no entra en ningún
cálculo y un tono desconocido pinta gris. Lo único que decide es **quién pinta**, y eso no se ve.

`tasks_update` deja al responsable de una tarea escribir su propia fila, así que lo que impide que
alguien repinte el plan no es una política: es que `color` figure en la lista de campos de
`app.enforce_task_update_scope()`. Una columna nueva **no está protegida por omisión**: está
protegida por estar escrita en esa lista.

(Con la `0030` el responsable sí pinta **la suya**, porque sale del disparador antes de llegar a esa
comparación. El campo sigue protegido para todos los demás, que es donde estaba el riesgo: el
límite se movió de «qué campo es» a «de quién es la tarea». La prueba `[175]` comprueba las dos
mitades.)

Y de ahí sale una regla para lo que venga: esa función **se reescribe entera** cada vez que una
migración la toca —`0003`, `0024`, `0025`, `0026`—, y perder un campo por el camino no da ningún
error, solo abre un permiso. Así que desde la `0026` cada migración que la reescriba comprueba al
terminar que siguen ahí los campos que protegía antes, y `supabase/verify.sql` (comprobación 18)
lo verifica en el proyecto real.

### 5.2.novodevicies · Un correo editable que no era el correo de nadie

La identidad de esta aplicación es el perfil (`profiles.id`): de él cuelgan las relaciones
académicas, las tareas, los comentarios, las actas y el registro de actividad. Quien pierde su
correo institucional tiene que poder cambiarlo **conservando ese perfil**; una cuenta nueva es otra
persona para la base de datos, y el trabajo de la anterior se queda a nombre de un perfil que ya no
usa nadie.

El cambio lo hace Supabase Auth, con su enlace de confirmación. Lo que la `0027` arregla son las dos
mitades que faltaban, y las dos son silenciosas:

- **El perfil no seguía a la cuenta.** `profiles.email` es la copia que lee la aplicación —el
  directorio, la ficha de la persona—, y nadie la actualizaba: la persona entraba con el correo
  nuevo y el grupo seguía viendo el viejo. Lo arregla un *trigger* `security definer` sobre
  `auth.users`, que vale para las dos vías: la persona desde «Mi perfil», o la administración desde
  el panel de Supabase cuando el enlace no llega.
- **El perfil podía desviarse, y eso era una suplantación barata.** `profiles_update_self` (`0003`)
  deja a cada cual escribir su propia fila **entera**, columna `email` incluida. Es decir que
  cualquiera podía poner en su perfil el correo de otra persona: seguiría entrando con el suyo, y en
  el directorio del grupo aparecería el ajeno. Ninguna política lo impedía, porque la política
  decide **qué filas**, no **qué columnas**. Ahora un `UPDATE` de `profiles.email` solo se admite si
  deja la fila diciendo lo que dice `auth.users`, que es la condición que cumple el *trigger*
  anterior y no cumple una petición a PostgREST. Prueba `[177]`, desde la sesión de quien sí puede
  escribir esa fila.

Las dos funciones son `security definer` porque leen o escriben fuera del alcance de
`authenticated`. En la segunda, además, de no serlo **fallaría cerrada**: el `select` sobre
`auth.users` no devolvería fila, el correo de la cuenta se leería como nulo y se rechazarían todos
los cambios, incluido el legítimo. Es menos grave que lo contrario, pero deja el cambio de correo
sin funcionar y sin motivo visible, que es la otra manera de que una pantalla no sirva para nada.

### 5.2.tricies · Conceder es la dirección peligrosa, y la papelera decidió por mí

La `0030` abre cuatro cosas al alumno **en su propio trabajo**: escribir su tarea entera y los
puntos de su lista de comprobación, convocar reuniones, poner hitos y escribir el contenido
académico. Las tres migraciones anteriores restringían; esta concede, y conceder no se nota.
Restringir de más produce una pantalla que no funciona y alguien se queja el mismo día; conceder de
más no da ningún error, no rompe nada y no se ve hasta que alguien ha cambiado lo que no debía. Por
eso de las cinco pruebas nuevas (`[181]`–`[185]`) **tres comprueban lo que NO se ha abierto**.

Tres cosas que esta migración dejó claras:

1. **El límite es el trabajo, no el rol.** `app.is_work_student(work)` recibe el trabajo y mira la
   pertenencia activa, con su `end_date`. Escrita como «¿tiene esta persona alguna función de
   estudiante?» habría dado a cualquier doctorando permisos en el trabajo de al lado, y no habría
   fallado nada en ninguna pantalla. Lo fijan `[74]` y `[185]`.

2. **Lista blanca para el contenido académico, y no lista negra.** `app.enforce_work_update_scope()`
   enumera las columnas **libres** —`description`, `objectives`, `hypothesis`, `methodology`,
   `keywords`— y compara el resto con `to_jsonb(new) - array[...]`. El disparador de las tareas hace
   lo contrario, enumera las protegidas, y por eso la `0026` tuvo que añadir una autocomprobación de
   que `color` seguía en la lista (§5.2.octovicies): ahí una columna nueva nace **desprotegida** y
   nadie se acuerda. Aquí nace protegida. `academic_works` tiene veinticinco columnas y crece, de
   modo que la diferencia no es de estilo. (`updated_at` va entre las libres porque lo escribe
   `academic_works_updated_at`, que es también `before update` y se ejecuta **antes** que este:
   PostgreSQL los ordena por nombre.)

3. **La papelera impidió el permiso que parecía más inocente.** El plan era que el responsable
   también **quitara** puntos de su lista: quitar no borra, archiva (§5.2.septvicies), y de la
   papelera vuelve. No funciona, y no por una decisión de diseño: `tasks_select` solo enseña lo
   archivado a quien tiene `can_manage_plan`, así que la fila resultante deja de ser visible para
   quien la escribe y PostgreSQL rechaza el `UPDATE` con «new row violates row-level security
   policy». Lo destapó la prueba `[45]`. Las salidas eran enseñarle una papelera que la `0025`
   decidió a propósito que fuera de quien planifica, o darle un borrado irreversible, que es peor.
   Así que **un punto se escribe y se corrige, y quitarlo es de quien planifica** — y para que eso
   sea vivible hubo que añadir lo que no existía: corregir el texto de un punto, que antes obligaba
   a quitarlo y escribirlo otra vez. Un permiso que la base de datos no puede dar sin romper otra
   garantía no es un permiso que falte: es una pantalla que hay que cambiar.

### 5.2.untricies · Una regla que era mas gruesa que el problema que tapaba

La `0029` congelaba `comments.work_id`: «de un comentario solo se puede cambiar el texto». Estaba
escrito para tapar un agujero concreto y real —el `using` de `comments_update` solo mira el autor,
no la pertenencia al trabajo, asi que el autor podia mudar su comentario al hilo de un trabajo del
que no es miembro y plantarles alli el comentario de un desconocido—.

Al llegar la `0031` resulto que esa regla tambien impedia lo unico que habia que permitir: que el
hilo de una tarea viajara con ella al mudarse de trabajo. Y ahi se ve que «no cambia nunca» no era
la regla, sino **una forma de cumplirla**, la mas gruesa. La regla de verdad es:

> un comentario esta en el trabajo de la cosa sobre la que se comenta.

Cierra exactamente el mismo agujero —el autor no se lo puede llevar a un trabajo cualquiera, porque
alli no esta la entidad— y ademas **cubre un caso que la version anterior no cubria**: un comentario
que nacio apuntando al trabajo equivocado se quedaba asi para siempre, porque la regla vieja solo
miraba los cambios. La nueva es mas estrecha, no mas ancha.

`app.trabajo_de_la_entidad` es `security definer` porque LEE OTRAS TABLAS para decidir. Sin eso la
comprobacion se haria con los permisos de quien edita, que puede no ver la tarea, y **fallaria
cerrada**: rechazaria una edicion legitima sin motivo visible (§5.2.quatervicies.bis).

### 5.2.duotricies · Una tarea no es una fila

Mover una tarea de trabajo parece `update tasks set work_id = ...`. No lo es, y esa es la leccion
de la `0031`. De una tarea cuelgan ocho cosas, y ninguna de ellas protesta si se queda atras:

| | |
|---|---|
| los puntos de su lista | son subtareas reales con su propio `work_id`: quedarian colgando de un padre de otro trabajo |
| su hilo de comentarios | `comments.work_id` esta desnormalizado para RLS: sin moverlo, la conversacion es invisible en los dos sitios |
| la columna del tablero | es de otro trabajo, y la `0024` lo rechaza |
| el hito | igual |
| las dependencias | `taskdeps_same_work` (`0012`) las rechaza, pero solo cuando alguien las toca |
| `documents.task_id` | la `0010` exige que documento y tarea sean del mismo trabajo, y su disparador **solo mira al escribir el documento**: una tarea que se muda rompe el invariante sin que nadie se entere |
| `meeting_agreements.task_id` | un acta de un trabajo no puede señalar una tarea de otro |
| el responsable | si no participa en el destino, la tarjeta queda a nombre de alguien que no puede abrirla |

Son nueve escrituras que tienen que ocurrir todas o ninguna, y eso es una transaccion: una politica
no las hace. De ahi que sea una funcion, y que al serlo `security definer` —se salta RLS— la
comprobacion de permisos de sus primeras lineas SEA la seguridad. Por eso `verify.sql` (22)
comprueba que ese texto siga ahi.

LA REGLA DE PERMISO necesitaba migracion y no pantalla: `tasks_update` admite la fila del origen por
el `using` si eres el RESPONSABLE, y el `with check` se contenta con `can_manage_plan` del destino.
Un doctorando que ademas tutele un TFG —combinacion corriente en un grupo— podia sacar su tarea de
un plan que no dirige. Lo fija la prueba `[187]`, cuya primera version estaba **mal planteada**:
usaba al investigador que es codirector del otro trabajo, o sea que si planificaba los dos. Fallo, y
lo que estaba mal era la prueba.

### 5.2.tertricies · Quien reparte los avisos no puede tener la llave maestra

La `0032` saca los avisos de la campana al movil y al ordenador, y eso obliga a que **algo de fuera
lea avisos de otras personas** para repartirlos. Firmar un «push» exige una clave privada (VAPID) y
cifrar el contenido para cada dispositivo: no se puede hacer desde el navegador —la clave acabaria
en el bundle, que es publico— ni desde un disparador de PostgreSQL, que no sabe firmar ECDSA. Lo
hace un workflow de GitHub Actions cada hora, como el `keepalive.yml`.

LA FORMA FACIL ERA LA CLAVE `service_role`, y este proyecto la tiene prohibida desde el primer dia
(`keepalive.yml`: «usa EXCLUSIVAMENTE la clave anon. Nunca service_role»). Con razon: esa clave se
salta RLS **entera**, de modo que una fuga no se queda en los avisos, se lleva el expediente
academico del grupo y los datos personales de todo el mundo. Y una clave que esta en los secretos de
un repositorio esta a una confusion de distancia de estar en un log.

ASI QUE EL CARTERO NO TIENE LLAVE MAESTRA: tiene un token que abre cuatro puertas estrechas.

| | |
|---|---|
| `avisos_por_enviar` | lo pendiente de las ultimas 72 h, sin leer, con el endpoint del dispositivo |
| `avisos_entregados` | marcar `pushed_at`, nada mas |
| `suscripcion_muerta` | borrar la suscripcion de un dispositivo que ya no existe (404/410) |
| `encolar_avisos` | pedir que se miren las fechas |

Del token se guarda **solo su `sha256`**, en `app.secretos`, igual que una contrasena: ni la
migracion ni quien la escribio lo conocen. Se genera con `select app.nuevo_token_del_cartero();` y
lo que devuelve se copia a los secretos de GitHub. Se revoca volviendo a ejecutar esa linea.

`app.secretos` vive en el esquema `app`, que **PostgREST no publica**, y ademas lleva RLS con **cero
politicas**, que es como se escribe «nadie, nunca». Las funciones de aqui arriba la leen porque son
`security definer` y corren como su propietario.

LO QUE HAY QUE TENER CLARO, Y NO ESCONDER: esas cuatro funciones viven en `public` y estan
concedidas al rol **`anon`**, porque el cartero llama con la clave anon, que es publica y va en el
bundle. O sea que la unica cosa entre un desconocido y el texto de los avisos pendientes es el
token. Por eso:

- son 244 bits aleatorios (dos `gen_random_uuid`), no se adivinan;
- la ventana es de 72 horas, asi que un token filtrado no abre el historico;
- `authenticated` **no** las puede ejecutar. Hay que revocarlo a mano, uno a uno: tanto Supabase
  como el arnes de pruebas fijan privilegios por omision que conceden todas las funciones nuevas de
  `public` a `anon` y a `authenticated`, y `revoke ... from public` quita el pseudo-rol PUBLIC
  **dejando intacta la concesion explicita**. Es la misma trampa de la §5.2.decies, por el otro lado;
- `verify.sql` (23) comprueba que las cuatro sigan conteniendo `es_el_cartero(p_token)`. Son
  `security definer`: si esa linea desapareciera, no fallaria nada, simplemente quedaria el buzon
  del grupo abierto a cualquiera con la clave publica. La prueba `[191]` lo intenta de verdad, con
  un token falso de la longitud correcta.

Y UNA DECISION DE PRODUCTO QUE TAMBIEN ES DE SEGURIDAD: la lista de dispositivos
(`push_subscriptions`) es de cada persona y **no tiene excepcion para la administracion de la
organizacion**. No hace falta para gestionar nada academico; dice donde esta cada uno y con que
trabaja; y quien pudiera escribir en ella podria hacer sonar el movil de otro con el texto que
quisiera. Lo fija la prueba `[190]`, que comprueba las tres cosas por separado —ver, escribir a
nombre de otro y borrar lo de otro—, porque un `delete` que RLS filtra **no da error**: devuelve
cero filas, que es la trampa de la §5.2.quatervicies.

TAMPOCO SE AVISA DE LO PRIVADO. La `0011` ya lo decia de las notas de direccion: avisar de que
existe una nota privada la filtra, porque el aviso revela que esta ahi. La `0032` no cambia esa
regla y no anade ningun disparador sobre `meeting_private_notes`.

### 5.2.quatertricies · Un alta no tiene disparador que la acote

La `0033` deja al alumno **apuntar tareas suyas** en su trabajo. Es una concesión pequeña en
pantalla y la más ancha de las que se han hecho hasta ahora en la base, por un motivo estructural:
en un `INSERT` **no hay fila anterior con la que comparar**, así que no hay disparador de alcance
que lo limite. `app.enforce_task_update_scope` es `before update`, y toda la doctrina de «una
política decide qué filas, un disparador decide qué columnas» se apoya en que exista una `old`. En
un alta, **la política es lo único que hay**, y por eso las cuatro condiciones del `with check` no
son cautelas de estilo:

| | |
|---|---|
| `app.is_work_student(work_id)` | su trabajo, no el de al lado |
| `assignee_id = app.uid()` | **suya**: apuntarle trabajo a otro es planificar |
| `parent_task_id is null` | de primer nivel: la lista de comprobación de un tercero no se toca |
| `deleted_at is null` | que no nazca en una papelera que no puede abrir |

La segunda es la que de verdad importa, y no es evidente. Sin ella, un alumno podía crear tareas
**a nombre de su director** —o sin responsable, que en un tablero compartido es lo mismo que
dejárselas a quien pase por allí—, y nada habría fallado: la tarjeta aparece en el plan como
cualquier otra. Lo mismo vale para la primera: una fila insertada con el `work_id` de otro trabajo
no da error en ninguna pantalla, se dibuja en el plan ajeno como si la hubiera escrito su director.
De las cuatro pruebas nuevas (`[196]`–`[199]`), **tres comprueban lo que no se ha abierto**, y la
`[197]` mira la fila y no el error, porque un `INSERT` rechazado y un `INSERT` que entra donde no
debe se parecen mucho cuando solo se lee el código de salida.

Y lo que **no** se concedió, por la misma razón que la §5.2.tricies: quitar la tarjeta. Archivar la
rechaza el disparador, y aunque no lo hiciera, `tasks_select` solo enseña lo archivado a quien
planifica, de modo que la fila dejaría de ser visible para quien la archiva y PostgreSQL mata el
`UPDATE`; borrar de verdad sigue pidiendo `can_manage_plan`. **Se apunta y se corrige; quitarlo es
del plan.** Es la segunda vez que la papelera decide un permiso, y la regla que deja escrita es la
misma: un permiso que la base no puede dar sin romper otra garantía no es un permiso que falte.

### 5.2.quintricies · Un permiso que no cabía en el papel administrativo

Crear un trabajo exigía `app.is_org_admin` (`works_insert`, `0003`). En un grupo real eso significa
que **una sola persona da de alta los trabajos de todo el mundo**, y la salida obvia —hacer
administradora a cada profesora— es la que no se puede tomar: quien administra ve **todos** los
trabajos del grupo, notas privadas de supervisión incluidas (§4). Repartir una carga de gestión no
puede costar la privacidad de las tutorías ajenas, así que el permiso tenía que existir **por
separado**: `organization_members.can_create_works`, apagado de serie y encendido una a una por la
administración. Lo descartado, y por qué: *cualquiera del grupo* mete a los alumnos en el reparto
—un TFG creándose su propio trabajo y dirigiéndolo—, y *quien ya dirija algo* deja a la recién
llegada sin poder empezar.

**Y abrir la política no habría bastado, habría sido peor.** Un trabajo no es una fila: es una fila
más su dirección. `works_select` solo enseña los trabajos de los que eres miembro y `wm_write` solo
deja añadir participantes a quien ya administra **ese** trabajo o tiene en él `can_manage_members`.
Con `works_insert` abierta a secas, la profesora insertaría el trabajo y acto seguido no podría
añadirse como directora, porque todavía no es miembro: el trabajo quedaría **invisible para quien
lo acaba de crear**, una fila huérfana que solo un administrador podría rescatar. De ahí
`app.crear_trabajo(...)`, que hace las dos inserciones o ninguna. La prueba `[201]` no comprueba que
la fila entre —eso es lo fácil— sino que **quien la creó la ve**.

Tres cosas que esa función tiene que vigilar por su cuenta, porque es `security definer` y dentro de
ella no hay RLS:

1. **La puerta va primero.** `app.puede_crear_trabajos(org)` es la primera línea; todo lo demás
   ocurre después. `works_insert` y `works_delete` siguen pidiendo administración, de modo que el
   camino directo no se ha ensanchado: defensa en profundidad.
2. **Quien crea, dirige** —salvo la administración—. Sin esa regla, cualquiera con la casilla podría
   crear un trabajo a nombre de un colega: se quedaría sin verlo y le habría adjudicado la dirección
   de un trabajo sin que el otro dijera nada (`[203]`).
3. **La dirección y el alumno, del grupo.** Sin comprobarlo se podría meter en un trabajo a
   cualquier cuenta de la base de datos (`[204]`).

Y la casilla no se la pone uno mismo: vive en `organization_members`, cuya escritura es solo de la
administración desde la `0003`. Lo fija `[202]`, que mira **la fila y no el error**, porque un
`UPDATE` que RLS filtra devuelve cero filas sin quejarse (§5.2.quatervicies).

### 5.2.sextricies · Dos columnas que llevaban años sin dueño

`tasks.milestone_id` existe desde la `0002` y `comments.parent_comment_id` desde la `0005`, y hasta
las `0035` y `0036` **no las escribía nadie**. El guarda `check:columnas` las cantaba en cada
ejecución, que es para lo que está. Al ponerlas en marcha apareció el mismo agujero en las dos, y
es un agujero que no se ve mirando el esquema:

**Una clave ajena no comprueba el trabajo.** `milestone_id references milestones(id)` admite el hito
de **cualquier** trabajo, y `parent_comment_id references comments(id)` el comentario de cualquier
hilo. La pantalla ofrece solo lo del trabajo que se está mirando, pero la pantalla no es la frontera:
una petición a PostgREST podía colgar una tarea del depósito de la tesis de otra persona, o una
respuesta del comentario de un trabajo ajeno. **Nada de eso da un error.** Lo que se ve después es
un hito con tareas que nadie de ese trabajo reconoce, o una respuesta que no se dibuja en ningún
sitio. Los dos casos se cierran con un disparador `before insert or update` —y tiene que ser un
disparador, porque una restricción `check` de tabla no puede consultar otra tabla— y las pruebas
`[205]` y `[207]` atacan **las dos puertas**: el alta y la edición. La segunda es la que se olvida:
la fila ya existe y solo se cambia una columna.

Dos decisiones que conviene dejar escritas:

1. **El hilo tiene dos niveles, y lo dice la base de datos.** De una respuesta no cuelga nada. No es
   una limitación de la pantalla que la base tolere: `app.enforce_comment_parent()` la rechaza. Y
   trae de regalo una garantía estructural —**una cadena de padres puede tener ciclos; con un solo
   nivel el ciclo no se puede ni escribir**, porque la raíz de una respuesta tiene el padre a nulo
   por definición—. Sin eso habría que vigilar los bucles al leer, que es el sitio donde un bucle se
   convierte en una pantalla colgada.
2. **Quién puede escribir estas columnas no lo cambia ninguna de las dos migraciones.** `milestone_id`
   sigue en la lista de columnas protegidas de `app.enforce_task_update_scope` (`0026`, `0030`) y una
   respuesta sigue necesitando `comments_insert`, o sea ser miembro del trabajo. Son migraciones de
   **integridad**, no de permisos, y mezclar las dos cosas en una habría sido la manera de colar un
   permiso sin discutirlo.

### 5.2.septtricies · Una asimetría que la pantalla no puede sostener

La dirección de un trabajo pidió ver **el último acceso de sus alumnos**, y con ello la primera
regla de este sistema que **no es simétrica**: el alumno no ve el de su dirección. Hasta la `0038`,
quien veía tu nombre veía tu foto y tu departamento, y la visibilidad era siempre mutua
(§5.2.duodevicies). Aquí no, y conviene dejar escrito por qué: la supervisión académica es una
relación desigual por definición —la dirección responde del seguimiento del trabajo y el alumno no
responde del de nadie—, y además las dos mitades no valen lo mismo. Saber si tu alumno se ha
asomado distingue «no ha hecho nada» de «no ha visto las tareas que le dejé», que son dos
conversaciones distintas; saber cuándo entró tu director no ayuda a hacer un TFG.

**Y una asimetría así no se puede sostener en la pantalla.** Si el dato viviera en `profiles`, el
alumno lo recibiría en la misma respuesta que el nombre de su director: RLS filtra **filas, no
columnas**, y `profiles_select` tiene que dejarle leer esa fila. Ocultar la columna en el
componente no es una frontera (ARCHITECTURE.md §2) y la respuesta de PostgREST se lee desde la
consola del navegador con la clave anon, que es pública. Por eso `profile_access` es una tabla
aparte: **es lo único que hace que la regla exista**. Es el mismo razonamiento que
`meeting_private_notes`, y la migración lo vigila: su autocomprobación falla si algún día aparece
una columna de acceso en `profiles`, y `verify.sql` (comprobación 28) lo repite sobre la base viva.

Tres decisiones más, por orden de lo que costaría equivocarse:

1. **La marca no la escribe el cliente, ni la suya.** La tabla **no tiene política de `insert`,
   `update` ni `delete`**; la única puerta es `public.registrar_acceso()`, `security definer` y
   **sin un solo parámetro**: lo único que puede escribir es «yo, ahora». Con una política de
   escritura por permisiva que fuese —`user_id = app.uid()`—, cualquiera con sesión podría fechar
   su propia visita donde le conviniera, y la marca dejaría de significar nada justo para la
   persona a la que se le mira. Es la regla de §5.2.septdecies, aplicada a una tabla entera. La
   prueba `[221]` ataca **las tres puertas**, y la de `update` es la que se olvida: sin política no
   da error, devuelve cero filas (§5.2.quatervicies).
2. **No sale de `auth.users.last_sign_in_at`, que era lo fácil.** La sesión del navegador se renueva
   sola con el token de refresco, y eso no es un inicio de sesión: esa columna se queda en el último
   día que alguien tecleó su contraseña. Quien entra cada mañana desde el mismo portátil tendría
   ahí una fecha de hace seis meses. Es el fallo de `is_archived` otra vez —una columna que no da
   ningún error y **contesta otra pregunta**— en su peor versión, porque la respuesta equivocada
   además acusa: «este alumno no entra desde junio» cuando entró ayer.
3. **Aquí sí se filtra por la actividad del otro**, al revés que en `profiles_select`. Allí no
   filtrarla es lo correcto, porque un nombre tiene que seguir resolviéndose en un acta de hace dos
   años; esto no es historial, es **información viva sobre una persona**, así que cuando el alumno
   deja de participar su director deja de ver cuándo entra (`[223]`), y un trabajo en la papelera
   tampoco autoriza nada.

Lo que **no** se guarda, y es parte del diseño: una sola fila por persona. Un historial de entradas
permitiría reconstruir a qué hora trabaja alguien y qué días no, y para dirigir un trabajo basta
con saber si se ha asomado. La pantalla lo dice con esas palabras, porque quien aparece en ella
tiene derecho a saber qué se sabe de él y quien la mira tiene que saber que su alumno no está
viendo lo mismo de vuelta.

En la interfaz hay un espejo de la política (`domain/people/ultimo-acceso.ts`), y no es decoración:
**«no puedo ver su acceso» y «no ha entrado nunca» llegan los dos como ausencia de fila**. Sin el
espejo, la tabla diría «Nunca ha entrado» de gente de la que no sabe nada, que es la acusación
falsa de la decisión 2 por otro camino. Por lo mismo, mientras la `0038` no esté aplicada el
repositorio devuelve `null` y **no se dibuja la columna**: una lista vacía habría pintado «Nunca ha
entrado» en todas las filas durante el rato que va del despliegue al pegado de la migración.

### 5.2.octotricies · Un fallo que no se puede arreglar después

Todas las secciones anteriores hablan de fallos que se arreglan: una política mal puesta se
corrige, una columna sin dueño se le asigna, un enlace roto se reescribe. La `0039` existe por una
clase distinta: **si el disparador de `work_history` no está, no pasa nada visible**. La aplicación
funciona igual, nadie ve un error, ninguna pantalla queda vacía — y dentro de tres años la serie
temporal no existe, porque el valor viejo se sobreescribió el día que alguien movió la fecha. No
hay recuperación posible, ni desde la copia de seguridad: lo que falta nunca llegó a escribirse.

De ahí que sea la comprobación **29** de `verify.sql` y no un comentario: es la única pieza de este
sistema cuyo fallo se paga con datos que no vuelven. Y por eso la prueba `[224]` mira **filas
escritas** y no ausencia de excepciones (el error de método del que avisa `supabase/tests/README.md`,
por cuarta vez en este proyecto).

Tres decisiones de seguridad, dos de ellas ya conocidas de la `0038`:

1. **`security definer` por necesidad, no por costumbre.** La tabla no tiene política de `insert`
   —la historia no la escribe nadie a mano, ni quien puede leerla (`[228]`)—, así que un disparador
   que corriese con los permisos de quien edita el trabajo chocaría contra esa ausencia y **haría
   fallar la edición entera**: nadie podría cambiar una fecha. Es el caso en el que las dos
   decisiones se sostienen la una a la otra, y conviene verlo junto para no «arreglar» ninguna de
   las dos por separado.
2. **El estado se guarda por su código.** `work_statuses` se renombra desde Administración → con el
   nombre guardado, la misma serie diría «Finalizado» en 2027 y «Cerrado» en 2029 como si fueran
   dos estados distintos, y nadie podría notarlo. El `code` es inmutable por *trigger* desde la
   `0020`. La prueba `[226]` renombra el catálogo y comprueba que el pasado no se reescribe.
3. **Solo la lee quien administra el grupo**, no la dirección del trabajo (`[229]`). Es la opción
   estrecha a propósito: ensanchar una política después es fácil; estrecharla cuando la gente ya
   cuenta con ella, no. La historia no lleva texto libre ni datos académicos, pero sí dice **quién**
   movió **qué** y **cuándo**, y eso, leído por el trabajo entero, alimenta discusiones que no
   ayudan a nadie a terminar una tesis.

Y una decisión que no es de seguridad pero se paga igual de cara: **no se purga**. El índice de
`activity_logs` lleva escrito «purga a 24 meses» desde la `0002`; si esa intención se cumpliera
aquí, se comería la primera promoción justo antes de poder estudiarla. Si algún día hace falta
recortar, que sea una decisión escrita y no el efecto secundario de un comentario heredado.

**Sobre el uso de estos datos.** Se recogen para gestión académica y son, de paso, lo que permitiría
estudiar en unos años cómo transcurren los trabajos del grupo. Eso es un **cambio de finalidad**: si
alguna vez salen de la plataforma para una publicación, salen seudonimizados y agregados, con el
visto bueno del comité de ética de la investigación de la UVa, y no antes. Con un grupo pequeño,
«el TFG dirigido por X en 2027» identifica a una persona aunque no lleve su nombre: por eso la
consulta §7.2 de `docs/EXPORTACION.md` ya sale sin títulos y sin nombres, y por eso no se ha añadido
ni un solo dato que solo sirva para el estudio.

### 5.2.novitricies · Dos columnas nuevas que nacen protegidas (y una que necesitó disparador)

La `0040` añade la calificación y el motivo de cierre, y es el primer cambio del proyecto que **no
escribe ni una política**. Vale la pena dejar escrito por qué, porque la conclusión no es «no hacía
falta pensarlo»: es que el trabajo ya estaba hecho y lo único nuevo era comprobarlo.

1. **El desenlace del trabajo no necesitó nada.** `closure_reason` y `closure_note` viven en
   `academic_works`, y ahí manda la lista blanca de `app.enforce_work_update_scope` (§5.2.tricies,
   punto 2): enumera las cinco columnas que un estudiante puede tocar y compara **todo lo demás**
   con `to_jsonb(new) - array[...]`. Una columna nueva nace fuera de la lista sin que nadie tenga
   que acordarse de añadirla. Eso es exactamente lo que prometía aquella decisión, y esta migración
   es la primera vez que se cobra la promesa. Por eso la prueba `[236]` la fija: una promesa sin
   prueba dura hasta la siguiente migración, y la autocomprobación de la `0040` falla si alguien
   mete `closure_reason` en esa lista.
2. **La calificación tampoco necesitó política.** Va en `work_members`, y `wm_write` solo deja
   escribir a quien administra el trabajo o tiene `can_manage_members`: **un estudiante no puede
   tocar ninguna fila de esa tabla**, así que no se puede poner nota (`[233]`). La nota se guarda en
   la fila de la persona y no en la cabecera del trabajo porque un trabajo puede tener dos
   estudiantes, y una sola nota en el trabajo sería falsa para uno de los dos.
3. **Lo que sí necesitó código es la regla que RLS no sabe expresar.** La clave ajena a `work_roles`
   admite cualquier función, de modo que se le podía poner un 9,5 al codirector sin que nada
   fallara, y lo que se vería después es una media de curso que mezcla a quien hace el trabajo con
   quien lo dirige. La regla cruza dos tablas y un `CHECK` de tabla no puede consultar otra, así que
   es un disparador — y vigila **las dos puertas**: el alta y la edición. La segunda es la que se
   olvida y la más probable: la fila ya tiene nota y alguien le cambia la función. `[234]` prueba
   las dos, y la autocomprobación de la migración **ejecuta** el caso en vez de mirar si el
   disparador existe, porque un disparador presente no demuestra que haga lo que dice su nombre.

Y una decisión que no es de permisos: **`closure_note` la lee también el estudiante**, como el resto
de la ficha. No se ha hecho una tabla aparte para esto —la asimetría de la `0038` existía porque el
dato era de la persona observada, no un juicio sobre su trabajo—, de modo que lo que no se le pueda
decir a la cara va en `meeting_private_notes` (§5.2.sexdecies) y el formulario lo avisa con esas
palabras antes de que alguien escriba nada.

### 5.2.quadragies · Una tabla que guarda promesas, no solo datos

`survey_responses` (`0041`) es la primera tabla de este proyecto cuyo contenido se recoge **bajo una
promesa explícita**: el formulario dice, antes de la primera pregunta, que la dirección del trabajo
no verá las respuestas, que se contesta una vez y no se puede corregir, y quién sí las lee. Eso
cambia lo que significa un fallo de permisos aquí. En el resto de la aplicación, una política floja
es un defecto que se corrige; en esta tabla, una política floja convierte lo recogido en **datos
obtenidos bajo una promesa falsa**, y eso no se arregla después apretando la política: lo recogido
ya está recogido. De ahí que las cuatro promesas tengan cada una su prueba (`[238]`–`[244]`) y que la
comprobación **31** de `verify.sql` vigile las dos que se pueden perder sin ruido.

1. **No hay política de `update` ni de `delete`. Para nadie.** Una encuesta que su autor puede
   retocar después de pensarlo mejor no es un dato, y una que la administración puede corregir no es
   una encuesta. La prueba `[240]` lo comprueba como hay que comprobarlo —mirando **el dato**, no la
   ausencia de excepción, porque un `UPDATE` sin política afecta a cero filas y no da error
   (§5.2.quatervicies)—. Se acepta a sabiendas lo que cuesta: una respuesta enviada por error se
   queda.
2. **La asimetría de la `0038`, otra vez y por el mismo motivo.** Quien dirige no ve la respuesta de
   su estudiante **ni que la haya contestado** (`[241]`), porque saber quién ha contestado ya es
   información sobre quién ha dicho algo. Es `app.is_admin_of_work`, no `is_work_supervisor`.
3. **El filtro de fecha que habría roto esto en silencio.** `app.puede_contestar_la_encuesta` **no**
   filtra por `end_date`, al revés que `app.puede_ver_el_acceso` de la `0038`. Allí se preguntaba por
   una supervisión en curso; aquí, por un trabajo que acabó, y la fecha de fin de la participación es
   justo la de quien lo terminó. Copiar aquel filtro —que es exactamente lo que haría cualquiera que
   viniese a «homogeneizar» las dos funciones— dejaría fuera precisamente a todos los que tienen algo
   que contar, y **no fallaría nada**: la encuesta sencillamente no le saldría a nadie, y la primera
   señal llegaría meses después en forma de una tasa de respuesta del 0 %. Por eso lo comprueba la
   propia migración y la comprobación 31 del panel, leyendo el cuerpo de la función.
4. **El consentimiento es una columna con `CHECK`, no una casilla de la pantalla.** `check
   (consentimiento)` significa que una fila sin consentimiento **no entra en la tabla**, aunque
   alguien llame a la API a mano. Una casilla que solo vive en el navegador es una cortesía.

**Y lo que esto NO resuelve**, escrito aquí porque tiene que estar escrito en alguna parte: quien
administra el grupo dirige además muchos de esos trabajos, de modo que para sus propios estudiantes
«lo lee la administración» significa, de hecho, «lo lee su director». Se asumió a conciencia —los
diez ítems del SUS preguntan por el sistema y no por las personas, y se contestan con la
calificación ya puesta— y la consecuencia es doble: el formulario **lo dice con esas palabras**,
porque quien contesta tiene derecho a saber quién lee, y cualquier publicación que use estos datos
tiene que declararlo en sus limitaciones. La alternativa que se descartó era guardar las respuestas
sin vínculo con el trabajo; se descartó porque entonces no se pueden cruzar con cómo transcurrió
(`0039`), que es la única razón por la que esto vale más que un formulario anónimo cualquiera. La
decisión es **irreversible en la práctica**: desligar cuarenta respuestas ya guardadas no las hace
anónimas.

## 6. Autenticación y alta de usuarios

- Supabase Auth, correo + contraseña, con `flowType: 'pkce'`.
- **Cambio del propio correo** (`0027`, y «Mi perfil»): `auth.updateUser({ email })` manda un enlace
  al correo nuevo y, con «Secure email change» —activado de serie—, otro al actual; hacen falta los
  dos y hasta entonces se entra con el de siempre. Gasta de la misma cuota de 2–4 correos por hora
  que las invitaciones, así que la vía alternativa es la de siempre: la administración lo cambia
  desde el panel de Supabase, y el perfil se entera igual porque el *trigger* es sobre
  `auth.users`. El perfil no cambia nunca de identificador, que es lo que conserva el historial.
- **Registro público deshabilitado.** El alta es siempre por invitación de un `ADMIN`.
- Un *trigger* `AFTER INSERT ON auth.users` crea la fila de `profiles`, pero **no** crea
  `organization_members`: sin esa fila, el usuario entra y no ve nada. La pertenencia es un acto
  administrativo explícito.
- Flujo de invitación: el `ADMIN` registra la invitación en la aplicación (tabla `invitations`) →
  la envía desde el panel de Supabase → la persona fija su contraseña → al crearse su perfil, el
  trigger `app.accept_invitation()` cierra la invitación y **la da de alta en la organización con
  la función prevista** → el `ADMIN` le asigna después sus relaciones académicas por trabajo.
- Quien se autentique **sin** invitación previa obtiene una cuenta sin organización: entra y no ve
  nada. Comprobado en la prueba 30 de `supabase/tests/`.
- **Correo: se usa el servicio integrado de Supabase** (decisión tomada, `FREE_TIER.md` §4). Son
  2–4 envíos por hora, compartidos entre invitación, recuperación de contraseña y enlace mágico.
  Implicaciones para la Fase 1:
  - La pantalla de invitaciones debe ser **una cola, no un formulario de envío masivo**: el
    administrador añade los 30 destinatarios, y la aplicación muestra enviadas / pendientes /
    fallidas, con reintento manual. Sin esto, el administrador creerá que ha invitado a 30 personas
    cuando solo han salido 3 correos.
  - El administrador necesita una vía alternativa: fijar contraseña temporal desde el panel de
    Supabase cuando un usuario no reciba el correo.
  - Migrar a SMTP institucional más adelante no requiere ningún cambio de código.
- Redirecciones a configurar en Supabase Auth (*Site URL* y *Redirect URLs*):
  `https://jgompil.github.io/ThesisManager/`, `https://jgompil.github.io/ThesisManager/*`
  y `http://localhost:5173/*` para desarrollo.

## 7. Gestión de secretos

| Secreto | Dónde vive | Dónde NO vive |
|---|---|---|
`VITE_SUPABASE_URL` | GitHub Variables + `.env.local` | — (no es secreto) |
`VITE_SUPABASE_ANON_KEY` | GitHub Secrets + `.env.local` | Es pública por diseño; aparece en el *bundle* |
`service_role` key | **En ningún sitio del proyecto** | Repositorio, frontend, workflows, Actions |
`AVISOS_TOKEN` | GitHub Secrets; su `sha256` en `app.secretos` | Repositorio, frontend. Abre cuatro funciones y 72 h, nada más (§5.2.tertricies) |
`VAPID_PRIVATE_KEY` | GitHub Secrets | Repositorio, frontend. Con ella se firman los avisos de este sitio |
`VAPID_PUBLIC_KEY` | GitHub Secrets + el *bundle* | — (es pública por diseño, como la clave anon) |
SMTP institucional | Panel de Supabase | Repositorio |
Clave de IA (Fase 6) | *Secrets* de Supabase Edge Functions | Repositorio, frontend |

`.env.local` está en `.gitignore`. El workflow de despliegue ejecuta
`./scripts/check-no-secrets.sh dist` y **aborta el despliegue** si encuentra una credencial
privilegiada. La comprobación **decodifica** los JWT presentes en `dist/` y rechaza cualquiera con
rol `service_role`, `supabase_admin` o `postgres`, además de buscar claves `sb_secret_<valor>` y
referencias a `SUPABASE_SERVICE_ROLE`.

Dos detalles que un simple `grep` no resuelve, y que están documentados en el propio script:

- La librería `@supabase/supabase-js` contiene las cadenas `"sb_secret_"` y `"sb_publishable_"` en
  su código de detección de formato de clave: buscar el prefijo suelto da **falso positivo** y
  bloquearía todos los despliegues.
- El rol de un JWT no es legible sin decodificar el payload: buscar el base64 de
  `"role":"service_role"` da **falso negativo**, porque la codificación depende del
  desplazamiento del fragmento dentro del payload.

## 8. RGPD y datos personales

- **Minimización de lo almacenado**: nombre, apellidos, correo institucional, departamento,
  grupo y, si cada cual quiere, su ORCID y su LinkedIn —dos perfiles que esa persona ya ha hecho
  públicos por su cuenta, y que escribe ella—. Nada más. Sin DNI, sin teléfono, sin dirección, sin fecha de nacimiento, sin expediente
  académico oficial.
- **Minimización de lo accesible**, que es distinto y se olvidó al principio: guardar poco no
  sirve de nada si todo el mundo lo ve todo. Desde la `0016` (§5.2.duodevicies) nadie accede a los
  datos de contacto de quien no tiene relación académica con él; la lista completa de correos del
  grupo solo la obtiene la administración.
- **Prohibido** cualquier dato clínico o identificativo de pacientes, incluso en descripciones de
  trabajos, objetivos o actas. Advertencia visible en los formularios de texto libre.
- Datos alojados en la infraestructura de Supabase: **elegir región UE** al crear el proyecto
  (Fráncfort o Irlanda) para no transferir datos fuera del EEE.
- Base jurídica: interés legítimo en la gestión académica del grupo. Conviene informar a los
  estudiantes de que sus datos de seguimiento se gestionan en esta plataforma.
- Derechos: `profiles` permite rectificación; la supresión se resuelve anonimizando `profiles`
  (nombre y correo) y conservando las relaciones académicas, que son registro académico legítimo.
- **El repositorio público no contendrá jamás datos reales**: ni *seeds*, ni volcados, ni capturas,
  ni artefactos de Actions (en un repositorio público los artefactos son descargables por cualquiera).
- `activity_logs` registra actor, acción y entidad para trazabilidad; se purga a los 24 meses.

## 9. Pruebas de seguridad obligatorias antes de cerrar la Fase 1

Cada una debe ejecutarse **contra la base de datos** con el JWT del usuario correspondiente, no
desde la interfaz.

> **Ya verificadas.** Las migraciones de `supabase/migrations/` se han aplicado a un
> PostgreSQL 16 real y se ejecutan **180 pruebas** de seguridad, todas correctas:
> `./scripts/test-rls.sh` (detalle en `supabase/tests/README.md`). Cubren los puntos 1–6, 12 y 13
> de la lista siguiente. Los puntos 7, 10 y 11 dependen del frontend y del despliegue, y los 8 y 9
> del proyecto real de Supabase; se validan en la Fase 1.
>
> Esa suite encontró y corrigió **dos** fallos reales. El primero, la política de `SELECT` de `academic_works`
> rechazaba el `INSERT ... RETURNING` de un administrador, porque `app.accessible_work_ids()` es
> `STABLE` y no ve la fila recién insertada. Dado que `supabase-js` usa `RETURNING` por defecto en
> `.insert().select()`, el fallo habría aparecido en el primer formulario de creación de trabajos
> de la Fase 1.
>
> El segundo apareció ya en producción y la suite **no** lo detectó: el `EXECUTE` que faltaba en
> `app.has_work_capability` (§5.2.ter). Las cuatro razones por las que se escapó, y lo que se ha
> cambiado para que no vuelva a pasar, están documentadas allí. El recuento subió de 31 a 149
> pruebas y el runner ahora falla de verdad cuando algo va mal, que antes no lo hacía.


1. Un usuario es estudiante de un trabajo y supervisor de otro: ambas cosas funcionan.
2. Un supervisor ve N trabajos y exactamente N.
3. Un estudiante que consulta `academic_works` sin filtros recibe **solo** su trabajo.
4. Un codirector que pide por `id` un trabajo ajeno recibe 0 filas (no un 403: 0 filas).
5. Un estudiante que consulta `meeting_private_notes` de su propio trabajo recibe 0 filas.
6. Cambiar un rol en el trabajo A no altera ningún permiso en el trabajo B.
7. La sesión sobrevive a cerrar y volver a abrir el navegador.
8. Los datos persisten tras reiniciar / reactivar el proyecto de Supabase.
9. El workflow de mantenimiento consulta `keepalive` correctamente.
10. El frontend se despliega y carga en GitHub Pages con rutas profundas.
11. `grep -rE '(service_role|sb_secret_|SUPABASE_SERVICE)' dist/` no devuelve nada.
12. Con solo la clave `anon` y sin sesión, `GET /rest/v1/academic_works` devuelve 0 filas.
13. Un estudiante que intenta `UPDATE` de `due_date` en su propia tarea es rechazado por el *trigger*.
