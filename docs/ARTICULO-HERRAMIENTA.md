# ARTÍCULO A — el artículo de herramienta (borrador)

> **Qué es esto.** El borrador completo del *software paper* de §2 de [`ESTUDIO.md`](ESTUDIO.md): el
> que se puede escribir sin esperar tres años, porque no necesita ni un dato de uso. Está redactado
> con la estructura de **SoftwareX**, que es fija; recortarlo a *JOSS* es quitar secciones, no
> reescribir (§«Cómo convertirlo», al final).
>
> **Está en inglés porque sus tres destinos lo son** (SoftwareX, Software Impacts, JOSS). Si
> prefieres una revista española —y entonces sería otro artículo, más de experiencia docente que de
> software—, se traduce y se reenfoca.
>
> **Este fichero está en el repositorio, que es público.** Me ha parecido lo correcto —el artículo
> describe este mismo repositorio y así queda trazable—, pero si prefieres que un borrador no esté a
> la vista, se saca con un `git rm` y se lleva a tu disco.
>
> **Lo que falta y no puedo poner yo**, marcado en el texto como `⟦PENDIENTE⟧`: las cifras de uso
> real (están en tu base de datos, con la consulta al lado), el DOI de Zenodo y la búsqueda
> bibliográfica del apartado de trabajo relacionado. Todo lo demás está escrito.

---

## Metadatos de código (tabla obligatoria en SoftwareX)

| Nº | Código | Valor |
|---|---|---|
| C1 | Current code version | `v1.0.0` (5-12-2026) — ⟦PENDIENTE: etiquetar `v1.1.0` con las migraciones 0038–0042 antes de enviar⟧ |
| C2 | Permanent link to code/repository | https://github.com/JGomPil/ThesisManager |
| C3 | Permanent link to Reproducible Capsule | ⟦PENDIENTE: DOI de Zenodo del *release*⟧ |
| C4 | Legal Code License | MIT |
| C5 | Code versioning system used | git |
| C6 | Software code languages, tools and services used | TypeScript, React 18, Vite, Tailwind CSS, PostgreSQL 15 (Supabase), GitHub Pages, GitHub Actions |
| C7 | Compilation requirements, operating environments | Node.js ≥ 20; any modern browser; a Supabase project (free tier) |
| C8 | Link to developer documentation | `README.md`, `ARCHITECTURE.md`, `DATABASE.md`, `SECURITY.md`, `docs/PUESTA_EN_MARCHA.md` |
| C9 | Support email for questions | javier.gomez.pilar@uva.es |

---

# Thesis Manager: a zero-cost platform for supervising undergraduate, master's and doctoral projects, with per-project permissions enforced in the database

**Javier Gómez Pilar** ^a,b^

^a^ Biomedical Engineering Group, University of Valladolid, Valladolid, Spain
^b^ ⟦PENDIENTE: CIBER-BBN u otra afiliación, si procede⟧

ORCID: 0000-0001-7882-7890

## Abstract

Research groups supervise final-year undergraduate projects, master's theses and doctoral theses
concurrently, yet the software available to them assumes a world of *teachers* and *students*. In a
research group that assumption breaks on the first day: the same person supervises an undergraduate
project, co-supervises a master's thesis and is a doctoral candidate on her own thesis, all at once.
We present Thesis Manager, a web platform in which **every permission is attached to a person's role
in a specific project, never to a global role**, and in which the security boundary lives in the
database as row-level security policies rather than in the user interface. The platform runs at zero
cost on static hosting plus a managed PostgreSQL free tier, so that a group without funding or IT
support can deploy it, and its privacy guarantees are checked by an executable suite of 244 security
assertions that runs on every deployment, together with a 32-item verification query that can be run
against a live installation. The platform also instruments its own effectiveness: it records the
history of each project's state and expected dates, the reason each project ended, and an end-of-
project usability questionnaire, so that the supervision process it supports can later be studied
with the data it produces. Thesis Manager is released under the MIT licence.

**Keywords:** academic supervision; thesis management; row-level security; educational technology;
research data management; open-source software.

---

## 1. Motivation and significance

Supervising academic projects is administrative work that nobody is given time for. A single
supervisor in an experimental research group may have, in the same term, four undergraduate projects
with June deadlines, two master's theses with a deposit date and a doctoral candidate in her third
year; the state of each lives in a mixture of email threads, a shared spreadsheet and memory. The
consequences are mundane and well known: deadlines noticed late, meetings whose agreements nobody
recorded, and a complete loss of institutional memory when a project ends — the questions "how long
did this normally take?" and "why did that student drop out?" cannot be answered two years later by
anyone.

