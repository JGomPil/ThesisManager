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

## 1. Objetivo, preguntas e hipótesis

> **Tercera versión, 15-12-2026 por la noche** (§11). Las dos anteriores se cayeron por el mismo
> motivo, y conviene dejarlo escrito: **hipótesis sobre variables que en este contexto no varían**.
> La primera ponía en el centro la comparación con promociones anteriores; la segunda, el
> aplazamiento de la fecha prevista —y en un TFG la fecha la pone la convocatoria y no se mueve
> nunca—. Esta versión solo usa variables de las que Javier confirma que varían.

### 1.0 Dos variables que NO se usan, y por qué

Decirlo antes que nada, porque las dos son las que cualquiera usaría por defecto:

- **La calificación, no.** En este grado casi todos los TFG acaban con un diez. Una variable sin
  varianza no puede ser la medida de eficacia de nada, y usarla produciría un «no se encontraron
  diferencias» que no significa nada. Se informa su distribución —ese dato es, en sí mismo, parte
  del resultado— y no entra en ningún contraste.
- **El aplazamiento de la fecha prevista, tampoco.** La fecha de fin la fija la convocatoria. El
  retraso en este contexto no existe en días: existe en **convocatorias**, y así se mide.

### 1.1 Objetivo

**General.** Describir, con datos de evento, **cuándo ocurre realmente el trabajo** de un proyecto
académico dirigido —no cuánto se tarda, que lo fija el calendario, sino cómo se reparte en el
tiempo disponible—, y determinar si ese ritmo se relaciona con el desenlace institucional y con lo
que estudiantes y dirección perciben de la herramienta que lo registra.

**Específicos.**

- **O1.** Caracterizar la distribución temporal de la actividad registrada a lo largo de la vida de
  un trabajo, y comparar esa forma entre tipos de trabajo con y sin fecha impuesta.
- **O2.** Determinar si el ritmo se asocia con **defender en la convocatoria ordinaria**.
- **O3.** Medir usabilidad y utilidad percibida, por separado para estudiantes y dirección.
- **O4.** Contrastar si lo percibido y lo ocurrido se corresponden en los mismos trabajos.

### 1.2 Preguntas e hipótesis

**RQ1 — ¿Cuándo ocurre lo que ocurre?** Con fecha de entrega fija, lo que varía no es *cuánto* se
tarda sino **cómo se reparte** el trabajo en el tiempo disponible.

La medida, definida ahora: para cada trabajo se toma cada rastro con fecha —tarea completada,
versión entregada, comentario— y se sitúa en la vida del trabajo como una fracción entre 0 (inicio)
y 1 (cierre). El **centro de gravedad** es la media de esas posiciones. 0,5 es el reparto uniforme;
por encima, el trabajo se acumula al final.

- **H1.** El centro de gravedad es **mayor que 0,5**.
  *Contraste*: Wilcoxon de una muestra contra 0,5, con IC de la mediana.
  *Por qué importa*: pone número a algo que todo el mundo cree saber, y lo pone **por trabajo**, lo
  que permite usarlo como señal y no solo como queja. Si saliera ≈ 0,5, el resultado sería más
  interesante todavía, porque contradice la creencia universal del profesorado.
- **H1b** *(exploratoria)*. El apelotonamiento es **mayor en los trabajos con fecha impuesta**
  (TFG, TFM) que en las tesis doctorales, que no tienen convocatoria.
  *Contraste*: Mann–Whitney entre los dos regímenes de plazo.
  *Por qué*: es un contraste interno que el propio catálogo de tipos regala, y separa «así son los
  estudiantes» de «así es un plazo impuesto». La *n* de tesis será pequeña: por eso es exploratoria
  y se informará con su intervalo, no con una conclusión.

**RQ2 — ¿Predice el ritmo el desenlace institucional?** El desenlace aquí no es la nota, es **en qué
convocatoria se defiende**: ordinaria (junio/julio), extraordinaria (septiembre) o ninguna.

