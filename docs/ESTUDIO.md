# ESTUDIO — qué se va a preguntar con estos datos, y cómo

> **Qué es este documento.** El protocolo del estudio de docencia que la plataforma hace posible:
> las preguntas, el diseño, las variables **con su origen exacto en el esquema**, el plan de
> análisis escrito **antes** de ver los datos, las amenazas a la validez y lo que hay que llevar al
> comité de ética. No es un borrador de artículo: es lo que hay que tener decidido para que luego
> haya artículo.
>
> **Por qué existe antes de tener un solo dato.** Porque el análisis decidido después de mirar los
> resultados no es análisis, es selección. Escribir ahora qué se va a comparar y con qué prueba es
> lo único que distingue un hallazgo de una casualidad bien contada, y lo único que permite decir
> en el artículo «se preespecificó» sin mentir. Fecha de cierre de este protocolo: **15 de
> diciembre de 2026**, antes de que exista la primera respuesta de la encuesta (`0041`).
>
> Estado: **protocolo**. Lo que aquí se decida no se cambia sin dejar constancia de qué se cambió,
> cuándo y por qué, al final del documento (§11).

---

## 1. Las dos preguntas, y la tercera que las une

**P1 — Lo objetivo.** En los trabajos dirigidos con la plataforma, ¿cómo son el **cumplimiento de
plazos** y el **desenlace** (terminación, abandono, cambio) comparados con los de las promociones
anteriores a la plataforma del mismo grupo y los mismos tipos de trabajo?

**P2 — Lo percibido.** ¿Cómo valoran **estudiantes y dirección** la usabilidad (SUS) y la utilidad
percibida de la plataforma, y **difieren entre los dos papeles**?

**P3 — El puente, que es la contribución de verdad.** ¿Se corresponden las dos cosas? Es decir:
¿los trabajos cuyos participantes perciben más utilidad son también los que menos se retrasan y más
terminan, o la percepción y el resultado van por libre?

**Por qué P3 y no solo P1 y P2.** Artículos que miden usabilidad de una herramienta docente hay
muchos, y artículos que cuentan tasas de finalización, también. Lo que casi nunca se puede hacer es
**cruzar las dos cosas sobre los mismos trabajos**, porque quien pasa la encuesta no suele tener los
datos de proceso y quien tiene los datos no suele pasar la encuesta. Aquí salen de la misma base de
datos, trabajo a trabajo. Si la respuesta a P3 es «no se corresponden» —percepción alta y plazos
igual de malos—, eso es **un resultado publicable y más interesante** que el sí, porque pone en
cuestión la práctica, extendidísima, de evaluar herramientas docentes solo con cuestionarios de
satisfacción.

---

## 2. ¿Uno, dos, o uno con las dos preguntas?

**Dos artículos, pero no partidos por P1 y P2.** Partirlos así daría dos artículos flojos que se
citan el uno al otro para justificar su propia mitad. El corte que sí funciona es **el sistema** por
un lado y **la evidencia** por otro, que son dos géneros distintos, con dos públicos y dos
calendarios:

### Artículo A — la herramienta (se puede escribir **ya**)

Un *software paper*: qué resuelve, cómo está construido y por qué así. No necesita ni un dato de
uso, y hoy está prácticamente listo, porque lo que piden estas revistas es justo lo que el
repositorio ya tiene: código abierto con licencia, documentación de instalación, pruebas
automáticas y archivo citable.

- **Destinos razonables**: *SoftwareX* (Elsevier, código abierto, formato breve), *Software
  Impacts*, o *JOSS* (Journal of Open Source Software, revisión abierta y rápida; exige
  documentación de instalación y pruebas, que ya existen).
