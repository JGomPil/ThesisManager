# EL ARTÍCULO — dónde está, qué falta y en qué orden

> **El manuscrito es un .docx, no este fichero.** Está en
> [`docs/articulo/ThesisManager-IEEE-ToE.docx`](articulo/ThesisManager-IEEE-ToE.docx): 5.300
> palabras, cinco figuras, cinco tablas, formato de manuscrito para revisión (una columna, doble
> espacio, Times 12, Letter), que es lo que *IEEE Transactions on Education* pide en el envío
> inicial. La maqueta a dos columnas la hace la revista.
>
> **A partir del momento en que lo abras en Word, el .docx es el original** y este repositorio solo
> guarda su primera versión. El generador (`docs/articulo/generar-docx.cjs`) se niega a sobrescribir
> un .docx más nuevo que él mismo, para no borrarte el trabajo; si alguna vez quieres rehacerlo de
> cero, hay que pedírselo con `--forzar`.
>
> **Los huecos están resaltados en amarillo dentro del documento.** Son treinta. Búscalos en Word
> con el carácter `⟦` y los recorres todos.

## El diseño, en una página

Con la fecha de entrega puesta por la convocatoria, **lo que varía entre trabajos no es cuánto
tardan: es dónde, dentro de ese plazo, está el trabajo**. Esa es la pregunta del artículo, y sale
de algo que solo tiene quien registró los eventos cuando pasaron.

| | Pregunta | Hipótesis |
|---|---|---|
| **RQ1** | ¿Cuándo ocurre lo que ocurre? | **H1** el centro de gravedad está por encima de 0,50 · **H1b** (exploratoria) se apelotona más donde la fecha la impone la institución que donde no hay convocatoria |
| **RQ2** | ¿Distingue el ritmo la convocatoria? | **H2** quien defiende en junio tiene el centro de gravedad más temprano que quien va a septiembre o no defiende |
| **RQ3** | ¿Cómo valoran la herramienta los dos papeles? | **H3** SUS ≥ 68 · **H4** la dirección percibe más utilidad que el estudiantado |
| **RQ4** | **La principal**: ¿se corresponden lo percibido y lo ocurrido? | **H5**, predicha **en negativo**: la asociación **no** llega a moderada |

**Dos medidas que no se usan, y en el artículo eso es un resultado y no una disculpa**: la
**calificación**, porque en este grado casi todo son dieces y una variable sin varianza no mide
nada; y el **retraso en días**, porque la fecha no la decide el estudiante. El retraso aquí existe
en **convocatorias**, y así se mide. Media literatura de herramientas docentes usa esas dos
medidas sin comprobar antes que varían: decirlo con los números delante es, probablemente, la
parte del artículo que más le sirve a quien no vaya a usar esta plataforma nunca.

**La regla de inclusión, fijada ahora**: un trabajo entra en RQ1, RQ2 y RQ4 si tiene **al menos
cinco rastros con fecha**. Y lo primero que se informa en los resultados es **la cobertura**: si
menos del 70 % la cumple, RQ1 y RQ2 pasan a exploratorias enteras, tal como está escrito.

Todo esto, con el razonamiento completo y el historial de lo que cambió y por qué, en
[`ESTUDIO.md`](ESTUDIO.md) §1 y §11. **Tres versiones del protocolo en un día**, y las tres
correcciones vinieron de lo mismo: hipótesis sobre variables que en este contexto no varían.

## Las cinco figuras

Todas en `docs/figuras/*.svg` (vectorial, para la revista) y en `docs/articulo/figuras/*.png` (a
doble resolución, que es lo que lleva el .docx). Las genera `docs/figuras/generar.py` sin ninguna
dependencia. El número del fichero es el número de la figura.

| Fig. | Fichero | Qué sostiene |
|---|---|---|
| 1 | `figura-1-permisos` | La decisión de diseño: una cuenta, tres funciones, tres conjuntos de permisos |
| 2 | `figura-2-registro` | Qué queda registrado en cada paso, y que lo que no se escribió cuando pasó no se recupera |
| 3 | `figura-3-diseno` | Cohorte, exclusiones y flujo de la muestra, estilo CONSORT |
| 4 | `figura-4-trayectoria` | **La que define el estudio**: la curva acumulada del trabajo, el centro de gravedad y los dos regímenes de plazo (H1, H1b) |
| 5 | `figura-5-puente` | La pregunta principal: los cuatro cuadrantes de concordancia, con la convocatoria en la **forma** del punto (H5) |