- **H2.** Los trabajos defendidos en la **convocatoria ordinaria** tienen el centro de gravedad
  **más temprano** que los defendidos en la extraordinaria o no defendidos.
  *Contraste*: Kruskal–Wallis entre los tres grupos y, si procede, comparación por pares con Holm.
  *Por qué importa*: si se sostiene, hay una señal observable **en enero** sobre algo que se decide
  en junio, y eso es accionable. Si no se sostiene, también sirve: significa que el apelotonamiento
  es universal y no distingue a quien llega de quien no.

**RQ3 — ¿Cómo valoran la herramienta los dos papeles?**

- **H3.** El SUS medio es **mayor o igual que 68**, el valor de referencia del baremo.
  *Contraste*: prueba de una muestra contra 68, con IC del 95 %.
- **H4.** La **dirección** declara **más utilidad percibida** que el estudiantado.
  *Contraste*: Mann–Whitney por papel, y después ítem a ítem con Holm.
  *Por qué esa dirección*: el problema de coordinación está concentrado en quien lleva doce
  trabajos; quien tiene uno puede vivir la herramienta como un sitio más donde rendir cuentas. Si
  sale al revés, es un resultado **contra** la sospecha de que se percibe como vigilancia.

**RQ4 — ¿Se corresponden lo percibido y lo ocurrido?** *Es la pregunta principal.*

- **H5.** La utilidad percibida (a nivel de trabajo) **no alcanza asociación moderada**
  (|ρ| < 0,30) con el centro de gravedad.
  *Contraste*: Spearman con IC del 95 % por *bootstrap*; y comparación de la utilidad percibida
  entre convocatorias. **Interpretación preespecificada**: con este *n* no se puede «demostrar» una
  nula, así que lo que se declara es si el IC **excluye** ρ = 0,50; en ese caso se concluye que la
  satisfacción **no sustituye** a la medida de proceso. Si aparece asociación moderada o alta, H5
  queda falsada y se dice con esas palabras.
  *Por qué se predice la discordancia*: la satisfacción con una herramienta mide la experiencia de
  usarla, no el resultado del proceso al que acompaña. Predecirlo por escrito, antes de ver nada,
  es lo que hace que el resultado valga.

### 1.3 Lo que esta medida NO es, y hay que decirlo en el artículo

**Mide actividad registrada, no trabajo.** Quien escribe la memoria tres semanas sin tocar la
plataforma no aparece. Lo que se está midiendo es el **ritmo con que el trabajo se hace visible en
la supervisión**, que para una plataforma de supervisión es el constructo pertinente, pero no es lo
mismo que esfuerzo y no se puede presentar como tal.

**Las reuniones quedan fuera de la medida.** En este grupo no se registran con regularidad
—confirmado por Javier—, así que incluirlas metería ruido con forma de dato. Los rastros que sí
deja la herramienta por sí sola son tareas, entregas y comentarios, y con esos tres se construye
todo. Se informará la **cobertura**: cuántos trabajos tienen suficientes rastros para calcular el
centro de gravedad.

**Regla de inclusión fijada ahora**: un trabajo entra en RQ1, RQ2 y RQ4 si tiene **al menos cinco
rastros con fecha**. Con menos, el centro de gravedad es un accidente. Los excluidos por esta regla
se cuentan y se describen aparte, nunca se ignoran en silencio.

---

## 2. Un solo artículo

**Decisión del 15-12-2026** (ver §11). Un artículo, en inglés, para una **revista de docencia**:
*IEEE Transactions on Education* como destino principal, con *Computers & Education* y *Assessment
& Evaluation in Higher Education* como alternativas según hacia dónde tiren los resultados. Envío
en **2029**, con los datos cerrados. El borrador y sus notas están en [`ARTICULO.md`](ARTICULO.md),
y el manuscrito con figuras en `docs/articulo/`.

**El artículo de herramienta para *SoftwareX* o *JOSS* queda descartado.** La plataforma ya está
depositada en Zenodo y es citable, que era el 80 % de lo que ese artículo daba; y partir el trabajo
en dos habría dejado un artículo de software sin evidencia y otro de docencia que se cita a sí
mismo para no describir la herramienta otra vez.

