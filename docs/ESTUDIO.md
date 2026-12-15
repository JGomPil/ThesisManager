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

> **Revisado el 15-12-2026 por la tarde** (ver §11). La versión de la mañana tenía tres preguntas y
> ninguna hipótesis, y ponía en el centro la comparación con las promociones anteriores. Está
> cambiado por lo que se explica en §1.3: esa comparación es la parte más débil del estudio y no
> puede sostener un artículo.

### 1.1 Objetivo

**General.** Determinar si instrumentar la dirección de trabajos académicos —registrar el proceso,
y no solo su estado actual— produce un retrato utilizable de cómo transcurren realmente esos
trabajos, y si el juicio que sus participantes hacen de la herramienta se corresponde con lo que
objetivamente les pasó.

**Específicos.**

- **O1.** Caracterizar, con datos de evento y no de recuerdo, **cómo evoluciona la fecha prevista
  de fin** de un trabajo a lo largo de su vida, y cómo se distribuyen los desenlaces.
- **O2.** Medir la **usabilidad** y la **utilidad percibida** de la plataforma, por separado para
  estudiantes y para dirección.
- **O3.** Contrastar **si lo percibido y lo ocurrido se corresponden** en los mismos trabajos.
- **O4.** *(secundario)* Comparar desenlaces y plazos con las promociones **anteriores** a la
  plataforma del mismo grupo.

### 1.2 Preguntas e hipótesis

Cada hipótesis lleva al lado cómo se contrasta. Si una hipótesis no se puede falsar con las
variables de §4, no es hipótesis y no está aquí.

**RQ1 — ¿Cómo se retrasa un trabajo?** No *cuánto*: **cómo**. Cuándo se mueve por primera vez la
fecha prevista de fin, cuántas veces se mueve y si eso anuncia algo.

- **H1.** Entre los trabajos cuya fecha prevista de fin se movió alguna vez, **el primer
  movimiento ocurre antes de la mitad** de la duración inicialmente prevista.
  *Contraste*: posición relativa del primer movimiento, Wilcoxon de una muestra contra 0,5.
  *Por qué importa*: si el retraso se anuncia pronto, el registro sirve de aviso y la dirección
  puede actuar; si solo aparece al final, el registro es una autopsia. Las dos respuestas son
  publicables y las dos cambian lo que uno hace el lunes.
- **H2.** El **número de aplazamientos** se asocia positivamente con el retraso total, y los
  trabajos que aplazaron **dos o más veces** acaban en desenlace de no finalización con más
  frecuencia que los que aplazaron menos.
  *Contraste*: Spearman; y tabla 2×2 (≥2 aplazamientos × finalizado/no) con prueba exacta de
  Fisher y *V* de Cramer.
  *Por qué importa*: si se sostiene, da una **regla de aviso** utilizable por cualquier director,
  con plataforma o sin ella: «al segundo aplazamiento, siéntate con él».

**RQ2 — ¿Cómo valoran la herramienta los dos papeles?**

- **H3.** El SUS medio es **mayor o igual que 68**, el valor de referencia del baremo publicado.
  *Contraste*: prueba de una muestra contra 68, con IC del 95 % y tamaño del efecto.
- **H4.** La **dirección** declara **más utilidad percibida** que el estudiantado.
  *Contraste*: Mann–Whitney por papel sobre la media de utilidad, y después ítem a ítem con Holm.
  *Por qué esa dirección y no la contraria*: el problema de coordinación que la plataforma resuelve
  está concentrado en quien dirige —que lleva doce trabajos a la vez—, mientras que quien tiene un
  solo trabajo puede vivirla como un sitio más donde rendir cuentas. Si sale al revés, es un
  resultado **contra** la sospecha de que estas herramientas se perciben como vigilancia, y
  entonces hay que decirlo así de claro.

**RQ3 — ¿Se corresponden lo percibido y lo ocurrido?** *Es la pregunta principal.*

