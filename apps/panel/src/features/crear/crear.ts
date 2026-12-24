import type { Tables } from '../../lib/database.types';
import { supabase } from '../../lib/supabase';
import type { Opcion } from '../reportes/consulta';
import { fechaCorta } from '../reportes/formato';

/** Lo que la administradora crea en el panel además del control diario (24-dic-2026). */
export type Tipo = 'viaje' | 'tanqueo';
export type Valores = Record<string, string>;
export type Contexto = {
  obra_id: string | null;
  conductor_id: string | null;
  recibe: string | null;
  despachador_id: string | null;
  unidad: 'h' | 'km' | 'ninguna' | null;
  lectura_antes: number | null;
  lectura_despues: number | null;
  viajes_dia: number;
  tanqueos_dia: number;
};
export type NombreLista = 'volquetas' | 'destinos' | 'conductores' | 'personas' | 'obras' | 'materiales' | 'canteras';

/** Combustible para guardar en la obra: no tiene máquina. */
export const BODEGA = 'bodega';
export const OTRO = 'otro';

export type CampoForm = {
  k: string;
  etiqueta: string;
  tipo: 'fecha' | 'hora' | 'numero' | 'texto' | 'lista';
  /** Para `lista`: opciones fijas o el catálogo de donde salen. En `texto`, nombres para sugerir. */
  opciones?: Opcion[] | NombreLista;
  /** Para `lista`: qué dice vacía. */
  vacio?: string;
  max?: number;
  /** Lo que cambia de un viaje o un tanqueo a otro: se borra en "Guardar y agregar otro". */
  propio?: true;
};

const op = (id: string, etiqueta: string): Opcion => ({ id, etiqueta });

export const CAMPOS: Record<Tipo, CampoForm[]> = {
  viaje: [
    { k: 'fecha', etiqueta: 'Fecha', tipo: 'fecha' },
    { k: 'equipo', etiqueta: 'Volqueta', tipo: 'lista', opciones: 'volquetas' },
    { k: 'persona', etiqueta: 'Conductor', tipo: 'lista', opciones: 'conductores' },
    { k: 'obra', etiqueta: 'Obra', tipo: 'lista', opciones: 'obras' },
    { k: 'material', etiqueta: 'Material', tipo: 'lista', opciones: 'materiales' },
    { k: 'material_otro', etiqueta: '¿Qué material?', tipo: 'texto', max: 60 },
    { k: 'm3', etiqueta: 'm³ del viaje', tipo: 'numero' },
    { k: 'recibe', etiqueta: 'Quién recibió', tipo: 'texto', max: 80 },
    { k: 'recibo', etiqueta: 'Remisión N.º (opcional)', tipo: 'texto', max: 30, propio: true },
    { k: 'cantera', etiqueta: 'Cantera (opcional)', tipo: 'texto', opciones: 'canteras', max: 60 },
    { k: 'hora_cargue', etiqueta: 'Hora de cargue (opcional)', tipo: 'hora', propio: true },
    { k: 'hora_descargue', etiqueta: 'Hora de descargue (opcional)', tipo: 'hora', propio: true },
    { k: 'punto_cargue', etiqueta: 'Punto de cargue (opcional)', tipo: 'texto', max: 60 },
    { k: 'punto_descargue', etiqueta: 'Punto de descargue (opcional)', tipo: 'texto', max: 60 },
    { k: 'observaciones', etiqueta: 'Observaciones (opcional)', tipo: 'texto', max: 500, propio: true },
  ],
  tanqueo: [
    { k: 'fecha', etiqueta: 'Fecha', tipo: 'fecha' },
    { k: 'hora', etiqueta: 'Hora (opcional)', tipo: 'hora', propio: true },
    { k: 'equipo', etiqueta: 'Máquina o Bodega', tipo: 'lista', opciones: 'destinos', propio: true },
    { k: 'obra', etiqueta: 'Obra', tipo: 'lista', opciones: 'obras' },
    { k: 'persona', etiqueta: 'Quién despachó', tipo: 'lista', opciones: 'personas' },
    { k: 'recibe', etiqueta: 'Quién recibió', tipo: 'texto', max: 80, propio: true },
    { k: 'combustible', etiqueta: 'Combustible', tipo: 'lista', opciones: [op('ACPM', 'ACPM'), op('gasolina', 'Gasolina')] },
    { k: 'lectura', etiqueta: 'Horómetro o km (opcional)', tipo: 'numero', propio: true },
    { k: 'galones', etiqueta: 'Galones', tipo: 'numero', propio: true },
    { k: 'precio', etiqueta: 'Precio del galón', tipo: 'numero' },
    { k: 'valor', etiqueta: 'Valor total (opcional)', tipo: 'numero', propio: true },
    { k: 'ciudad', etiqueta: 'Ciudad del combustible', tipo: 'texto', max: 60 },
    { k: 'recibo', etiqueta: 'Recibo N.º (opcional)', tipo: 'texto', max: 30, propio: true },
    { k: 'pago', etiqueta: 'Quién pagó', tipo: 'lista', opciones: [op('hyn', 'H&N'), op('por_cobrar', 'Por cobrar')], vacio: 'Sin marcar', propio: true },
  ],
};

