import { describe, expect, it } from 'vitest'
import {
  avisaDeQueNoLlegan, estadoDeAvisos, invitaAEncender, type EntornoDeAvisos,
} from '@/domain/avisos/estado-del-dispositivo'

const base: EntornoDeAvisos = {
  soporta: true, permiso: 'default', suscrito: false, esIOS: false, instalada: false,
}

describe('en que situacion esta este aparato', () => {
  it('sin permiso todavia, ofrece encenderlo', () => {
    const r = estadoDeAvisos(base)
    expect(r.estado).toBe('apagado')
    expect(r.accion).toBe('encender')
  })

  it('suscrito, ofrece apagarlo solo aqui', () => {
    const r = estadoDeAvisos({ ...base, permiso: 'granted', suscrito: true })
    expect(r.estado).toBe('encendido')
    expect(r.accion).toBe('apagar')
    expect(r.explicacion).toContain('sin tocar los demas')
  })

  it('bloqueado no ofrece boton, porque no habria forma de que funcionara', () => {
    const r = estadoDeAvisos({ ...base, permiso: 'denied' })
    expect(r.estado).toBe('bloqueado')
    expect(r.accion).toBeNull()
  })

  it('EL IPHONE SIN INSTALAR MANDA SOBRE TODO LO DEMAS', () => {
    // El caso que justifica que esto sea una funcion. En iOS no existe
    // `PushManager` hasta que la aplicacion esta en la pantalla de inicio, asi
    // que `soporta` es false y la respuesta ingenua seria «tu navegador no
    // puede». La verdad es «todavia no».
    const r = estadoDeAvisos({ ...base, soporta: false, esIOS: true, instalada: false })
    expect(r.estado).toBe('instalar-primero')
    expect(r.explicacion).toContain('pantalla de inicio')
  })

  it('el iPhone ya instalado se comporta como cualquier otro', () => {
    expect(estadoDeAvisos({ ...base, esIOS: true, instalada: true }).estado).toBe('apagado')
    expect(
      estadoDeAvisos({ ...base, esIOS: true, instalada: true, permiso: 'granted', suscrito: true }).estado,
    ).toBe('encendido')
  })

  it('un navegador de escritorio sin soporte lo dice, y recuerda que la campana sigue', () => {
    const r = estadoDeAvisos({ ...base, soporta: false })
    expect(r.estado).toBe('no-soportado')
    expect(r.explicacion).toContain('campana')
  })

  it('bloqueado pesa mas que suscrito: una suscripcion vieja con el permiso retirado no sirve', () => {
    const r = estadoDeAvisos({ ...base, permiso: 'denied', suscrito: true })
    expect(r.estado).toBe('bloqueado')
  })
})

describe('el hueco entre el navegador y el servidor', () => {
  // EL FALLO QUE SE CORRIGE AQUI (28-12-2026). Un comentario del 23 de
  // diciembre aparecio en la campana y no sono en ningun aparato. El reparto
  // habia hecho su trabajo -el registro del workflow de ese dia dice «avisos
  // entregados: 1», sin un solo fallo-, y aun asi la pantalla de avisos decia
  // «este dispositivo recibe avisos». Las dos cosas pueden ser ciertas a la
  // vez: la suscripcion vive en el navegador Y en una fila del servidor, y si
  // se pierde la fila -el navegador la renovo, o un envio devolvio 410 y el
  // reparto la dio por muerta- el navegador sigue diciendo que si. Era el
  // unico estado sin sintoma.
  const suscrito: Partial<EntornoDeAvisos> = { permiso: 'granted', suscrito: true }

  it('el navegador dice que si y el servidor no lo tiene: se dice, y se ofrece repararlo', () => {
    const r = estadoDeAvisos({ ...base, ...suscrito, registrado: false })
    expect(r.estado).toBe('desincronizado')
    expect(r.accion).toBe('reactivar')
  })

  it('los dos dicen que si: encendido de verdad', () => {
    const r = estadoDeAvisos({ ...base, ...suscrito, registrado: true })
    expect(r.estado).toBe('encendido')
    expect(r.accion).toBe('apagar')
  })

  it('mientras no se sabe, NO se da la alarma', () => {
    // `undefined` es «todavia no ha contestado el servidor», no «no te tiene».
    // Confundirlos pondria el aviso rojo en cada carga de la pagina, y un
    // aviso que sale siempre se aprende a no mirar.
    expect(estadoDeAvisos({ ...base, ...suscrito }).estado).toBe('encendido')
  })

  it('sin suscripcion en el navegador, el dato del servidor no cambia nada', () => {
    // Aqui lo que falta es encenderlo, y decir ademas que el servidor no lo
    // tiene seria contar dos veces lo mismo.
    expect(estadoDeAvisos({ ...base, registrado: false }).estado).toBe('apagado')
  })

  it('bloqueado pesa mas: sin permiso no hay nada que reparar', () => {
    expect(
      estadoDeAvisos({ ...base, permiso: 'denied', suscrito: true, registrado: false }).estado,
    ).toBe('bloqueado')
  })
})

describe('cuando hay que avisar de que los avisos no llegan', () => {
  const avisa = (e: Partial<EntornoDeAvisos>) => avisaDeQueNoLlegan(estadoDeAvisos({ ...base, ...e }))

  it('solo el estado que no se nota', () => {
    expect(avisa({ permiso: 'granted', suscrito: true, registrado: false })).toBe(true)
  })

  it('lo que uno mismo ha decidido no se le echa en cara', () => {
    expect(avisa({})).toBe(false)                                        // apagado
    expect(avisa({ permiso: 'denied' })).toBe(false)                     // bloqueado
    expect(avisa({ soporta: false })).toBe(false)                        // sin soporte
    expect(avisa({ soporta: false, esIOS: true })).toBe(false)           // falta instalar
    expect(avisa({ permiso: 'granted', suscrito: true, registrado: true })).toBe(false)
  })
})

describe('cuando invitar a encenderlos', () => {
  const invita = (e: Partial<EntornoDeAvisos>) => invitaAEncender(estadoDeAvisos({ ...base, ...e }))

  it('apagado: se invita, que es el caso para el que existe la frase', () => {
    expect(invita({})).toBe(true)
  })

  it('un iPhone sin instalar: se invita, porque lo que falta se puede arreglar', () => {
    expect(invita({ soporta: false, esIOS: true })).toBe(true)
  })

  it('YA ENCENDIDO: NO se invita', () => {
    // El fallo que se corrige aqui: la campana seguia ofreciendo «que me avise
    // tambien aqui» en un aparato que ya recibia avisos, lo que da a entender
    // que la aplicacion no se ha enterado de que ya se dijo que si.
    expect(invita({ permiso: 'granted', suscrito: true })).toBe(false)
  })

  it('bloqueado en el navegador: no se invita, aunque esten apagados', () => {
    // Invitar aqui seria mandar a alguien a un boton que no puede funcionar.
    expect(invita({ permiso: 'denied' })).toBe(false)
  })

  it('navegador sin soporte: no se invita', () => {
    expect(invita({ soporta: false })).toBe(false)
  })
})
