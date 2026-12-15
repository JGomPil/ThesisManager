import { describe, expect, it } from 'vitest'
import {
  calificacionEnLetra, formatoDeNota, MOTIVOS_DE_CIERRE, mencionesParaNivel,
  parseNota, rotuloDeMencion, rotuloDeMotivo,
} from '@/domain/works/desenlace'

describe('motivos de cierre', () => {
  it('los ocho del `check` de la base, y en el orden del desplegable', () => {
    expect(MOTIVOS_DE_CIERRE.map((m) => m.valor)).toEqual([
      'DEFENDIDO', 'ENTREGADO', 'NO_PRESENTADO', 'ABANDONO',
      'CAMBIO_DE_TEMA', 'CAMBIO_DE_DIRECCION', 'BAJA_ACADEMICA', 'OTRO',
    ])
  })

  it('todos tienen rótulo y pista: un desplegable con un código dentro no se entiende', () => {
    for (const m of MOTIVOS_DE_CIERRE) {
      expect(m.rotulo.length).toBeGreaterThan(2)
      expect(m.pista.length).toBeGreaterThan(5)
    }
  })

  it('traduce el código, y deja pasar lo que no conoce en vez de enseñar un hueco', () => {
    expect(rotuloDeMotivo('ABANDONO')).toBe('Abandono')
    expect(rotuloDeMotivo(null)).toBeNull()
    // Si alguien amplía el `check` de la base sin tocar esto, la ficha enseña
    // el código: feo, pero legible, y no un espacio en blanco que parece error.
    expect(rotuloDeMotivo('PRORROGA')).toBe('PRORROGA')
  })

  it('la mención se traduce igual', () => {
    expect(rotuloDeMencion('MATRICULA_HONOR')).toBe('Matrícula de honor')
    expect(rotuloDeMencion('CUM_LAUDE')).toBe('Cum laude')
    expect(rotuloDeMencion(null)).toBeNull()
  })
})

describe('mencionesParaNivel', () => {
  it('cum laude es de tesis; matrícula de honor, de grado y máster', () => {
    expect(mencionesParaNivel('DOCTORADO').map((m) => m.valor)).toEqual(['CUM_LAUDE'])
    expect(mencionesParaNivel('GRADO').map((m) => m.valor)).toEqual(['MATRICULA_HONOR'])
    expect(mencionesParaNivel('MASTER').map((m) => m.valor)).toEqual(['MATRICULA_HONOR'])
  })

  it('un nivel que no se reconoce ofrece las dos, no ninguna', () => {
    // Equivocarse ofreciendo de más se arregla eligiendo bien; esconder la que
    // corresponde obliga a entrar en la base de datos.
    expect(mencionesParaNivel(null)).toHaveLength(2)
    expect(mencionesParaNivel('EXPERTO')).toHaveLength(2)
  })
})

describe('formatoDeNota', () => {
  it('con coma, que es como se escribe un acta en español', () => {
    expect(formatoDeNota(8.5)).toBe('8,5')
    expect(formatoDeNota(9.75)).toBe('9,75')
  })

  it('un 10 es «10», no «10,00»: los ceros de relleno parecen medidos', () => {
    expect(formatoDeNota(10)).toBe('10')
    expect(formatoDeNota(7)).toBe('7')
  })

  it('un 0 es un 0, no «sin nota»', () => {
    expect(formatoDeNota(0)).toBe('0')
    expect(formatoDeNota(null)).toBeNull()
  })
})

describe('calificacionEnLetra', () => {
  it('los cortes del RD 1125/2003', () => {
    expect(calificacionEnLetra(4.9)).toBe('Suspenso')
    expect(calificacionEnLetra(5)).toBe('Aprobado')
    expect(calificacionEnLetra(6.9)).toBe('Aprobado')
    expect(calificacionEnLetra(7)).toBe('Notable')
    expect(calificacionEnLetra(8.99)).toBe('Notable')
    expect(calificacionEnLetra(9)).toBe('Sobresaliente')
    expect(calificacionEnLetra(10)).toBe('Sobresaliente')
  })

  it('sin nota no hay letra', () => {
    expect(calificacionEnLetra(null)).toBeNull()
  })
})

describe('parseNota', () => {
  it('acepta la coma, que es lo que pone el teclado español', () => {
    expect(parseNota('8,5')).toEqual({ ok: true, valor: 8.5 })
    expect(parseNota('8.5')).toEqual({ ok: true, valor: 8.5 })
    expect(parseNota(' 9,75 ')).toEqual({ ok: true, valor: 9.75 })
  })

  it('vacío es «sin calificar», y cero es un cero', () => {
    expect(parseNota('')).toEqual({ ok: true, valor: null })
    expect(parseNota('   ')).toEqual({ ok: true, valor: null })
    expect(parseNota('0')).toEqual({ ok: true, valor: 0 })
  })

  it('rechaza el error de tecleo con palabras, no con un error de PostgreSQL', () => {
    const fuera = parseNota('47')
    expect(fuera.ok).toBe(false)
    expect(fuera.ok === false && fuera.error).toContain('0 a 10')
  })

  it('rechaza lo que no es un número y los decimales de más', () => {
    expect(parseNota('notable').ok).toBe(false)
    expect(parseNota('8,555').ok).toBe(false)
    expect(parseNota('-1').ok).toBe(false)
  })
})