Las 3, 4 y 5 son **plantillas**: dibujadas enteras, con los números en blanco. Dibujar una figura
antes de tener los datos es otra forma de preespecificar, y obliga a comprobar hoy que el dato que
la figura pide existe.

**Fuera del artículo**: `figura-arquitectura.svg`, que en un artículo de software era central.

## Lo que hay que hacer, y cuándo

**Ahora, y es lo único que caduca:**

1. **Nada caduca ya.** La línea base pre-plataforma (§9 de `ESTUDIO.md`) **ha dejado de hacer
   falta**: el artículo no compara con promociones anteriores, porque de los trabajos de antes no
   existe registro de cuándo pasó nada — que es justamente la premisa del artículo, no un
   descuido. Si algún día la recoges, servirá para otra cosa; ya no bloquea nada.
2. **Las referencias de §II-A**, que ahora son fáciles: procrastinación académica (Steel 2007 es
   la revisión canónica) y estudios de *learning analytics* sobre cuándo se entrega. El hueco que
   hay que señalar: eso está medido sobre tareas semanales de una asignatura, no sobre un trabajo
   de un curso entero con una sola entrega.
3. **El comité de ética**: la aprobación, antes de analizar nada, no al enviar.

**Septiembre de 2027, y es lo que más importa ahora** (media hora):

4. **Comprobar la cobertura**: ¿cuántos trabajos cerrados superan los cinco rastros? Es lo único
   que puede tumbar RQ1 y RQ2, y en 2027 todavía se puede hacer algo —una plantilla de tareas por
   tipo, por ejemplo, para que el plan deje rastro solo—. En 2029 ya no.
5. De paso: que los trabajos cerrados lleven **desenlace escrito** —un cierre sin motivo entra
   como dato ausente y no se recupera— y mirar la tasa de respuesta en la tarjeta de
   Administración.

**En 2029, al escribir:**

6. Rellenar los treinta y cuatro huecos amarillos (R1–R11 y los `PENDIENTE`).
7. Poner los números reales en las figuras 3 y 5, y sustituir la 4 por la versión con datos:
   una curva gris por trabajo y la mediana encima (editar `generar.py`, nunca el SVG).
8. Revisar que §III sigue describiendo la plataforma que existe: tres años dan para cambios.
9. Contar palabras y recortar: *IEEE ToE* no publica artículos largos.

## Sobre las referencias [6]–[10]: lo que he comprobado y lo que no

Las encontré buscando y **no las he leído**: tengo título, autor principal, año y sitio, no el PDF.
Las páginas, el número y el DOI van marcados `⟦verificar⟧`. **No te fíes de que estén bien por
estar escritos**: una referencia inventada es peor que una que falta, porque la que falta se ve.

Lo que sí comprobé, porque de ello depende §II-B, es **el patrón**: estas plataformas modelan la
autorización con roles globales y ninguna de las descripciones que pude ver trata el caso de una
persona con varios papeles a la vez. Merece la pena confirmarlo leyendo dos o tres: si alguna sí lo
resuelve, el encuadre cambia —seguiría habiendo contribución, pero sería «cómo» y no «que falta»—.

Aviso de calidad: casi toda esa literatura está en sitios de poco impacto y varias son trabajos de
fin de carrera publicados. Sirven para decir «esto se ha hecho muchas veces y siempre así», que es
lo que dice §II-B, no para apoyarse en sus resultados. Para §II-A, que es docencia y no software,
hacen falta referencias de otra calidad.

## Cómo rehacer el .docx

```bash
npm i --no-save docx                     # no se añade a package.json: esto no es la app
python3 docs/figuras/generar.py          # si han cambiado las figuras
node docs/articulo/generar-docx.cjs      # --forzar si ya lo editaste y aun así quieres rehacerlo
```
