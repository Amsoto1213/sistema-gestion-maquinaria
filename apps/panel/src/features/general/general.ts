import { itemsParaExcel, type Campo } from '../formularios/formularios';
import { fechaCorta, ESTADOS, textoActividad, textoNovedades, textoRecibo } from '../reportes/formato';
import type { ReporteDiarioFila } from '../reportes/consulta';
import type { Celda } from '../reportes/excel';
import { sumarDias } from '../resumenes/resumenes';
import { textoDestino, textoPago, textoReceptor, totalesPago, valorDe, type TanqueoFila, type TotalPago } from '../tanqueos/consulta';
import type { ViajeFila } from '../viajes/consulta';
import { textoMaterial, textoOrigen } from '../viajes/formato';
import { descanso, diaCorto, esDomingo } from './festivos';

/**
 * HU-35: el reporte general que H&N arma a mano para cobrar. Junta horas,
 * combustible y viajes de una obra o una máquina. Cada hoja se define una vez y
 * sirve igual para la pantalla y para el Excel. Los anulados no cuentan.
 */
export type Columna = { titulo: string; ancho?: number; formato?: 'pesos' | 'numero' };
export type Bloque = { titulo?: string; columnas: Columna[]; filas: Celda[][]; totales?: Celda[][]; vacio?: string };
export type HojaGeneral = { nombre: string; bloques: Bloque[] };

export type Maquina = { codigo: string; tipo: string; vehiculo: boolean };
export type DatosGeneral = {
  desde: string;
  hasta: string;
  controles: ReporteDiarioFila[];
  tanqueos: TanqueoFila[];
  viajes: ViajeFila[];
  campos: Campo[];
  /** La máquina elegida en el filtro: se le buscan los días aunque no tenga nada. */
  maquina: Maquina | null;
  /** 'EXC-01|2026-12-08' → obra donde sí reportó ese día (al filtrar por obra). */
  enOtraObra?: Map<string, string>;
  /** 'EXC-01|2026-12-08': días enteros con la máquina parada. No falta su control. */
  paradas?: ReadonlySet<string>;
};

const suma = (v: (number | null)[]) => v.reduce<number>((s, x) => s + (x ?? 0), 0);
const redondo = (v: number, dec: number) => Math.round(v * 10 ** dec) / 10 ** dec;
const porFecha = (a: { fecha: string; capturado_en: string }, b: { fecha: string; capturado_en: string }) =>
  a.fecha.localeCompare(b.fecha) || a.capturado_en.localeCompare(b.capturado_en);
const recibos = (ts: TanqueoFila[]) => ts.map((t) => textoRecibo('tanqueo', t)).join(', ') || '—';
const numero = (v: number | null) => (v === null ? '—' : v.toLocaleString('es-CO', { maximumFractionDigits: 1 }));
const ddmm = (f: string) => fechaCorta(f).slice(0, 5);

export function diasEntre(desde: string, hasta: string): string[] {
  const dias: string[] = [];
  for (let d = desde; d <= hasta; d = sumarDias(d, 1)) dias.push(d);
  return dias;
}

export type PorBuscar = { fecha: string; equipo: string; tipo: string; que: string; pista: string };