**Qué se conserva de aquel borrador**: la descripción del modelo de permisos y del registro del
proceso —que en un artículo de docencia no son la contribución, pero sí el apartado de diseño de la
intervención— y dos de sus tres figuras.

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

### 4.1 De ritmo (RQ1) — las que no existirían sin fechas en cada rastro

| Variable | De dónde sale | Notas |
|---|---|---|
| **Centro de gravedad** | Media de la posición relativa de cada rastro con fecha | **La variable de H1.** Posición = (fecha del rastro − `start_date`) / (cierre − `start_date`). 0,5 es reparto uniforme |
| **Fracción del último cuarto** | Rastros con posición > 0,75, sobre el total | Descriptiva, para enseñar la forma sin depender de un solo número |
| **Nº de rastros** | Recuento | Regla de inclusión: **≥ 5**. Se informa cuántos trabajos quedan fuera |
| **Silencio inicial** | (Primer rastro − `start_date`) / duración | Cuánto tarda en aparecer la primera señal. Descriptiva y, probablemente, reveladora |
| **Régimen de plazo** | `work_types.academic_level` | Fecha impuesta (TFG, TFM) frente a sin convocatoria (tesis). La variable de H1b |

**Los rastros son tres clases, y solo tres**: tareas completadas (`tasks.completed_at`), versiones
entregadas (`document_versions.submitted_at`) y comentarios (`comments.created_at`). **Las
reuniones quedan fuera** porque en este grupo no se registran con regularidad, y un dato recogido a
medias es peor que ninguno: parece dato.

### 4.2 De resultado (RQ2)

| Variable | De dónde sale | Notas |
|---|---|---|
| **Convocatoria** | `defense_date` o `actual_end_date` contra el calendario del curso | Tres valores: **ordinaria** (junio/julio), **extraordinaria** (septiembre), **no defendió**. Es la forma en que el retraso existe de verdad en un TFG |
| **Desenlace** | `academic_works.closure_reason` (`0040`) | Agrupado en tres, decidido ahora: terminado, no terminado, continuó en otro sitio |
| **Duración** | `actual_end_date − start_date` | Descriptiva. Con convocatoria fija varía poco, y por eso no es resultado |
| ~~**Calificación**~~ | `work_members.grade` | **NO se usa como resultado.** En este grado casi todo son dieces: se informa la distribución y ahí acaba su papel |

### 4.3 De percepción (RQ3) y el puente (RQ4)

| Variable | De dónde sale | Notas |
|---|---|---|
| **SUS** (0–100) | Los diez `survey_responses.sus_01…sus_10` | En crudo; la fórmula en `EXPORTACION.md` §9.1 y en `src/domain/surveys/instrumento.ts`, con pruebas |
| **Utilidad percibida** | Los cinco `util_*` | 1–5. Se informan por separado **y** como media |
| **Papel** | `survey_responses.respondent_role` | La redacción de los cinco ítems cambia según el papel, a propósito |
| **Comentario** | `survey_responses.comentario` | Codificación temática |
| **Tasa de respuesta** | Elegibles contra respondidas | **Se informa siempre**, global y por desenlace |

**El puente (H5)** cruza la utilidad percibida con el **centro de gravedad**, a nivel de trabajo.
No con la nota, que no varía, ni con días de retraso, que no existen.

### 4.4 Covariables

Tipo de trabajo (`work_types.short_name`, `academic_level`), curso (`academic_years.code`), número
de personas en la dirección y si hubo relevo (`work_members`, con `start_date`/`end_date`), número
de estudiantes del trabajo, y si el trabajo instanció plantilla (`tasks.template_task_id`).

**Lo que no se puede contestar, y se dice en limitaciones**: cuántas veces se abrió la aplicación,
cuánto se estuvo dentro y quién miró qué. `profile_access` guarda **una sola fecha** por persona,
la última, por decisión de privacidad deliberada (`0038`), y **no se va a cambiar**: registrar eso
permitiría reconstruir el horario de trabajo de un doctorando. Un artículo con menos resolución es
mejor que una plataforma que vigila.

