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
export function tipoDeEquipo(texto: string): string | null {
  const u = sinTildes(texto).toUpperCase();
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
  ];
  return reglas.find(([patron]) => u.includes(patron))?.[1] ?? null;
}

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

function vacioANulo(valor: string): string | null {
  const v = valor.trim();
  return v === '' ? null : v;
}

export function planificar(filas: FilaMaestro[]): Plan {
  const avisos: Aviso[] = [];
  const equipos: EquipoPlan[] = [];
  const usados = new Set<string>();

  for (const f of filas) {
    const codigo = f.codigo.trim().toUpperCase();
    if (!codigo) continue;
    const tipo = tipoDeEquipo(f.equipo);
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
      marca: vacioANulo(f.marca),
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