- **El ángulo que lo hace publicable y no un manual**: no es «otra herramienta de gestión de TFG».
  Son tres decisiones poco habituales y defendibles:
  1. **Los permisos son por trabajo y no por rol global.** La misma persona dirige un TFG, codirige
     un TFM y es doctoranda de su tesis **a la vez**, y el sistema lo sostiene sin trucos. Es el
     caso que rompe a casi todas las plataformas de este tipo, que asumen «profesor» y «alumno».
  2. **La frontera de seguridad está en la base de datos, no en la interfaz** (RLS con 243 pruebas
     que se ejecutan en cada despliegue). Un artículo de herramienta que puede *enseñar* cómo
     comprueba sus propias garantías de privacidad es raro, y aquí se puede: `SECURITY.md` y
     `supabase/tests/`.
  3. **Coste cero y sin servidor propio**, lo que la hace replicable por cualquier grupo sin
     financiación ni soporte informático — que es la barrera real de adopción de estas
     herramientas, y suele quedar fuera de los artículos que las presentan.
- **Qué falta para enviarlo**: redactarlo (4–6 páginas), un DOI de Zenodo del *release*
  (`CITATION.cff` ya está) y dos o tres figuras (modelo de permisos, flujo de un trabajo, pantalla).

### Artículo B — la evidencia (**2029**, cuando haya n)

P1 + P2 + P3 en un solo artículo, en una revista de docencia universitaria o de tecnología
educativa.

- **Destinos razonables**: *IEEE Transactions on Education*, *Computers & Education* (exigente en n
  y en diseño), *Assessment & Evaluation in Higher Education*; en español, *REDU — Revista de
  Docencia Universitaria*, *RIED* o *Educación XX1*.
- **Por qué los tres juntos**: sin P1 es un estudio de satisfacción; sin P2, un recuento
  administrativo; con P3 es una pregunta.

**Orden recomendado**: A ahora (y queda citable), B cuando el n lo permita, citando a A para no
tener que describir la herramienta otra vez y poder dedicar el espacio al diseño y a los resultados.

---

## 3. Diseño

- **Tipo**: observacional, de cohortes, con **comparación histórica** (promociones anteriores a la
  plataforma) y **análisis intra-cohorte por intensidad de uso**. No es un ensayo: no hay
  asignación aleatoria y no la va a haber, porque asignar al azar a qué estudiantes se les dirige
  con plataforma y a cuáles no es, además de inviable, cuestionable.
- **Unidad de análisis**: **el trabajo** para P1 y P3; **la persona** para P2 (un trabajo con dos
  estudiantes da dos respuestas).
- **Criterios de inclusión**: trabajos de los tipos TFG, TFM y tesis del grupo, con fecha de inicio
  dentro del periodo de estudio y estado **terminal** al cierre de datos (`work_statuses.is_terminal`),
  no borrados (`academic_works.deleted_at is null`).
- **Exclusiones, decididas ahora**: los trabajos de la Academia de Alumnos Internos (otro régimen,
  sin plazos comparables) y los trabajos de demostración. Un trabajo cerrado **sin desenlace
  escrito** entra en P1 con el desenlace como dato ausente, y no se recodifica como «finalizado»
  por omisión: justamente ese fue el agujero que la `0040` vino a tapar.
- **Cierre de datos**: 30 de septiembre del año en que se escriba B, para que el curso entre
  completo.

---

## 4. Las variables, y de dónde sale cada una

Esto es lo que no se puede improvisar después: cada variable, con su tabla y su columna. Si una
variable no está en esta tabla, **no existe**, por mucho que parezca obvia.

### 4.1 De resultado (P1)

| Variable | De dónde sale | Notas |
|---|---|---|
| **Desenlace** | `academic_works.closure_reason` (`0040`) | Lista cerrada de ocho valores. Se agrupa en tres: *terminado* (`DEFENDIDO`, `ENTREGADO`), *no terminado* (`ABANDONO`, `NO_PRESENTADO`, `BAJA_ACADEMICA`) y *continuó en otro sitio* (`CAMBIO_DE_TEMA`, `CAMBIO_DE_DIRECCION`). Agrupación **decidida ahora**, no después de ver los recuentos |
| **Retraso** | `academic_works.actual_end_date − expected_end_date` | En días. El `expected_end_date` de referencia es **el primero que se escribió**, que solo se puede saber por `work_history` (`0039`): el de la fila de hoy ya está movido |
| **Veces que se movió el fin previsto** | `work_history` con `field = 'expected_end_date'` | La variable que no existiría sin la `0039`. Consulta §7.1 de `EXPORTACION.md` |
| **Duración** | `actual_end_date − start_date` | En meses |
| **Días en cada estado** | `work_history` con `field = 'status'` y `lead()` | Permite «¿cuánto se tarda en pasar de En revisión a Finalizado?». Consulta §7.2 |
| **Calificación** | `work_members.grade`, `grade_distinction` (`0040`) | **Variable secundaria y con cuidado**: la nota la pone quien dirige, que es parte interesada en que la herramienta funcione. Se informa, no se usa como medida de eficacia |

