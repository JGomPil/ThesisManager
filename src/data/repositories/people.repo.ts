import { supabase } from '@/lib/supabase'
import { AVATARS_BUCKET, esUrlExterna, reducirImagen } from '@/lib/avatars'
import type { OrganizationMemberRow, ProfileAccessRow, ProfileRow } from '@/data/types/database'

export type PendingAccount = {
  id: string
  full_name: string
  email: string
  created_at: string
}

/** Lo que devuelve la búsqueda por correo: lo justo para poder elegir a alguien. */
export type PersonFound = {
  id: string
  full_name: string
  email: string
  department: string | null
}

export type Membership = OrganizationMemberRow & {
  organization: { id: string; name: string; slug: string } | null
}

export type OrgRole = OrganizationMemberRow['role']

/** Lo justo para saber quién administra el grupo y quién puede crear trabajos. */
export type OrgMemberBrief = {
  user_id: string
  role: OrgRole
  is_active: boolean
  can_create_works: boolean
}

/**
 * ¿Ha fallado porque la `0038` todavía no está aplicada?
 *
 * Las migraciones se aplican a mano desde el panel de Supabase, así que entre
 * el despliegue del frontend y ese pegado hay un rato en el que la tabla y la
 * función no existen. Si eso dejara la pantalla de Personas en el panel de
 * error, una columna nueva habría roto el directorio entero —el nombre, el
 * correo, las relaciones académicas—, que es funcionalidad que ya estaba. Mismo
 * criterio que `templates.repo` con la `0019`: lo nuevo degrada, lo que ya
 * estaba no se rompe.
 *
 * `42P01` es «la tabla no existe»; `PGRST202`, «la función no está en el
 * esquema expuesto». Se mira también el nombre porque PostgREST no manda
 * siempre el mismo código según la versión, y aquí preferimos equivocarnos
 * callando una columna a dejar una pantalla sin datos.
 */
function faltaLa0038(error: { code?: string; message?: string } | null): boolean {
  if (!error) return false
  if (error.code === '42P01' || error.code === 'PGRST202' || error.code === 'PGRST200') return true
  const m = error.message ?? ''
  return m.includes('profile_access') || m.includes('registrar_acceso')
}

/** La marca de una persona. `last_seen_at` es ISO 8601, en UTC. */
export type UltimoAcceso = Pick<ProfileAccessRow, 'user_id' | 'last_seen_at'>