/** Todo lo que lleva el reporte, ya calculado. `hoy` evita pedir recibos de días que no han llegado. */
export function calcular(d: DatosGeneral, hoy: string) {
  const vigentes = <T extends { estado: string; fecha: string; capturado_en: string }>(l: T[]) =>
    l.filter((r) => r.estado !== 'anulado').sort(porFecha);
  const controles = vigentes(d.controles);
  const tanqueos = vigentes(d.tanqueos);
  const viajes = vigentes(d.viajes);
  const dias = diasEntre(d.desde, d.hasta < hoy ? d.hasta : hoy);

  const tipos = new Map<string, string>();
  if (d.maquina) tipos.set(d.maquina.codigo, d.maquina.tipo);
  for (const r of [...controles, ...tanqueos, ...viajes]) if (r.equipo) tipos.set(r.equipo.codigo, r.equipo.tipo);

  const maquinas = [...tipos].sort(([a], [b]) => a.localeCompare(b)).map(([codigo, tipo]) => {
    const cs = controles.filter((r) => r.equipo?.codigo === codigo);
    const ts = tanqueos.filter((t) => t.equipo?.codigo === codigo);
    const vs = viajes.filter((v) => v.equipo?.codigo === codigo);
    // Se esperan controles de la máquina que ya reporta en el periodo, o de la elegida.
    const esperaControl = cs.length > 0 || (d.maquina?.codigo === codigo && !d.maquina.vehiculo);
    const conControl = new Set(cs.map((r) => r.fecha));
    const conViaje = new Set(vs.map((v) => v.fecha));
    const conLectura = ts.filter((t) => t.lectura !== null);
    const km = vs.length > 0 && conLectura.length > 1
      ? Number(conLectura.at(-1)!.lectura) - Number(conLectura[0].lectura) : null;
    // De tanqueo a tanqueo: el primero es la base y sus galones no cuentan.
    const galonesKm = km === null ? 0 : suma(ts.slice(ts.indexOf(conLectura[0]) + 1, ts.indexOf(conLectura.at(-1)!) + 1).map((t) => Number(t.galones)));
    // Igual que en Reportes: no faltan los domingos, el día de hoy ni los días con la máquina parada.
    const parada = (f: string) => d.paradas?.has(`${codigo}|${f}`) ?? false;
    const sinControl = esperaControl ? dias.filter((f) => f < hoy && !conControl.has(f)) : [];
    return {
      codigo, tipo, controles: cs, tanqueos: ts, viajes: vs, esperaControl,
      sinRegistro: sinControl.filter((f) => !esDomingo(f) && !parada(f)),
      noSeEsperaba: new Map(sinControl.filter((f) => esDomingo(f) || parada(f)).map((f) => [f, parada(f) ? 'Máquina parada' : 'Domingo'])),
      sinViajes: vs.length > 0 ? dias.filter((f) => !conViaje.has(f)) : [],
      diasConRegistro: conControl.size,
      diasConHoras: new Set(cs.filter((r) => (r.trabajado ?? 0) > 0).map((r) => r.fecha)).size,
      trabajado: redondo(suma(cs.map((r) => (r.trabajado === null ? null : Number(r.trabajado)))), 1),
      unidad: cs[0]?.equipo?.unidad ?? 'h',
      inicial: cs[0]?.lectura_inicial ?? null,
      final: cs.at(-1)?.lectura_final ?? null,
      pago: totalesPago(ts),
      diasConViajes: conViaje.size,
      m3: redondo(suma(vs.map((v) => Number(v.m3))), 2),
      km: km !== null && km > 0 ? km : null,
      kmGalon: km !== null && km > 0 && galonesKm > 0 ? redondo(km / galonesKm, 2) : null,
    };
  });

  const enOtra = (codigo: string, f: string) => d.enOtraObra?.get(`${codigo}|${f}`);
  const buscar: PorBuscar[] = [];
  for (const m of maquinas) {
    for (const f of m.sinRegistro) {
      if (enOtra(m.codigo, f)) continue;
      const antes = m.controles.filter((r) => r.fecha < f).at(-1);
      const despues = m.controles.find((r) => r.fecha > f);
      const nota = descanso(f);
      const dato = (r: ReporteDiarioFila) => `${textoRecibo('control', r)} (${ddmm(r.fecha)}`;
      buscar.push({
        fecha: f, equipo: m.codigo, tipo: nota ? 'Confirmar' : 'Recibo de horas',
        que: `Recibo de horas del ${ddmm(f)}${nota ? ` (${nota})` : ''}`,
        pista: [
          antes ? `Anterior ${dato(antes)}, final ${numero(antes.lectura_final)})` : 'Antes no hay recibos en el periodo',
          despues ? `siguiente ${dato(despues)}, inicial ${numero(despues.lectura_inicial)})` : 'después no hay más recibos cargados',
        ].join('; '),
      });
    }
  }
  for (const [r, equipo, reporte] of [
    ...controles.map((r) => [r, r.equipo?.codigo ?? '', 'control'] as const),
    ...tanqueos.map((r) => [r, textoDestino(r), 'tanqueo'] as const),
    ...viajes.map((r) => [r, r.equipo?.codigo ?? '', 'viaje'] as const),
  ])
    if (r.estado === 'a_revisar')
      buscar.push({ fecha: r.fecha, equipo, tipo: 'Dato por revisar', que: r.motivo_revision ?? 'Está a revisar', pista: `Recibo ${textoRecibo(reporte, r)}` });
  buscar.sort((a, b) => a.fecha.localeCompare(b.fecha) || a.equipo.localeCompare(b.equipo));

  const origenes = new Map<string, { origen: string; material: string; viajes: number; m3: number }>();
  for (const v of viajes) {
    const origen = textoOrigen(v), material = textoMaterial(v), k = `${origen}|${material}`;
    const o = origenes.get(k) ?? { origen, material, viajes: 0, m3: 0 };
    o.viajes += 1;
    o.m3 = redondo(o.m3 + Number(v.m3), 2);
    origenes.set(k, o);
  }
  return {
    dias, controles, tanqueos, viajes, maquinas, buscar,
    bodega: tanqueos.filter((t) => !t.equipo),
    pago: totalesPago(tanqueos),
    horas: redondo(suma(maquinas.filter((m) => m.unidad === 'h').map((m) => m.trabajado)), 1),
    origenes: [...origenes.values()].sort((a, b) => b.viajes - a.viajes || a.origen.localeCompare(b.origen)),
  };
}
export type General = ReturnType<typeof calcular>;

