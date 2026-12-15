# EXPORTACIÓN — consultas con los catálogos ya resueltos

Las tablas guardan identificadores: `work_type_id`, `status_id`, `work_role_id`. Exportar una
tabla en crudo desde el *Table Editor* de Supabase produce un CSV lleno de UUID que no sirve para
entregar nada a nadie. Aquí están las consultas con los `JOIN` hechos, pensadas para pegar en el
**SQL Editor** de Supabase y descargar el resultado, o para volcarlas a CSV desde `psql`.

Las tres vías de exportación, y para qué sirve cada una:

| Vía | Qué da | Cuándo |
|---|---|---|
**Informes → CSV** (en la aplicación) | Una fila por trabajo, con las dos cifras de progreso | El día a día, y para una comisión |
**Administración → Copia de los datos académicos** | JSON con todo lo legible, para reconstruir | Antes de un cambio gordo; al cerrar un curso |
**Estas consultas** | Lo que haga falta, con los nombres en claro | Una entrega concreta: el historial de alguien, un listado para la secretaría |

> **Ninguna de las tres incluye `meeting_private_notes`**, y es deliberado: ver `SECURITY.md`
> §5.2.sexdecies. Si alguna vez hiciera falta exportarlas, es una decisión consciente de quien
> administra, no el comportamiento por omisión de una consulta copiada de aquí.

> **Protección de datos.** Todo lo de abajo contiene datos personales. Destino: unidad
> institucional de la UVa o disco cifrado; nunca un servicio personal ni el repositorio.
> `SECURITY.md` §8.

## 1. Todos los trabajos, con catálogos y personas en claro

```sql
select
  w.title                                as "Título",
  wt.name                                as "Tipo",
  ws.name                                as "Estado",
  ay.code                                as "Curso",
  p.name                                 as "Titulación",
  rl.name                                as "Línea de investigación",
  w.start_date                           as "Inicio",
  w.expected_end_date                    as "Fin previsto",
  w.actual_end_date                      as "Fin real",
  w.defense_date                         as "Defensa",
  w.progress_override                    as "Progreso académico (%)",
  (select string_agg(pr.full_name, ' / ' order by pr.full_name)
     from work_members m
     join work_roles r  on r.id = m.work_role_id
     join profiles  pr  on pr.id = m.user_id
    where m.work_id = w.id and m.status = 'ACTIVE' and r.is_student)      as "Estudiante(s)",
  (select pr.full_name
     from work_members m
     join work_roles r  on r.id = m.work_role_id
     join profiles  pr  on pr.id = m.user_id
    where m.work_id = w.id and m.status = 'ACTIVE' and r.is_supervisory
    order by m.is_primary desc, m.created_at
    limit 1)                                                             as "Dirección principal",
  (select count(*) from tasks t
    where t.work_id = w.id and t.parent_task_id is null)                  as "Tareas",
  (select count(*) from tasks t
    where t.work_id = w.id and t.parent_task_id is null
      and t.status = 'COMPLETADA')                                        as "Tareas completadas"
from academic_works w
join work_types     wt on wt.id = w.work_type_id
join work_statuses  ws on ws.id = w.status_id
left join academic_years ay on ay.id = w.academic_year_id
left join programs       p  on p.id  = w.program_id
left join research_lines rl on rl.id = w.research_line_id
where w.deleted_at is null
order by ay.code desc nulls last, wt.display_order, w.title;
```

**Las subtareas no se cuentan** (`parent_task_id is null`): son los puntos de las listas de
comprobación, y contarlas haría que una tarea con diez puntos pesara diez veces más que una sin
lista. Es la misma regla que aplica la aplicación.

## 2. Historial de una persona

Para entregarle a alguien su propio expediente de seguimiento, o para un informe de tutoría.