### 4.2 De percepción (P2)

| Variable | De dónde sale | Notas |
|---|---|---|
| **SUS** (0–100) | Los diez `survey_responses.sus_01…sus_10` | En crudo; la fórmula, en `EXPORTACION.md` §9.1 y en `src/domain/surveys/instrumento.ts` con pruebas |
| **Utilidad percibida** | `util_seguimiento`, `util_plazos`, `util_comunicacion`, `util_autonomia`, `util_recomendaria` | Cinco ítems, 1–5. Se informan **por separado y como media**; la media sola esconde que «comunicación» y «autonomía» pueden ir en direcciones opuestas |
| **Papel** | `survey_responses.respondent_role` | `STUDENT` / `SUPERVISOR`. La redacción de los cinco ítems de utilidad cambia según el papel, a propósito |
| **Comentario** | `survey_responses.comentario` | Análisis cualitativo: codificación temática, dos codificadores si se puede |
| **Tasa de respuesta** | Elegibles vs. respondidas | `EXPORTACION.md` §9.3. **Se informa siempre**, también si es mala |

### 4.3 De uso (P3) — y la limitación que hay que declarar

La plataforma **no registra sesiones**: `profile_access` guarda **una sola fecha** por persona, la
última, y fue una decisión de privacidad deliberada (`0038`). Así que la intensidad de uso **no se
mide en visitas**, sino en los rastros que deja el trabajo, todos con su fecha:

| Proxy de uso | De dónde sale |
|---|---|
| Tareas creadas y completadas | `tasks.created_at`, `tasks.completed_at` |
| Reuniones registradas y asistencia | `meetings.scheduled_at`, `meeting_participants.attended` |
| Actas con acuerdos | `meeting_agreements` por reunión |
| Entregas y revisiones | `document_versions.submitted_at`, `reviewed_at` |
| Conversación | `comments.created_at` por trabajo |
| Uso de plantilla | `tasks.template_task_id` distinto de null |

**Índice de uso** (definido ahora): número de rastros de las seis clases anteriores **por mes de
vida del trabajo**, y se analiza por terciles (uso bajo / medio / alto). Normalizado por duración
porque si no, los trabajos largos saldrían siempre como «más usados».

**Lo que esto no puede contestar, y se dice en limitaciones**: cuántas veces se abrió la aplicación,
cuánto tiempo se estuvo dentro y quién miró qué. No está, no se puede reconstruir y **no se va a
añadir**: registrar eso permitiría reconstruir el horario de trabajo de un doctorando, que es
exactamente lo que la `0038` decidió no hacer. Un artículo con menos resolución es mejor que una
plataforma que vigila.

### 4.4 Covariables

Tipo de trabajo (`work_types.short_name`, `academic_level`), curso (`academic_years.code`), número
de personas en la dirección y si hubo relevo (`work_members`, con `start_date`/`end_date`), número
de estudiantes del trabajo, y si el trabajo usó plantilla.

---

## 5. Cuánta muestra, y qué se puede contestar con ella

Estimación realista para 2029: **60–120 trabajos** cerrados y **80–200 respuestas** de encuesta
(contando dos papeles por trabajo), con una tasa de respuesta que, al ir la encuesta dentro de la
herramienta y avisada al cerrar, debería estar bastante por encima del 30–40 % de una encuesta por
correo.

Lo que eso permite y lo que no, dicho ahora para no prometer de más:

- **Sí**: estadística descriptiva con intervalos de confianza, comparación del SUS con el baremo
  publicado (media 68), comparación estudiante vs. dirección (Mann–Whitney), comparación de
  desenlaces entre cohortes (χ² o Fisher si hay celdas pequeñas), correlaciones de Spearman para
  P3, y tamaños del efecto siempre.
- **No**: modelos de ecuaciones estructurales (piden n ≥ 100 **por grupo**), regresión con muchas
  covariables (una regla prudente es un predictor por cada 10–15 casos: con 80 trabajos, tres o
  cuatro predictores como mucho), ni análisis por subgrupos pequeños («las TFM de 2028» con n = 7
  no es un subgrupo, es una anécdota).
- **Alfa de Cronbach** del SUS y de los cinco ítems de utilidad: se calcula y se informa, que es lo
  primero que pide un revisor de un cuestionario. Para eso la consulta §9.1 saca **los ítems en
  crudo**, no la media: desde una media no se puede calcular.

---

## 6. Plan de análisis, preespecificado

1. **Descriptivos** de todo lo de §4, por tipo de trabajo y curso, con n delante de cada media.
2. **P1**: desenlace (tres grupos de §4.1) × cohorte (pre-plataforma / con plataforma), χ² o prueba
   exacta de Fisher; retraso en días, Mann–Whitney (no se asume normalidad: con 60–120 trabajos y
   retrasos muy sesgados a la derecha, la t de Student sobra). Tamaño del efecto: *r* y *V* de
   Cramer.
3. **P2**: SUS medio e IC 95 %, comparación con 68 mediante prueba de una muestra; estudiante vs.
   dirección con Mann–Whitney; los cinco ítems de utilidad, uno a uno, con corrección de
   comparaciones múltiples (Holm).
4. **P3**: Spearman entre SUS / utilidad y retraso, duración e índice de uso, **a nivel de
   trabajo** (promediando las respuestas del mismo trabajo cuando haya dos). Se informa también el
   caso de discordancia explícita: trabajos con percepción alta y retraso alto, y al revés.
5. **Cualitativo**: codificación temática de los comentarios, con las categorías construidas desde
   el material y no decididas de antemano, e informando cuántos comentarios caen en cada una.
6. **Análisis no previstos**: si se hace alguno, se etiqueta como **exploratorio** en el artículo.
   Esa palabra es la diferencia entre honesto y no honesto.

---

## 7. Amenazas a la validez (escribirlas aquí ahora evita descubrirlas en la revisión)

1. **Autoselección de la dirección.** Quien adopta una plataforma de seguimiento probablemente ya
   dirigía con más método. Una parte de cualquier diferencia a favor es del director, no de la
   herramienta. No se puede eliminar; se declara y, si el n lo permite, se ajusta por director.
2. **El investigador es parte interesada**, y además dirige muchos de los trabajos y administra el
   grupo. Es la amenaza más seria y no tiene arreglo técnico: se declara en limitaciones, el
   instrumento es uno publicado y no uno propio, la encuesta se contesta **con la calificación ya
   puesta** y este protocolo se cierra antes de ver los datos.
3. **Comparación histórica frágil.** Las promociones anteriores difieren en más cosas que la
   plataforma (temas, financiación, personas, pandemia). La comparación se limita a los mismos
   tipos de trabajo y el mismo grupo, y aun así es **asociación y no causa**, dicho con esas
   palabras en el resumen.
4. **Deseabilidad social.** Contesta gente a la que le ha dirigido el trabajo quien administra el
   grupo. Mitigado en parte (ítems sobre el sistema, no sobre personas; nota ya puesta; la
   dirección no ve nada), no eliminado.
5. **Datos ausentes no aleatorios.** Quien abandona un trabajo es justamente quien no contesta la
   encuesta. Se informa la tasa de respuesta **por desenlace**, no solo la global, porque ahí es
   donde se ve el sesgo.
6. **El dato que se mide porque existe.** La calificación está, pero medir la eficacia de una
   herramienta con una nota que pone quien la usa es circular. Se informa como descriptivo.

---

## 8. Ética y protección de datos