export const vacios = (tipo: Tipo): Valores => ({
  ...Object.fromEntries(CAMPOS[tipo].map((c) => [c.k, ''])),
  ...(tipo === 'tanqueo' ? { combustible: 'ACPM' } : {}),
});

/** Para el siguiente: queda lo que se repite y se borra lo propio de cada uno. */
export const paraOtro = (tipo: Tipo, v: Valores): Valores => {
  const limpio = vacios(tipo);
  return Object.fromEntries(CAMPOS[tipo].map((c) => [c.k, c.propio ? limpio[c.k] : v[c.k]]));
};

/** Los que se ven: el nombre del material solo en "Otro"; en Bodega no hay lectura. */
export const visibles = (tipo: Tipo, v: Valores) =>
  CAMPOS[tipo].filter((c) => (c.k !== 'material_otro' || v.material === OTRO) && (c.k !== 'lectura' || v.equipo !== BODEGA));

/** De quién tenía la máquina ese día salen la obra y las personas, hasta que ella las cambie. */
export function propuestos(tipo: Tipo, c: Contexto | undefined): Valores {
  if (!c) return {};
  return tipo === 'viaje'
    ? { obra: c.obra_id ?? '', persona: c.conductor_id ?? '' }
    : { obra: c.obra_id ?? '', persona: c.despachador_id ?? '', recibe: c.recibe ?? '' };
}

const PUNTO_DE_MILES = /^\d{1,3}(\.\d{3})+$/;
/** Como lo escriben: 12,5 o 12.5. En pesos, además, 10.840 es diez mil. */
export function leer(t: string, pesos = false): number {
  const x = t.replace(/[$\s]/g, '');
  if (pesos && PUNTO_DE_MILES.test(x)) return Number(x.replaceAll('.', ''));
  return /^\d+([.,]\d+)?$/.test(x) ? Number(x.replace(',', '.')) : NaN;
}
const numero = (v: number) => Number(v).toLocaleString('es-CO', { maximumFractionDigits: 1 });

/** Ayuda debajo de cada campo. */
export function notaDe(tipo: Tipo, k: string, v: Valores, c: Contexto | undefined): string | null {
  if (k === 'equipo' && c) {
    const n = tipo === 'viaje' ? c.viajes_dia : c.tanqueos_dia;
    return n === 0 ? null : `Ya tiene ${n} ${tipo}${n === 1 ? '' : 's'} ese día`;
  }
  if (k === 'lectura' && c) {
    if (c.lectura_antes !== null && c.lectura_despues !== null) return `Entre ${numero(c.lectura_antes)} y ${numero(c.lectura_despues)}`;
    if (c.lectura_antes !== null) return `Anterior: ${numero(c.lectura_antes)}`;
    if (c.lectura_despues !== null) return `Siguiente: ${numero(c.lectura_despues)}`;
  }
  if (k === 'valor' && !v.valor.trim()) {
    const total = Math.round(leer(v.galones) * leer(v.precio, true));
    return total > 0 ? `$${numero(total)} (galones × precio)` : null;
  }
  return null;
}

type Dato = string | number | boolean | null;
type Armado = { ok: true; p: Record<string, Dato> } | { ok: false; error: string };
const no = (error: string): Armado => ({ ok: false, error });
const texto = (t: string) => t.trim() || null;

