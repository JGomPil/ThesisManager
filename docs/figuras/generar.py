#!/usr/bin/env python3
"""
Las figuras del artículo (docs/ARTICULO.md), para IEEE Transactions on Education.

EL NÚMERO DEL FICHERO ES EL NÚMERO DE LA FIGURA EN EL ARTÍCULO. La que no va en
el artículo —la de arquitectura— no lleva número. Así no hay que acordarse de
ninguna correspondencia: figura-4-*.svg es la Fig. 4.

CADA FIGURA SIRVE A UNA PARTE DEL ARGUMENTO, y si no sirve a ninguna, sobra:

  1 · permisos      → la contribución de diseño (§III-A)
  2 · registro      → de dónde sale cada variable (§III-C y Tabla I)
  3 · diseño        → cohorte, exclusiones y flujo de la muestra (§IV-A)
  4 · trayectoria   → QUÉ se mide del retraso: define H1 y H2 de un vistazo
  5 · puente        → la pregunta principal: concordancia percepción/proceso (H5)

Las 3, 4 y 5 son **plantillas**: están dibujadas enteras y los números se
rellenan en 2029. Una figura diseñada antes de ver los datos es una forma más
de preespecificar, y además obliga a comprobar hoy que el dato que la figura
pide existe de verdad.

POR QUÉ UN GENERADOR Y NO TRES SVG ESCRITOS A MANO. Porque una figura de un
artículo se corrige diez veces: cambia un rótulo, se añade una fila, el revisor
pide que quepa en una columna. Editar coordenadas a mano en un SVG de trescientas
líneas es la forma más rápida de que la figura 1 y la figura 3 dejen de parecerse
entre sí. Aquí las tres comparten rejilla, tipografía y grosores, y cambiar el
tamaño del texto en todas es cambiar una constante.

DOS REGLAS DE LAS QUE NO ME SALGO, porque una revista las comprueba y un lector
las nota:

  · **Legibles en blanco y negro.** Nada se distingue solo por el color: lo que
    distingue un «sí» de un «no» es la FORMA (un visto, un aspa, un círculo a
    medias), y el color va encima como refuerzo. Media revista todavía imprime
    en gris, y un revisor puede estar leyendo el PDF en un portátil con el
    contraste al mínimo.
  · **Sin dependencias.** Se escribe el SVG a mano: ni matplotlib, ni graphviz,
    ni una fuente que haya que instalar. Una figura que solo se regenera en el
    ordenador de quien la hizo es una figura que no se regenera.

LOS RÓTULOS VAN EN INGLÉS porque la figura acompaña a un artículo en inglés, y
una figura en otro idioma que el texto es un descuido que se ve desde la primera
página. Los comentarios siguen en español, como el resto del repositorio. Si
algún día el destino es una revista española, todas las cadenas están en las
listas de cada figura y se traducen de una pasada.

Uso:  python3 docs/figuras/generar.py
"""
from pathlib import Path

SALIDA = Path(__file__).parent

# Tipografía y color, en un solo sitio.
FUENTE = 'Helvetica, Arial, sans-serif'
TINTA = '#1a1a1a'        # texto
SUAVE = '#5c6670'        # texto secundario
LINEA = '#9aa3ab'        # trazos de caja
FONDO = '#f4f6f8'        # relleno suave
ACENTO = '#1f4e79'       # SOLO para la frontera de seguridad y los énfasis
ALERTA = '#9b2c2c'       # SOLO para «no»

# ----------------------------------------------------------------------------
# Piezas sueltas
# ----------------------------------------------------------------------------


def texto(x, y, t, *, tam=15, peso='normal', color=TINTA, anclaje='start'):
    seguro = (t.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;'))
    return (f'<text x="{x}" y="{y}" font-family="{FUENTE}" font-size="{tam}" '
            f'font-weight="{peso}" fill="{color}" text-anchor="{anclaje}">{seguro}</text>')


def caja(x, y, w, h, *, relleno=FONDO, borde=LINEA, radio=6, grosor=1.2, discontinua=False):
    guiones = ' stroke-dasharray="6 4"' if discontinua else ''
    return (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{radio}" '
            f'fill="{relleno}" stroke="{borde}" stroke-width="{grosor}"{guiones}/>')


def visto(cx, cy, *, color=ACENTO):
    """Un «sí»: se reconoce por la forma, no por el color."""
    return (f'<path d="M {cx-7} {cy} l 5 5.5 l 9.5 -11" fill="none" stroke="{color}" '
            f'stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>')


def aspa(cx, cy, *, color=ALERTA):
    """Un «no»."""
    return (f'<path d="M {cx-6} {cy-6} l 12 12 M {cx+6} {cy-6} l -12 12" fill="none" '
            f'stroke="{color}" stroke-width="2.4" stroke-linecap="round"/>')


def medio(cx, cy, *, color=ACENTO):
    """«Solo lo suyo»: un círculo a medias, que en gris sigue siendo medio."""
    return (f'<circle cx="{cx}" cy="{cy}" r="7.5" fill="none" stroke="{color}" stroke-width="2"/>'
            f'<path d="M {cx} {cy-7.5} A 7.5 7.5 0 0 1 {cx} {cy+7.5} Z" fill="{color}"/>')


MARCAS = {'si': visto, 'no': aspa, 'medio': medio}


def flecha(x1, y1, x2, y2, *, color=LINEA, grosor=1.4, curva=0):
    """Una arista. `curva` separa las que salen del mismo punto."""
    if curva:
        mx, my = (x1 + x2) / 2, (y1 + y2) / 2 + curva
        d = f'M {x1} {y1} Q {mx} {my} {x2} {y2}'
    else:
        d = f'M {x1} {y1} L {x2} {y2}'
    return (f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{grosor}" '
            f'marker-end="url(#punta)"/>')


def envoltorio(ancho, alto, cuerpo):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {ancho} {alto}" '
            f'width="{ancho}" height="{alto}" role="img">\n'
            f'  <defs><marker id="punta" viewBox="0 0 10 10" refX="9" refY="5" '
            f'markerWidth="7" markerHeight="7" orient="auto-start-reverse">'
            f'<path d="M 0 0 L 10 5 L 0 10 z" fill="{LINEA}"/></marker></defs>\n'
            f'  <rect width="{ancho}" height="{alto}" fill="#ffffff"/>\n'
            + '\n'.join('  ' + l for l in cuerpo) + '\n</svg>\n')


