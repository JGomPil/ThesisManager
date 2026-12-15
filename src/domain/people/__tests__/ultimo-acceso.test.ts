import { describe, expect, it } from 'vitest'
import {
  hayAccesosQueEnsenar, quienEnsenaSuAcceso, textoDeAcceso,
} from '@/domain/people/ultimo-acceso'

const DIRECTOR = 'director-1'
const ALUMNO = 'alumno-1'
const CODIRECTOR = 'codirector-1'
const AJENO = 'ajeno-1'

const alumno = { is_student: true, is_supervisory: false }
const supervision = { is_student: false, is_supervisory: true }
const otra = { is_student: false, is_supervisory: false }

/** Un trabajo con su dirección y su alumno, los dos activos. */
const tfg = {
  members: [
    { user_id: DIRECTOR, status: 'ACTIVE' as const, role: supervision },
    { user_id: CODIRECTOR, status: 'ACTIVE' as const, role: supervision },
    { user_id: ALUMNO, status: 'ACTIVE' as const, role: alumno },
    { user_id: AJENO, status: 'ACTIVE' as const, role: otra },
  ],
}

const personas = [DIRECTOR, CODIRECTOR, ALUMNO, AJENO]

describe('quienEnsenaSuAcceso', () => {
  it('quien dirige ve el de sus alumnos, y el suyo', () => {
    const v = quienEnsenaSuAcceso({
      viewerId: DIRECTOR, isOrgAdmin: false, personas, works: [tfg],
    })
    expect(v.has(ALUMNO)).toBe(true)
    expect(v.has(DIRECTOR)).toBe(true)
  })

  it('EL ALUMNO NO VE EL DE SU DIRECCIÓN: es toda la gracia de la 0038', () => {
    const v = quienEnsenaSuAcceso({
      viewerId: ALUMNO, isOrgAdmin: false, personas, works: [tfg],
    })
    expect(v.has(DIRECTOR)).toBe(false)
    expect(v.has(CODIRECTOR)).toBe(false)
    // El suyo sí: es un dato personal suyo.
    expect([...v]).toEqual([ALUMNO])
  })

  it('dirigir no es ver a todos: ni el codirector ni quien solo colabora', () => {
    const v = quienEnsenaSuAcceso({
      viewerId: DIRECTOR, isOrgAdmin: false, personas, works: [tfg],
    })
    expect(v.has(CODIRECTOR)).toBe(false)
    expect(v.has(AJENO)).toBe(false)
  })

  it('la administración ve el de cualquiera que la pantalla dibuje', () => {
    const v = quienEnsenaSuAcceso({
      viewerId: 'admin-1', isOrgAdmin: true, personas, works: [],
    })
    expect([...v].sort()).toEqual([...personas, 'admin-1'].sort())
  })

  it('al alumno dado de baja se le deja de mirar', () => {
    const conBaja = {
      members: [
        { user_id: DIRECTOR, status: 'ACTIVE' as const, role: supervision },
        { user_id: ALUMNO, status: 'INACTIVE' as const, role: alumno },
      ],
    }
    const v = quienEnsenaSuAcceso({
      viewerId: DIRECTOR, isOrgAdmin: false, personas, works: [conBaja],
    })
    expect(v.has(ALUMNO)).toBe(false)
  })

  it('quien dejó de dirigir deja de mirar: las dos partes tienen que estar activas', () => {
    const exDirector = {
      members: [
        { user_id: DIRECTOR, status: 'INACTIVE' as const, role: supervision },
        { user_id: ALUMNO, status: 'ACTIVE' as const, role: alumno },
      ],
    }
    const v = quienEnsenaSuAcceso({
      viewerId: DIRECTOR, isOrgAdmin: false, personas, works: [exDirector],
    })
    expect(v.has(ALUMNO)).toBe(false)
  })

  it('sin sesión no se ve nada', () => {
    const v = quienEnsenaSuAcceso({
      viewerId: null, isOrgAdmin: true, personas, works: [tfg],
    })
    expect(v.size).toBe(0)
  })
})

describe('hayAccesosQueEnsenar', () => {
  it('la columna no se dibuja si lo único visible es uno mismo', () => {
    expect(hayAccesosQueEnsenar(new Set([ALUMNO]), ALUMNO)).toBe(false)
  })

  it('y sí en cuanto hay alguien más', () => {
    expect(hayAccesosQueEnsenar(new Set([DIRECTOR, ALUMNO]), DIRECTOR)).toBe(true)
  })
})

describe('textoDeAcceso', () => {
  const ahora = new Date(2026, 11, 15, 10, 0, 0) // 15-12-2026, 10:00

  it('«Nunca ha entrado» no es un hueco de datos: es un hecho', () => {
    expect(textoDeAcceso(null, ahora)).toBe('Nunca ha entrado')
    expect(textoDeAcceso(undefined, ahora)).toBe('Nunca ha entrado')
    expect(textoDeAcceso('', ahora)).toBe('Nunca ha entrado')
  })

  it('cuenta días de calendario, no bloques de 24 horas', () => {
    // Anoche a las 23:50: lleva diez horas fuera y hay que decir «ayer».
    expect(textoDeAcceso(new Date(2026, 11, 14, 23, 50).toISOString(), ahora)).toBe('Ayer')
    expect(textoDeAcceso(new Date(2026, 11, 15, 0, 5).toISOString(), ahora)).toBe('Hoy')
  })

  it('los días, mientras dicen algo', () => {
    expect(textoDeAcceso(new Date(2026, 11, 12, 9, 0).toISOString(), ahora)).toBe('Hace 3 días')
    expect(textoDeAcceso(new Date(2026, 10, 20, 9, 0).toISOString(), ahora)).toBe('Hace 25 días')
  })

  it('pasado el mes, la fecha: «hace 47 días» no se sitúa en el curso', () => {
    expect(textoDeAcceso(new Date(2026, 9, 15, 9, 0).toISOString(), ahora))
      .toBe('15 de octubre de 2026')
  })

  it('una fecha ilegible se trata como no haber entrado, no revienta la tabla', () => {
    expect(textoDeAcceso('esto no es una fecha', ahora)).toBe('Nunca ha entrado')
  })
})