/** Listo para el servidor, o el primer dato que falta. Los mismos obligatorios que en el celular, sin las firmas. */
export function armar(tipo: Tipo, v: Valores, clientId: string): Armado {
  if (!v.fecha) return no('Escoja la fecha.');
  if (!v.equipo) return no(tipo === 'viaje' ? 'Escoja la volqueta.' : 'Escoja la máquina o Bodega.');
  const comun = { client_id: clientId, fecha: v.fecha, obra_id: v.obra, recibo: texto(v.recibo) };
  if (tipo === 'viaje') {
    if (!v.persona) return no('Escoja el conductor.');
    if (!v.obra) return no('Escoja la obra.');
    if (!v.material) return no('Escoja el material.');
    if (v.material === OTRO && !v.material_otro.trim()) return no('Escriba qué material.');
    const m3 = leer(v.m3);
    if (!(m3 > 0)) return no('Escriba los m³ del viaje, solo números.');
    if (m3 > 60) return no(`Revise los m³: ${numero(m3)} es mucho para un viaje.`);
    if (!v.recibe.trim()) return no('Escriba quién recibió.');
    if (v.hora_cargue && v.hora_descargue && v.hora_descargue < v.hora_cargue) return no('El descargue no puede ser antes del cargue.');
    return {
      ok: true,
      p: {
        ...comun, equipo_id: v.equipo, conductor_id: v.persona, m3,
        material_id: v.material === OTRO ? null : Number(v.material), material_otro: v.material === OTRO ? v.material_otro.trim() : null,
        cantera: texto(v.cantera), hora_cargue: v.hora_cargue || null, hora_descargue: v.hora_descargue || null,
        punto_cargue: texto(v.punto_cargue), punto_descargue: texto(v.punto_descargue), receptor_nombre: v.recibe.trim(),
        observaciones: texto(v.observaciones),
      },
    };
  }
  const bodega = v.equipo === BODEGA;
  if (!v.obra) return no('Escoja la obra.');
  if (!v.persona) return no('Escoja quién despachó.');
  if (!v.recibe.trim()) return no('Escriba quién recibió.');
  const lectura = bodega || !v.lectura.trim() ? null : leer(v.lectura);
  if (Number.isNaN(lectura)) return no('Revise el horómetro o los km: solo números, sin punto de miles.');
  const galones = leer(v.galones);
  if (!(galones > 0)) return no('Escriba los galones, solo números.');
  if (galones > 500) return no(`Revise los galones: ${numero(galones)} es mucho.`);
  const precio = leer(v.precio, true);
  if (!(precio > 0)) return no('Escriba el precio del galón, solo números.');
  const valor = v.valor.trim() ? leer(v.valor, true) : null;
  if (Number.isNaN(valor)) return no('Revise el valor total: solo números.');
  if (!v.ciudad.trim()) return no('Escriba la ciudad del combustible.');
  return {
    ok: true,
    p: {
      ...comun, hora: v.hora || null, equipo_id: bodega ? null : v.equipo, despachado_por: v.persona, combustible: v.combustible,
      lectura, galones, precio_galon: precio, valor_cop: valor, ciudad: v.ciudad.trim(), entregado_a_nombre: v.recibe.trim(),
      pagado_hyn: v.pago === '' ? null : v.pago === 'hyn',
    },
  };
}

export const textoGuardado = (tipo: Tipo, v: Valores) => `${tipo === 'viaje' ? 'Viaje' : 'Tanqueo'} del ${fechaCorta(v.fecha)} guardado.`;

export async function crear(tipo: Tipo, p: Record<string, Dato>): Promise<void> {
  const { error } = await supabase.rpc(tipo === 'viaje' ? 'crear_viaje_admin' : 'crear_tanqueo_admin', { p });
  if (error) throw new Error(error.message || `No se pudo guardar el ${tipo}.`);
}

export async function traerContexto(equipo: string, fecha: string): Promise<Contexto> {
  const { data, error } = await supabase.rpc('contexto_oficina', { p_equipo: equipo, p_fecha: fecha });
  if (error) throw new Error(error.message || 'No se pudieron traer los datos de la máquina.');
  return data as unknown as Contexto;
}

/** El mismo interruptor de los controles que faltan (parámetro controles_admin). */
export async function traerEncendido(): Promise<boolean> {
  const { data, error } = await supabase.from('parametros').select('valor').eq('clave', 'controles_admin').maybeSingle();
  if (error) throw error;
  return data?.valor === true;
}

const TIPOS_VOLQUETA = ['VOLQUETA', 'CAMION'];

// `order` acepta cualquier texto: el `satisfies` hace fallar el typecheck si la columna no existe.
export async function traerListas(): Promise<Record<NombreLista, Opcion[]>> {
  const [equipos, personas, obras, materiales, canteras] = await Promise.all([
    supabase.from('equipos').select('id, codigo, tipo').eq('activo', true).order('codigo' satisfies keyof Tables<'equipos'>),
    supabase.from('perfiles').select('id, nombre, rol').eq('activo', true).order('nombre' satisfies keyof Tables<'perfiles'>),
    supabase.from('obras').select('id, nombre').eq('activa', true).order('nombre' satisfies keyof Tables<'obras'>),
    supabase.from('materiales').select('id, nombre').eq('activo', true).order('nombre' satisfies keyof Tables<'materiales'>),
    supabase.from('canteras').select('id, nombre').eq('activo', true).order('orden' satisfies keyof Tables<'canteras'>),
  ]);
  for (const r of [equipos, personas, obras, materiales, canteras]) if (r.error) throw r.error;
  const nombres = (l: { id: string | number; nombre: string }[] | null) => (l ?? []).map((x) => op(String(x.id), x.nombre));
  const maquina = (e: { id: string; codigo: string; tipo: string }) => op(e.id, `${e.codigo} · ${e.tipo}`);
  return {
    volquetas: (equipos.data ?? []).filter((e) => TIPOS_VOLQUETA.includes(e.tipo)).map(maquina),
    destinos: [op(BODEGA, 'Bodega'), ...(equipos.data ?? []).map(maquina)],
    conductores: nombres((personas.data ?? []).filter((p) => p.rol === 'volquetero')),
    personas: nombres(personas.data),
    obras: nombres(obras.data),
    materiales: [...nombres(materiales.data), op(OTRO, 'Otro')],
    canteras: nombres(canteras.data),
  };
}
