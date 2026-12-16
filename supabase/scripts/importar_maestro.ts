// HU-07 · Carga inicial del maestro de equipos, operadores y asignaciones.
//
// Uso (desde supabase/scripts/, con `npm install` hecho):
//   SUPABASE_URL=https://<ref>.supabase.co SUPABASE_SERVICE_ROLE_KEY=... \
//   node --experimental-strip-types importar_maestro.ts \
//     --xlsx ../../Formato_Preoperacional.xlsx --obra "Obra Prueba" [--dry-run]
//   Con la codificación de H&N (25 equipos, dic-2026):
//     --xlsx "MTO-CODIFICACION DE QUIPOS Y VEHICULOS.xlsx" --hoja "COD EQUIPOS -VEHICULOS "
//   Cada máquina queda en la obra de su columna UBICACIÓN (la crea si no existe).
//   --obra solo se usa para las filas sin ubicación (o en hojas sin esa columna).
//   Una máquina que ya está ubicada no se mueve: eso se hace desde el panel.
//
// La service role key solo vive en el entorno de esta ejecución (CLAUDE.md:
// nunca en apps/ ni en Git). Se puede correr varias veces: no duplica nada
// y no cambia la clave de un usuario que ya existe.
import { mkdirSync, writeFileSync } from 'node:fs';
import { parseArgs } from 'node:util';
import { createClient } from '@supabase/supabase-js';
import ExcelJS from 'exceljs';
import {
  generarClave,
  nombreObra,
  normalizarCodigo,
  planificar,
  reporteInconsistencias,
  sinTildes,
  type FilaMaestro,
} from './importar_maestro_lib.ts';

const { values } = parseArgs({
  options: {
    xlsx: { type: 'string' },
    obra: { type: 'string' },
    hoja: { type: 'string', default: 'EQUIPOS' },
    salida: { type: 'string', default: 'salida' },
    dominio: { type: 'string', default: 'hyn.local' },
    'dry-run': { type: 'boolean', default: false },
  },
});

function exigir(valor: string | undefined, nombre: string): string {
  if (!valor) {
    console.error(`Falta ${nombre}`);
    process.exit(1);
  }
  return valor;
}

const rutaXlsx = exigir(values.xlsx, '--xlsx');
const obraPorDefecto = values.obra?.trim() ?? '';
const dryRun = values['dry-run'] === true;

function celda(v: ExcelJS.CellValue): string {
  if (v === null || v === undefined) return '';
  if (typeof v === 'object' && 'richText' in v) return v.richText.map((t) => t.text).join('');
  if (typeof v === 'object' && 'result' in v) return String(v.result ?? '');
  return String(v).trim();
}

async function leerMaestro(ruta: string, hoja: string): Promise<FilaMaestro[]> {
  const libro = new ExcelJS.Workbook();
  await libro.xlsx.readFile(ruta);
  const ws = libro.getWorksheet(hoja);
  if (!ws) throw new Error(`No encontré la hoja "${hoja}" en ${ruta}`);

  const norm = (s: string) => sinTildes(s).toUpperCase().replace(/\s+/g, ' ').trim();
  let encabezado: Map<string, number> | null = null;
  const filas: FilaMaestro[] = [];
  ws.eachRow((row) => {
    const valores = (row.values as ExcelJS.CellValue[]).slice(1).map(celda);
    if (!encabezado) {
      if (valores.some((v) => norm(v) === 'CODIGO INTERNO')) {
        encabezado = new Map(valores.map((v, i) => [norm(v), i]));
      }
      return;
    }
    // Acepta la hoja EQUIPOS del FT-SST-001 v2 y la codificación de H&N
    // (MTO-CODIFICACION, hoja "COD EQUIPOS -VEHICULOS"), que nombra distinto las columnas.
    const col = (...nombres: string[]) => {
      for (const n of nombres) {
        const i = encabezado!.get(n);
        if (i !== undefined) return valores[i] ?? '';
      }
      return '';
    };
    filas.push({
      codigo: col('CODIGO INTERNO'),
      equipo: col('EQUIPO / VEHICULO', 'EQUIPO- VEHICULO', 'EQUIPO - VEHICULO'),
      marca: col('MARCA'),
      linea: col('LINEA'),
      placa: col('PLACA'),
      modelo: col('MODELO (ANO)', 'MODELO -ANO', 'MODELO - ANO'),
      motor: col('NO. MOTOR'),
      serie: col('NO. SERIE / VIN', 'NO. SERIE'),
      operador: col('OPERADOR ASIGNADO', 'OPERADOR'),
      notas: col('NOTAS DE DEPURACION DE DATOS'),
      ubicacion: col('UBICACION', 'UBICACACION'),
    });
  });
  if (!encabezado) throw new Error('No encontré la fila de encabezados (CÓDIGO INTERNO)');
  return filas;
}

const filas = await leerMaestro(rutaXlsx, values.hoja!);
const plan = planificar(filas);

// Obra de cada máquina: la de la hoja o, si no tiene, la de --obra.
const obraDeEquipo = new Map<string, string>();
for (const f of filas) {
  const codigo = normalizarCodigo(f.codigo);
  const obra = nombreObra(f.ubicacion) || obraPorDefecto;
  if (codigo && obra) obraDeEquipo.set(codigo, obra);
}
const sinObra = plan.equipos.filter((e) => !obraDeEquipo.has(e.codigo)).map((e) => e.codigo);
if (sinObra.length > 0 && !obraPorDefecto) {
  console.error(`Sin obra: ${sinObra.join(', ')}. La hoja no trae UBICACIÓN para ellas; agregue --obra.`);
  process.exit(1);
}
const obrasUsadas = [...new Set(obraDeEquipo.values())].sort();
const textoObras = obrasUsadas.join(', ');
const hoy = new Date().toISOString().slice(0, 10);

