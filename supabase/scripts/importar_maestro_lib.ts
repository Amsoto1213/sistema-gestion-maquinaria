// Lógica pura del importador del maestro (HU-07): sin red ni archivos, para
// poder probarla con `node --test`. La lectura del xlsx y las llamadas a
// Supabase están en importar_maestro.ts.
import { randomInt } from 'node:crypto';

export type FilaMaestro = {
  codigo: string;
  equipo: string;
  marca: string;
  linea: string;
  placa: string;
  modelo: string;
  motor: string;
  serie: string;
  operador: string;
  notas: string;
  /** Columna UBICACIÓN de la codificación de H&N: la obra donde está la máquina. */
  ubicacion?: string;
};

export type Nivel = 'bloqueante' | 'aviso' | 'info';
export type Aviso = { codigo: string; nivel: Nivel; mensaje: string };

export type EquipoPlan = {
  codigo: string;
  tipo: string;
  marca: string | null;
  linea: string | null;
  placa: string | null;
  modelo_anio: number | null;
  motor: string | null;
  serie: string | null;
  notas: string | null;
  operador: string | null; // clave normalizada, null si no tiene
};

export type OperadorPlan = {
  clave: string; // nombre normalizado en mayúsculas, sin tildes
  nombre: string;
  usuario: string;
  rol: 'operador' | 'volquetero';
  equipo: string; // código del equipo asignado
};

export type Plan = {
  equipos: EquipoPlan[];
  operadores: OperadorPlan[];
  avisos: Aviso[];
};

const SIN_OPERADOR = new Set(['', 'SIN ASIGNAR', 'SIN OPERADOR', 'NO TIENE', 'N/A']);
const CON_PLACA = new Set(['VOLQUETA', 'CAMION', 'CAMIONETA', 'MOTOCARRO']);

export function sinTildes(texto: string): string {
  return texto.normalize('NFD').replace(/\p{Diacritic}/gu, '');
}

/** Texto de la hoja ("CAMIONETA NAVARA", "RODILLO TÁNDEM (BENITÍN)") → tipos_equipo.codigo */
export function tipoDeEquipo(texto: string, linea = ''): string | null {
  const u = sinTildes(texto).toUpperCase();
  // La codificación dice solo "VIBRO": el Ammann ARX es rodillo tándem (benitín).
  if (u.includes('VIBRO') && /^ARX/i.test(linea.trim())) return 'RODILLO_TANDEM';
  const reglas: [string, string][] = [
    ['MINIEXCAVADORA', 'MINIEXCAVADORA'],
    ['RETROEXCAVADORA', 'RETROEXCAVADORA'],
    ['EXCAVADORA', 'EXCAVADORA'],
    ['MINICARGADOR', 'MINICARGADOR'],
    ['MOTONIVELADORA', 'MOTONIVELADORA'],
    ['MOTOCARRO', 'MOTOCARRO'],
    ['CAMIONETA', 'CAMIONETA'],
    ['CAMION', 'CAMION'],
    ['VOLQUETA', 'VOLQUETA'],
    ['RODILLO', 'RODILLO_TANDEM'],
    ['BENITIN', 'RODILLO_TANDEM'],
    ['VIBROCOMPACTADOR', 'VIBROCOMPACTADOR'],
    ['VIBRO', 'VIBROCOMPACTADOR'], // "VIBRO BOMAG", "VIBRO ANMANN" en la codificación
  ];
  return reglas.find(([patron]) => u.includes(patron))?.[1] ?? null;
}

/** "EXC-1" → "EXC-01", "cp-2" → "CP-02": H&N escribe el número con dos dígitos. */
// Cómo escribe la codificación algunas obras → nombre de la obra en el sistema.
const OBRAS_ESCRITAS: Record<string, string> = {
  SANJACINTO: 'San Jacinto',
  'CARTAGENA-VILLA ROSA 20 DE JULIO': 'Cartagena - Villa Rosa 20 de Julio',
};
const MINUSCULAS = new Set(['de', 'del', 'la', 'las', 'los', 'y', 'el']);

/** 'MAHATES' → 'Mahates'; 'SANJACINTO' y 'SAN JACINTO' → 'San Jacinto'. Vacío si no hay ubicación. */
export function nombreObra(ubicacion: string | undefined): string {
  const t = (ubicacion ?? '').replace(/\s+/g, ' ').trim();
  if (!t) return '';
  const fijo = OBRAS_ESCRITAS[t.toUpperCase()];
  if (fijo) return fijo;
  return t
    .toLowerCase()
    .split(' ')
    .map((p, i) => (i > 0 && MINUSCULAS.has(p) ? p : p.charAt(0).toUpperCase() + p.slice(1)))
    .join(' ');
}

export function normalizarCodigo(codigo: string): string {
  const c = codigo.trim().toUpperCase().replace(/\s+/g, '');
  const m = /^([A-Z]{2,4})-?(\d{1,3})$/.exec(c);
  return m ? `${m[1]}-${m[2].padStart(2, '0')}` : c;
}