Three kinds of software exist in this space, and none fits a research group. Institutional
*academic management systems* handle enrolment and grades, not supervision; they are also closed to
the supervisor, who cannot add a field or a reminder. *Generic project-management tools* (issue
trackers, Kanban boards) fit the activity but not the people: they have no notion of a project
*type* with its own rules on duration, defence and deposit, and no notion of academic roles.
*Thesis-management platforms* have been described repeatedly over the last fifteen years
[6–10], and they converge on a common shape: an institutional deployment, and an authorisation
model based on **global roles** — typically *student*, *supervisor*, *panel member* and
*administrator*, each with a fixed set of functions. Their reported evaluations concentrate on
acceptance and perceived usefulness of the prototype, and the published descriptions do not address
what happens when one person holds several of those roles simultaneously.

That last assumption is the one that matters, and it is the motivation for this software. In a
research group, academic relationships are **not mutually exclusive and not global**. A post-doctoral
researcher co-supervises a master's thesis while finishing her own; a doctoral candidate tutors an
undergraduate project. Any system that models "role" as a property of the *person* must then either
grant that person the union of all privileges — so the doctoral candidate can read supervision notes
about her peers — or force the group to create duplicate accounts. Both are routinely observed in
practice, and both are the same bug.

Thesis Manager takes the opposite modelling decision: **there is no global role** (Fig. 1). Participation is
a row relating a person, a project and an academic function, and every authorisation question is
asked of that relation. The contribution of this paper is not a feature list; it is three design
decisions that a group in this situation can reuse:

1. **Per-project authorisation** (§2.1), which makes the overlapping-roles case ordinary rather than
   exceptional.
2. **The security boundary in the database, and tested** (§2.3). Hiding a button is usability, never
   protection — the front end is public code holding a public key. Every access rule is a row-level
   security policy, and the claims the interface makes about privacy are asserted by a test suite
   that runs on each deployment.
3. **Zero marginal cost** (§2.1). No server to administer and no licence, which is the actual
   adoption barrier for a research group, and is usually absent from papers presenting such tools.

## 2. Software description

### 2.1 Software architecture

Thesis Manager is a single-page application (React 18, TypeScript, Vite) served as static files from
GitHub Pages, talking to a managed PostgreSQL database (Supabase) over its auto-generated REST
interface. There is no application server, and therefore no server to patch, scale or pay for: the
deployment target is a static host plus a database free tier, and a GitHub Actions workflow builds
and publishes on each push.

The absence of a back end has one architectural consequence that drives everything else (Fig. 2). **All
application code is public and runs on the user's machine with a public key**, so no authorisation
decision can be taken there. The database is not a persistence layer in this design; it is the
security perimeter. The schema comprises 44 tables with 99 row-level security policies and 80
`SECURITY DEFINER` helper functions in a private `app` schema, each with an explicitly fixed
`search_path` so that it cannot be hijacked by a shadowed object. The source tree (158 files, ~30 000
lines) is layered so that this stays true: presentation components may call data repositories, data
repositories may call the database, and the pure domain layer may import neither — a rule enforced by
a build-time check, after a test that imported the Supabase client brought a deployment down.

Schema changes are numbered, immutable SQL migrations (42 at the time of writing), each ending in a
`DO` block that asserts its own postconditions and aborts if they do not hold. This matters more than
it sounds: several of the properties the platform guarantees are invisible when broken — a missing
trigger produces no error and no empty screen, only data that silently stops being recorded — so the
migration that creates such a trigger also verifies that it exists, fires on the right operations and
is `SECURITY DEFINER`.

### 2.2 Software functionalities

- **Project types as a configurable catalogue.** Undergraduate project, master's thesis, doctoral
  thesis and internal-student academy are rows, not enumerated constants, each carrying its own rules
  (expected duration, whether a defence or a deposit is required, how many supervisors are allowed,
  whether several students may share the project) and its own task template.
- **Per-project participation** with any number of supervisors, co-supervisors, students and
  collaborators, with start and end dates, so that a change of supervisor is recorded rather than
  overwritten. Capability resolution is the *union* of a person's active roles in that project, with
  per-row exceptions.
- **Planning**: tasks with dependencies, subtasks, milestones, a Kanban board with configurable
  columns, and a Gantt-style timeline; task templates instantiate a plan for a new project from its
  type.
- **Meetings** with attendance, shared minutes and agreements that can be turned into tasks, plus
  **private supervision notes** that live in a separate table with its own policy, visible only to
  supervisory roles.
