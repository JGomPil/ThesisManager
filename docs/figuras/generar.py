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
        ('Created',   'type, expected dates,\nsupervision'),
        ('Running',   'tasks, meetings,\nsubmissions, comments'),
        ('Closed',    'terminal status\n+ reason'),
        ('Afterwards', 'questionnaire to student\nand to supervisor'),
    ]
    rastros = [
        ('work_history', 'the starting point:\ninitial status and dates'),
        ('work_history', 'every change of status,\nexpected date and progress'),
        ('closure_reason\nwork_members.grade', 'why it ended\nand with what grade'),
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
        c.append(caja(x, 206, ANCHO_PASO, 128, relleno=FONDO))
        for k, linea in enumerate(lineas_tabla):
            c.append(f'<text x="{x + ANCHO_PASO / 2}" y="{234 + k * 18}" font-family="ui-monospace, '
                     f'Menlo, Consolas, monospace" font-size="13" fill="{TINTA}" '
                     f'text-anchor="middle">{linea}</text>')
        for k, linea in enumerate(que.split('\n')):
            c.append(texto(x + ANCHO_PASO / 2, 288 + k * 17, linea, tam=12,
                           color=SUAVE, anclaje='middle'))

    c.append(texto(40, 384, 'Any platform does the top row. The bottom row is what makes it '
                            'possible to ask, later, whether it helped:', tam=14, color=TINTA))
    c.append(texto(40, 408, 'the previous value of an expected date cannot be reconstructed the '
                            'day it is needed — either it was being recorded, or it is gone.',
                   tam=14, color=SUAVE))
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
# Figura 4 · Que se mide exactamente del retraso
#
# ES LA FIGURA MAS IMPORTANTE DEL ARTICULO y la que no existiria sin la 0039.
# Un lector entiende «se retraso tres meses»; lo que no entiende sin dibujo es
# que aqui se mide la TRAYECTORIA: cuando se movio la fecha por primera vez,
# cuantas veces se movio y cuanto sumo. Las tres variables derivadas se ven de
# un golpe, y con ellas H1 y H2 se leen sin ir al texto.
#
# Es un ESQUEMA, y lo dice en la propia figura. Dibujar aqui datos de ejemplo
# seria pedir que alguien los cite.
# ----------------------------------------------------------------------------
def figura_4():
    c = []
    ANCHO, ALTO = 1180, 700
    X0, X1 = 170, 940          # eje de tiempo
    Y0 = 430                   # linea base del eje
    def X(frac):
        return X0 + frac * (X1 - X0)

    # Reparto del eje. El fin previsto ORIGINAL tiene que estar en el eje de
    # tiempo, no solo como linea horizontal: sin el no se ve el denominador de
    # A, y A es una fraccion. Con estos numeros A sale 0,47, que es justo el
    # caso que H1 predice y se lee sin calcular.
    T_M1, T_M2, T_PREV, T_FIN = 0.35, 0.62, 0.74, 1.00

    c.append(texto(40, 40, 'What is measured about a delay', tam=17, peso='bold'))
    c.append(texto(40, 64, 'Schematic. The platform records every value the expected end date '
                           'ever had, with its timestamp, so the trajectory \u2014 and not only '
                           'the final gap \u2014 can be measured.', tam=13, color=SUAVE))

    # Ejes
    c.append(f'<line x1="{X0}" y1="{Y0}" x2="{X1 + 70}" y2="{Y0}" stroke="{TINTA}" '
             f'stroke-width="1.6" marker-end="url(#punta)"/>')
    c.append(f'<line x1="{X0}" y1="{Y0}" x2="{X0}" y2="130" stroke="{TINTA}" '
             f'stroke-width="1.6" marker-end="url(#punta)"/>')
    c.append(texto(X1 + 80, Y0 + 5, 'calendar time', tam=13, color=SUAVE))
    c.append(f'<g transform="rotate(-90 86 290)">'
             f'{texto(86, 290, "expected end date, as recorded", tam=13, color=SUAVE, anclaje="middle")}</g>')

    # La escalera: la fecha prevista solo sube, y cada peldaño es un aplazamiento
    tramos = [(0.0, T_M1, 350), (T_M1, T_M2, 290), (T_M2, T_FIN, 220)]
    for x_ini, x_fin, y in tramos:
        c.append(f'<line x1="{X(x_ini)}" y1="{y}" x2="{X(x_fin)}" y2="{y}" '
                 f'stroke="{ACENTO}" stroke-width="3"/>')
    for x_sube, y_de, y_a, n in [(T_M1, 350, 290, 1), (T_M2, 290, 220, 2)]:
        c.append(f'<line x1="{X(x_sube)}" y1="{y_de}" x2="{X(x_sube)}" y2="{y_a}" '
                 f'stroke="{ACENTO}" stroke-width="3" stroke-dasharray="5 3"/>')
        c.append(f'<circle cx="{X(x_sube)}" cy="{(y_de + y_a) / 2}" r="11" fill="#ffffff" '
                 f'stroke="{ACENTO}" stroke-width="1.6"/>')
        c.append(texto(X(x_sube), (y_de + y_a) / 2 + 5, str(n), tam=13, peso='bold',
                       color=ACENTO, anclaje='middle'))

    # El plazo original, en los dos ejes
    c.append(f'<line x1="{X0}" y1="350" x2="{X1 + 30}" y2="350" stroke="{SUAVE}" '
             f'stroke-width="1" stroke-dasharray="4 4"/>')
    c.append(texto(X1 + 38, 346, 'originally', tam=12, color=SUAVE))
    c.append(texto(X1 + 38, 362, 'expected end', tam=12, color=SUAVE))
    c.append(f'<line x1="{X(T_PREV)}" y1="350" x2="{X(T_PREV)}" y2="{Y0}" stroke="{SUAVE}" '
             f'stroke-width="1" stroke-dasharray="4 4"/>')

    # Hitos del eje de tiempo
    for frac, rotulo in [(0.0, 'start'), (T_M1, 'move 1'), (T_M2, 'move 2'),
                         (T_PREV, 'originally\nexpected end'), (T_FIN, 'actual end')]:
        c.append(f'<line x1="{X(frac)}" y1="{Y0 - 6}" x2="{X(frac)}" y2="{Y0 + 6}" '
                 f'stroke="{TINTA}" stroke-width="1.6"/>')
        for k, linea in enumerate(rotulo.split('\n')):
            c.append(texto(X(frac), Y0 + 26 + k * 15, linea, tam=12.5, anclaje='middle',
                           color=SUAVE if 'originally' in rotulo else TINTA))

    # A · la posicion relativa del primer aplazamiento, con su denominador debajo
    def corchete(y, x_a, x_b, color):
        return [f'<line x1="{x_a}" y1="{y}" x2="{x_b}" y2="{y}" stroke="{color}" stroke-width="2"/>',
                f'<line x1="{x_a}" y1="{y - 6}" x2="{x_a}" y2="{y + 6}" stroke="{color}" stroke-width="2"/>',
                f'<line x1="{x_b}" y1="{y - 6}" x2="{x_b}" y2="{y + 6}" stroke="{color}" stroke-width="2"/>']

    c.extend(corchete(Y0 + 72, X0, X(T_M1), ALERTA))
    c.append(texto(X(T_M1) + 12, Y0 + 77, 'time to the first move', tam=12.5, color=ALERTA))
    c.extend(corchete(Y0 + 108, X0, X(T_PREV), SUAVE))
    c.append(texto(X(T_PREV) + 12, Y0 + 113, 'originally planned duration', tam=12.5, color=SUAVE))

    c.append(caja(X0, Y0 + 132, 560, 62, relleno='#ffffff', borde=ALERTA))
    c.append(texto(X0 + 16, Y0 + 155, 'A \u00b7 the ratio of the two \u2014 here 0.47',
                   tam=13.5, peso='bold'))
    c.append(texto(X0 + 16, Y0 + 176, 'H1: it is below 0.5, so a delay announces itself while '
                                      'there is still time to act', tam=12.5, color=SUAVE))

    # B · el numero de aplazamientos
    c.append(caja(X0 + 26, 148, 330, 62, relleno='#ffffff', borde=ALERTA))
    c.append(texto(X0 + 42, 171, 'B \u00b7 number of moves  =  2', tam=13.5, peso='bold'))
    c.append(texto(X0 + 42, 192, 'H2: two or more is the warning sign', tam=12.5, color=SUAVE))

    # C · el retraso total
    c.extend([f'<line x1="{X1 + 8}" y1="220" x2="{X1 + 8}" y2="350" stroke="{ALERTA}" stroke-width="2"/>',
              f'<line x1="{X1 + 2}" y1="220" x2="{X1 + 14}" y2="220" stroke="{ALERTA}" stroke-width="2"/>',
              f'<line x1="{X1 + 2}" y1="350" x2="{X1 + 14}" y2="350" stroke="{ALERTA}" stroke-width="2"/>'])
    c.append(texto(X1 + 22, 278, 'C \u00b7 total', tam=13, peso='bold'))
    c.append(texto(X1 + 22, 296, 'slippage', tam=13, peso='bold'))

    c.append(texto(40, 668, 'A conventional schema keeps only the current value, so it yields C '
                            'and nothing else. A and B exist only because every earlier value was '
                            'written down as it changed.', tam=13, color=ACENTO))
    return envoltorio(ANCHO, ALTO, c)


# ----------------------------------------------------------------------------
# Figura 5 · La pregunta principal, dibujada antes de tener la respuesta
#
# El articulo se juega aqui: si la percepcion y el proceso van por libre, los
# cuestionarios de satisfaccion -con los que se evalua media docena de
# herramientas docentes al ano- no bastan. La figura pone los cuatro cuadrantes
# con nombre y deja el recuento en blanco.
#
# SIN PUNTOS DE EJEMPLO, a proposito. Una nube de puntos inventada en una
# plantilla acaba leida como un resultado, y ya no hay forma de desmentirlo.
# ----------------------------------------------------------------------------
def figura_5():
    c = []
    ANCHO, ALTO = 1180, 660
    X0, X1, Y0, Y1 = 220, 900, 540, 120
    MX, MY = (X0 + X1) / 2, (Y0 + Y1) / 2

    c.append(texto(40, 40, 'Do perception and process agree?', tam=17, peso='bold'))
    c.append(texto(40, 64, 'Template for the primary analysis (H5). One point per project; '
                           'the counts in each quadrant are filled at the 2029 cutoff.',
                   tam=13, color=SUAVE))

    c.append(caja(X0, Y1, X1 - X0, Y0 - Y1, relleno='#ffffff'))
    c.append(f'<line x1="{MX}" y1="{Y1}" x2="{MX}" y2="{Y0}" stroke="{LINEA}" '
             f'stroke-width="1.2" stroke-dasharray="6 4"/>')
    c.append(f'<line x1="{X0}" y1="{MY}" x2="{X1}" y2="{MY}" stroke="{LINEA}" '
             f'stroke-width="1.2" stroke-dasharray="6 4"/>')

    # Ejes
    c.append(texto((X0 + X1) / 2, Y0 + 40, 'perceived usefulness at project level  (1 \u2013 5)',
                   tam=13.5, anclaje='middle'))
    c.append(texto(X0 - 10, Y0 + 20, 'low', tam=12, color=SUAVE, anclaje='middle'))
    c.append(texto(X1 + 10, Y0 + 20, 'high', tam=12, color=SUAVE, anclaje='middle'))
    c.append(f'<g transform="rotate(-90 110 330)">'
             f'{texto(110, 330, "slippage of the expected end date  (days)", tam=13.5, anclaje="middle")}</g>')
    c.append(texto(X0 - 24, Y1 + 10, 'high', tam=12, color=SUAVE, anclaje='end'))
    c.append(texto(X0 - 24, Y0 - 4, 'on time', tam=12, color=SUAVE, anclaje='end'))

    cuadrantes = [
        (X0, Y1, 'It slipped, and they say it did not help', 'concordant', SUAVE),
        (MX, Y1, 'It slipped, and they say it helped', 'DISCORDANT', ALERTA),
        (X0, MY, 'On time, and they say it did not help', 'DISCORDANT', ALERTA),
        (MX, MY, 'On time, and they say it helped', 'concordant', SUAVE),
    ]
    for x, y, rotulo, clase, color in cuadrantes:
        c.append(texto(x + 24, y + 32, rotulo, tam=13, peso='bold'))
        c.append(texto(x + 24, y + 52, clase, tam=11.5, peso='bold', color=color))
        c.extend(hueco(x + 24, y + 62, ancho=60, t='n = ?'))

    c.append(caja(940, 120, 200, 200, relleno=FONDO))
    c.append(texto(960, 148, 'Pre-specified', tam=13.5, peso='bold'))
    for k, linea in enumerate(['H5: the association', 'does NOT reach',
                               '|\u03c1| = 0.30.', '',
                               'Reported either way,', 'with a bootstrap CI',
                               'and the four counts.', '',
                               'If it is reached, H5', 'is falsified, and the',
                               'paper says so.']):
        c.append(texto(960, 172 + k * 16, linea, tam=11.5, color=SUAVE))

    c.append(texto(40, 614, 'The two discordant quadrants are the point of the study: a tool can '
                            'be liked and change nothing, or be resented and still help.',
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