```sql
select
  w.title            as "Trabajo",
  wt.short_name      as "Tipo",
  r.name             as "Su función",
  ws.name            as "Estado",
  ay.code            as "Curso",
  w.start_date       as "Inicio",
  w.expected_end_date as "Fin previsto",
  w.defense_date     as "Defensa"
from work_members m
join profiles       pr on pr.id = m.user_id
join work_roles     r  on r.id  = m.work_role_id
join academic_works w  on w.id  = m.work_id
join work_types     wt on wt.id = w.work_type_id
join work_statuses  ws on ws.id = w.status_id
left join academic_years ay on ay.id = w.academic_year_id
where pr.email = 'persona@uva.es'      -- ← cambiar
  and w.deleted_at is null
order by w.start_date desc nulls last;
```

Sale **una fila por función**: quien dirige un TFG y es doctorando de su propia tesis aparece dos
veces, con funciones distintas. No es un duplicado, es el diseño de roles no excluyentes.

## 3. Plan de trabajo de un trabajo

```sql
select
  case when t.parent_task_id is null then t.title else '  ↳ ' || t.title end as "Tarea",
  t.status      as "Estado",
  t.priority    as "Prioridad",
  pr.full_name  as "Responsable",
  t.start_date  as "Inicio",
  t.due_date    as "Fecha límite",
  t.completed_at as "Completada"
from tasks t
left join profiles pr on pr.id = t.assignee_id
where t.work_id = '00000000-0000-0000-0000-000000000000'   -- ← cambiar
order by coalesce(t.parent_task_id, t.id), t.parent_task_id nulls first, t.order_index;
```

## 4. Entregas y su estado de revisión

```sql
select
  w.title            as "Trabajo",
  d.name             as "Documento",
  dt.name            as "Tipo de documento",
  v.version_label    as "Versión",
  v.review_status    as "Estado de revisión",
  autor.full_name    as "Entregado por",
  v.submitted_at     as "Entregado el",
  revisor.full_name  as "Revisado por",
  v.reviewed_at      as "Revisado el",
  (v.storage_path is not null) as "Fichero alojado aquí",
  (select count(*) from document_comments c where c.version_id = v.id) as "Comentarios"
from document_versions v
join documents       d  on d.id = v.document_id
join academic_works  w  on w.id = v.work_id
left join document_types dt     on dt.id = d.document_type_id
left join profiles       autor  on autor.id = v.author_id
left join profiles       revisor on revisor.id = v.reviewer_id
where d.deleted_at is null and w.deleted_at is null
order by w.title, d.name, v.submitted_at desc;
```

## 5. Reuniones y acuerdos (sin notas privadas)

```sql
select
  w.title           as "Trabajo",
  mt.title          as "Reunión",
  mt.scheduled_at   as "Fecha",
  mt.modality       as "Modalidad",
  mt.summary        as "Acta compartida",
  (select count(*) from meeting_participants mp where mp.meeting_id = mt.id) as "Asistentes",
  (select string_agg(a.description, ' · ' order by a.order_index)
     from meeting_agreements a where a.meeting_id = mt.id)                   as "Acuerdos"
from meetings mt
join academic_works w on w.id = mt.work_id
where w.deleted_at is null
order by mt.scheduled_at desc;
```

`summary` es el **acta compartida**, la que ve también el estudiante. Las notas privadas viven en
otra tabla y esta consulta no las toca.

## 6. Carga de dirección por persona y curso

```sql
select
  pr.full_name  as "Director/a",
  ay.code       as "Curso",
  wt.short_name as "Tipo",
  count(*)      as "Trabajos",
  count(*) filter (where not ws.is_terminal) as "En curso"
from work_members m
join work_roles     r  on r.id  = m.work_role_id and r.is_supervisory
join profiles       pr on pr.id = m.user_id
join academic_works w  on w.id  = m.work_id
join work_types     wt on wt.id = w.work_type_id
join work_statuses  ws on ws.id = w.status_id
left join academic_years ay on ay.id = w.academic_year_id
where m.status = 'ACTIVE' and w.deleted_at is null
group by pr.full_name, ay.code, wt.short_name
order by pr.full_name, ay.code desc nulls last;
```

## 7. Cómo transcurren los trabajos (serie temporal, `0039`)

`work_history` guarda **un cambio por fila**: estado, fechas previstas, progreso y cierre, con la
fecha en que se cambió y quién lo hizo. Es lo que permite responder «¿cuánto se retrasan de media
los TFM?» o «¿cuánto tiempo pasan en revisión?», que con las columnas del trabajo no se puede
contestar, porque guardan el valor de hoy. **Solo la lee quien administra el grupo.**