- **Autorización**: el estudio se somete al **Comité de Ética de la Investigación de la Universidad
  de Valladolid** antes de analizar nada con fines de publicación. La recogida en sí es gestión
  académica ordinaria; lo que necesita visto bueno es el **cambio de finalidad**.
- **Base jurídica** de la gestión: misión de interés público (docencia). Del estudio:
  **consentimiento** para la encuesta, e interés legítimo en investigación para los datos de
  proceso, siempre seudonimizados y agregados.
- **Consentimiento**: el de la encuesta está en la propia herramienta, en una columna con
  `CHECK (consentimiento)` — una fila sin él no entra en la tabla. El texto, en el anexo A.
- **Seudonimización**: ninguna consulta de publicación saca nombres ni títulos (los títulos
  identifican el tema y, con él, a la persona). Las consultas ya escritas así son §7.2 y §9.1–9.4
  de `EXPORTACION.md`.
- **Lo que no sale nunca de la plataforma**: las notas privadas de supervisión
  (`meeting_private_notes`) y el último acceso (`profile_access`). Ninguna de las dos está en
  ninguna consulta de exportación, y es deliberado.
- **Tamaño de celda**: no se publica ninguna celda con menos de 5 casos en tablas cruzadas; con un
  grupo pequeño, «el TFG dirigido por X en 2027» identifica a una persona sin nombrarla.
- **Conservación**: los datos de la encuesta se conservan mientras dure el estudio y su revisión
  (cinco años desde la publicación, por reproducibilidad); los de gestión, lo que dure el
  expediente académico.
- **Derechos**: quien contestó puede pedir que se retire su respuesta escribiendo a la dirección del
  grupo. **La plataforma no deja borrarla a nadie**, tampoco a quien administra (no hay política de
  `delete`), así que retirarla es un acto deliberado en la base de datos y queda constancia.
- **El conflicto de papeles**, otra vez y por escrito: quien administra el grupo dirige trabajos, de
  modo que para sus propios estudiantes «lo lee la administración» significa «lo lee su director».
  El formulario lo dice con esas palabras. En el artículo va en limitaciones, no en una nota al pie.

---

## 9. La línea base pre-plataforma: lo único que caduca

**El problema.** P1 compara con las promociones anteriores, y de esas promociones no hay nada en la
base de datos. Esos datos existen hoy en actas, correos y memoria, y se degradan rápido: dentro de
tres años, «¿cuándo empezó aquel TFM y cuándo lo defendió?» ya no lo sabe nadie con precisión.

**Lo mínimo que hay que recoger por cada trabajo anterior** (seis campos, nada más):

1. tipo (TFG / TFM / tesis), 2. curso académico, 3. fecha de inicio, 4. fin **previsto** inicial,
5. fin real (o abandono), 6. desenlace según la lista de la `0040`.

La calificación, si está a mano, mejor; no es imprescindible.

**Cómo meterlos**: la aplicación ya permite crear trabajos con fechas pasadas y marcarles estado
terminal y desenlace, así que no hace falta nada nuevo. Si son más de treinta, compensa un `insert`
directo en el panel de Supabase, y entonces hay que crear el trabajo **y** sus `work_members`
(`app.crear_trabajo` lo hace en una sola operación y deja la dirección puesta).

**Cómo se distinguirán después de los «de verdad»**: por el curso académico, y porque no tendrán ni
tareas, ni reuniones, ni historia (`work_history` empieza el día que se crea la fila). Esa ausencia
es, de hecho, lo que marca la cohorte.

**Decisión pendiente, y es tuya**: cuántos cursos hacia atrás. Tres cursos es lo razonable; cinco,
si las actas lo permiten sin inventar nada. **Un dato reconstruido de memoria es peor que ninguno**:
si de un trabajo no se sabe la fecha de inicio, ese trabajo no entra, y se declara cuántos quedaron
fuera por eso.

---

## 10. Calendario y lo que queda por decidir

