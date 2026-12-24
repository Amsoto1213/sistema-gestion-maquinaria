import { num, pesos } from '../rendimiento/rendimiento';
import type { General } from '../general/general';
import type { ReporteDiarioFila } from '../reportes/consulta';
import { fechaCorta, textoActividad, textoNovedades, textoRecibo } from '../reportes/formato';
import { horaTanqueo, textoReceptor, valorDe, type TanqueoFila } from '../tanqueos/consulta';
import type { ViajeFila } from '../viajes/consulta';
import { horaSola, textoMaterial, textoOrigen } from '../viajes/formato';

/**
 * HU-39: los recibos que H&N adjunta a una cuenta de cobro, armados con los
 * reportes solo al pedirlos. Un dato o una firma que no está en el reporte sale
 * en blanco: nunca se inventa ni se toma de otro día.
 */
export type TipoRecibo = 'horas' | 'viajes' | 'tanqueos';
export type Casilla = { etiqueta: string; valor: string; /** De 12. */ ancho: number };
export type FirmaRecibo = { rotulo: string; nombre: string; /** null = el papel no la pide. */ cedula: string | null; /** Qué adjunto es; null = nadie firma eso en el sistema. */ orden: number | null };
export type Recibo = {
  tipo: TipoRecibo;
  id: string;
  clientId: string;
  titulo: string;
  numero: string;
  fecha: string;
  aRevisar: boolean;
  casillas: Casilla[][];
  firmas: FirmaRecibo[];
  pie: string;
};

export const TIPOS: { tipo: TipoRecibo; etiqueta: string }[] = [
  { tipo: 'horas', etiqueta: 'Horas máquina' },
  { tipo: 'viajes', etiqueta: 'Viajes' },
  { tipo: 'tanqueos', etiqueta: 'Tanqueos' },
];

/** Más que esto es un Word muy pesado: se pide acortar las fechas. */
export const MAX_RECIBOS = 500;

const c = (etiqueta: string, valor: string | null | undefined, ancho: number): Casilla => ({ etiqueta, valor: valor ?? '', ancho });
const marca = (si: boolean) => (si ? '☒' : '☐');
const n = (v: number | null, dec: number) => (v === null ? '' : num(Number(v), dec));
const hora = (iso: string | null) => (iso ? horaSola(iso) : '');
const fechaColombia = (iso: string) => fechaCorta(new Date(iso).toLocaleDateString('en-CA', { timeZone: 'America/Bogota' }));
/** El celular anota esto cuando quien recibe no firmó; en el recibo se ve en la firma vacía. */
const sinNota = (t: string | null) => (t ?? '').replace('(sin firma de quien recibe)', '').trim();
const vacio = (t: string) => (t === '—' ? '' : t);
const hecho = (iso: string) => `Reporte hecho en el celular el ${fechaColombia(iso)} a las ${horaSola(iso)}`.replace(/\.?$/, '.'); // "p. m." ya trae el punto
/** `cuando` es el día en que lo escribió, no el del trabajo. */
const enOficina = (que: string, por: string, cuando: string) => `${que} hecho en la oficina por ${por} el ${fechaColombia(cuando)}.`;

const VARADO = ['varado', 'varado_combustible'];

export function reciboHoras(r: ReporteDiarioFila): Recibo {
  const km = r.equipo?.unidad === 'km';
  const lectura = km ? 'Kilometraje' : 'Horómetro';
  const otras = r.novedades.filter((x) => !VARADO.includes(x) && x !== 'mantenimiento');
  const otra = textoNovedades(otras, r.novedad_otro);
  const enPanel = [r.operario_panel && 'el operario', r.obra_panel && 'el representante de la obra'].filter(Boolean);
  const firmoOtroDia = r.representante_firmado_en !== null && fechaColombia(r.representante_firmado_en) !== fechaColombia(r.capturado_en);
  return {
    tipo: 'horas', id: r.id, clientId: r.client_id, titulo: 'CONTROL DE TRABAJO DIARIO', numero: textoRecibo('control', r),
    fecha: r.fecha, aRevisar: r.estado === 'a_revisar',
    casillas: [
      [c('Equipo', [r.equipo?.codigo, r.equipo?.tipo].filter(Boolean).join(' · '), 6), c('Serie o placa', r.equipo?.placa ?? r.equipo?.serie, 6)],
      [c('Operador', r.operador?.nombre, 6), c('Obra', r.obra?.nombre, 6)],
      [c('Dirección de la obra', r.obra?.direccion, 12)],
      [
        c(`${lectura} inicial`, n(r.lectura_inicial, 1), 3), c(`${lectura} final`, n(r.lectura_final, 1), 3),
        c(km ? 'Km recorridos' : 'Horas trabajadas', n(r.trabajado, 1), 3),
        c('Standby', r.hubo_standby ? 'Sí' : 'No', 3),
      ],
      [c('Actividad', textoActividad(r.actividad, r.actividad_otra), 12)],
      [
        c('Varado', marca(r.novedades.some((x) => VARADO.includes(x))), 3), c('Mantenimiento', marca(r.novedades.includes('mantenimiento')), 3),
        c('Otro', [marca(otras.length > 0), otra].filter(Boolean).join(' '), 6),
      ],
      [c('Observaciones', r.observaciones, 12)],
    ],
    firmas: [
      { rotulo: 'Firma operario', nombre: r.operador?.nombre ?? '', cedula: r.operador?.cedula ?? '', orden: 1 },
      { rotulo: 'Firma representante de la obra', nombre: r.representante_nombre ?? '', cedula: r.representante_cedula ?? '', orden: 2 },
    ],
    pie: (r.hecho_por ? enOficina('Control', r.hecho_por.nombre, r.capturado_en) : hecho(r.capturado_en)) + (firmoOtroDia ? ` La obra firmó el ${fechaColombia(r.representante_firmado_en!)}.` : '')
      + (enPanel.length > 0 ? ` En la oficina ${enPanel.length > 1 ? 'firmaron' : 'firmó'} ${enPanel.join(' y ')}.` : ''),
  };
}