def hueco(x, y, ancho=46, alto=22, *, t='n = ?'):
    """Un dato que se rellena en 2029. Va con borde discontinuo y en monoespaciada
    para que NADIE lo confunda con un resultado: una figura con números de
    ejemplo acaba, tarde o temprano, publicada con los números de ejemplo."""
    return [caja(x, y, ancho, alto, relleno='#ffffff', borde=SUAVE, radio=3,
                 grosor=1.0, discontinua=True),
            f'<text x="{x + ancho / 2}" y="{y + 15}" font-family="ui-monospace, Menlo, '
            f'Consolas, monospace" font-size="12" fill="{SUAVE}" text-anchor="middle">'
            f'{t}</text>']


def rotulo_en_arista(x, y, t):
    """Rótulo con fondo blanco: una arista que lo cruza lo haría ilegible."""
    ancho = len(t) * 7.3 + 14
    return [caja(x - ancho / 2, y - 12, ancho, 22, relleno='#ffffff', borde='#ffffff', radio=3),
            texto(x, y + 4, t, tam=13, color=SUAVE, anclaje='middle')]


# ----------------------------------------------------------------------------
# Figura 1 · El modelo de permisos
#
# Es la figura que sostiene el argumento del artículo, asi que dice las dos
# cosas a la vez: que la MISMA persona tiene tres funciones simultaneas (banda
# de arriba) y que de cada funcion sale un conjunto de capacidades DISTINTO
# (matriz de abajo). Con solo la banda, el lector ve un caso raro; con solo la
# matriz, ve una tabla de permisos como la de cualquier sistema. Juntas se ve
# lo que importa: que las tres columnas conviven en una sola cuenta.
#
# Las capacidades son las de verdad, las del catalogo (`work_roles`) y las que
# abrieron las migraciones 0030 y 0033 al estudiante. Si alguna vez cambian,
# esta figura miente: se corrige aqui.
# ----------------------------------------------------------------------------
def figura_1():
    c = []
    ANCHO, ALTO = 1180, 742

    # --- Banda: una persona, tres trabajos
    c.append(caja(40, 34, 236, 92, relleno='#ffffff', borde=ACENTO, grosor=1.8))
    c.append(texto(158, 68, 'M.', tam=22, peso='bold', anclaje='middle'))
    c.append(texto(158, 90, 'one account', tam=13, color=SUAVE, anclaje='middle'))
    c.append(texto(158, 110, 'no global role', tam=13, color=SUAVE, anclaje='middle'))

    trabajos = [
        (18,  'P1 · Undergraduate project', 'supervisor'),
        (108, 'P2 · Master\u2019s thesis', 'co-supervisor'),
        (198, 'P3 · Doctoral thesis (her own)', 'doctoral candidate'),
    ]
    for y, titulo, funcion in trabajos:
        c.append(caja(560, y, 340, 72))
        c.append(texto(580, y + 30, titulo, tam=15, peso='bold'))
        c.append(texto(580, y + 52, f'her role here: {funcion}', tam=13, color=SUAVE))
        c.append(flecha(276, 80, 556, y + 36, curva=(y - 110) * 0.18))

    # Leyenda, en el hueco que deja la banda.
    c.append(texto(40, 176, 'In each project she can:', tam=13, peso='bold', color=SUAVE))
    for i, (marca, rotulo) in enumerate([
        ('si', 'yes'), ('medio', 'only her own'), ('no', 'no'),
    ]):
        y = 206 + i * 30
        c.append(MARCAS[marca](54, y))
        c.append(texto(76, y + 5, rotulo, tam=14, color=SUAVE))

    # --- Matriz
    FILAS = [
        ('Manage the plan: tasks, milestones, dependencies', 'si',  'si',  'medio'),
        ('Read private supervision notes',                   'si',  'si',  'no'),
        ('Validate deliverables',                            'si',  'si',  'no'),
        ('Add or remove participants',                       'si',  'no',  'no'),
        ('Write the academic content of the project',        'si',  'si',  'si'),
        ('Change the status and the official dates',         'si',  'si',  'no'),
        ('Set the academic progress judgement',              'si',  'si',  'no'),
    ]
    X0, Y0 = 40, 318
    COL_ROTULO, COL = 520, 200
    FILA = 50
    cabeceras = [('P1', 'supervisor'), ('P2', 'co-supervisor'), ('P3', 'student')]

    c.append(caja(X0, Y0, COL_ROTULO + COL * 3, 62 + FILA * len(FILAS),
                  relleno='#ffffff', borde=LINEA))
    c.append(f'<rect x="{X0}" y="{Y0}" width="{COL_ROTULO + COL * 3}" height="62" '
             f'fill="{FONDO}" stroke="none"/>')

    for i, (p, f) in enumerate(cabeceras):
        cx = X0 + COL_ROTULO + COL * i + COL / 2
        c.append(texto(cx, Y0 + 28, p, tam=15, peso='bold', anclaje='middle'))
        c.append(texto(cx, Y0 + 48, f, tam=13, color=SUAVE, anclaje='middle'))
    c.append(f'<line x1="{X0}" y1="{Y0 + 62}" x2="{X0 + COL_ROTULO + COL * 3}" '
             f'y2="{Y0 + 62}" stroke="{LINEA}" stroke-width="1.2"/>')

    for i, (rotulo, *marcas) in enumerate(FILAS):
        y = Y0 + 62 + FILA * i
        if i:
            c.append(f'<line x1="{X0}" y1="{y}" x2="{X0 + COL_ROTULO + COL * 3}" y2="{y}" '
                     f'stroke="#e3e7ea" stroke-width="1"/>')
        c.append(texto(X0 + 20, y + FILA / 2 + 5, rotulo, tam=14))
        for j, marca in enumerate(marcas):
            c.append(MARCAS[marca](X0 + COL_ROTULO + COL * j + COL / 2, y + FILA / 2))

    for j in range(3):
        x = X0 + COL_ROTULO + COL * j
        c.append(f'<line x1="{x}" y1="{Y0}" x2="{x}" y2="{Y0 + 62 + FILA * len(FILAS)}" '
                 f'stroke="{LINEA}" stroke-width="1"/>')

    return envoltorio(ANCHO, ALTO, c)