| Cuándo | Qué |
|---|---|
| Ahora | Protocolo cerrado (este documento) |
| Ahora | Artículo A: se puede empezar a redactar ya |
| Primer trimestre de 2027 | Línea base pre-plataforma (§9), mientras las actas estén a mano |
| 2027 | Primeras respuestas de encuesta; **no se miran los resultados** más que para comprobar que la recogida funciona |
| Mediados de 2028 | Revisión intermedia: tasa de respuesta y n previsto. Si la tasa es mala, se arregla la recogida (recordatorio), no el análisis |
| 2029 | Cierre de datos, análisis según §6, artículo B |

**Lo que queda por decidir y no decido yo** (en orden de urgencia):

1. **Cuántos cursos de línea base** (§9). Caduca.
2. **Si se somete a la CEI ahora o al analizar.** Ahora es más trabajo y más tranquilo; algunos
   comités prefieren ver el protocolo antes de la recogida, y este ya lo está.
3. **Destino del artículo A**, que condiciona el formato (JOSS es corto y con revisión abierta;
   *SoftwareX* pide estructura fija).
4. **Si se amplía a otros grupos de la UVa.** Multiplicaría el n y quitaría de encima la amenaza
   número 1 (la autoselección del director), porque habría varios directores. También convierte el
   estudio en multicéntrico, con lo que eso supone de permisos.

---

## 11. Cambios al protocolo

Cualquier cambio posterior a hoy va aquí, con fecha y motivo. Un protocolo que se puede cambiar sin
dejar rastro no sirve para nada.

| Fecha | Qué cambió | Por qué |
|---|---|---|
| 15-12-2026 | Versión inicial | — |

---

## Anexo A · Hoja de información y consentimiento (encuesta)

> Texto para el comité de ética. La versión corta, la que se lee dentro de la aplicación, está en
> `src/features/surveys/survey-page.tsx` y dice lo mismo en menos palabras: si alguna vez dejan de
> decir lo mismo, manda esta y hay que corregir la pantalla.

**Título del estudio**: Seguimiento estructurado de trabajos académicos: resultados de proceso y
utilidad percibida de una plataforma de supervisión.

**Responsable**: Javier Gómez Pilar, Grupo de Ingeniería Biomédica, Universidad de Valladolid.

**Qué te pedimos.** Contestar un cuestionario de dieciséis preguntas sobre la plataforma que has
usado durante tu trabajo. Se tarda unos cuatro minutos y se contesta una sola vez, cuando el trabajo
ya está cerrado.

**Por qué a ti.** Porque has participado en un trabajo académico dirigido con esta plataforma, como
estudiante o como dirección.

**Es voluntario.** No contestar no tiene ninguna consecuencia de ningún tipo. Cuando se te pregunta,
el trabajo ya está cerrado y la calificación, puesta: tu respuesta no puede afectar a tu evaluación.

**Quién lee tus respuestas.** Las lee **quien administra el grupo de investigación**, que en este
grupo **dirige también trabajos**. Te lo decimos con claridad para que lo sepas al escribir. **La
dirección de tu trabajo no ve tus respuestas, ni siquiera si has contestado**, y esto no es una
promesa de intenciones: la base de datos no se lo permite, y hay pruebas automáticas que lo
comprueban en cada actualización.

**Qué se hace con ellas.** Mejorar la herramienta y, posiblemente, publicar un estudio sobre cómo se
dirigen estos trabajos. En cualquier publicación los datos salen **agregados y sin nombres**, y no
se publica ningún recuento con menos de cinco casos. Tus respuestas se guardan junto a datos del
trabajo (tipo, curso, duración, si se retrasó), no junto a tu nombre.

**Una sola vez.** Una vez enviada no se puede modificar ni volver a enviar: queremos tu impresión,
no una respuesta pulida. Si te arrepientes de algo que escribiste, escríbenos y lo retiramos a mano.

**El comentario libre.** Escribe lo que quieras sobre la herramienta. Te pedimos que **no incluyas
nombres de personas**: si hay algo sobre alguien, cuéntanoslo por otro medio.

**Tus derechos.** Puedes pedir acceso, rectificación o supresión de tus respuestas escribiendo a la
dirección del grupo. También puedes reclamar ante la Agencia Española de Protección de Datos.

**Al enviar el cuestionario** declaras que has leído esta información y que participas
voluntariamente.