/**
 * Datos que la codificación trae distintos de la tarjeta de propiedad, la licencia
 * de tránsito o la póliza (revisión del 16-dic-2026). Manda el documento: se aplica
 * solo si la fila trae el dato viejo, y queda en el reporte.
 */
export const CORRECCIONES_DOCUMENTO: Record<string, { de: Partial<FilaMaestro>; a: Partial<FilaMaestro>; fuente: string }> = {
  'VOL-02': { de: { serie: '1FVG3DV7RHD7646' }, a: { motor: '471952S1089938', serie: '1FVHG3DV2RHVD7649' }, fuente: 'póliza de QJZ862' },
  'VOL-03': { de: { serie: '1FVHG3DV2RHVD7649' }, a: { motor: '471952S1084337', serie: '1FVHG3DV7RHVD7646' }, fuente: 'póliza de QJZ870' },
  'VH-01': { de: { serie: 'YQ09U4958' }, a: { linea: 'NHR', motor: '1P7694', serie: '9GDNLR55XFB037573' }, fuente: 'licencia de tránsito de WGU838' },
  'VH-02': { de: { serie: 'CAT0140KVSZL02249' }, a: { motor: 'YD25335930T', serie: 'MNTVCUD40Z0037803' }, fuente: 'licencia de tránsito de BPR848' },
  'RC-03': { de: { serie: 'CAT00416LH9P01288' }, a: { serie: 'CAT00416CH9P01280' }, fuente: 'tarjeta de registro MC764767' },
  'MN-01': { de: { motor: '8FJ2441' }, a: { motor: '02E0101' }, fuente: 'tarjeta de registro MC702614' },
  'MN-02': { de: { motor: 'BFJ2441' }, a: { motor: '8FJ2441' }, fuente: 'tarjeta de registro MI025827' },
  'RC-02': { de: { linea: '8760' }, a: { linea: 'B760' }, fuente: 'hoja de vida del maestro de equipos' },
  'MN-05': { de: { motor: '' }, a: { motor: 'IR85246U114486M' }, fuente: 'tarjeta de registro MC774274' },
};

export function claveOperador(nombre: string): string {
  return sinTildes(nombre).toUpperCase().replace(/\s+/g, ' ').trim();
}

function tituloCase(clave: string): string {
  return clave
    .toLowerCase()
    .split(' ')
    .map((p) => p.charAt(0).toUpperCase() + p.slice(1))
    .join(' ');
}

/** "JAVIER SARMIENTO" → "javier.sarmiento" (cumple ^[a-z0-9._-]{3,30}$) */
export function usuarioBase(clave: string): string {
  const base = clave
    .toLowerCase()
    .split(' ')
    .filter(Boolean)
    .join('.')
    .replace(/[^a-z0-9._-]/g, '')
    .slice(0, 28);
  return base.length >= 3 ? base : base.padEnd(3, 'x');
}

const ALFABETO = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; // sin O, 0, I, l, 1

/** Clave inicial legible de 8 caracteres, para entregarla en persona. */
export function generarClave(largo = 8): string {
  let clave = '';
  for (let i = 0; i < largo; i++) clave += ALFABETO[randomInt(ALFABETO.length)];
  return clave;
}

/** Política mínima de clave: Auth exige 6 caracteres (config.toml, minimum_password_length). */
export function validarClave(clave: string): string | null {
  if (clave.length < 6) return 'La clave debe tener al menos 6 caracteres.';
  if (/\s/.test(clave)) return 'La clave no puede tener espacios.';
  return null;
}

const MARCAS: Record<string, string> = { HITACHY: 'HITACHI', ANMANN: 'AMMANN', HIUNDAY: 'HYUNDAI', CHEVOLET: 'CHEVROLET' };

/** Corrige la ortografía de marcas que la codificación escribe distinto. */
export function normalizarMarca(marca: string): string {
  const m = marca.trim().toUpperCase();
  return MARCAS[m] ?? marca.trim();
}

function vacioANulo(valor: string): string | null {
  const v = valor.trim();
  return v === '' ? null : v;
}

