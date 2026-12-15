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

La pregunta principal no es «¿funciona la herramienta?» sino **si lo que la gente percibe de ella
se corresponde con lo que objetivamente le pasó a su trabajo**. Las cuatro preguntas y las seis
hipótesis están en [`ESTUDIO.md`](ESTUDIO.md) §1, con el contraste de cada una; en el manuscrito
son la Tabla I.

Lo que cambió respecto del primer protocolo, y por qué, está en §11 de `ESTUDIO.md`. En resumen:
**la comparación con las promociones anteriores dejó de ser el centro** (es recuerdo y no dato,
está confundida y no tiene potencia) y pasó a ser una comparación secundaria declarada como frágil.
El artículo se apoya en lo que la plataforma genera de verdad: **cómo se retrasa un trabajo**, con
datos de evento, y **el cruce con la percepción**.

## Las cinco figuras

Todas en `docs/figuras/*.svg` (vectorial, para la revista) y en `docs/articulo/figuras/*.png` (a
doble resolución, que es lo que lleva el .docx). Las genera `docs/figuras/generar.py` sin ninguna
dependencia. El número del fichero es el número de la figura.

| Fig. | Fichero | Qué sostiene |
|---|---|---|
| 1 | `figura-1-permisos` | La contribución de diseño: una cuenta, tres funciones, tres conjuntos de permisos |
| 2 | `figura-2-registro` | De dónde sale cada variable, y qué se pierde si no se registró |
| 3 | `figura-3-diseno` | Cohorte, exclusiones y flujo de la muestra, estilo CONSORT |
| 4 | `figura-4-trayectoria` | **La más importante**: define de un vistazo qué se mide del retraso, y con ello H1 y H2 |
| 5 | `figura-5-puente` | La pregunta principal: los cuatro cuadrantes de concordancia (H5) |

Las 3, 4 y 5 son **plantillas**: están dibujadas enteras y los números se rellenan en 2029. Dibujar
una figura antes de tener los datos es otra forma de preespecificar, y además obliga a comprobar
hoy que el dato que la figura pide existe.

**Fuera del artículo**: `figura-arquitectura.svg`. En un artículo de software era central; en uno
de docencia, la arquitectura no es la contribución. Se queda como documentación.

## Lo que hay que hacer, y cuándo

**Ahora, y es lo único que caduca:**

1. **La línea base pre-plataforma** (§9 de `ESTUDIO.md`). Seis campos por cada trabajo anterior:
   tipo, curso, inicio, fin previsto inicial, fin real y desenlace. Hay que decidir **cuántos
   cursos atrás** y hacerlo mientras actas, correos y memoria lo permitan. Ojo: ahora sostiene solo
   RQ4, que es secundaria, así que **si no se puede, el artículo se sostiene sin ella** — pero
   entonces hay que quitar RQ4 del resumen.
2. **Las referencias docentes de §II-A**, que es el apartado que convierte la introducción en una
   de revista de docencia. Las de herramientas ([6]–[10]) ya están, con el aviso de abajo.
3. **El comité de ética**: la aprobación, antes de analizar nada, no al enviar.

**Cada curso, en septiembre** (media hora):

4. Comprobar que los trabajos cerrados llevan **desenlace escrito** —un cierre sin motivo entra
   como dato ausente y no se recupera— y mirar la tasa de respuesta en la tarjeta de
   Administración. Si baja mucho, aún hay tiempo de arreglar la recogida; lo que no se puede
   arreglar en 2029 es el análisis.

**En 2029, al escribir:**

5. Rellenar los treinta huecos amarillos (R1–R11 y los `PENDIENTE`).
6. Poner los números reales en las figuras 3 y 5 (editar `generar.py`, no el SVG).
7. Revisar que §III sigue describiendo la plataforma que existe: tres años dan para cambios.
8. Contar palabras y recortar: *IEEE ToE* no publica artículos largos.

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