> Estas dos consultas son para **estudio y seguimiento interno**. Si alguna vez salen de la
> plataforma para una publicación, salen seudonimizadas (la segunda ya lo está) y agregadas: con un
> grupo pequeño, «el TFG dirigido por X en 2027» identifica a una persona aunque no lleve su nombre.
> Ver `SECURITY.md` §8.

**7.1. Cuánto se mueve el fin previsto, trabajo a trabajo**

```sql
select
  w.title                                   as "Título",
  wt.short_name                             as "Tipo",
  ay.code                                   as "Curso",
  min(h.old_value::date)                    as "Primer fin previsto",
  max(h.new_value::date)                    as "Último fin previsto",
  count(*)                                  as "Veces que se movió",
  max(h.new_value::date) - min(h.old_value::date) as "Días de desplazamiento"
from work_history h
join academic_works w  on w.id  = h.work_id
join work_types     wt on wt.id = w.work_type_id
left join academic_years ay on ay.id = w.academic_year_id
where h.field = 'expected_end_date'
  and h.old_value is not null
group by w.id, w.title, wt.short_name, ay.code
order by "Días de desplazamiento" desc nulls last;
```

**7.2. Cuánto dura cada estado (seudonimizada, sin títulos ni nombres)**

El trabajo sale como un identificador corto y estable, no como su título: un título lleva el nombre
del tema y, con él, el de la persona. `lead(...)` empareja cada cambio con el siguiente, así que la
última fila de cada trabajo —el estado en el que está ahora— tiene duración nula a propósito.

```sql
select
  left(md5(h.work_id::text), 8) as "Trabajo",
  wt.short_name                 as "Tipo",
  h.new_value                   as "Estado",
  h.changed_at::date            as "Desde",
  (lead(h.changed_at) over (partition by h.work_id order by h.changed_at))::date as "Hasta",
  (lead(h.changed_at) over (partition by h.work_id order by h.changed_at))::date
    - h.changed_at::date        as "Días en ese estado"
from work_history h
join academic_works w  on w.id  = h.work_id
join work_types     wt on wt.id = w.work_type_id
where h.field = 'status'
order by "Trabajo", "Desde";
```

## 8. Cómo acabaron y con qué nota (`0040`)

La calificación vive en `work_members` y no en el trabajo, porque es de la persona: un trabajo con
dos estudiantes tiene dos notas. El motivo de cierre sí es del trabajo, y es una lista cerrada de
ocho valores para que se pueda agrupar: `DEFENDIDO`, `ENTREGADO`, `NO_PRESENTADO`, `ABANDONO`,
`CAMBIO_DE_TEMA`, `CAMBIO_DE_DIRECCION`, `BAJA_ACADEMICA` y `OTRO`.

> Lo mismo que en §7, y aquí con más motivo: una nota es un dato personal de los que no se discuten.
> Dentro de la plataforma la ven quienes participan en el trabajo; **fuera de ella, solo agregada**.
> La 8.1 lleva nombres porque es para un acta o una comisión; la 8.2 no lleva ninguno porque es la
> que se mira para contar.

**8.1. Las notas de un curso, con nombre (uso interno: actas, comisión)**

```sql
select
  ay.code                     as "Curso",
  wt.short_name               as "Tipo",
  w.title                     as "Título",
  p.full_name                 as "Estudiante",
  wm.grade                    as "Nota",
  case wm.grade_distinction
    when 'MATRICULA_HONOR' then 'Matrícula de honor'
    when 'CUM_LAUDE'       then 'Cum laude'
  end                         as "Mención",
  ws.name                     as "Estado",
  w.closure_reason            as "Desenlace",
  w.defense_date              as "Defensa"
from work_members wm
join work_roles     r  on r.id  = wm.work_role_id and r.is_student
join academic_works w  on w.id  = wm.work_id
join profiles       p  on p.id  = wm.user_id
join work_types     wt on wt.id = w.work_type_id
left join work_statuses  ws on ws.id = w.status_id
left join academic_years ay on ay.id = w.academic_year_id
where w.deleted_at is null
order by ay.code desc, wt.short_name, wm.grade desc nulls last;
```