export function planificar(filas: FilaMaestro[]): Plan {
  const avisos: Aviso[] = [];
  const equipos: EquipoPlan[] = [];
  const usados = new Set<string>();

  for (const original of filas) {
    const codigo = normalizarCodigo(original.codigo);
    if (!codigo) continue;
    let f = original;
    const crudo = original.codigo.trim().toUpperCase();
    if (crudo !== codigo) {
      avisos.push({ codigo, nivel: 'info', mensaje: `Código "${crudo}" cargado como ${codigo}.` });
    }
    const corr = CORRECCIONES_DOCUMENTO[codigo];
    if (corr && Object.entries(corr.de).every(([k, v]) => (f[k as keyof FilaMaestro] ?? '').trim().toUpperCase() === v)) {
      f = { ...f, ...corr.a };
      avisos.push({
        codigo,
        nivel: 'aviso',
        mensaje: `La hoja no coincide con la ${corr.fuente}: se cargó ${Object.entries(corr.a).map(([k, v]) => `${k} ${v}`).join(', ')}. Corregir la codificación.`,
      });
    }
    const tipo = tipoDeEquipo(f.equipo, f.linea);
    if (!tipo) {
      avisos.push({
        codigo,
        nivel: 'bloqueante',
        mensaje: `No se cargó: no reconozco el tipo "${f.equipo}".`,
      });
      continue;
    }
    const anio = Number.parseInt(f.modelo, 10);
    const claveOp = claveOperador(f.operador);
    equipos.push({
      codigo,
      tipo,
      marca: vacioANulo(normalizarMarca(f.marca)),
      linea: vacioANulo(f.linea),
      placa: vacioANulo(f.placa),
      modelo_anio: Number.isFinite(anio) ? anio : null,
      motor: vacioANulo(f.motor),
      serie: vacioANulo(f.serie),
      notas: vacioANulo(f.notas),
      operador: SIN_OPERADOR.has(claveOp) ? null : claveOp,
    });
  }

  // Serie duplicada: el índice único de equipos la rechazaría. Ninguno de los
  // equipos involucrados lleva la serie hasta que H&N la verifique en placa.
  const porSerie = new Map<string, EquipoPlan[]>();
  for (const e of equipos) {
    if (!e.serie) continue;
    const k = e.serie.toUpperCase();
    porSerie.set(k, [...(porSerie.get(k) ?? []), e]);
  }
  for (const [serie, lista] of porSerie) {
    if (lista.length < 2) continue;
    const codigos = lista.map((e) => e.codigo).join(' / ');
    for (const e of lista) e.serie = null;
    avisos.push({
      codigo: codigos,
      nivel: 'bloqueante',
      mensaje: `Serie duplicada (${serie}): se cargaron sin serie hasta verificarla en la placa de cada máquina.`,
    });
  }

  for (const e of equipos) {
    if (!e.placa && CON_PLACA.has(e.tipo)) {
      avisos.push({ codigo: e.codigo, nivel: 'aviso', mensaje: 'Placa pendiente por registrar.' });
    }
    if (!e.motor) {
      avisos.push({ codigo: e.codigo, nivel: 'aviso', mensaje: 'Falta el número de motor.' });
    }
    if (e.notas) {
      avisos.push({ codigo: e.codigo, nivel: 'info', mensaje: `Nota de la hoja: ${e.notas}` });
    }
    if (!e.operador) {
      avisos.push({
        codigo: e.codigo,
        nivel: 'info',
        mensaje: 'Sin operador asignado: el equipo se carga sin asignación.',
      });
    } else if (!e.operador.includes(' ')) {
      avisos.push({
        codigo: e.codigo,
        nivel: 'aviso',
        mensaje: `Operador "${tituloCase(e.operador)}" sin apellido: completarlo en la hoja.`,
      });
    }
  }

  // Operadores: uno por persona; si aparece en varios equipos, gana el primero.
  const operadores: OperadorPlan[] = [];
  const porClave = new Map<string, OperadorPlan>();
  const usuarios = new Set<string>();
  for (const e of equipos) {
    if (!e.operador) continue;
    const previo = porClave.get(e.operador);
    if (previo) {
      avisos.push({
        codigo: e.codigo,
        nivel: 'aviso',
        mensaje: `${tituloCase(e.operador)} ya está asignado a ${previo.equipo}: solo se asigna el primero.`,
      });
      continue;
    }
    let usuario = usuarioBase(e.operador);
    for (let n = 2; usuarios.has(usuario) || usados.has(usuario); n++) {
      usuario = `${usuarioBase(e.operador).slice(0, 26)}${n}`;
    }
    usuarios.add(usuario);
    const op: OperadorPlan = {
      clave: e.operador,
      nombre: tituloCase(e.operador),
      usuario,
      rol: e.tipo === 'VOLQUETA' ? 'volquetero' : 'operador',
      equipo: e.codigo,
    };
    porClave.set(e.operador, op);
    operadores.push(op);
  }

  return { equipos, operadores, avisos };
}

export function reporteInconsistencias(plan: Plan, obra: string, fecha: string): string {
  const orden: Nivel[] = ['bloqueante', 'aviso', 'info'];
  const titulo: Record<Nivel, string> = {
    bloqueante: 'Para resolver antes del piloto',
    aviso: 'Cargados con aviso (unificar o completar)',
    info: 'Notas',
  };
  const lineas = [
    `# Inconsistencias del maestro de equipos`,
    ``,
    `Obra: ${obra} · Generado: ${fecha} · Equipos cargados: ${plan.equipos.length} · Operadores: ${plan.operadores.length}`,
    ``,
  ];
  for (const nivel of orden) {
    const items = plan.avisos.filter((a) => a.nivel === nivel);
    if (items.length === 0) continue;
    lineas.push(`## ${titulo[nivel]}`, '');
    for (const a of items) lineas.push(`- **${a.codigo}**: ${a.mensaje}`);
    lineas.push('');
  }
  return lineas.join('\n');
}
