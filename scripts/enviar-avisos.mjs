/* =============================================================================
 * El cartero: lleva al movil y al ordenador lo que ya esta en la campana.
 *
 * Lo ejecuta `.github/workflows/avisos.yml`. Una PASADA hace cuatro cosas, en
 * este orden:
 *
 *   1. pide a la base que mire las fechas       (public.encolar_avisos)
 *   2. coge lo pendiente de las ultimas 72 h    (public.avisos_por_enviar)
 *   3. lo manda cifrado a cada dispositivo      (web-push, con VAPID)
 *   4. marca lo entregado y olvida los aparatos que ya no existen
 *
 * Y NO HACE UNA PASADA, SE QUEDA HACIENDOLAS. Esta es la decision del
 * 28-12-2026 y conviene entender por que, porque de entrada parece un
 * desperdicio.
 *
 * El workflow PEDIA una pasada cada media hora -48 al dia- y GitHub le estaba
 * dando 4,2: una cada cinco horas de media, con huecos reales de tres a siete.
 * No es un fallo de configuracion ni se arregla cambiando el `cron`: GitHub
 * descarta los disparos programados cuando hay cola, y cuanto mas frecuente es
 * el `cron`, mayor proporcion descarta. El `keepalive.yml` de este mismo
 * repositorio pide tres al dia y recibe tres. Medido, no supuesto.
 *
 * O sea que un comentario escrito a las diez de la manana sonaba en el movil a
 * media tarde, y eso, visto desde el telefono, no se distingue de que los
 * avisos no funcionen. Era el fallo de fondo del 23 de diciembre.
 *
 * Lo que si se controla es CUANTO DURA cada ejecucion. Asi que en vez de
 * pelearse con el planificador, cada ejecucion se queda repartiendo durante
 * horas, con una pasada por minuto, y el `cron` solo sirve para encadenar la
 * siguiente antes de que se acabe la anterior (`concurrency` las pone en fila
 * en vez de solaparlas). La latencia deja de depender de cuando quiera
 * arrancar GitHub y pasa a ser el minuto de la pausa.
 *
 * LAS FECHAS NO SE MIRAN CADA MINUTO, y es a proposito: `encolar_avisos`
 * recorre tareas e hitos, es la parte cara, y un recordatorio de que algo vence
 * dentro de tres dias no mejora por calcularse sesenta veces por hora. Se hace
 * en la primera pasada y luego una de cada quince. Lo que si se mira cada
 * minuto es lo que ya esta en la campana, que es lo urgente.
 *
 * SIN `AVISOS_MINUTOS` SIGUE HACIENDO UNA SOLA PASADA Y SALIENDO. Es lo que
 * conviene al lanzarlo a mano para comprobar algo, y lo que hacia antes.
 *
 * NO LLEVA LA CLAVE `service_role`, y es la decision de fondo de la 0032
 * (SECURITY.md §5.2.tertricies). Entra con la clave anon -la publica, la misma
 * que el keepalive- y un TOKEN que solo abre esas cuatro puertas. Si este
 * workflow se filtrara entero, lo peor que se podria hacer con el es leer el
 * texto de los avisos pendientes de las ultimas 72 horas.
 *
 * NO SE REGISTRA NI UN TITULO NI UN ENDPOINT. El repositorio es publico, y con
 * el los registros de Actions: todo lo que se imprime aqui son numeros. Un log
 * que dijera «Enviado: Revisa el capitulo de metodos» seria publicar el trabajo
 * del grupo en una pagina web.
 *
 * Y TAMPOCO SE IMPRIME UNA PASADA QUE NO HA HECHO NADA. Son cientos por
 * ejecucion y casi todas estan vacias: un registro con trescientas lineas que
 * dicen «nada que repartir» esconde la unica que importa. Solo se escribe la
 * pasada que ha movido algo o ha fallado, y un resumen al final.
 *
 * CUANDO SE MARCA UN AVISO COMO ENTREGADO: cuando TODOS los aparatos de esa
 * persona lo han recibido o han resultado estar muertos. Si a uno le falla el
 * servicio de push por un rato, el aviso se queda pendiente y se reintenta en
 * la pasada siguiente; el `tag` del aviso hace que al que ya lo recibio se le
 * sustituya el mismo aviso en vez de apilarsele otro igual.
 * ========================================================================== */
import webpush from 'web-push'

const {
  SUPABASE_URL,
  SUPABASE_ANON_KEY,
  AVISOS_TOKEN,
  VAPID_PUBLIC_KEY,
  VAPID_PRIVATE_KEY,
  VAPID_SUBJECT,
  AVISOS_LIMITE,
  AVISOS_MINUTOS,
  AVISOS_PAUSA,
  AVISOS_ENCOLAR_CADA,
} = process.env

