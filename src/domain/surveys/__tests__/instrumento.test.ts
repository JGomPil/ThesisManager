import { describe, expect, it } from 'vitest'
import {
  adjetivoSUS, ANCLAJES, estaCompleta, ITEMS_SUS, itemsDeLaEncuesta, itemsSinContestar,
  puntuacionSUS, type ItemId, type Respuestas,
} from '@/domain/surveys/instrumento'

/** Contesta lo mismo a todo, para no repetir el objeto en cada prueba. */
function todo(valor: number, rol: 'STUDENT' | 'SUPERVISOR' = 'STUDENT'): Respuestas {
  const r: Respuestas = {}
  for (const i of itemsDeLaEncuesta(rol)) r[i.id] = valor
  return r
}

/** El cuestionario «perfecto»: 5 en los positivos y 1 en los negativos. */
function perfecto(): Respuestas {
  const r: Respuestas = {}
  for (const i of ITEMS_SUS) r[i.id] = i.positivo ? 5 : 1
  return r
}

describe('el instrumento', () => {
  it('son diez ítems de SUS, ni uno más', () => {
    // Si alguien añade o quita uno, la puntuación deja de ser comparable con la
    // literatura y esta prueba es el único sitio donde se va a enterar.
    expect(ITEMS_SUS).toHaveLength(10)
  })

  it('la polaridad alterna: impares en positivo, pares en negativo', () => {
    ITEMS_SUS.forEach((item, indice) => {
      expect(item.positivo).toBe(indice % 2 === 0)
    })
  })

  it('las claves son las columnas de la base, en orden', () => {
    expect(ITEMS_SUS.map((i) => i.id)).toEqual([
      'sus_01', 'sus_02', 'sus_03', 'sus_04', 'sus_05',
      'sus_06', 'sus_07', 'sus_08', 'sus_09', 'sus_10',
    ])
  })

  it('quince ítems para cada papel, con los mismos identificadores', () => {
    const alumno = itemsDeLaEncuesta('STUDENT')
    const direccion = itemsDeLaEncuesta('SUPERVISOR')
    expect(alumno).toHaveLength(15)
    expect(direccion).toHaveLength(15)
    expect(alumno.map((i) => i.id)).toEqual(direccion.map((i) => i.id))
  })

  it('la redacción de los cinco de utilidad SÍ cambia según el papel', () => {
    // «La comunicación con mi dirección» y «con el estudiante» no son la misma
    // pregunta, y por eso la base guarda el papel de quien contesta.
    const alumno = itemsDeLaEncuesta('STUDENT').find((i) => i.id === 'util_comunicacion')!
    const direccion = itemsDeLaEncuesta('SUPERVISOR').find((i) => i.id === 'util_comunicacion')!
    expect(alumno.texto).not.toBe(direccion.texto)
    expect(alumno.texto).toContain('dirección')
    expect(direccion.texto).toContain('estudiante')
  })

  it('ningún ítem llega vacío a la pantalla', () => {
    for (const rol of ['STUDENT', 'SUPERVISOR'] as const) {
      for (const i of itemsDeLaEncuesta(rol)) expect(i.texto.length).toBeGreaterThan(20)
    }
  })

  it('cinco puntos de escala, como el original', () => {
    expect(ANCLAJES.map((a) => a.valor)).toEqual([1, 2, 3, 4, 5])
  })
})

describe('qué falta por contestar', () => {
  it('al abrir, faltan los quince', () => {
    expect(itemsSinContestar('STUDENT', {})).toHaveLength(15)
    expect(estaCompleta('STUDENT', {})).toBe(false)
  })

  it('completa cuando están los quince', () => {
    expect(itemsSinContestar('STUDENT', todo(3))).toEqual([])
    expect(estaCompleta('STUDENT', todo(3))).toBe(true)
  })

  it('un valor fuera de la escala cuenta como sin contestar', () => {
    const r = { ...todo(3), sus_04: 7 } as Respuestas
    expect(itemsSinContestar('STUDENT', r)).toEqual<ItemId[]>(['sus_04'])
  })

  it('los devuelve en el orden de la pantalla, que es donde hay que ir a buscarlos', () => {
    const r: Respuestas = { ...todo(4) }
    delete r.sus_09
    delete r.sus_02
    delete r.util_plazos
    expect(itemsSinContestar('STUDENT', r)).toEqual<ItemId[]>(['sus_02', 'sus_09', 'util_plazos'])
  })
})

describe('puntuacionSUS', () => {
  it('el cuestionario perfecto son 100 puntos', () => {
    expect(puntuacionSUS(perfecto())).toBe(100)
  })

  it('el peor posible son 0', () => {
    const r: Respuestas = {}
    for (const i of ITEMS_SUS) r[i.id] = i.positivo ? 1 : 5
    expect(puntuacionSUS(r)).toBe(0)
  })

  it('marcar «3» en todo da 50, el punto medio de la escala', () => {
    expect(puntuacionSUS(todo(3))).toBe(50)
  })

  it('marcar «5» en TODO —sin leer— da 50, no 100', () => {
    // Es el motivo de que la polaridad alterne: quien marca la misma columna
    // de arriba abajo no saca la puntuación máxima, saca el medio. Si esta
    // prueba dijera 100, el signo estaría mal aplicado en alguna parte.
    expect(puntuacionSUS(todo(5))).toBe(50)
    expect(puntuacionSUS(todo(1))).toBe(50)
  })

  it('un caso con cuentas a mano', () => {
    // Impares (positivos): 4,4,4,4,4 → (4-1)·5 = 15
    // Pares (negativos):   2,2,2,2,2 → (5-2)·5 = 15
    // (15+15) · 2,5 = 75
    const r: Respuestas = {}
    for (const i of ITEMS_SUS) r[i.id] = i.positivo ? 4 : 2
    expect(puntuacionSUS(r)).toBe(75)
  })

  it('con un ítem sin contestar NO hay puntuación: nueve respuestas no son un SUS', () => {
    const r = perfecto()
    delete r.sus_07
    expect(puntuacionSUS(r)).toBeNull()
  })

  it('los cinco de utilidad no entran en la puntuación', () => {
    const base = perfecto()
    const conUtilidad = { ...base, util_plazos: 1, util_recomendaria: 1 }
    expect(puntuacionSUS(conUtilidad)).toBe(puntuacionSUS(base))
  })
})

describe('adjetivoSUS', () => {
  it('los cortes publicados, con el 68 como media de la población', () => {
    expect(adjetivoSUS(90)).toBe('Excelente')
    expect(adjetivoSUS(85)).toBe('Excelente')
    expect(adjetivoSUS(75)).toBe('Bueno')
    expect(adjetivoSUS(68)).toBe('Aceptable (en la media)')
    expect(adjetivoSUS(67.5)).toBe('Mejorable')
    expect(adjetivoSUS(40)).toBe('Malo')
  })

  it('sin puntuación no hay letra', () => {
    expect(adjetivoSUS(null)).toBeNull()
  })
})