export function reciboViaje(v: ViajeFila): Recibo {
  return {
    tipo: 'viajes', id: v.id, clientId: v.client_id, titulo: 'SUMINISTRO DE MATERIALES · CONTROL DE VIAJE', numero: textoRecibo('viaje', v),
    fecha: v.fecha, aRevisar: v.estado === 'a_revisar',
    casillas: [
      [c('Vehículo', [v.equipo?.codigo, v.equipo?.placa && `Placa ${v.equipo.placa}`].filter(Boolean).join(' · '), 6), c('Obra', v.obra?.nombre, 6)],
      [c('Material', vacio(textoMaterial(v)), 6), c('Cantera', vacio(textoOrigen(v)), 6)],
      [c('m³', n(v.m3, 2), 6), c('Viajes', '1', 6)],
      [c('Hora de cargue', hora(v.hora_cargue), 6), c('Hora de descargue', hora(v.hora_descargue), 6)],
      [c('Abscisa de cargue', v.punto_cargue, 6), c('Abscisa de descargue', v.punto_descargue, 6)],
      [c('Observaciones', sinNota(v.observaciones), 12)],
    ],
    firmas: [
      { rotulo: 'Despachado por', nombre: '', cedula: null, orden: null },
      { rotulo: 'Transportado por', nombre: v.conductor?.nombre ?? '', cedula: null, orden: 2 },
      { rotulo: 'Recibido por', nombre: v.receptor_nombre ?? '', cedula: null, orden: 1 },
    ],
    pie: v.hecho_por ? enOficina('Viaje', v.hecho_por.nombre, v.recibido_en) : hecho(v.capturado_en),
  };
}

export function reciboTanqueo(t: TanqueoFila): Recibo {
  const recibe = sinNota(vacio(textoReceptor(t)));
  const valor = valorDe(t);
  return {
    tipo: 'tanqueos', id: t.id, clientId: t.client_id, titulo: 'CONTROL DE SUMINISTRO DE COMBUSTIBLE', numero: textoRecibo('tanqueo', t),
    fecha: t.fecha, aRevisar: t.estado === 'a_revisar',
    casillas: [
      [c('Hora', hora(horaTanqueo(t)), 4), c('Ciudad', t.ciudad, 4), c('Obra', t.obra?.nombre, 4)],
      [c('Equipo', t.equipo ? `${t.equipo.codigo} · ${t.equipo.tipo}` : 'Bodega', 8), c('Placa', t.equipo?.placa, 4)],
      [
        c('Conductor u operador', recibe, 4), c('Horómetro', t.equipo?.unidad === 'h' ? n(t.lectura, 1) : '', 4),
        c('Kilometraje', t.equipo?.unidad === 'km' ? n(t.lectura, 1) : '', 4),
      ],
      [
        c('Combustible', `ACPM ${marca(t.combustible === 'ACPM')}   Gasolina ${marca(t.combustible === 'gasolina')}`, 5),
        c('Galones', n(t.galones, 3), 2), c('Precio del galón', t.precio_galon === null ? '' : pesos(Number(t.precio_galon)), 2),
        c('Valor total', valor === null ? '' : pesos(valor), 3),
      ],
    ],
    firmas: [
      { rotulo: 'Despachado por', nombre: t.despachador?.nombre ?? '', cedula: null, orden: 2 },
      { rotulo: 'Recibido por', nombre: recibe, cedula: null, orden: 1 },
    ],
    pie: t.hecho_por ? enOficina('Tanqueo', t.hecho_por.nombre, t.recibido_en) : hecho(t.capturado_en),
  };
}

/** Los recibos en el orden en que se imprimen: horas, viajes y tanqueos, cada uno por fecha. */
export function recibosDe(g: Pick<General, 'controles' | 'viajes' | 'tanqueos'>): Recibo[] {
  return [...g.controles.map(reciboHoras), ...g.viajes.map(reciboViaje), ...g.tanqueos.map(reciboTanqueo)];
}