---

## 5. Cuánta muestra, y qué se puede contestar con ella

Estimación realista para 2029: **60–120 trabajos** cerrados y **80–200 respuestas** de encuesta
(contando dos papeles por trabajo), con una tasa de respuesta que, al ir la encuesta dentro de la
herramienta y avisada al cerrar, debería estar bastante por encima del 30–40 % de una encuesta por
correo.

Lo que eso permite y lo que no, dicho ahora para no prometer de más:

- **Sí**: descriptivos con intervalos de confianza; el contraste del centro de gravedad contra
  0,5 (H1), que con 60–120 trabajos tiene potencia de sobra porque es de una sola muestra;
  comparación del SUS con el baremo (68); estudiantado frente a dirección (Mann–Whitney); el
  ritmo por convocatoria (H2), que es lo más justo de potencia y por eso se informa con intervalos
  y no solo con una *p*; Spearman para el puente; y tamaños del efecto siempre.
- **No**: modelos de ecuaciones estructurales (piden n ≥ 100 **por grupo**), regresión con muchas
  covariables (una regla prudente es un predictor por cada 10–15 casos: con 80 trabajos, tres o
  cuatro predictores como mucho), ni análisis por subgrupos pequeños («las TFM de 2028» con n = 7
  no es un subgrupo, es una anécdota). Tampoco **H1b con las tesis**: serán unas pocas, y por eso
  va declarada exploratoria desde ahora y no cuando el resultado decepcione.
- **Alfa de Cronbach** del SUS y de los cinco ítems de utilidad: se calcula y se informa, que es lo
  primero que pide un revisor de un cuestionario. Para eso la consulta §9.1 saca **los ítems en
  crudo**, no la media: desde una media no se puede calcular.

---

## 6. Plan de análisis, preespecificado

Uno por hipótesis, en este orden, y nada más. Lo que no esté aquí y se haga igual se etiqueta como
**exploratorio** en el artículo; esa palabra es la diferencia entre honesto y no honesto.

| # | Qué se contrasta | Prueba | Tamaño del efecto |
|---|---|---|---|
| 0 | Descriptivos de todo §4 por tipo y curso, con la *n* delante de cada media. Incluye la **distribución de la calificación**, que se informa y no se contrasta | — | — |
| H1 | Centro de gravedad contra 0,5 | Wilcoxon de una muestra | *r*, y la mediana con IC |
| H1b | Centro de gravedad, fecha impuesta contra sin convocatoria | Mann–Whitney | *r*, con IC (exploratoria) |
| H2 | Centro de gravedad por convocatoria (ordinaria / extraordinaria / no defendió) | Kruskal–Wallis; pares con Holm | ε², y *r* por par |
| H3 | SUS medio contra 68 | Una muestra | *d*, e IC del 95 % |
| H4 | Utilidad percibida, dirección contra estudiantado | Mann–Whitney; luego ítem a ítem con Holm | *r* |
| H5 | Utilidad percibida × centro de gravedad, **a nivel de trabajo** | Spearman con IC *bootstrap*; y utilidad por convocatoria | ρ, y el recuento de los cuatro cuadrantes |

**Decisiones que se toman ahora para no tomarlas luego:**

- **Nada de normalidad.** Pruebas no paramétricas desde el principio. Mirar la distribución para
  elegir la prueba es elegir la prueba por el resultado.
- **Cobertura antes que nada.** Lo primero que se informa es cuántos trabajos superan la regla de
  los cinco rastros. Si la supera menos del 70 %, RQ1 y RQ2 pasan a exploratorias **enteras**, y
  así se dirá: una medida de ritmo calculada sobre la mitad de la muestra describe a esa mitad.
- **Promediado a nivel de trabajo** para H5, con el análisis repetido por papel como sensibilidad.
  Las dos versiones se informan, salga lo que salga.
- **Holm dentro de cada familia**: los cinco ítems de utilidad son una familia; las comparaciones
  por pares de H2, otra. Entre familias no se corrige.