**8.2. Desenlace y nota media por tipo y curso (agregada, sin nombres)**

Las dos cifras juntas, que es como hay que leerlas: una nota media alta sobre los que llegan al
final no dice nada si por el camino se cayó la mitad. `count(*) filter (where ...)` cuenta sin
repetir la consulta, y los trabajos sin desenlace escrito salen aparte en vez de desaparecer.

```sql
select
  ay.code       as "Curso",
  wt.short_name as "Tipo",
  count(distinct w.id)                                               as "Trabajos",
  count(distinct w.id) filter (where w.closure_reason = 'DEFENDIDO')  as "Defendidos",
  count(distinct w.id) filter (where w.closure_reason in ('ABANDONO', 'BAJA_ACADEMICA')) as "Abandonos",
  count(distinct w.id) filter (where w.closure_reason in ('CAMBIO_DE_TEMA', 'CAMBIO_DE_DIRECCION')) as "Cambios",
  count(distinct w.id) filter (where w.closure_reason is null and ws.is_terminal) as "Cerrados sin motivo",
  round(avg(wm.grade), 2)                                            as "Nota media",
  count(wm.grade)                                                    as "Notas registradas"
from academic_works w
join work_types wt on wt.id = w.work_type_id
left join work_statuses  ws on ws.id = w.status_id
left join academic_years ay on ay.id = w.academic_year_id
left join work_members wm on wm.work_id = w.id
  and wm.work_role_id in (select id from work_roles where is_student)
where w.deleted_at is null
group by ay.code, wt.short_name
order by ay.code desc, wt.short_name;
```

## 9. La encuesta al cerrar (`0041`)

Dieciséis ítems por respuesta: los diez del **System Usability Scale** y cinco de utilidad
percibida, todos **en crudo** de 1 a 5, más un comentario libre. La corrección de signo de los
ítems negativos (los pares del SUS) se hace **al calcular**, nunca al guardar, así que estas
consultas la llevan escrita: cópiala tal cual.

> Las respuestas las lee quien administra el grupo. La dirección de un trabajo **no ve** las de su
> estudiante, ni que las haya contestado, y eso es lo que promete el formulario. Para publicar: las
> tres primeras consultas ya salen sin nombres; la cuarta trae texto libre y hay que leerla antes de
> citar nada de ella. `SECURITY.md` §5.2.quadragies.

**9.1. Una fila por respuesta, con los ítems en crudo y la puntuación SUS**

Es la tabla que se lleva a R o a Python: con los diez ítems en columnas se calcula el **alfa de
Cronbach**, que es lo primero que pide un revisor de un cuestionario, y que no se puede calcular
desde una media.

```sql
select
  left(md5(r.work_id::text), 8) as "Trabajo",
  r.respondent_role             as "Papel",
  wt.short_name                 as "Tipo",
  ay.code                       as "Curso",
  r.instrument                  as "Instrumento",
  r.sus_01, r.sus_02, r.sus_03, r.sus_04, r.sus_05,
  r.sus_06, r.sus_07, r.sus_08, r.sus_09, r.sus_10,
  ((r.sus_01 - 1) + (5 - r.sus_02) + (r.sus_03 - 1) + (5 - r.sus_04) + (r.sus_05 - 1)
 + (5 - r.sus_06) + (r.sus_07 - 1) + (5 - r.sus_08) + (r.sus_09 - 1) + (5 - r.sus_10)) * 2.5
                                as "SUS",
  r.util_seguimiento, r.util_plazos, r.util_comunicacion,
  r.util_autonomia, r.util_recomendaria,
  r.submitted_at::date          as "Fecha"
from survey_responses r
join academic_works w  on w.id  = r.work_id
join work_types     wt on wt.id = w.work_type_id
left join academic_years ay on ay.id = w.academic_year_id
order by "Curso", "Tipo", "Papel";
```

**9.2. La tabla del artículo: SUS y utilidad por papel y tipo**