- **H5.** La asociación entre utilidad percibida (a nivel de trabajo) y los indicadores objetivos
  de plazo **no alcanza magnitud moderada** (|ρ| < 0,30).
  *Contraste*: Spearman con IC del 95 % por *bootstrap*. **Interpretación preespecificada**: con
  este *n* no se puede «demostrar» una nula; lo que se declara es si el IC **excluye** ρ = 0,50, en
  cuyo caso se concluye que la satisfacción **no sustituye** a la medida de proceso. Si aparece una
  correlación moderada o alta, H5 queda falsada y se dice con esas palabras.
  *Por qué se predice la discordancia*: medir la satisfacción con una herramienta mide la
  experiencia de usarla, no el resultado del proceso al que acompaña. Predecirlo por escrito, antes
  de ver nada, es lo que hace que el resultado valga; encontrarlo después y presentarlo como
  hallazgo sería contar una casualidad.
- **H6** *(exploratoria)*. Los trabajos del tercil **alto** de intensidad de uso se retrasan menos
  que los del tercil bajo.
  *Contraste*: Kruskal–Wallis por terciles. Se informa **siempre** como asociación y nunca como
  efecto: quien más usa la herramienta es probablemente quien más implicado está, y eso explicaría
  lo mismo.

**RQ4 *(secundaria)* — ¿Y comparado con antes?** Desenlace y retraso frente a las promociones
pre-plataforma del mismo grupo y los mismos tipos de trabajo. Sin hipótesis direccional, porque no
hay base para predecir el tamaño y porque el diseño no permite atribuir la diferencia a la
plataforma. Se informa con sus intervalos y con las amenazas de §7 al lado.

### 1.3 Por qué la comparación histórica deja de ser el centro

Lo era en la primera versión de este documento, y era un error. Tres razones, por orden de peso:

1. **Es recuerdo, no dato.** La línea base hay que reconstruirla de actas y correos, y la variable
   que más importa —la fecha de fin **inicialmente** prevista— es justamente la que no está escrita
   en ninguna parte para los trabajos de antes. Comparar un dato de evento con un dato reconstruido
   favorece sistemáticamente al presente, que es la mano que mece el resultado.
2. **Está confundida hasta el fondo.** Las promociones anteriores difieren en temas, financiación,
   personas y una pandemia, y ninguna de las dos cohortes se eligió.
3. **No tiene potencia.** Con 40–80 trabajos por lado y tres categorías de desenlace solo se
   detectarían diferencias enormes; y una diferencia enorme aquí sería más sospechosa que
   convincente.

Lo que sí sostienen los datos que la plataforma genera de verdad es **RQ1 y RQ3**: un retrato de
evento, dentro de la cohorte, sin recuerdo de por medio, y su cruce con la percepción. El artículo
se apoya en esos dos y lleva RQ4 como comparación secundaria y declaradamente frágil.

**Esto no significa que la línea base sobre.** Sigue mereciendo la pena recogerla (§9) y sigue
caducando: una comparación frágil **declarada como frágil** añade contexto, y si al final no se
puede recoger, el artículo se sostiene sin ella. Lo que no se puede es construirlo encima.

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

### 4.1 De resultado (P1)

| Variable | De dónde sale | Notas |
|---|---|---|
| **Desenlace** | `academic_works.closure_reason` (`0040`) | Lista cerrada de ocho valores. Se agrupa en tres: *terminado* (`DEFENDIDO`, `ENTREGADO`), *no terminado* (`ABANDONO`, `NO_PRESENTADO`, `BAJA_ACADEMICA`) y *continuó en otro sitio* (`CAMBIO_DE_TEMA`, `CAMBIO_DE_DIRECCION`). Agrupación **decidida ahora**, no después de ver los recuentos |
| **Retraso** | `academic_works.actual_end_date − expected_end_date` | En días. El `expected_end_date` de referencia es **el primero que se escribió**, que solo se puede saber por `work_history` (`0039`): el de la fila de hoy ya está movido |
| **Veces que se movió el fin previsto** | `work_history` con `field = 'expected_end_date'` | La variable que no existiría sin la `0039`. Consulta §7.1 de `EXPORTACION.md` |
| **Posición relativa del primer aplazamiento** | `(changed_at del primer cambio de expected_end_date − start_date) / (primer expected_end_date − start_date)` | **La variable de H1.** 0 = el primer día; 1 = el día del plazo original; > 1 = se movió cuando ya iba tarde. Solo existe gracias a que `work_history` guarda también el valor **inicial**, con su fecha (`0039`, líneas 159–168) |
| **Aplazó dos o más veces** | Recuento de cambios de `expected_end_date` ≥ 2 | **La variable de H2**, dicotomizada *antes* de ver los datos para que el punto de corte no se elija por conveniencia |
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