# ----------------------------------------------------------------------------
# Figura 2 · Dónde está la frontera
#
# Esta figura tiene UN trabajo: que se vea de un vistazo que no hay servidor de
# aplicación y que lo que decide quién ve qué está DENTRO de la base de datos.
# De ahí que la frontera sea lo único con color fuerte y trazo grueso, y que el
# navegador lleve escrito que su código es público: es la premisa de la que
# sale todo lo demás, y un lector que no la vea leerá el resto como si hubiera
# un servidor escondido en alguna parte.
# ----------------------------------------------------------------------------
def figura_2():
    c = []
    ANCHO, ALTO = 1180, 560

    # Navegador
    c.append(caja(40, 60, 320, 340, relleno='#ffffff'))
    c.append(texto(60, 92, 'Browser', tam=17, peso='bold'))
    c.append(texto(60, 114, 'public code · public key', tam=13, color=SUAVE))
    piezas = [
        ('Screens (React)', 'features/'),
        ('Pure domain, with tests', 'domain/'),
        ('Data access', 'data/'),
    ]
    for i, (t, ruta) in enumerate(piezas):
        y = 140 + i * 70
        c.append(caja(60, y, 280, 56, relleno=FONDO))
        c.append(texto(76, y + 24, t, tam=14))
        c.append(texto(76, y + 43, ruta, tam=12, color=SUAVE))
    c.append(texto(60, 368, 'Static files on GitHub Pages', tam=13, color=SUAVE))
    c.append(texto(60, 388, 'no application server', tam=13, color=SUAVE))

    # La frontera, rotulada ARRIBA Y EN HORIZONTAL. Lo intente girado sobre la
    # linea y es un mal sitio: el unico hueco vertical libre es por donde pasa
    # la flecha de la peticion, asi que o se cruzaban o habia que apartar la
    # flecha a la altura de un titulo, donde parece que lo señala a el. En dos
    # lineas porque el rotulo entero no cabe en los 198 px que separan las dos
    # cajas, y encogerlo lo dejaria mas pequeño que todo lo demas.
    for k, linea in enumerate(['THE SECURITY', 'BOUNDARY']):
        c.append(texto(470, 26 + k * 19, linea, tam=14, peso='bold', color=ACENTO,
                       anclaje='middle'))
    c.append(f'<line x1="470" y1="58" x2="470" y2="470" stroke="{ACENTO}" '
             f'stroke-width="3" stroke-dasharray="10 6"/>')
    c.append(texto(470, 500, 'everything on the left is public', tam=13, color=SUAVE, anclaje='middle'))
    c.append(texto(470, 520, 'and decides nothing', tam=13, color=SUAVE, anclaje='middle'))

    # Petición
    # A media altura y no junto a los titulos: una flecha que acaba a la altura
    # del subtitulo de la caja parece señalarlo a el y no a la caja.
    c.append(flecha(362, 250, 560, 250, color=SUAVE))
    c.extend(rotulo_en_arista(461, 234, 'REST + JWT'))

    # Base de datos
    c.append(caja(560, 60, 580, 400, relleno='#ffffff', borde=ACENTO, grosor=1.8))
    c.append(texto(584, 92, 'PostgreSQL (Supabase)', tam=17, peso='bold'))
    c.append(texto(584, 114, 'this is where it is decided who sees what', tam=13, color=ACENTO))

    bloques = [
        ('Row-level security policies', '99 policies over 44 tables', 136),
        ('Helper functions in the «app» schema',
         '80 SECURITY DEFINER functions,\nwith a fixed search_path', 204),
        ('Triggers',
         'project history, edit scope,\ncatalogue codes kept immutable', 292),
        ('Numbered migrations', '42, each asserting its own\npostconditions', 380),
    ]
    for titulo, detalle, y in bloques:
        alto = 54 if '\n' not in detalle else 72
        c.append(caja(584, y, 532, alto, relleno=FONDO))
        c.append(texto(604, y + 23, titulo, tam=14, peso='bold'))
        for k, linea in enumerate(detalle.split('\n')):
            c.append(texto(604, y + 42 + k * 17, linea, tam=12, color=SUAVE))

    # Lo que comprueba las promesas. En dos lineas: en una se salia del lienzo.
    c.append(texto(584, 494, '244 security assertions on every deployment', tam=13, color=ACENTO))
    c.append(texto(584, 514, 'a 32-row query verifies a live installation', tam=13, color=ACENTO))
    return envoltorio(ANCHO, ALTO, c)