const faltan = Object.entries({
  SUPABASE_URL, SUPABASE_ANON_KEY, AVISOS_TOKEN, VAPID_PUBLIC_KEY, VAPID_PRIVATE_KEY,
}).filter(([, v]) => !v || String(v).trim() === '').map(([k]) => k)

if (faltan.length > 0) {
  console.error(`Faltan secretos: ${faltan.join(', ')}`)
  process.exit(1)
}

// `mailto:` es lo que exige el estandar VAPID para que el servicio de push
// sepa a quien escribir si algo va mal. No es un secreto.
webpush.setVapidDetails(
  VAPID_SUBJECT && VAPID_SUBJECT.trim() !== '' ? VAPID_SUBJECT : 'mailto:no-reply@uva.es',
  VAPID_PUBLIC_KEY,
  VAPID_PRIVATE_KEY,
)

const base = SUPABASE_URL.replace(/\/+$/, '')

async function rpc(nombre, cuerpo) {
  const respuesta = await fetch(`${base}/rest/v1/rpc/${nombre}`, {
    method: 'POST',
    headers: {
      apikey: SUPABASE_ANON_KEY,
      Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(cuerpo),
  })

  if (!respuesta.ok) {
    // El cuerpo del error de PostgREST no lleva datos de nadie: es el mensaje
    // de la excepcion. Se imprime porque sin el no hay forma de distinguir un
    // token mal copiado de una migracion sin aplicar.
    const texto = await respuesta.text()
    throw new Error(`${nombre}: HTTP ${respuesta.status} ${texto.slice(0, 300)}`)
  }
  return respuesta.json()
}

/* -----------------------------------------------------------------------------
 * Una pasada
 *
 * Devuelve lo que ha movido, para que quien la llama decida si merece la pena
 * escribirlo. No lanza: un fallo de red o un 5xx de Supabase en el minuto 40 no
 * puede llevarse por delante las cinco horas de reparto que quedan, asi que se
 * recoge aqui y se cuenta como pasada fallida.
 * -------------------------------------------------------------------------- */
const limite = Number.parseInt(AVISOS_LIMITE ?? '200', 10)

async function unaPasada({ encolar }) {
  const r = { creados: 0, envios: 0, marcados: 0, muertos: 0, fallos: 0, motivos: new Map(), error: null }

  try {
    /* 1 y 2: que mire las fechas, y traer lo pendiente ---------------------- */
    if (encolar) r.creados = (await rpc('encolar_avisos', { p_token: AVISOS_TOKEN })) ?? 0
    const filas = await rpc('avisos_por_enviar', { p_token: AVISOS_TOKEN, p_limite: limite })
    r.envios = filas.length
    if (filas.length === 0) return r

    /* 3: mandarlo
     *
     * Una fila es «este aviso, a este aparato». Se agrupa por aviso porque la
     * marca de entregado es del aviso, no del aparato. */
    const porAviso = new Map()
    for (const f of filas) {
      if (!porAviso.has(f.aviso_id)) porAviso.set(f.aviso_id, [])
      porAviso.get(f.aviso_id).push(f)
    }

    const entregados = []        // avisos que se pueden marcar
    const sellados = new Set()   // endpoints que han recibido algo
    const muertos = new Set()    // endpoints que ya no existen

    for (const [avisoId, destinos] of porAviso) {
      // El `tag` es el id del aviso: si este mismo aviso se reintenta, el
      // dispositivo sustituye el que ya tenia en vez de apilar otro igual.
      const carga = JSON.stringify({
        title: destinos[0].titulo,
        body: destinos[0].cuerpo ?? '',
        url: destinos[0].enlace ?? './',
        tag: avisoId,
      })

      let todosResueltos = true

      for (const d of destinos) {
        if (muertos.has(d.endpoint)) continue
        try {
          await webpush.sendNotification(
            { endpoint: d.endpoint, keys: { p256dh: d.p256dh, auth: d.auth_key } },
            carga,
            // 72 horas: lo mismo que la ventana de la base. Un aviso que el
            // servicio de push no ha podido entregar en tres dias ya no sirve.
            { TTL: 60 * 60 * 72, urgency: 'normal' },
          )
          sellados.add(d.endpoint)
        } catch (e) {
          const codigo = e?.statusCode ?? 0
          if (codigo === 404 || codigo === 410) {
            // Aplicacion desinstalada o permiso retirado: esa suscripcion esta
            // muerta para siempre. Si no se borrara, se reintentaria en cada
            // pasada hasta el fin de los tiempos.
            muertos.add(d.endpoint)
          } else {
            // Un fallo pasajero (429, 5xx, red). El aviso se queda pendiente y
            // se reintenta en la pasada siguiente, dentro de la ventana de 72 h.
            todosResueltos = false
            const motivo = codigo !== 0
              ? `HTTP ${codigo}${codigo === 403 ? ' (la clave VAPID no coincide con la suscripcion)' : ''}`
              : String(e?.message ?? 'desconocido').slice(0, 160)
            r.motivos.set(motivo, (r.motivos.get(motivo) ?? 0) + 1)
            r.fallos += 1
          }
        }
      }

      if (todosResueltos) entregados.push(avisoId)
    }

    /* 4: marcar y limpiar --------------------------------------------------- */
    for (const endpoint of muertos) {
      try {
        await rpc('suscripcion_muerta', { p_token: AVISOS_TOKEN, p_endpoint: endpoint })
      } catch (e) {
        console.error(`No se ha podido olvidar un dispositivo muerto: ${e.message}`)
      }
    }
    r.muertos = muertos.size

    if (entregados.length > 0) {
      r.marcados = await rpc('avisos_entregados', {
        p_token: AVISOS_TOKEN,
        p_ids: entregados,
        p_endpoints: [...sellados],
      })
    }
  } catch (e) {
    // El mensaje de PostgREST no lleva datos de nadie, y sin el no hay forma de
    // distinguir un token mal copiado de una caida pasajera.
    r.error = String(e?.message ?? e).slice(0, 300)
  }

  return r
}

/* -----------------------------------------------------------------------------
 * El bucle
 *
 * `AVISOS_MINUTOS` es cuanto se queda repartiendo; sin ella, una pasada y
 * fuera, que es lo que conviene al lanzarlo a mano. `AVISOS_PAUSA` es el
 * silencio entre pasadas y es, en la practica, LA LATENCIA DE UN AVISO.
 *
 * El reloj se mira ANTES de dormir, no despues: asi la ejecucion no se pasa del
 * limite que le ha dado el workflow, que tiene su propio `timeout-minutes` y
 * cortaria el proceso en seco dejando el resumen sin escribir.
 * -------------------------------------------------------------------------- */
const minutos = Number.parseInt(AVISOS_MINUTOS ?? '0', 10)
const pausa = Math.max(10, Number.parseInt(AVISOS_PAUSA ?? '60', 10)) * 1000
const encolarCada = Math.max(1, Number.parseInt(AVISOS_ENCOLAR_CADA ?? '15', 10))
const hasta = Date.now() + (Number.isFinite(minutos) ? minutos : 0) * 60_000

const dormir = (ms) => new Promise((r) => setTimeout(r, ms))

const total = { pasadas: 0, creados: 0, envios: 0, marcados: 0, muertos: 0, fallos: 0, errores: 0 }
const motivos = new Map()

console.log(
  minutos > 0
    ? `Repartiendo durante ${minutos} min, una pasada cada ${pausa / 1000} s.`
    : 'Una sola pasada.',
)

for (;;) {
  const n = total.pasadas
  const r = await unaPasada({ encolar: n % encolarCada === 0 })
  total.pasadas += 1
  total.creados += r.creados
  total.envios += r.envios
  total.marcados += r.marcados
  total.muertos += r.muertos
  total.fallos += r.fallos
  for (const [m, v] of r.motivos) motivos.set(m, (motivos.get(m) ?? 0) + v)

  // Solo se escribe lo que ha pasado algo. Ver la cabecera: trescientas lineas
  // iguales esconden la unica que importa.
  if (r.error !== null) {
    total.errores += 1
    console.error(`[pasada ${total.pasadas}] fallo: ${r.error}`)
  } else if (r.envios > 0 || r.creados > 0 || r.muertos > 0) {
    console.log(
      `[pasada ${total.pasadas}] recordatorios creados: ${r.creados} · `
      + `envios: ${r.envios} · entregados: ${r.marcados} · `
      + `aparatos olvidados: ${r.muertos} · fallos pasajeros: ${r.fallos}`,
    )
  }

  if (Date.now() + pausa >= hasta) break
  await dormir(pausa)
}

/* -----------------------------------------------------------------------------
 * El resumen
 * -------------------------------------------------------------------------- */
console.log(`Pasadas: ${total.pasadas}`)
console.log(`Recordatorios de fecha creados: ${total.creados}`)
console.log(`Envios por hacer (aviso x dispositivo): ${total.envios}`)
console.log(`Avisos entregados: ${total.marcados}`)
console.log(`Dispositivos olvidados por no existir: ${total.muertos}`)
console.log(`Envios con fallo pasajero (se reintentan): ${total.fallos}`)
for (const [motivo, veces] of motivos) console.log(`  · ${motivo}: ${veces}`)
if (total.errores > 0) console.log(`Pasadas que no se pudieron hacer: ${total.errores}`)

// Un fallo pasajero NO tumba el workflow: se reintenta solo en la pasada
// siguiente, y un rojo en Actions por algo que se arregla en media hora solo
// ensena a no mirar los rojos. Una pasada entera fallida tampoco, por lo mismo:
// con una pasada por minuto, un 5xx suelto de Supabase es ruido.
process.exit(0)