export const peopleRepo = {
  /** Perfil del usuario autenticado. RLS garantiza que solo pueda ser el suyo. */
  me: async (userId: string): Promise<ProfileRow | null> => {
    const { data, error } = await supabase.from('profiles').select('*').eq('id', userId).maybeSingle()
    if (error) throw error
    return data
  },

  updateMe: async (userId: string, patch: Partial<ProfileRow>): Promise<ProfileRow> => {
    const { data, error } = await supabase.from('profiles').update(patch).eq('id', userId).select('*').single()
    if (error) throw error
    return data
  },

  /**
   * Una persona por su identificador, para su ficha.
   *
   * No lleva ningún filtro de autorización, y es correcto: `profiles_select`
   * (0016/0017) ya devuelve 0 filas si quien pregunta no tiene relación con
   * ella. Se usa `maybeSingle` precisamente por eso: «no visible» y «no existe»
   * deben ser el MISMO resultado, porque distinguirlos confirmaría que esa
   * persona existe a quien no puede verla.
   */
  byId: async (id: string): Promise<ProfileRow | null> => {
    const { data, error } = await supabase.from('profiles').select('*').eq('id', id).maybeSingle()
    if (error) throw error
    return data
  },

  /**
   * Pertenencias administrativas del usuario. Son INDEPENDIENTES de las
   * relaciones académicas: ser administrador no convierte a nadie en director.
   */
  myMemberships: async (userId: string): Promise<Membership[]> => {
    const { data, error } = await supabase
      .from('organization_members')
      .select('*, organization:organizations(id,name,slug)')
      .eq('user_id', userId)
      .eq('is_active', true)
    if (error) throw error
    return (data ?? []) as unknown as Membership[]
  },

  /**
   * Cuentas creadas a mano que todavía no pertenecen a ninguna organización.
   *
   * NO sale de `profiles`: `profiles_select` no deja ver a quien no comparte
   * organización, y eso es deliberado. Sale de `public.pending_accounts()`, que
   * comprueba por dentro que quien pregunta administra algo y devuelve solo las
   * cuentas sin pertenencia. Ver la cabecera de la migración 0013.
   */
  pendingAccounts: async (): Promise<PendingAccount[]> => {
    const { data, error } = await supabase.rpc('pending_accounts')
    if (error) throw error
    return data ?? []
  },

  /**
   * Autoriza una cuenta: la mete en la organización.
   *
   * No necesitó ninguna política nueva —`org_members_write` ya permitía a la
   * administración escribir filas de su organización—; lo que faltaba era
   * poder VER a quién autorizar.
   */
  authorize: async (
    organizationId: string, userId: string, role: OrganizationMemberRow['role'],
  ): Promise<void> => {
    const { error } = await supabase
      .from('organization_members')
      .insert({ organization_id: organizationId, user_id: userId, role })
    if (error) throw error
  },

  /**
   * Quién pertenece al grupo y con qué papel ADMINISTRATIVO.
   *
   * No es una relación académica: administrar el grupo y dirigir un trabajo son
   * los dos ejes independientes de SECURITY.md §2. Esto es el primero.
   *
   * Lo puede leer cualquier miembro, no solo la administración: `org_members_
   * select` deja ver las filas de la propia organización. Es deliberado —saber
   * a quién hay que pedir un alta es parte de poder usar la aplicación—, y en
   * la pantalla se traduce en una insignia junto al nombre.
   */
  orgMembers: async (organizationId: string): Promise<OrgMemberBrief[]> => {
    const { data, error } = await supabase
      .from('organization_members')
      .select('user_id, role, is_active, can_create_works')
      .eq('organization_id', organizationId)
      .eq('is_active', true)
    if (error) throw error
    return (data ?? []) as OrgMemberBrief[]
  },

  /**
   * Cambia el papel administrativo de alguien que YA pertenece al grupo.
   *
   * DOS COSAS QUE NO DECIDE ESTA FUNCIÓN, y conviene saber dónde están:
   *
   *  a) Quién puede llamarla. La política `org_members_write` exige ser
   *     administrador de esa organización. Si no lo eres, el UPDATE no afecta a
   *     ninguna fila —y no da error, que es la trampa de siempre—, así que aquí
   *     se pide la fila de vuelta y se dice con palabras cuando no viene.
   *
   *  b) Que el grupo no se quede sin administradores. Eso lo impone el
   *     disparador `org_members_last_admin` de la migración 0023, no la
   *     pantalla: un formulario que no ofrece la opción no protege de nada,
   *     porque cualquiera con sesión puede hablar con PostgREST. La pantalla
   *     además lo avisa antes, que es otra cosa: educar, no proteger.
   */
  setOrgRole: async (organizationId: string, userId: string, role: OrgRole): Promise<void> => {
    const { data, error } = await supabase
      .from('organization_members')
      .update({ role })
      .eq('organization_id', organizationId)
      .eq('user_id', userId)
      .select('user_id')
      .maybeSingle()
    if (error) throw error
    if (data === null) {
      throw new Error(
        'No se ha podido cambiar el papel: o esa persona ya no pertenece al grupo, o tu cuenta no ' +
          'lo administra. Si deberías poder, lo más probable es que falte aplicar alguna migración.',
      )
    }
  },

  /**
   * Enciende o apaga el permiso de crear trabajos (migración 0034).
   *
   * Es la misma tabla y la misma política que el papel administrativo
   * (`org_members_write`, solo la administración), de ahí que se parezcan
   * tanto. Y como allí, una respuesta vacía no es un error de red: es que la
   * política no ha dejado tocar la fila.
   */
  setPuedeCrearTrabajos: async (
    organizationId: string, userId: string, valor: boolean,
  ): Promise<void> => {
    const { data, error } = await supabase
      .from('organization_members')
      .update({ can_create_works: valor })
      .eq('organization_id', organizationId)
      .eq('user_id', userId)
      .select('user_id')
      .maybeSingle()
    if (error) throw error
    if (data === null) {
      throw new Error(
        'No se ha podido cambiar el permiso: o esa persona ya no pertenece al grupo, o tu cuenta no ' +
          'lo administra. Si deberías poder, lo más probable es que falte aplicar alguna migración.',
      )
    }
  },

  /**
   * Directorio de personas visibles.
   *
   * «Visibles» ya no quiere decir «de mi organización» (migración 0016): son
   * las personas que participan en algún trabajo que yo puedo ver, más mi
   * propio perfil, más —si administro— los miembros de mi organización. Un
   * estudiante ve a su dirección y a sus compañeros de trabajo, y a nadie más.
   *
   * No hay NINGÚN filtro aquí que haga eso: lo hace `profiles_select`. Esta
   * función pide `*` de `profiles` y recibe lo que RLS le deja recibir, que es
   * la única forma de que el límite no dependa de que la pantalla acierte.
   */
  directory: async (): Promise<ProfileRow[]> => {
    const { data, error } = await supabase
      .from('profiles')
      .select('*')
      .eq('is_active', true)
      .order('full_name')
    if (error) throw error
    return data ?? []
  },

  /**
   * Los últimos accesos que quien pregunta puede ver (migración 0038).
   *
   * NO LLEVA NINGÚN FILTRO, y es lo importante: `pacc_select` devuelve la fila
   * propia, las de los alumnos activos de los trabajos que uno dirige y —si
   * administra— las de su grupo. Filtrar aquí duplicaría la regla en un sitio
   * donde no protege nada, porque la misma consulta se puede hacer desde la
   * consola del navegador con la clave anon, que es pública.
   *
   * Que la lista venga corta no es un error: es el alcance de quien mira. Quien
   * decide qué celda se dibuja es `domain/people/ultimo-acceso`, porque «no
   * puedo verlo» y «no ha entrado nunca» llegan los dos como ausencia de fila y
   * decir «Nunca» del primero sería acusar a alguien de lo que no se sabe.
   *
   * DEVUELVE `null`, Y NO UNA LISTA VACÍA, CUANDO LA `0038` NO ESTÁ APLICADA.
   * La diferencia es la misma de arriba y aquí se paga cara: con `[]` la
   * pantalla no podría distinguir «nadie ha entrado» de «todavía no se puede
   * preguntar», y entre el despliegue y el pegado de la migración en el panel
   * enseñaría una columna entera de «Nunca ha entrado» sobre alumnos que entran
   * cada día. `null` significa «no hay columna que enseñar».
   */
  accesos: async (): Promise<UltimoAcceso[] | null> => {
    const { data, error } = await supabase.from('profile_access').select('user_id, last_seen_at')
    if (error) {
      if (faltaLa0038(error)) return null
      throw error
    }
    return data ?? []
  },

  /**
   * Apunta que esta persona acaba de abrir la aplicación.
   *
   * NO LANZA NUNCA, y es deliberado: apuntar una visita no puede ser jamás el
   * motivo de que alguien no entre, ni de que vea un aviso rojo que no le dice
   * nada y que no puede arreglar. Si falla, lo que se pierde es una fecha; si
   * propagara el error, lo que se pierde es la sesión de trabajo de alguien.
   *
   * La función no acepta parámetros: lo único que puede escribir es «yo, ahora»
   * (ver la cabecera de la migración 0038). Y como mucho escribe una vez cada
   * diez minutos por persona, así que llamarla en cada arranque no es un
   * problema para el plan gratuito.
   */
  registrarAcceso: async (): Promise<void> => {
    try {
      const { error } = await supabase.rpc('registrar_acceso')
      if (error && !faltaLa0038(error)) {
        // Ni `throw` ni `toast`: queda en la consola para quien esté depurando.
        console.warn('No se ha podido apuntar el acceso:', error.message)
      }
    } catch {
      // Sin red, o la petición cancelada al cerrar la pestaña. No hay nada que
      // hacer ni nada que contar.
    }
  },

  /**
   * Sube la foto de perfil y deja la RUTA en `profiles.avatar_url`.
   *
   * Tres cosas que no son evidentes:
   *
   *  a) La ruta es `<user_id>/<timestamp>.webp`. El primer segmento es la llave
   *     de autorización de las políticas del cubo (migración 0017): cambiarlo
   *     sin cambiar las políticas abriría el cubo.
   *  b) El nombre lleva marca de tiempo para que cambiar de foto NO sobrescriba
   *     la anterior en la misma ruta. Si se sobrescribiera, las URL firmadas que
   *     ya estén en pantalla seguirían sirviendo la vieja desde la caché del
   *     navegador y el usuario creería que no se ha guardado.
   *  c) Se borra la anterior DESPUÉS de guardar la nueva, y si ese borrado falla
   *     no se deshace nada: quedaría un fichero huérfano de 20 kB, que es
   *     muchísimo menos grave que quedarse sin foto por un error de limpieza.
   */
  uploadAvatar: async (userId: string, file: File): Promise<string> => {
    const reducida = await reducirImagen(file)
    const ruta = `${userId}/${Date.now()}.webp`

    const { error: errSubida } = await supabase.storage
      .from(AVATARS_BUCKET)
      .upload(ruta, reducida, { contentType: 'image/webp', upsert: false, cacheControl: '3600' })
    if (errSubida) throw errSubida

    const anterior = (await peopleRepo.me(userId))?.avatar_url ?? null

    const { error } = await supabase
      .from('profiles')
      .update({ avatar_url: ruta })
      .eq('id', userId)
    if (error) throw error

    if (anterior && !esUrlExterna(anterior) && anterior !== ruta) {
      await supabase.storage.from(AVATARS_BUCKET).remove([anterior])
    }
    return ruta
  },

  /** Quita la foto: primero la referencia, después el fichero. */
  removeAvatar: async (userId: string, rutaActual: string | null): Promise<void> => {
    const { error } = await supabase
      .from('profiles')
      .update({ avatar_url: null })
      .eq('id', userId)
    if (error) throw error

    if (rutaActual && !esUrlExterna(rutaActual)) {
      await supabase.storage.from(AVATARS_BUCKET).remove([rutaActual])
    }
  },

  /**
   * Localiza a UNA persona por su correo exacto.
   *
   * Existe porque el directorio ya no es el grupo entero: para añadir a un
   * codirector con el que nunca se ha coincidido hay que poder encontrarlo.
   *
   * `public.find_person_by_email` (0016) exige correo exacto —no acepta
   * comodines ni cadenas vacías— y solo contesta a quien puede añadir
   * participantes en algún trabajo. A quien no, le devuelve vacío: la lista
   * entera no se puede reconstruir dirección a dirección sin conocerlas.
   *
   * Devuelve `null` cuando no hay nadie, que es información que el usuario
   * necesita («esa persona todavía no tiene cuenta, invítala») y no un error.
   */
  findByEmail: async (email: string): Promise<PersonFound | null> => {
    const { data, error } = await supabase.rpc('find_person_by_email', { p_email: email })
    if (error) throw error
    return (data ?? [])[0] ?? null
  },
}