# ----------------------------------------------------------------------------
# Figura 3 · El ciclo de un trabajo y lo que queda grabado
#
# La figura del argumento de §2.4: la plataforma no solo gestiona el proceso,
# lo DEJA MEDIDO. Por eso lo que se dibuja arriba es el recorrido -que cualquier
# plataforma tiene- y debajo, colgando de cada paso, lo único que distingue a
# esta: en qué tabla queda el rastro. La fila de abajo es el artículo.
# ----------------------------------------------------------------------------
def figura_2bis():
    c = []
    ANCHO, ALTO = 1180, 470

    pasos = [
        ('Created',    'type, calendar,\nsupervision'),
        ('Running',    'tasks, submissions,\ncomments'),
        ('Closed',     'terminal status,\nreason, defence'),
        ('Afterwards', 'questionnaire to student\nand to supervisor'),
    ]
    rastros = [
        ('work_history', 'the starting point,\nand every later change'),
        ('completed_at\nsubmitted_at \u00b7 created_at',
         'a timestamp on every trace:\nthis is the rhythm (Fig. 4)'),
        ('closure_reason\ndefense_date', 'how it ended, and in\nwhich call it was defended'),
        ('survey_responses', 'SUS (10 items) + usefulness (5),\nraw, write-once'),
    ]

    X0, ANCHO_PASO, HUECO = 40, 250, 36
    for i, ((titulo, detalle), (tabla, que)) in enumerate(zip(pasos, rastros)):
        x = X0 + i * (ANCHO_PASO + HUECO)

        c.append(caja(x, 50, ANCHO_PASO, 92, relleno='#ffffff', borde=ACENTO, grosor=1.6))
        c.append(texto(x + ANCHO_PASO / 2, 82, titulo, tam=17, peso='bold', anclaje='middle'))
        for k, linea in enumerate(detalle.split('\n')):
            c.append(texto(x + ANCHO_PASO / 2, 104 + k * 17, linea, tam=12,
                           color=SUAVE, anclaje='middle'))

        if i < len(pasos) - 1:
            c.append(flecha(x + ANCHO_PASO + 4, 96, x + ANCHO_PASO + HUECO - 4, 96, color=ACENTO))

        # Lo que queda grabado, colgando del paso.
        c.append(f'<line x1="{x + ANCHO_PASO / 2}" y1="142" x2="{x + ANCHO_PASO / 2}" y2="206" '
                 f'stroke="{LINEA}" stroke-width="1.2" stroke-dasharray="4 4"/>')
        # Todas las cajas de abajo, de la MISMA altura aunque una lleve dos
        # nombres de tabla: una fila de cajas desiguales se lee como si la
        # distinta fuera mas importante, y aqui las cuatro valen igual.
        lineas_tabla = tabla.split('\n')
        c.append(caja(x, 206, ANCHO_PASO, 134, relleno=FONDO))
        for k, linea in enumerate(lineas_tabla):
            c.append(f'<text x="{x + ANCHO_PASO / 2}" y="{234 + k * 18}" font-family="ui-monospace, '
                     f'Menlo, Consolas, monospace" font-size="13" fill="{TINTA}" '
                     f'text-anchor="middle">{linea}</text>')
        for k, linea in enumerate(que.split('\n')):
            c.append(texto(x + ANCHO_PASO / 2, 288 + k * 17, linea, tam=12,
                           color=SUAVE, anclaje='middle'))

    c.append(texto(40, 384, 'Any platform does the top row. The bottom row is what makes it '
                            'possible to ask, later, whether it helped:', tam=14, color=TINTA))
    c.append(texto(40, 408, 'the moment at which something happened cannot be recovered the '
                            'day it is needed — either it was written down as it happened, '
                            'or it is gone.', tam=14, color=SUAVE))
    c.append(texto(40, 444, 'Questionnaire responses are not visible to the project\u2019s '
                            'supervisor, and cannot be rewritten: the table has no UPDATE policy.',
                   tam=13, color=ACENTO))
    return envoltorio(ANCHO, ALTO, c)