/** Los de una cuenta: lo que cobra. Si no cobra combustible, van de información los tanqueos de su obra o máquina en esas fechas. */
export function soloDeCuenta(g: General, reportes: string[]): General {
  const van = new Set(reportes);
  const cobrados = g.tanqueos.filter((t) => van.has(t.id));
  return {
    ...g,
    controles: g.controles.filter((r) => van.has(r.id)),
    viajes: g.viajes.filter((v) => van.has(v.id)),
    tanqueos: cobrados.length > 0 ? cobrados : g.tanqueos,
  };
}

/** Días sin control de cada máquina; los que estuvo en otra obra no faltan. */
export function diasSinReporte(g: General, enOtraObra?: Map<string, string>): { equipo: string; dias: string[] }[] {
  return g.maquinas
    .map((m) => ({ equipo: m.codigo, dias: m.sinRegistro.filter((f) => !enOtraObra?.has(`${m.codigo}|${f}`)) }))
    .filter((m) => m.dias.length > 0);
}

export const claveFirma = (clientId: string, orden: number) => `${clientId}:${orden}`;

/** Lo que conviene saber antes de enviar los recibos. `firmas` son las que ya llegaron. */
export function avisosDe(recibos: Recibo[], firmas: ReadonlyMap<string, unknown>, sinReporte: ReturnType<typeof diasSinReporte>): string[] {
  const cuantos = (k: number, uno: string, varios: string) => (k === 0 ? [] : [k === 1 ? `1 recibo ${uno}` : `${k} recibos ${varios}`]);
  const faltan = (r: Recibo, orden: number) => r.firmas.some((f) => f.orden === orden) && !firmas.has(claveFirma(r.clientId, orden));
  const obra = recibos.filter((r) => r.tipo === 'horas' && faltan(r, 2)).length;
  const otras = recibos.filter((r) => (r.tipo === 'horas' ? faltan(r, 1) : faltan(r, 1) || faltan(r, 2))).length;
  return [
    ...cuantos(obra, 'de horas va sin la firma del representante de la obra.', 'de horas van sin la firma del representante de la obra.'),
    ...cuantos(otras, 'va sin la firma del operario, del conductor, del encargado o de quien recibe.', 'van sin la firma del operario, del conductor, del encargado o de quien recibe.'),
    ...cuantos(recibos.filter((r) => r.aRevisar).length, 'está por revisar.', 'están por revisar.'),
    ...(recibos.some((r) => r.tipo === 'horas')
      ? sinReporte.map((m) => `${m.equipo} no tiene control diario ${m.dias.length === 1 ? 'el' : 'los días'} ${m.dias.map((f) => fechaCorta(f).slice(0, 5)).join(', ')}.`)
      : []),
  ];
}

/** Columnas que se imprimen en el recibo: cambiar otra (quién pagó, la cuenta) no lo corrige. */
const IMPRESAS: Record<TipoRecibo, string[]> = {
  horas: ['equipo_id', 'obra_id', 'fecha', 'lectura_inicial', 'lectura_final', 'hubo_standby', 'actividad_id', 'actividad_otra', 'novedades', 'novedad_otro', 'recibo', 'observaciones'],
  viajes: ['equipo_id', 'obra_id', 'fecha', 'material_id', 'material_otro', 'cantera', 'm3', 'hora_cargue', 'hora_descargue', 'punto_cargue', 'punto_descargue', 'receptor_nombre', 'recibo', 'observaciones'],
  tanqueos: ['equipo_id', 'obra_id', 'fecha', 'lectura', 'combustible', 'galones', 'precio_galon', 'ciudad', 'valor_cop', 'recibo', 'entregado_a_id', 'entregado_a_nombre'],
};

export type Cambio = { registro_id: string; hecho_en: string; despues: unknown };

/** Fecha de la última corrección de cada reporte que cambia lo que dice su recibo. */
export function correcciones(tipo: TipoRecibo, cambios: Cambio[]): Map<string, string> {
  const m = new Map<string, string>();
  for (const x of cambios) {
    if (!IMPRESAS[tipo].some((k) => k in ((x.despues ?? {}) as object))) continue;
    if (x.hecho_en > (m.get(x.registro_id) ?? '')) m.set(x.registro_id, x.hecho_en);
  }
  return m;
}

export const pieDe = (r: Recibo, corregido: string | undefined) => (corregido ? `${r.pie} Corregido el ${fechaColombia(corregido)}.` : r.pie);

const FIRMANTE: Record<'viajes' | 'tanqueos', [number, string][]> = {
  viajes: [[2, 'el conductor'], [1, 'quien recibió']],
  tanqueos: [[2, 'quien despachó'], [1, 'quien recibió']],
};

/** El pie de un viaje o un tanqueo dice qué firmas se hicieron en la oficina. El de horas ya lo trae del reporte. */
export function conFirmasDePanel(recibos: Recibo[], enPanel: ReadonlySet<string>): Recibo[] {
  return recibos.map((r) => {
    if (r.tipo === 'horas') return r;
    const quienes = FIRMANTE[r.tipo].filter(([orden]) => enPanel.has(claveFirma(r.clientId, orden))).map(([, q]) => q);
    return quienes.length === 0 ? r : { ...r, pie: `${r.pie} En la oficina ${quienes.length > 1 ? 'firmaron' : 'firmó'} ${quienes.join(' y ')}.` };
  });
}
