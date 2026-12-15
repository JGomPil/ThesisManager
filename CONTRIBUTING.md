# Cómo contribuir, pedir ayuda o avisar de un fallo

> **In English.** This project is developed in Spanish, including its code comments and
> documentation, because its users are Spanish-speaking academics. **Issues and pull requests in
> English are welcome** and will be answered in English. The essentials: open an issue at
> https://github.com/JGomPil/ThesisManager/issues; security problems go to
> javier.gomez.pilar@uva.es and not to a public issue; run `npm run verificar` before opening a pull
> request; changes to the database are new numbered migrations, never edits to existing ones; and
> any change to an access rule needs a test in `supabase/tests/` that fails without it. The rest of
> this file explains why.

## Avisar de un fallo

En https://github.com/JGomPil/ThesisManager/issues, con tres cosas: **qué esperabas**, **qué pasó**
y **cómo repetirlo**. Si es una pantalla, una captura ahorra media conversación.

Lo que más ayuda en este proyecto concreto: decir **con qué papel** estabas actuando —dirección,
estudiante, administración— y **en qué trabajo**, porque casi todo lo que hace esta aplicación
depende de la relación entre una persona y un trabajo, y el mismo botón se comporta distinto según
esa relación. «No me deja editar» es un informe de fallo; «como codirector de un TFM no me deja
quitar a un participante» es un informe que se puede arreglar (y, en ese ejemplo, es el
comportamiento correcto).

**No pegues datos reales de personas** en una incidencia pública: ni nombres de estudiantes, ni
correos, ni títulos de trabajos en curso. Si el fallo solo se entiende con esos datos, escribe al
correo de abajo.

## Un problema de seguridad no va en una incidencia pública

Si crees que alguien puede ver algo que no debería —o escribir algo que no debería—, escribe
directamente a **javier.gomez.pilar@uva.es** y espera respuesta antes de contarlo en público. No es
burocracia: hay instalaciones de esto con datos de estudiantes reales, y una incidencia pública es
un aviso a cualquiera que la lea.

Lo que ayuda en ese correo: qué cuenta usabas, qué pediste y qué te devolvió. Si puedes, añade la
consulta exacta: toda la frontera de seguridad está en la base de datos, así que un problema de
verdad se reproduce con una llamada a la API y no hace falta la interfaz.

## Pedir ayuda o proponer algo

Las dudas de uso y las propuestas también van a las incidencias. Antes de proponer una
funcionalidad, merece la pena mirar [`ROADMAP.md`](ROADMAP.md): está lo que hay, lo que vendrá y
—más útil— **lo que se decidió no hacer, con su motivo**. Varias propuestas razonables ya se
estudiaron y se descartaron por razones que siguen valiendo.

## Cambiar el código

```bash
npm install
cp .env.example .env.local      # URL y clave anónima de tu proyecto de Supabase
npm run dev
```

Para levantar una base de datos propia, [`docs/PUESTA_EN_MARCHA.md`](docs/PUESTA_EN_MARCHA.md). Se
tarda unos quince minutos y no cuesta dinero.

**Antes de abrir un *pull request*:**

```bash
npm run verificar      # typecheck, lint, pruebas unitarias, los guardas y la compilación
npm run test:rls       # las pruebas de seguridad          · necesita Docker
npm run check:export   # las consultas de la documentación · necesita Docker
```

Las tres tandas se ejecutan también en cada despliegue, así que un *pull request* que no las pase no
se puede fusionar. Las dos últimas levantan un PostgreSQL de usar y tirar; si no tienes Docker,
dilo en el *pull request* y se ejecutan por ti. No las quites.

### Cuatro reglas que no son de estilo

Las convenciones de formato las impone el *linter* y no hay nada que discutir. Estas cuatro sí
importan, y las tres primeras están comprobadas por un guarda que falla el despliegue:

1. **La base de datos se cambia con una migración nueva, nunca editando una que ya existe.** Las
   migraciones ya aplicadas están en bases de datos de otra gente: editarlas no cambia nada allí y
   hace que el repositorio describa un esquema que no existe. Cada migración termina comprobando
   sus propias postcondiciones y abortando si no se cumplen.
2. **Toda regla de acceso necesita una prueba en `supabase/tests/` que falle sin ella.** Y la prueba
   mira **el dato resultante**, no la ausencia de excepción: un `UPDATE` que la seguridad por filas
   filtra afecta a cero filas y **no da ningún error**, de modo que una prueba escrita al revés pasa
   mientras el dato se queda como estaba. Está explicado en `supabase/tests/README.md`.
3. **La capa `domain/` no importa infraestructura.** Nada de `@/lib`, `@/data` o `@/features` en
   funciones puras ni en sus pruebas (los `import type` sí, que TypeScript los borra). Una prueba
   unitaria que arrastra el cliente de Supabase levanta una conexión real para comprobar una
   función de tres líneas, y un día tumba el despliegue entero.
4. **Escondido no es protegido.** No ocultes un botón para impedir algo: el *front* es código
   público con una clave pública, y quien quiera saltárselo no usa tu botón. Esconderlo está bien
   —ofrecer lo que va a fallar es mala interfaz—, pero lo que de verdad lo impide tiene que estar en
   una política o un disparador, con su prueba.

### Sobre los comentarios

Este repositorio comenta **por qué**, no **qué**. Un comentario que repite lo que dice la línea de
abajo sobra; el que explica qué se descartó, o qué fallo tuvo esto una vez y cómo se vería si
volviera, es el que evita que alguien «arregle» dentro de dos años algo que está así a propósito.
Varias decisiones del esquema solo se sostienen porque su motivo está escrito al lado.

Están en español. Si contribuyes en inglés, escríbelos en inglés: mejor un comentario claro en otro
idioma que ninguno.

## Licencia

Al contribuir aceptas que tu aportación se publique bajo la licencia **MIT** del proyecto
([`LICENSE`](LICENSE)).

## Citarlo

Si lo usas en un trabajo académico, hay un [`CITATION.cff`](CITATION.cff) con los datos.