# ----------------------------------------------------------------------------
# Figura 3 · El diseño del estudio y el flujo de la muestra
#
# Estilo CONSORT, que es lo que un revisor de docencia espera ver y casi nunca
# ve en estos articulos: de cuantos se parte, que se excluye y por que, y
# cuantos quedan en cada pregunta. Dibujarlo AHORA, vacio, obliga a comprobar
# que cada recuento se puede sacar; y en 2029 es rellenar nueve huecos.
#
# La banda de arriba lleva las fechas que hacen creible la preespecificacion:
# el protocolo se cerro ANTES de que existiera la primera respuesta, y eso se
# puede comprobar en el historial publico del repositorio.
# ----------------------------------------------------------------------------
def figura_3():
    c = []
    ANCHO, ALTO = 1180, 720

    # Banda de tiempo. Las fechas son las que hacen creible la preespecificacion:
    # el protocolo se cerro ANTES de que existiera la primera respuesta, y eso
    # se puede comprobar en el historial publico del repositorio.
    c.append(texto(40, 34, 'Timeline', tam=15, peso='bold'))
    c.append(f'<line x1="40" y1="76" x2="1140" y2="76" stroke="{LINEA}" stroke-width="1.4"/>')
    for x, fecha, l1, l2 in [
            (40, 'Nov 2026', 'platform in', 'production use'),
            (305, 'Dec 2026', 'protocol and analysis plan', 'fixed, before any response'),
            (610, '2027 \u2013 2029', 'cohort accrues;', 'results not inspected'),
            (940, '30 Sep 2029', 'data cutoff', '')]:
        c.append(f'<circle cx="{x + 2}" cy="76" r="5" fill="{ACENTO}"/>')
        c.append(texto(x + 2, 58, fecha, tam=13, peso='bold', color=ACENTO))
        c.append(texto(x + 2, 98, l1, tam=12.5, color=SUAVE))
        if l2:
            c.append(texto(x + 2, 115, l2, tam=12.5, color=SUAVE))

    # LA COLUMNA PRINCIPAL ES LA COHORTE; las exclusiones SALEN DE ELLA hacia un
    # lado. Dibujadas en la propia columna -que es como estaban al principio-
    # se leen como si todos los trabajos pasaran por «excluidos», que es justo
    # lo contrario de lo que dicen.
    CX, W = 420, 420
    EJE = CX + W / 2

    def principal(y, titulo, detalle, alto=78, destacado=False):
        c.append(caja(CX, y, W, alto, relleno='#ffffff' if destacado else FONDO,
                      borde=ACENTO if destacado else LINEA,
                      grosor=1.8 if destacado else 1.2))
        c.append(texto(CX + 20, y + 30, titulo, tam=14.5, peso='bold'))
        if detalle:
            c.append(texto(CX + 20, y + 52, detalle, tam=12.5, color=SUAVE))
        c.extend(hueco(CX + W - 80, y + alto / 2 - 11))

    def excluidos(y, titulo, detalle):
        X, AN = 60, 250
        c.append(caja(X, y, AN, 70, relleno='#ffffff', borde=SUAVE, discontinua=True))
        c.append(texto(X + 16, y + 26, titulo, tam=13, peso='bold', color=SUAVE))
        c.append(texto(X + 16, y + 48, detalle, tam=11.5, color=SUAVE))
        c.extend(hueco(X + AN - 70, y + 14, ancho=56, alto=18, t='n = ?'))
        # La flecha sale DEL EJE, no del borde de la caja de arriba: si sale de
        # otro sitio, parece que los excluidos salen de la nada.
        c.append(flecha(EJE, y + 35, X + AN + 6, y + 35, color=SUAVE))

    c.append(texto(40, 162, 'Flow of projects', tam=15, peso='bold'))
    principal(186, 'Projects created in the platform', 'all types, all supervisors')
    c.append(f'<line x1="{EJE}" y1="264" x2="{EJE}" y2="424" stroke="{LINEA}" stroke-width="1.4"/>')
    excluidos(270, 'Excluded by protocol', 'internal-student academy; demonstrations')
    excluidos(352, 'Not closed at cutoff', 'still running, or deleted')
    c.append(flecha(EJE, 414, EJE, 430))
    principal(430, 'INCLUDED: closed projects', 'undergraduate / master\u2019s / doctoral',
              alto=84, destacado=True)

    # Por tipo, a la derecha del incluido
    c.append(flecha(CX + W, 472, CX + W + 50, 472))
    c.append(caja(CX + W + 50, 418, 290, 108, relleno=FONDO))
    c.append(texto(CX + W + 72, 446, 'By project type', tam=13.5, peso='bold'))
    for k, t in enumerate(['undergraduate', 'master\u2019s', 'doctoral']):
        c.append(texto(CX + W + 72, 472 + k * 22, t, tam=12.5, color=SUAVE))
        c.extend(hueco(CX + W + 218, 458 + k * 22, ancho=50, alto=18, t='?'))

    # La encuesta cuelga de los incluidos
    c.append(flecha(EJE, 514, EJE, 548))
    c.append(caja(CX - 60, 548, W + 120, 128, relleno='#ffffff', borde=ACENTO, grosor=1.8))
    c.append(texto(CX - 40, 576, 'Questionnaire at closure', tam=14.5, peso='bold'))
    c.append(texto(CX - 40, 596, 'one invitation per participant, never per project',
                   tam=12.5, color=SUAVE))
    for quien, x in [('Students', CX - 40), ('Supervisors', CX + 190)]:
        c.append(texto(x, 622, quien, tam=13, peso='bold'))
        for k, (rotulo, y) in enumerate([('invited', 642), ('answered', 662)]):
            c.append(texto(x, y, rotulo, tam=12, color=SUAVE))
            c.extend(hueco(x + 78, y - 14, ancho=46, alto=18, t='?'))

    # La cohorte historica, aparte y dicho que es secundaria
    c.append(caja(880, 186, 260, 166, relleno='#ffffff', borde=SUAVE, discontinua=True))
    c.append(texto(900, 214, 'Historical cohort', tam=14, peso='bold', color=SUAVE))
    c.append(texto(900, 234, 'SECONDARY (RQ4)', tam=11.5, peso='bold', color=ALERTA))
    for k, linea in enumerate(['same group, same project types,', 'before the platform;',
                               'reconstructed from records,', 'so recalled and not recorded']):
        c.append(texto(900, 258 + k * 17, linea, tam=12, color=SUAVE))
    c.extend(hueco(900, 322, t='n = ?'))

    c.append(texto(40, 706, 'Every box is counted; nothing is dropped silently. Boxes with a '
                            'dashed outline are filled at the 2029 data cutoff.',
                   tam=12.5, color=SUAVE))
    return envoltorio(ANCHO, ALTO, c)