const VERIFICADO: Columna = { titulo: 'Verificado en físico (✔)', ancho: 14 };
const col = (titulo: string, ancho = 12, formato?: Columna['formato']): Columna => ({ titulo, ancho, formato });
const gal = (v: number) => redondo(v, 3);
const pesos = (v: number) => Math.round(v);

/** Las hojas, con los nombres de los archivos que H&N ya usa. Las que no tienen datos no salen. */
export function hojasGeneral(d: DatosGeneral, g: General): HojaGeneral[] {
  const hojas: HojaGeneral[] = [];
  const conControl = g.maquinas.filter((m) => m.esperaControl);
  const conViajes = g.maquinas.filter((m) => m.viajes.length > 0);

  const resumen: Bloque[] = [];
  if (conControl.length > 0)
    resumen.push({
      titulo: 'Horas máquina',
      columnas: [col('Código'), col('Equipo', 24), col('Días con recibo'), col('Días con horas'), col('Días sin registro'), col('Lectura inicial', 12, 'numero'), col('Lectura final', 12, 'numero'), col('Trabajado', 12, 'numero'), col('Unidad', 8)],
      filas: conControl.map((m) => [m.codigo, m.tipo, m.diasConRegistro, m.diasConHoras, m.sinRegistro.filter((f) => !d.enOtraObra?.has(`${m.codigo}|${f}`)).length, m.inicial, m.final, m.trabajado, m.unidad]),
      totales: conControl.length > 1 && conControl.every((m) => m.unidad === 'h') ? [['Total', '', '', '', '', '', '', g.horas, 'h']] : undefined,
    });
  if (g.tanqueos.length > 0 || conControl.length > 0) {
    const fila = (codigo: string, tipo: string, p: ReturnType<typeof totalesPago>): Celda[] =>
      [codigo, tipo, p.total.tanqueos, gal(p.total.galones), pesos(p.total.valor), pesos(p.hyn.valor), pesos(p.porCobrar.valor), pesos(p.sinMarcar.valor)];
    resumen.push({
      titulo: 'Combustible por equipo',
      columnas: [col('Código'), col('Equipo o destino', 24), col('Tanqueos'), col('Galones', 12, 'numero'), col('Valor total', 14, 'pesos'), col('Pagado por H&N', 14, 'pesos'), col('Por cobrar', 14, 'pesos'), col('Sin marcar quién pagó', 14, 'pesos')],
      filas: [
        ...g.maquinas.filter((m) => m.tanqueos.length > 0).map((m) => fila(m.codigo, m.tipo, m.pago)),
        ...(g.bodega.length > 0 ? [fila('—', 'Bodega', totalesPago(g.bodega))] : []),
      ],
      totales: [fila('Total', '', g.pago)],
      vacio: 'No hay tanqueos en el periodo.',
    });
    const precios = new Map<number, { n: number; galones: number }>();
    for (const t of g.tanqueos) {
      if (t.precio_galon === null) continue;
      const p = precios.get(Number(t.precio_galon)) ?? { n: 0, galones: 0 };
      precios.set(Number(t.precio_galon), { n: p.n + 1, galones: p.galones + Number(t.galones) });
    }
    if (precios.size > 0)
      resumen.push({
        titulo: 'Galones por precio',
        columnas: [col('Precio del galón', 14, 'pesos'), col('Tanqueos'), col('Galones', 12, 'numero')],
        filas: [...precios].sort(([a], [b]) => a - b).map(([p, x]) => [p, x.n, gal(x.galones)]),
      });
  }
  if (conViajes.length > 0) {
    resumen.push({
      titulo: 'Viajes por volqueta',
      columnas: [col('Código'), col('Placa'), col('Días con viajes'), col('Viajes'), col('m³', 10, 'numero'), col('Galones', 12, 'numero'), col('Valor combustible', 14, 'pesos'), col('Galones por viaje', 12, 'numero'), col('Km entre tanqueos', 12, 'numero'), col('Km por galón', 12, 'numero')],
      filas: conViajes.map((m) => [m.codigo, m.viajes[0].equipo?.placa ?? '', m.diasConViajes, m.viajes.length, m.m3, gal(m.pago.total.galones), pesos(m.pago.total.valor), m.pago.total.galones > 0 ? redondo(m.pago.total.galones / m.viajes.length, 2) : null, m.km, m.kmGalon]),
    });
    resumen.push({
      titulo: 'Viajes por origen y material',
      columnas: [col('Origen', 20), col('Material', 24), col('Viajes'), col('m³', 10, 'numero')],
      filas: g.origenes.map((o) => [o.origen, o.material, o.viajes, o.m3]),
      totales: [['Total', '', g.viajes.length, redondo(suma(g.origenes.map((o) => o.m3)), 2)]],
    });
  }
  hojas.push({ nombre: 'Resumen', bloques: resumen });

  if (conControl.length > 0) {
    const items = itemsParaExcel(d.campos, 'control_diario', g.controles);
    hojas.push({
      nombre: 'Horas máquina',
      bloques: conControl.map((m) => ({
        titulo: `${m.codigo} · ${m.tipo}`,
        columnas: [col('Fecha'), col('Día', 6), col('Recibo', 10), col('Lectura inicial', 12, 'numero'), col('Lectura final', 12, 'numero'), col('Trabajado', 11, 'numero'), col('Operador', 22), col('Actividad u observación', 40), col('Estado', 11), ...items.columnas, VERIFICADO],
        filas: [...m.controles.map((r) => ({ f: r.fecha, r })), ...[...m.sinRegistro, ...m.noSeEsperaba.keys()].map((f) => ({ f, r: null }))]
          .sort((a, b) => a.f.localeCompare(b.f))
          .map(({ f, r }): Celda[] => {
            if (!r) {
              const otra = d.enOtraObra?.get(`${m.codigo}|${f}`);
              const nota = descanso(f);
              const texto = otra ? `En otra obra: ${otra}` : m.noSeEsperaba.get(f) ?? `Sin registro${nota ? ` (${nota})` : ''}`;
              return [fechaCorta(f), diaCorto(f), '—', null, null, null, '', texto, '', ...items.columnas.map(() => ''), ''];
            }
            const nota = [r.hubo_standby ? 'Standby' : '', textoActividad(r.actividad, r.actividad_otra), textoNovedades(r.novedades, r.novedad_otro), r.observaciones ?? '', r.hecho_por ? `Hecho en el panel por ${r.hecho_por.nombre}` : ''].filter(Boolean).join(' · ');
            return [fechaCorta(f), diaCorto(f), textoRecibo('control', r), r.lectura_inicial, r.lectura_final, r.trabajado, r.operador?.nombre ?? '', nota, ESTADOS[r.estado] ?? r.estado, ...items.celdas(r), ''];
          }),
        totales: [['Total', '', '', m.inicial, m.final, m.trabajado, `${m.diasConRegistro} ${m.diasConRegistro === 1 ? 'día' : 'días'}`, '', '', ...items.columnas.map(() => ''), '']],
      })),
    });
  }

  if (g.tanqueos.length > 0) {
    const items = itemsParaExcel(d.campos, 'tanqueo', g.tanqueos);
    const relleno = Array.from({ length: 5 + items.columnas.length + 1 }, () => '');
    // Sin marcar no se le carga a nadie: va en su propio renglón hasta que la administradora lo defina.
    const deQuien = (titulo: string, pago: TotalPago, pagado: boolean | null): Celda[] =>
      [titulo, '', '', '', '', '', gal(pago.galones), null, pesos(pago.valor), null, `Recibos: ${recibos(g.tanqueos.filter((t) => t.pagado_hyn === pagado))}`, ...relleno.slice(2)];
    hojas.push({
      nombre: 'Combustible',
      bloques: [{
        columnas: [col('Fecha'), col('Día', 6), col('Recibo', 10), col('Código', 10), col('Máquina o vehículo', 24), col('Ciudad', 14), col('Galones', 10, 'numero'), col('Precio galón', 12, 'pesos'), col('Valor total', 14, 'pesos'), col('Horómetro o km', 13, 'numero'), col('Entregado por', 20), col('Recibido por', 20), col('Observaciones', 30), col('Quién pagó', 12), ...items.columnas, VERIFICADO],
        filas: g.tanqueos.map((t) => {
          const v = valorDe(t);
          return [fechaCorta(t.fecha), diaCorto(t.fecha), textoRecibo('tanqueo', t), t.equipo?.codigo ?? '—', t.equipo ? [t.equipo.tipo, t.equipo.placa].filter(Boolean).join(' ') : 'Bodega', t.ciudad ?? '', Number(t.galones), t.precio_galon === null ? null : Number(t.precio_galon), v === null ? null : pesos(v), t.lectura === null ? null : Number(t.lectura), t.despachador?.nombre ?? '', textoReceptor(t), t.motivo_revision ?? '', textoPago(t.pagado_hyn), ...items.celdas(t), ''];
        }),
        totales: [
          ['Total', '', '', '', '', '', gal(g.pago.total.galones), null, pesos(g.pago.total.valor), null, ...relleno.slice(1)],
          deQuien('Pagado por H&N', g.pago.hyn, true),
          deQuien('Por cobrar', g.pago.porCobrar, false),
          ...(g.pago.sinMarcar.tanqueos > 0 ? [deQuien('Sin marcar quién pagó', g.pago.sinMarcar, null)] : []),
        ],
      }],
    });
  }

  if (g.viajes.length > 0) {
    const items = itemsParaExcel(d.campos, 'viaje', g.viajes);
    hojas.push({
      nombre: 'Viajes',
      bloques: [{
        columnas: [col('Fecha'), col('Día', 6), col('Recibo', 10), col('Cantera u origen', 20), col('Descargue', 20), col('Material', 24), col('Código', 10), col('Placa', 10), col('Viajes', 8), col('m³', 8, 'numero'), col('Conductor', 22), col('Estado', 11), ...items.columnas, VERIFICADO],
        filas: g.viajes.map((v) => [fechaCorta(v.fecha), diaCorto(v.fecha), textoRecibo('viaje', v), textoOrigen(v), v.punto_descargue ?? v.obra?.nombre ?? '—', textoMaterial(v), v.equipo?.codigo ?? '', v.equipo?.placa ?? '', 1, Number(v.m3), v.conductor?.nombre ?? '', ESTADOS[v.estado] ?? v.estado, ...items.celdas(v), '']),
        totales: [['Total', '', '', '', '', '', '', '', g.viajes.length, redondo(suma(g.viajes.map((v) => Number(v.m3))), 2), '', '', ...items.columnas.map(() => ''), '']],
      }],
    });
    hojas.push({
      nombre: 'Viajes por día',
      bloques: [{
        columnas: [col('Fecha'), col('Día', 6), ...conViajes.flatMap((m) => [col(`Viajes ${m.codigo}`), col(`Galones ${m.codigo}`, 14, 'numero')])],
        filas: g.dias.map((f) => [fechaCorta(f), diaCorto(f), ...conViajes.flatMap((m): Celda[] => [
          m.viajes.filter((v) => v.fecha === f).length || null,
          gal(suma(m.tanqueos.filter((t) => t.fecha === f).map((t) => Number(t.galones)))) || null,
        ])]),
        totales: [['Total', '', ...conViajes.flatMap((m) => [m.viajes.length, gal(m.pago.total.galones)])]],
      }],
    });
  }

  if (g.buscar.length > 0)
    hojas.push({
      nombre: 'Recibos por buscar',
      bloques: [{
        columnas: [col('#', 5), col('Fecha'), col('Día', 6), col('Equipo', 10), col('Tipo', 18), col('Qué buscar', 44), col('Pista para encontrarlo', 60), col('Encontrado (✔)', 12), col('Dato correcto o nota', 30)],
        filas: g.buscar.map((b, i) => [i + 1, fechaCorta(b.fecha), diaCorto(b.fecha), b.equipo, b.tipo, b.que, b.pista, '', '']),
      }],
    });
  return hojas;
}
