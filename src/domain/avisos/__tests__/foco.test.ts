import { describe, expect, it } from 'vitest'
import { enlaceDelFoco, leerFoco, tarjetaDeLaTarea } from '@/domain/avisos/foco'

describe('leerFoco', () => {
  it('sin cadena de consulta, no hay foco', () => {
    expect(leerFoco('')).toEqual({
      tarea: null, hito: null, reunion: null, documento: null, comentario: null,
    })
  })

  it('lee cada clave por su nombre', () => {
    expect(leerFoco('?hito=h1').hito).toBe('h1')
    expect(leerFoco('?reunion=r1').reunion).toBe('r1')
    expect(leerFoco('?documento=d1').documento).toBe('d1')
  })

  it('combina dos claves: el comentario de una tarea', () => {
    // Es el caso de «te ha mencionado» en el hilo de una tarea: hay que abrir
    // la tarea Y resaltar el comentario de dentro.
    const foco = leerFoco('?tarea=t1&comentario=c9')
    expect(foco.tarea).toBe('t1')
    expect(foco.comentario).toBe('c9')
  })

  it('un parámetro vacío cuenta como ausente', () => {
    expect(leerFoco('?tarea=').tarea).toBeNull()
    expect(leerFoco('?tarea=%20%20').tarea).toBeNull()
  })

  it('no hace caso de lo que no es un foco', () => {
    expect(leerFoco('?pagina=3&tarea=t1')).toEqual({
      tarea: 't1', hito: null, reunion: null, documento: null, comentario: null,
    })
  })
})

describe('enlaceDelFoco', () => {
  it('escribe el enlace como lo espera la ficha del trabajo', () => {
    expect(enlaceDelFoco('w1', 'tarea', 't1')).toBe('/trabajos/w1?tarea=t1')
    expect(enlaceDelFoco('w1', 'reunion', 'r1')).toBe('/trabajos/w1?reunion=r1')
    expect(enlaceDelFoco('w1', 'hito', 'h1')).toBe('/trabajos/w1?hito=h1')
  })

  it('ida y vuelta: lo que escribe, `leerFoco` lo lee', () => {
    // Es el contrato entero en una linea: quien escribe el enlace (el panel,
    // el calendario, el .ics) y quien lo lee (la ficha) no pueden separarse.
    const enlace = enlaceDelFoco('w1', 'documento', 'd1')
    expect(leerFoco(enlace.slice(enlace.indexOf('?'))).documento).toBe('d1')
  })
})

describe('tarjetaDeLaTarea', () => {
  const tareas = [
    { id: 'madre', parent_task_id: null },
    { id: 'punto', parent_task_id: 'madre' },
    { id: 'suelta', parent_task_id: null },
  ]

  it('una tarea de primer nivel es su propia tarjeta', () => {
    expect(tarjetaDeLaTarea(tareas, 'suelta')).toBe('suelta')
  })

  it('un punto de una lista de comprobación abre la tarjeta de su tarea', () => {
    // El tablero no pinta los puntos como tarjetas: viven dentro de la ficha
    // de su tarea, y ahí es donde hay que llevar.
    expect(tarjetaDeLaTarea(tareas, 'punto')).toBe('madre')
  })

  it('una tarea que no está (papelera, otro trabajo) no abre nada', () => {
    expect(tarjetaDeLaTarea(tareas, 'fantasma')).toBeNull()
  })

  it('un punto cuya tarea no está tampoco abre nada', () => {
    expect(tarjetaDeLaTarea([{ id: 'punto', parent_task_id: 'madre' }], 'punto')).toBeNull()
  })

  it('sin foco, nada', () => {
    expect(tarjetaDeLaTarea(tareas, null)).toBeNull()
  })
})