console.log(`Obras: ${textoObras}`);
console.log(`Equipos: ${plan.equipos.length} · Operadores: ${plan.operadores.length} · Avisos: ${plan.avisos.length}`);
const salidaDir = values.salida!;
mkdirSync(salidaDir, { recursive: true });
writeFileSync(`${salidaDir}/inconsistencias.md`, reporteInconsistencias(plan, textoObras, hoy));
console.log(`Reporte: ${salidaDir}/inconsistencias.md`);

if (dryRun) {
  console.log('--dry-run: no se escribió nada en Supabase.');
  process.exit(0);
}

const url = exigir(process.env.SUPABASE_URL, 'SUPABASE_URL');
const llave = exigir(process.env.SUPABASE_SERVICE_ROLE_KEY, 'SUPABASE_SERVICE_ROLE_KEY');
const db = createClient(url, llave, { auth: { persistSession: false } });

function ok<T>(r: { data: T; error: { message: string } | null }, paso: string): T {
  if (r.error) throw new Error(`${paso}: ${r.error.message}`);
  return r.data;
}

// 1. Obras (por nombre; las que faltan se crean)
const obraId = new Map<string, string>();
for (const nombre of obrasUsadas) {
  const existente = ok(await db.from('obras').select('id').eq('nombre', nombre).maybeSingle(), `obra ${nombre}`);
  obraId.set(
    nombre,
    existente?.id ?? ok(await db.from('obras').insert({ nombre }).select('id').single(), `crear obra ${nombre}`).id,
  );
}

// 2. Equipos (por código). unidad la pone el trigger desde el tipo.
const payloadEquipos = plan.equipos.map(({ operador: _op, ...e }) => e);
ok(await db.from('equipos').upsert(payloadEquipos, { onConflict: 'codigo' }), 'equipos');
const equipos = ok(await db.from('equipos').select('id, codigo').in('codigo', plan.equipos.map((e) => e.codigo)), 'leer equipos');
const equipoId = new Map(equipos.map((e) => [e.codigo, e.id]));

// 2b. Ubicación: la máquina sin obra vigente queda en la de la hoja. La que ya
// está en una obra no se mueve (eso lo hace la administradora con ubicar_equipo).
const ubicadas = new Set(
  ok(await db.from('ubicaciones_equipo').select('equipo_id').is('hasta', null), 'leer ubicaciones').map((u) => u.equipo_id),
);
let ubicadasNuevas = 0;
for (const [codigo, id] of equipoId) {
  const obra = obraDeEquipo.get(codigo);
  if (!obra || ubicadas.has(id)) continue;
  ok(await db.from('ubicaciones_equipo').insert({ equipo_id: id, obra_id: obraId.get(obra)! }), `ubicar ${codigo}`);
  ubicadasNuevas++;
}

// 3. Usuarios de Auth + perfiles + asignaciones
const existentes = new Map<string, string>();
for (let pagina = 1; ; pagina++) {
  const { data, error } = await db.auth.admin.listUsers({ page: pagina, perPage: 200 });
  if (error) throw new Error(`listar usuarios: ${error.message}`);
  for (const u of data.users) if (u.email) existentes.set(u.email.toLowerCase(), u.id);
  if (data.users.length < 200) break;
}

const credenciales: string[] = ['nombre,usuario,clave_inicial,equipo'];
let asignados = 0;
let yaAsignados = 0;
for (const op of plan.operadores) {
  const correo = `${op.usuario}@${values.dominio}`;
  let id = existentes.get(correo);
  if (!id) {
    const clave = generarClave();
    const { data, error } = await db.auth.admin.createUser({ email: correo, password: clave, email_confirm: true });
    if (error) throw new Error(`crear usuario ${op.usuario}: ${error.message}`);
    id = data.user.id;
    credenciales.push(`${op.nombre},${op.usuario},${clave},${op.equipo}`);
  }
  ok(await db.from('perfiles').upsert({ id, usuario: op.usuario, nombre: op.nombre, rol: op.rol }, { onConflict: 'id' }), `perfil ${op.usuario}`);

  const eqId = equipoId.get(op.equipo);
  if (!eqId) continue;
  const vigente = ok(await db.from('asignaciones').select('equipo_id, obra_id').eq('perfil_id', id).is('hasta', null).maybeSingle(), `asignación de ${op.usuario}`);
  if (vigente) {
    if (vigente.equipo_id !== eqId) {
      console.warn(`  ! ${op.usuario} ya tiene otra asignación vigente: no se toca (usar asignar() desde el panel).`);
    }
    yaAsignados++;
    continue;
  }
  // La obra la pone el trigger t05 desde la ubicación de la máquina.
  const obra = obraDeEquipo.get(op.equipo);
  ok(
    await db.from('asignaciones').insert({ perfil_id: id, equipo_id: eqId, obra_id: obra ? obraId.get(obra)! : null }),
    `asignar ${op.usuario}`,
  );
  asignados++;
}

console.log(`Obras: ${textoObras} · máquinas ubicadas ahora: ${ubicadasNuevas}`);
console.log(`Asignaciones nuevas: ${asignados} · ya existentes: ${yaAsignados}`);
if (credenciales.length > 1) {
  // Un archivo por corrida: repetir el importador nunca pisa claves ya entregadas.
  const archivo = `${salidaDir}/credenciales_${new Date().toISOString().replace(/[:.]/g, '-')}.csv`;
  writeFileSync(archivo, credenciales.join('\n') + '\n', { mode: 0o600 });
  console.log(`Usuarios nuevos con clave inicial: ${credenciales.length - 1} → ${archivo}`);
} else {
  console.log('Sin usuarios nuevos: no se generó archivo de credenciales.');
}