- **Deliverables**: documents with versions, submission and review dates, review status and threaded
  comments.
- **Notifications** in-app and as web push, each linking to the specific object it refers to rather
  than to the project page.
- **Dual progress reporting**: the supervisor's academic judgement and the mechanical percentage of
  completed tasks are stored and displayed as two separate figures, and the second is never presented
  as the first.
- **Research instrumentation** (§2.4).
- **Data export**: a documented catalogue of SQL queries with identifiers already resolved to names,
  plus a full JSON backup of everything an administrator may read.

### 2.3 Verifying the privacy claims

A platform that tells a student "your supervisor cannot see this" is making a claim that the student
cannot check. We therefore treat those claims as testable propositions.

The repository contains 42 SQL test files with 244 labelled assertions, executed against a
throwaway PostgreSQL container on every push: each one sets the session role and user identity and
then asserts what that person can and cannot read or write. A representative example is the one
asymmetric rule in the system — a supervisor can see when each of her active students last used the
platform, an administrator can see this for anyone in the group, and **a student cannot see it for her
supervisor** — which required storing that timestamp in its own table rather than as a column of the
profile, because row-level security filters rows and not columns, and a student may legitimately read
her supervisor's profile row.

Two methodological points are worth stating because they generalise. First, a filtered `UPDATE`
under row-level security **affects zero rows and raises no error**; a test that merely checks for the
absence of an exception therefore passes while the data is unchanged, so every write test asserts the
resulting value instead. Second, a live installation needs a different instrument from a test suite:
a single verification query returns 32 rows of `OK`/`FAIL` with a human-readable detail column, so
that an administrator can confirm, from the database console of a running deployment, that every
guarantee is in place.

### 2.4 Instrumenting the supervision process

Three design decisions make the platform a research instrument on the process it supports, which is
unusual enough to be worth describing separately (Fig. 3).

**The history of each project.** A conventional schema stores the current state, so moving an
expected end date from June to September erases June. A trigger records one row per change of state,
expected date, actual end, defence date and progress, storing states by their immutable code rather
than their editable name. This is the only defect in such a system that cannot be repaired later: a
missing column can be added and filled tomorrow, whereas a time series that was never written cannot
be reconstructed, not even from a backup.

**How and why each project ended.** A grade attached to the *person's participation* rather than to
the project — because a project may have two students — and a closed list of eight closure reasons,
because the datum exists in order to be counted and free text yields four unmatchable spellings of
"dropped out".

**An end-of-project questionnaire.** When a project reaches a terminal state, its student and its
supervisor are each invited to answer the ten-item System Usability Scale [1,2] in its Spanish
translation, five items of perceived usefulness derived from UTAUT [3] and one open question.
Responses are stored raw on a 1–5 scale — the sign correction of the negatively worded items is
applied when scoring, never when storing — and they are write-once: the table has no `UPDATE` or
`DELETE` policy for anyone, including administrators. The supervisor of a project cannot see her
student's response, nor whether she answered.

## 3. Illustrative examples

**Deploying it.** A group clones the repository, creates a free Supabase project, pastes a single
generated `install.sql` bundle into the SQL console, sets two public values (project URL and
anonymous key) and enables GitHub Pages. No server, no container, no cost. The first account becomes
the organisation's administrator; subsequent accounts exist only by invitation, and an account
without an organisation sees nothing — a property asserted by the test suite.

**The overlapping-roles case.** Suppose M. supervises undergraduate project P1, co-supervises
master's thesis P2 and is the doctoral candidate of thesis P3. In P1 she may edit the plan, record
meetings and read private supervision notes; in P2 the same, unless the principal supervisor
restricted her; in P3 she may write her own tasks, convene meetings, write the academic content of
her own thesis — and she may *not* alter its status, its official dates or the supervisor's progress
judgement, nor read anything of P1 or P2 belonging to anyone else. None of this requires a special
case: it is the union of her per-project rows, resolved by the same policies as everyone else's.

**Answering a question that used to be unanswerable.** With the recorded history, a supervisor can
ask how far the expected end date of each master's thesis drifted and how many days projects spend in
each state; with the closure reasons, how many projects of each type ended in a defence, a change of
topic or a withdrawal. Ready-to-run queries for both are documented and are themselves executed
against the schema on every deployment, so that a documented query cannot silently rot.

## 4. Impact