- **Ausentes**: no se imputa nada. Se informa cuántos faltan en cada variable y la tasa de
  respuesta **por desenlace**, que es donde se ve el sesgo de que quien abandona no contesta.
- **Alfa de Cronbach** del SUS y de los cinco ítems de utilidad.
- **Cualitativo**: codificación temática de los comentarios, categorías construidas desde el
  material, con el recuento de cada una. Dos codificadores si se puede, y entonces el acuerdo.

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
6. **El dato que se mide porque existe.** La calificación está, pero además de ser circular
   —la pone quien usa la herramienta— en este grado **no varía**: casi todo son dieces. Se informa
   su distribución como descriptivo y no entra en ningún contraste. Que media literatura de
   herramientas docentes use la nota como medida de eficacia sin comprobar antes que tiene
   varianza es, de hecho, algo que merece un párrafo en la discusión.
7. **La actividad registrada no es el trabajo.** Quien escribe la memoria tres semanas sin tocar
   la plataforma no aparece. Se mide el ritmo con que el trabajo **se hace visible en la
   supervisión**, que es el constructo pertinente para una plataforma de supervisión, y se dice
   con esas palabras; no se presenta como esfuerzo.
8. **Cobertura desigual de los rastros.** Las reuniones quedaron fuera por no registrarse. Si
   tareas, entregas y comentarios resultan también escasos en parte de la muestra, el centro de
   gravedad de esos trabajos es un accidente: de ahí la regla de los cinco rastros y la
   comprobación de cobertura de septiembre de 2027.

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
| Septiembre de 2027 | **Primera comprobación de cobertura**: ¿cuántos trabajos cerrados superan los cinco rastros? Es lo único que puede tumbar RQ1 y RQ2, y en 2027 todavía se puede hacer algo (una plantilla de tareas por tipo, por ejemplo). En 2029 ya no |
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
| 15-12-2026 (mañana) | Versión inicial | — |
| 15-12-2026 (tarde) | §1 reescrita: objetivo, cuatro preguntas y **seis hipótesis** con su contraste, donde antes había tres preguntas y ninguna hipótesis | Sin hipótesis escritas antes de los datos no hay preespecificación que valga: «lo comparamos todo y contamos lo que salió» es selección. Y al escribirlas se vio que las que se sostienen con datos de evento (H1, H2, H5) no son las que estaban en el centro |
| 15-12-2026 (tarde) | La comparación histórica pasa de **pregunta principal** a **secundaria** (RQ4), y RQ3 pasa a principal | Es recuerdo y no dato, está confundida y no tiene potencia (§1.3). Apoyar el artículo en ella era apoyarlo en su parte más débil |
| 15-12-2026 (tarde) | Dos artículos → **uno**, en inglés, revista de docencia, 2029 | Decisión de Javier. El de software sobraba teniendo el depósito de Zenodo |
| 15-12-2026 (noche) | **Fuera las hipótesis de aplazamiento** (H1, H2 de la versión de la tarde) | Javier: en un TFG la fecha la pone la convocatoria y no se mueve casi nunca. Una hipótesis sobre una variable sin varianza no se puede contrastar, y habríamos llegado a 2029 para descubrir que los dos contrastes salen vacíos |
| 15-12-2026 (noche) | **Fuera la calificación como medida de eficacia** | Javier: en este grado casi todos los TFG acaban con un diez. Se informa su distribución, que ya es un resultado, y no entra en ningún contraste |
| 15-12-2026 (noche) | **Fuera las reuniones** de las medidas de actividad | Javier: no se registran casi nunca. Un dato recogido a medias es peor que ninguno, porque parece dato |
| 15-12-2026 (noche) | Nueva RQ1: **el ritmo** (centro de gravedad de la actividad registrada), y RQ2: la **convocatoria** en vez de los días de retraso | Es lo que varía de verdad con fecha de entrega fija, y las dos salen de rastros que la herramienta deja sola: tareas, entregas y comentarios |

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
