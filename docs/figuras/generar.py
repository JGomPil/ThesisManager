#!/usr/bin/env python3
"""
Las figuras del artículo de herramienta (docs/ARTICULO-HERRAMIENTA.md).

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
Salida: docs/figuras/figura-1-permisos.svg, figura-2-arquitectura.svg,
        figura-3-ciclo.svg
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
def figura_3():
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


if __name__ == '__main__':
    for nombre, figura in [
        ('figura-1-permisos.svg', figura_1()),
        ('figura-2-arquitectura.svg', figura_2()),
        ('figura-3-ciclo.svg', figura_3()),
    ]:
        (SALIDA / nombre).write_text(figura, encoding='utf-8')
        print(f'{nombre}: {len(figura)} bytes')