Uno por hipótesis, en este orden, y nada más. Lo que no esté aquí y se haga igual se etiqueta como
**exploratorio** en el artículo; esa palabra es la diferencia entre honesto y no honesto.

| # | Qué se contrasta | Prueba | Tamaño del efecto |
|---|---|---|---|
| 0 | Descriptivos de todo §4, por tipo y curso, con la *n* delante de cada media | — | — |
| H1 | Posición relativa del primer aplazamiento vs. 0,5 | Wilcoxon de una muestra | *r*, y la mediana con IC |
| H2a | Nº de aplazamientos × retraso total | Spearman | ρ con IC *bootstrap* |
| H2b | (≥2 aplazamientos) × (finalizado / no) | Fisher exacta | *V* de Cramer, y RR |
| H3 | SUS medio vs. 68 | Una muestra (Wilcoxon si hay asimetría) | *d*, e IC del 95 % de la media |
| H4 | Utilidad percibida, dirección vs. estudiantado | Mann–Whitney; después ítem a ítem con **Holm** | *r* |
| H5 | Utilidad percibida × retraso, duración e índice de uso, **a nivel de trabajo** | Spearman, IC *bootstrap* | ρ, y el recuento de los cuatro cuadrantes de discordancia |
| H6 | Retraso por terciles de intensidad de uso | Kruskal–Wallis | ε² |
| RQ4 | Desenlace × cohorte; retraso × cohorte | χ² o Fisher; Mann–Whitney | *V* de Cramer; *r* |

**Decisiones que se toman ahora para no tomarlas luego:**

- **Nada de normalidad.** Con 40–80 trabajos y retrasos sesgados a la derecha, las pruebas son no
  paramétricas desde el principio. No se mira la distribución para decidir la prueba: eso es
  elegir la prueba por el resultado.
- **Promediado a nivel de trabajo** para H5: cuando un trabajo tenga dos respuestas (estudiante y
  dirección) se promedian, y se repite el análisis **por separado para cada papel** como
  sensibilidad. Las dos versiones se informan, salga lo que salga.
- **Corrección de comparaciones múltiples** (Holm) dentro de cada familia: los cinco ítems de
  utilidad son una familia; las correlaciones de H5 son otra. Entre familias no se corrige.
- **Ausentes**: no se imputa nada. Se informa cuántos faltan en cada variable, y la tasa de
  respuesta **por desenlace**, que es donde se ve el sesgo de que quien abandona no contesta.
- **Alfa de Cronbach** del SUS y de los cinco ítems de utilidad, que es lo primero que pregunta un
  revisor de cuestionarios. Para eso la consulta §9.1 de `EXPORTACION.md` saca los ítems **en
  crudo**: desde una media no se puede calcular.
- **Cualitativo**: codificación temática de los comentarios, con las categorías construidas desde
  el material y no decididas de antemano, informando cuántos comentarios caen en cada una. Dos
  codificadores si se puede, y entonces también el acuerdo.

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
| 15-12-2026 (mañana) | Versión inicial | — |
| 15-12-2026 (tarde) | §1 reescrita: objetivo, cuatro preguntas y **seis hipótesis** con su contraste, donde antes había tres preguntas y ninguna hipótesis | Sin hipótesis escritas antes de los datos no hay preespecificación que valga: «lo comparamos todo y contamos lo que salió» es selección. Y al escribirlas se vio que las que se sostienen con datos de evento (H1, H2, H5) no son las que estaban en el centro |
| 15-12-2026 (tarde) | La comparación histórica pasa de **pregunta principal** a **secundaria** (RQ4), y RQ3 pasa a principal | Es recuerdo y no dato, está confundida y no tiene potencia (§1.3). Apoyar el artículo en ella era apoyarlo en su parte más débil |
| 15-12-2026 (tarde) | Dos artículos → **uno**, en inglés, revista de docencia, 2029 | Decisión de Javier. El de software sobraba teniendo el depósito de Zenodo |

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