# ----------------------------------------------------------------------------
# Figura 4 · El ritmo: cuando ocurre lo que ocurre
#
# ES LA FIGURA QUE DEFINE EL ESTUDIO. Con fecha de entrega fija -la pone la
# convocatoria y no se mueve-, lo que varia de un trabajo a otro no es cuanto
# se tarda: es COMO se reparte el trabajo en el tiempo disponible. La curva
# acumulada lo ensena de un vistazo, y la diagonal da el patron de referencia
# sin necesidad de explicar nada: si el trabajo se repartiera por igual, seria
# la recta.
#
# Las dos curvas son los dos regimenes de plazo (H1b): con convocatoria y sin
# ella. Las exponentes estan elegidas para que los centros de gravedad caigan
# en 0,69 y 0,57, que son valores plausibles y, sobre todo, DISTINTOS entre si
# -si fueran iguales, la figura ilustraria lo contrario de lo que dice-.
#
# Es un ESQUEMA y lo dice. Sin datos inventados que alguien pueda citar.
# ----------------------------------------------------------------------------
def figura_4():
    c = []
    ANCHO, ALTO = 1180, 660
    X0, X1 = 170, 760
    Y0, Y1 = 500, 120          # Y0 es el cero del eje

    def X(f):
        return X0 + f * (X1 - X0)

    def Y(f):
        return Y0 - f * (Y0 - Y1)

    c.append(texto(40, 40, 'When does the work actually happen?', tam=17, peso='bold'))
    c.append(texto(40, 64, 'Schematic. Each recorded trace \u2014 a completed task, a submitted '
                           'version, a comment \u2014 is placed in the life of the project as a '
                           'fraction between 0 and 1.', tam=13, color=SUAVE))

    # Ejes
    c.append(f'<line x1="{X0}" y1="{Y0}" x2="{X1 + 30}" y2="{Y0}" stroke="{TINTA}" '
             f'stroke-width="1.6"/>')
    c.append(f'<line x1="{X0}" y1="{Y0}" x2="{X0}" y2="{Y1 - 20}" stroke="{TINTA}" '
             f'stroke-width="1.6"/>')
    for f, r in [(0, 'start'), (0.25, ''), (0.5, 'midpoint'), (0.75, ''), (1, 'closure')]:
        c.append(f'<line x1="{X(f)}" y1="{Y0}" x2="{X(f)}" y2="{Y0 + 6}" stroke="{TINTA}" '
                 f'stroke-width="1.4"/>')
        if r:
            c.append(texto(X(f), Y0 + 22, r, tam=12.5, anclaje='middle', color=SUAVE))
    # El rotulo del eje, alineado a la IZQUIERDA y no centrado: centrado cae
    # justo donde van las marcas de los centros de gravedad.
    c.append(texto(X0, Y0 + 48, 'position in the life of the project', tam=13.5))
    for f, r in [(0, '0'), (0.5, '50%'), (1, '100%')]:
        c.append(texto(X0 - 12, Y(f) + 5, r, tam=12, anclaje='end', color=SUAVE))
    c.append(f'<g transform="rotate(-90 96 310)">'
             f'{texto(96, 310, "share of all recorded traces, cumulative", tam=13.5, anclaje="middle")}</g>')

    # La diagonal: el reparto uniforme
    c.append(f'<line x1="{X(0)}" y1="{Y(0)}" x2="{X(1)}" y2="{Y(1)}" stroke="{SUAVE}" '
             f'stroke-width="1.4" stroke-dasharray="6 5"/>')
    # Texto horizontal sobre una recta a 45 grados: o se aleja tanto que ya no
    # se sabe que rotula, o se cruzan. Con fondo blanco encima de la propia
    # recta, que es donde tiene que estar.
    c.append(caja(X(0.33) - 86, Y(0.40) - 26, 172, 40, relleno='#ffffff', borde='#ffffff',
                  radio=3))
    c.append(texto(X(0.33), Y(0.40) - 8, 'evenly spread', tam=12.5, color=SUAVE,
                   anclaje='middle'))
    c.append(texto(X(0.33), Y(0.40) + 8, '(centre of gravity = 0.50)', tam=11.5, color=SUAVE,
                   anclaje='middle'))

    def curva(k, color, grosor, guiones=''):
        pts = ' '.join(f'{X(i / 40):.1f},{Y((i / 40) ** k):.1f}' for i in range(41))
        return (f'<polyline points="{pts}" fill="none" stroke="{color}" '
                f'stroke-width="{grosor}"{guiones}/>')

    # Con convocatoria: muy cargada al final
    c.append(curva(2.2, ACENTO, 3))
    c.append(texto(X(0.80), Y(0.33), 'fixed deadline', tam=13, peso='bold', color=ACENTO))
    c.append(texto(X(0.80), Y(0.27), '(undergraduate, master\u2019s)', tam=12, color=ACENTO))
    # Sin convocatoria
    c.append(curva(1.3, TINTA, 2, ' stroke-dasharray="7 4"'))
    c.append(texto(X(0.14), Y(0.78), 'no fixed deadline', tam=13, peso='bold'))
    c.append(texto(X(0.14), Y(0.72), '(doctoral)', tam=12, color=SUAVE))

    # Los dos centros de gravedad, en el eje
    for k, color, etiqueta in [(2.2, ACENTO, '0.69'), (1.3, TINTA, '0.57')]:
        cg = k / (k + 1)
        c.append(f'<line x1="{X(cg)}" y1="{Y0 + 8}" x2="{X(cg)}" y2="{Y0 + 74}" stroke="{color}" '
                 f'stroke-width="2"/>')
        c.append(f'<circle cx="{X(cg)}" cy="{Y0}" r="5" fill="{color}"/>')
        c.append(texto(X(cg), Y0 + 92, etiqueta, tam=12.5, peso='bold', color=color,
                       anclaje='middle'))
    c.append(f'<line x1="{X(0.5)}" y1="{Y0 + 8}" x2="{X(0.5)}" y2="{Y0 + 74}" stroke="{SUAVE}" '
             f'stroke-width="1.2" stroke-dasharray="4 4"/>')
    c.append(texto(X0, Y0 + 92, 'centre of gravity:', tam=12.5, color=SUAVE))

    # Lo que se contrasta
    c.append(caja(810, 120, 330, 160, relleno=FONDO))
    c.append(texto(832, 150, 'What is tested', tam=14, peso='bold'))
    for k, linea in enumerate([
            'H1  the centre of gravity of a',
            '\u2003  project is above 0.50',
            '',
            'H1b  it is higher where the',
            '\u2003   deadline is imposed than',
            '\u2003   where there is none']):
        c.append(texto(832, 176 + k * 18, linea, tam=12.5, color=SUAVE))

    c.append(caja(810, 300, 330, 200, relleno='#ffffff', borde=SUAVE, discontinua=True))
    c.append(texto(832, 328, 'What it is not', tam=14, peso='bold', color=ALERTA))
    for k, linea in enumerate([
            'Recorded activity, not effort.',
            'Someone writing for three weeks',
            'without touching the platform',
            'does not appear.',
            '',
            'Meetings are excluded: they are',
            'not logged reliably here, and a',
            'half-kept record is worse than',
            'none, because it looks like data.']):
        c.append(texto(832, 354 + k * 17, linea, tam=12, color=SUAVE))

    c.append(texto(40, 626, 'With the submission date fixed by the institution, what varies '
                            'between projects is not how long they take \u2014 it is where in '
                            'that time the work sits.', tam=13, color=ACENTO))
    return envoltorio(ANCHO, ALTO, c)