Thesis Manager has been in production use in the Biomedical Engineering Group of the University of
Valladolid since November 2026, currently with ⟦PENDIENTE: nº de cuentas activas⟧ accounts and
⟦PENDIENTE: nº de trabajos⟧ projects ⟦consulta: `select count(*) from profiles;` y
`select wt.short_name, count(*) from academic_works w join work_types wt on wt.id = w.work_type_id
where w.deleted_at is null group by 1;`⟧.

Its impact is of three kinds. For the supervising group, it replaces a spreadsheet with a record that
survives the people who made it; the questions that previously had no answer — how long these
projects actually take, how often expectations slip, why they end the way they do — became answerable
on the day the history started being written, and not before.

For other groups, the contribution is a deployable artefact with a replication cost of zero and a
security model that can be inspected and, unusually, *executed*: the 244 assertions are not a claim
about the code, they are a test anyone can run. A group with a different academic structure changes
catalogue rows, not code.

For education research, the platform is an instrument. A protocol has been registered in the
repository for an observational cohort study of the projects it supports, with its research
questions, variables, pre-specified analysis and consent text fixed **before the first questionnaire
response existed** — a sequencing that the architecture makes verifiable, since the protocol and the
migration that creates the response table are adjacent commits in a public history. The analysis
itself is outside the scope of this paper.

The main limitation is one of scope, and it is deliberate. The platform records *artefacts* with
their timestamps — tasks, meetings, submissions, comments — and does not record sessions: the only
usage datum it keeps is each person's single most recent access, with no history. Keeping more would
allow a supervisor to reconstruct a doctoral candidate's working hours, which we judged a worse
outcome than a coarser research instrument. Consequently, questions about intensity of use must be
answered through proxies rather than directly.

## 5. Conclusions

The assumption that academic software can model a person's role once and globally is false in a
research group, and the cost of that falsehood is paid in privilege creep and duplicate accounts.
Thesis Manager shows that the alternative — authorisation attached to the relation between a person
and a project, enforced in the database and verified by an executable suite — is practical at a
deployment cost of zero. We also argue, by construction, that a platform of this kind should record
the process it manages well enough to allow its own effectiveness to be questioned later: the
decision to record the history of a project costs almost nothing on the day it is taken and cannot be
taken retroactively.

## Declaration of competing interest

The author is the developer of the software described and the supervisor of several of the academic
projects managed with it.

## Acknowledgements

⟦PENDIENTE: financiación del grupo, si procede, y agradecimientos a quienes probaron la
plataforma⟧

## References

1. Brooke J. SUS: a 'quick and dirty' usability scale. In: Jordan PW, Thomas B, Weerdmeester BA,
   McClelland IL, editors. Usability Evaluation in Industry. London: Taylor & Francis; 1996.
   p. 189–194.
2. Bangor A, Kortum P, Miller J. Determining what individual SUS scores mean: adding an adjective
   rating scale. J Usability Stud. 2009;4(3):114–123.
3. Venkatesh V, Morris MG, Davis GB, Davis FD. User acceptance of information technology: toward a
   unified view. MIS Q. 2003;27(3):425–478.
4. Lewis JR. The System Usability Scale: past, present, and future. Int J Hum-Comput Interact.
   2018;34(7):577–590.
5. Sauro J, Lewis JR. Quantifying the User Experience: Practical Statistics for User Research. 2nd
   ed. Cambridge (MA): Morgan Kaufmann; 2016.
6. Abu Bakar MA, Jailani N, Shukur Z, Mohd Yatim NF. Final year supervision management system as a
   tool for monitoring computer science projects. Procedia Soc Behav Sci. 2011;18:273–281.
   ⟦verificar páginas y DOI⟧
7. Romdhani I, Tawse E, Habibullah S. Student project performance management system for effective
   final year and dissertation projects supervision. In: Proceedings of the London International
   Conference on Education (LICE); 2011. ⟦verificar⟧
8. Kar OH, Fadzal N, et al. Integrated supervision and evaluation system for final year project.
   In: IEEE Student Conference on Research and Development (SCOReD); 2017. ⟦verificar⟧
9. Prototype development of a Final Year Project Management System to monitor student's
   performance. J Adv Res Appl Sci Eng Technol. 2024;40. ⟦verificar autores, número y páginas⟧
10. Salmi, Darmatasia. Web-based thesis management and monitoring system. J Agents (UIN Alauddin).
    2023. ⟦verificar⟧

---

## Figuras