El **68** de la columna de referencia no es un adorno: es la media de la población del SUS, y sin
ella un 73 no se puede interpretar. Y `n` va delante de las medias a propósito — una media de tres
respuestas no es una media.

```sql
select
  r.respondent_role as "Papel",
  wt.short_name     as "Tipo",
  count(*)          as "n",
  round(avg(((r.sus_01 - 1) + (5 - r.sus_02) + (r.sus_03 - 1) + (5 - r.sus_04) + (r.sus_05 - 1)
           + (5 - r.sus_06) + (r.sus_07 - 1) + (5 - r.sus_08) + (r.sus_09 - 1) + (5 - r.sus_10)) * 2.5), 1)
                    as "SUS medio",
  round(stddev_samp(((r.sus_01 - 1) + (5 - r.sus_02) + (r.sus_03 - 1) + (5 - r.sus_04) + (r.sus_05 - 1)
                   + (5 - r.sus_06) + (r.sus_07 - 1) + (5 - r.sus_08) + (r.sus_09 - 1) + (5 - r.sus_10)) * 2.5), 1)
                    as "Desv. tipica",
  68                as "Media de referencia (Brooke/Bangor)",
  round(avg(r.util_seguimiento), 2)  as "Seguimiento",
  round(avg(r.util_plazos), 2)       as "Plazos",
  round(avg(r.util_comunicacion), 2) as "Comunicacion",
  round(avg(r.util_autonomia), 2)    as "Autonomia",
  round(avg(r.util_recomendaria), 2) as "Recomendaria"
from survey_responses r
join academic_works w  on w.id  = r.work_id
join work_types     wt on wt.id = w.work_type_id
group by r.respondent_role, wt.short_name
order by r.respondent_role, wt.short_name;
```

**9.3. La tasa de respuesta, que es lo primero que pregunta un revisor**

Elegible es quien participó —con papel de estudiante o de supervisión— en un trabajo que llegó a un
estado terminal. Que esto se pueda contestar es justamente para lo que sirve la unicidad
`(work_id, respondent_id)`: sin ella no habría denominador.

```sql
with elegibles as (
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
)
select
  e.papel                                       as "Papel",
  count(*)                                      as "Elegibles",
  count(sr.id)                                  as "Contestadas",
  round(100.0 * count(sr.id) / nullif(count(*), 0), 1) as "Tasa (%)"
from elegibles e
left join survey_responses sr
  on sr.work_id = e.work_id and sr.respondent_id = e.user_id
group by e.papel
order by e.papel;
```

**9.4. Los comentarios, para codificarlos**

Texto escrito por personas sobre un trabajo concreto: aunque el identificador vaya cifrado, **una
frase puede identificar a alguien** en un grupo pequeño. Se lee antes de citar, y se cita
parafraseado salvo que la frase sea inocua.

```sql
select
  left(md5(r.work_id::text), 8) as "Trabajo",
  r.respondent_role             as "Papel",
  wt.short_name                 as "Tipo",
  w.closure_reason              as "Desenlace",
  r.comentario                  as "Comentario"
from survey_responses r
join academic_works w  on w.id  = r.work_id
join work_types     wt on wt.id = w.work_type_id
where r.comentario is not null
order by "Tipo", "Papel";
```

## 10. Volcar a CSV desde `psql`

El SQL Editor de Supabase descarga el resultado en CSV con un botón, y para una consulta suelta
es lo más rápido. Para automatizarlo:

```bash
psql "postgresql://postgres:<PASS>@db.<REF>.supabase.co:5432/postgres" \
  -c "\copy (<la consulta, sin el punto y coma final>) to 'trabajos.csv' with (format csv, header, delimiter ';')"
```

**Separador `;` y no coma**: Excel en configuración regional española abre un CSV de comas metiendo
toda la fila en una celda. Y si los acentos salen mal al abrirlo en Windows, al fichero le falta el
BOM de UTF-8; se añade con:

```bash
printf '\xEF\xBB\xBF' | cat - trabajos.csv > trabajos-excel.csv
```

La exportación de **Informes → CSV** de la aplicación ya lleva las dos cosas resueltas.