# ----------------------------------------------------------------------------
# Figura 5 · La pregunta principal, dibujada antes de tener la respuesta
#
# El articulo se juega aqui: si lo que la gente percibe de la herramienta no se
# corresponde con el ritmo al que trabajo, entonces los cuestionarios de
# satisfaccion -con los que se evalua media docena de herramientas docentes al
# ano- no bastan para decir que algo funciona.
#
# LA CONVOCATORIA VA EN LA FORMA DEL PUNTO y no en el color, por la misma regla
# que el resto: en gris tiene que seguir leyendose. Y SIN PUNTOS DE EJEMPLO: una
# nube inventada en una plantilla acaba leida como un resultado, y entonces ya
# no hay forma de desmentirlo.
# ----------------------------------------------------------------------------
def figura_5():
    c = []
    ANCHO, ALTO = 1180, 680
    X0, X1, Y0, Y1 = 230, 880, 560, 130
    MX, MY = (X0 + X1) / 2, (Y0 + Y1) / 2

    c.append(texto(40, 40, 'Do perception and process agree?', tam=17, peso='bold'))
    c.append(texto(40, 64, 'Template for the primary analysis (H5). One point per project; the '
                           'counts in each quadrant are reported with the correlation.',
                   tam=13, color=SUAVE))

    c.append(caja(X0, Y1, X1 - X0, Y0 - Y1, relleno='#ffffff'))
    c.append(f'<line x1="{MX}" y1="{Y1}" x2="{MX}" y2="{Y0}" stroke="{LINEA}" '
             f'stroke-width="1.2" stroke-dasharray="6 4"/>')
    c.append(f'<line x1="{X0}" y1="{MY}" x2="{X1}" y2="{MY}" stroke="{LINEA}" '
             f'stroke-width="1.2" stroke-dasharray="6 4"/>')

    c.append(texto((X0 + X1) / 2, Y0 + 44, 'perceived usefulness at project level  (1 \u2013 5)',
                   tam=13.5, anclaje='middle'))
    c.append(texto(X0, Y0 + 22, 'low', tam=12, color=SUAVE, anclaje='middle'))
    c.append(texto(X1, Y0 + 22, 'high', tam=12, color=SUAVE, anclaje='middle'))
    c.append(f'<g transform="rotate(-90 112 345)">'
             f'{texto(112, 345, "centre of gravity of the recorded work", tam=13.5, anclaje="middle")}</g>')
    c.append(texto(X0 - 22, Y1 + 6, 'late', tam=12, color=SUAVE, anclaje='end'))
    c.append(texto(X0 - 22, Y1 + 22, '(0.9)', tam=11, color=SUAVE, anclaje='end'))
    c.append(texto(X0 - 22, MY + 4, '0.5', tam=11, color=SUAVE, anclaje='end'))
    c.append(texto(X0 - 22, Y0 - 16, 'early', tam=12, color=SUAVE, anclaje='end'))
    c.append(texto(X0 - 22, Y0, '(0.2)', tam=11, color=SUAVE, anclaje='end'))

    for x, y, rotulo, clase, color in [
            (X0, Y1, 'Worked at the end, and says it did not help', 'concordant', SUAVE),
            (MX, Y1, 'Worked at the end, and says it helped', 'DISCORDANT', ALERTA),
            (X0, MY, 'Worked throughout, and says it did not help', 'DISCORDANT', ALERTA),
            (MX, MY, 'Worked throughout, and says it helped', 'concordant', SUAVE)]:
        c.append(texto(x + 24, y + 32, rotulo, tam=13, peso='bold'))
        c.append(texto(x + 24, y + 52, clase, tam=11.5, peso='bold', color=color))
        c.extend(hueco(x + 24, y + 62, ancho=60, t='n = ?'))

    # Leyenda: la convocatoria, en la FORMA
    c.append(caja(920, 130, 220, 150, relleno=FONDO))
    c.append(texto(942, 158, 'Defended in', tam=13.5, peso='bold'))
    c.append(f'<circle cx="952" cy="182" r="5.5" fill="{ACENTO}"/>')
    c.append(texto(968, 187, 'the ordinary call', tam=12, color=SUAVE))
    c.append(f'<rect x="946" y="202" width="11" height="11" fill="none" stroke="{TINTA}" '
             f'stroke-width="1.8"/>')
    c.append(texto(968, 213, 'the resit call', tam=12, color=SUAVE))
    c.extend([aspa(952, 234)])
    c.append(texto(968, 239, 'did not defend', tam=12, color=SUAVE))
    c.append(texto(942, 266, 'shape, not colour', tam=11, color=SUAVE))

    c.append(caja(920, 300, 220, 220, relleno='#ffffff', borde=SUAVE, discontinua=True))
    c.append(texto(942, 328, 'Pre-specified', tam=13.5, peso='bold'))
    for k, linea in enumerate(['H5: the association does', 'NOT reach |\u03c1| = 0.30.', '',
                               'Reported either way, with', 'a bootstrap CI and the four',
                               'counts.', '', 'If a moderate association', 'appears, H5 is falsified',
                               'and the paper says so, in', 'those words.']):
        c.append(texto(942, 354 + k * 16, linea, tam=11.5, color=SUAVE))

    c.append(texto(40, 636, 'The two discordant quadrants are the point of the study: a tool can '
                            'be liked and change nothing, or be resented and still help. Either '
                            'would be missed by a satisfaction questionnaire alone.',
                   tam=13, color=ACENTO))
    return envoltorio(ANCHO, ALTO, c)


if __name__ == '__main__':
    for nombre, figura in [
        ('figura-1-permisos.svg', figura_1()),
        ('figura-2-registro.svg', figura_2bis()),
        ('figura-3-diseno.svg', figura_3()),
        ('figura-4-trayectoria.svg', figura_4()),
        ('figura-5-puente.svg', figura_5()),
        ('figura-arquitectura.svg', figura_2()),
    ]:
        (SALIDA / nombre).write_text(figura, encoding='utf-8')
        print(f'{nombre}: {len(figura)} bytes')