Hechas y en `docs/figuras/`, en SVG (vectorial, que es lo que piden estas revistas) y generadas por
`docs/figuras/generar.py`: corregir un rótulo es editar una cadena y volver a ejecutarlo, no pelearse
con coordenadas. Las tres son **legibles en blanco y negro** —lo que distingue un «sí» de un «no» es
la forma, no el color— y ninguna es una captura de pantalla, porque las tres explican decisiones y no
pantallas.

**Figura 1** — `figura-1-permisos.svg`

> *Per-project authorisation.* The same account holds three different academic functions at the same
> time, and each resolves to a different set of capabilities. A co-supervisor differs from the
> principal supervisor in exactly one of them; the student has genuine write access to her own
> planning and to the academic content of her thesis, and none to its official record. No case in
> this figure is a special case in the code: all of them are the same policies applied to different
> rows.

**Figura 2** — `figura-2-arquitectura.svg`

> *Architecture, and where the security boundary is.* The browser holds public code and a public
> key, so no authorisation decision can be taken there. Every access rule is a row-level security
> policy in the database, checked by 244 assertions on every deployment and verifiable on a live
> installation with a single query.

**Figura 3** — `figura-3-ciclo.svg`

> *The life of a project and what is recorded at each step.* The top row is common to any
> supervision platform; the bottom row is what makes it possible to ask, years later, whether the
> platform helped — and it only works if it was switched on from the beginning.

Si la revista admite una cuarta, puede ir una captura de la ficha de un trabajo; no es necesaria.

## Cómo convertirlo en un artículo de JOSS (si eliges ese destino)

JOSS pide ~1000 palabras: se queda el **Summary** (el abstract, ampliado a dos párrafos), el
**Statement of need** (§1 recortado a los tres primeros párrafos y el de los roles solapados), una
mención de §2.3 y las referencias. Fuera: §2.2 entero, §3 y §4. A cambio exige cosas que el
repositorio **ya cumple**: licencia abierta, documentación de instalación, pruebas automáticas y
y guía de contribución (`CONTRIBUTING.md`, escrita ya con esto en mente).

## Sobre las referencias 6–10: lo que he comprobado y lo que no

Las he encontrado buscando, y **no las he leído**: tengo el título, el autor principal, el año y el
sitio, no el PDF. Los datos bibliográficos completos —páginas, número, DOI— van marcados
`⟦verificar⟧` y hay que rellenarlos abriendo cada una; **no te fíes de que estén bien por estar
escritos**.

Lo que sí he comprobado, porque es de lo que depende el argumento de §1, es **el patrón**: las
plataformas publicadas de este tipo modelan la autorización con roles globales —estudiante,
supervisor, miembro del tribunal, administrador—, y en ninguna de las descripciones que he podido
ver se trata el caso de una persona con varios de esos papeles a la vez. Eso es exactamente lo que
sostiene la contribución, así que **merece la pena que lo confirmes leyendo dos o tres**: si alguna
sí lo resuelve, el encuadre del artículo cambia —seguiría habiendo contribución, pero sería «cómo»
y no «que falta»—.

Dos avisos de calidad. Primero, casi toda esta literatura está en **revistas y congresos de poco
impacto**, y varias son trabajos de fin de carrera publicados: citarlas está bien para decir «esto
se ha hecho muchas veces y siempre así», que es justo lo que quieres decir, pero no para apoyarte en
sus resultados. Segundo, **falta la búsqueda en español** (TFG, TFM, «plataforma de seguimiento»),
que puede dar algún trabajo de REDU o RIED más cercano a tu contexto.

Búsquedas que funcionaron, por si quieres ampliarlas: *web-based thesis supervision management
system*, *final year project management system role-based access control*.

## Lo que hay que hacer antes de enviar, en orden

1. Etiquetar `v1.1.0` y depositarlo en Zenodo → DOI para C3. (El `CITATION.cff` ya está, pero le
   faltan `version` y `date-released`: corregido en este mismo commit.)
2. ~~Las tres figuras.~~ **Hechas** (`docs/figuras/`).
3. ~~La búsqueda bibliográfica de §1.~~ **Hecha**: cinco candidatas (refs. 6–10), pendientes de que
   abras los PDF para completar los datos y de confirmar el patrón que sostiene §1 (ver la sección
   anterior). Falta la búsqueda en español, que puede dar algo más cercano a tu contexto.
4. Rellenar los cuatro ⟦PENDIENTE⟧ de cifras y afiliación.
5. Elegir destino: *SoftwareX* (formato fijo, el texto ya lo tiene), *Software Impacts* (más corto)
   o *JOSS* (abierto y rápido, pero pide `CONTRIBUTING.md`).
