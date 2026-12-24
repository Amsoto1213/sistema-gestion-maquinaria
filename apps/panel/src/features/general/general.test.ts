import { describe, expect, it, vi } from 'vitest';

vi.mock('../../lib/supabase', () => ({ supabase: {} }));

import type { ReporteDiarioFila } from '../reportes/consulta';
import type { TanqueoFila } from '../tanqueos/consulta';
import type { ViajeFila } from '../viajes/consulta';
import { errorFiltros } from './consulta';
import { CONTROLES, TANQUEOS, VIAJES } from './datos-hyn';
import { descanso, diaCorto, festivos } from './festivos';
import { calcular, hojasGeneral, type DatosGeneral } from './general';

const comun = { client_id: 'c', estado: 'enviado' as const, motivo_revision: null, datos_extra: {}, recibido_en: '2026-12-22T00:00:00Z' };
const tanqueos: TanqueoFila[] = TANQUEOS.map(([fecha, recibo, codigo, galones, precio, valor, lectura, hyn], i) => ({
  ...comun, equipo_id: null, obra_id: null, id: `t${i}`, numero: i + 1, fecha, recibo, galones, precio_galon: precio, ciudad: null, valor_cop: Math.round(valor), lectura,
  pagado_hyn: hyn, combustible: 'ACPM', entregado_a_nombre: 'X', capturado_en: `${fecha}T15:00:00Z`,
  equipo: codigo ? { id: codigo, codigo, tipo: 'T', placa: null, unidad: 'h' } : null, obra: { nombre: 'Mahates' }, despachador: null as never, receptor: null, hecho_por: null,
}));
const viajes: ViajeFila[] = VIAJES.map(([fecha, recibo, cantera, material], i) => ({
  ...comun, id: `v${i}`, numero: i + 1, fecha, recibo, cantera, m3: 15, material: { nombre: material }, material_otro: null, hora_cargue: null,
  hora_descargue: null, punto_cargue: null, punto_descargue: null, receptor_nombre: null, observaciones: null,
  capturado_en: `${fecha}T15:00:00Z`, equipo: { id: 'v2', codigo: 'VOL-02', tipo: 'VOLQUETA', placa: 'QJZ862' }, obra: { nombre: 'Mahates' },
  conductor: { nombre: 'X', usuario: 'x' }, cuenta_id: null, hecho_por: null,
}));
const controles: ReporteDiarioFila[] = CONTROLES.map(([fecha, recibo, ini, fin, horas, standby], i) => ({
  ...comun, id: `r${i}`, numero: i + 1, fecha, recibo, lectura_inicial: ini, lectura_final: fin, trabajado: horas, hubo_standby: standby,
  novedades: [], novedad_otro: null, observaciones: null, firmado_en: null, client_id: 'c', representante_nombre: null, representante_cedula: null, representante_firmado_en: null, actividad: null, actividad_otra: null,
  capturado_en: `${fecha}T15:00:00Z`, obra: { nombre: 'San Jacinto', direccion: null, responsable: null, contratista: null },
  equipo: { id: 'cp1', codigo: 'CP-01', tipo: 'VIBROCOMPACTADOR', marca: null, linea: null, placa: null, serie: null, unidad: 'h', tarifa: null },
  hecho_por: null, operario_firmado_en: null, operario_panel: null, obra_panel: null,
  operador: { nombre: 'X', usuario: 'x', cedula: null }, cuenta_id: null,
}));
const datos = (d: Partial<DatosGeneral>): DatosGeneral => ({
  desde: '2026-12-02', hasta: '2026-12-21', controles: [], tanqueos: [], viajes: [], campos: [], maquina: null, ...d,
});
const HOY = '2026-12-22';

describe('HU-35: los mismos totales de los archivos de H&N', () => {
  it('Mahates, tanqueos: 27, 803,776 galones, $8.752.532 y $7.343.332 por cobrar', () => {
    const d = datos({ tanqueos });
    const g = calcular(d, HOY);
    const hojas = hojasGeneral(d, g);
    const combustible = hojas[0].bloques.find((b) => b.titulo === 'Combustible por equipo')!;
    expect(combustible.totales).toEqual([['Total', '', 27, 803.776, 8752532, 1409200, 7343332, 0]]);
    expect(combustible.filas.map((f) => [f[0], ...f.slice(2)])).toEqual([
      ['CP-02', 4, 95, 1043000, 271000, 772000, 0],
      ['MN-04', 7, 107.8, 1175152, 216800, 958352, 0],
      ['MN-05', 3, 40, 433600, 216800, 216800, 0],
      ['MT-01', 5, 171, 1860240, 487800, 1372440, 0],
      ['VOL-02', 4, 221.4, 2399976, 0, 2399976, 0],
      ['—', 4, 168.576, 1840564, 216800, 1623764, 0],
    ]);
    expect(hojas[0].bloques.find((b) => b.titulo === 'Galones por precio')!.filas).toEqual([[10840, 23, 683.776], [11170, 4, 120]]);
    const hoja = hojas.find((h) => h.nombre === 'Combustible')!.bloques[0];
    expect(hoja.filas).toHaveLength(27);
    // Cada renglón, también los de totales, tiene una celda por columna.
    for (const f of [...hoja.filas, ...hoja.totales!]) expect(f).toHaveLength(hoja.columnas.length);
    expect(String(hoja.totales![1][10]).replace('Recibos: ', '').split(', ').sort()).toEqual(['189', '190', '191', '192', '193']);
  });

  it('Mahates, volqueta: 32 viajes en 11 días, 1.160 km y 6,99 km por galón', () => {
    const d = datos({ hasta: '2026-12-20', viajes, tanqueos: tanqueos.filter((t) => t.equipo?.codigo === 'VOL-02') });
    const g = calcular(d, HOY);
    const bloques = hojasGeneral(d, g)[0].bloques;
    expect(bloques.find((b) => b.titulo === 'Viajes por volqueta')!.filas).toEqual([
      ['VOL-02', 'QJZ862', 11, 32, 480, 221.4, 2399976, 6.92, 1160, 6.99],
    ]);
    expect(g.origenes.map((o) => [o.origen, o.material, o.viajes])).toEqual([
      ['ARROYO HONDO', 'CRUDO', 12], ['ARROYO HONDO', 'SUB BASE', 10], ['Obra Mahates', 'CEMENTO', 8], ['Obra Mahates', 'RESIDUO DE EXCAVACION', 2],
    ]);
  });

  it('San Jacinto, CP-01: 7 recibos, 1,4 horas y 5 días por buscar, sin los domingos', () => {
    const d = datos({ desde: '2026-12-07', hasta: '2026-12-20', controles, maquina: { codigo: 'CP-01', tipo: 'VIBROCOMPACTADOR', vehiculo: false } });
    const g = calcular(d, HOY);
    expect(g.maquinas[0]).toMatchObject({ diasConRegistro: 7, diasConHoras: 1, trabajado: 1.4, inicial: 496.8, final: 498.2 });
    expect(g.buscar.map((b) => [b.fecha.slice(8), b.tipo])).toEqual([
      ['08', 'Confirmar'], ['16', 'Recibo de horas'], ['17', 'Recibo de horas'], ['18', 'Recibo de horas'], ['19', 'Recibo de horas'],
    ]);
    expect(g.buscar[0].que).toBe('Recibo de horas del 08/12 (Festivo: Inmaculada Concepción)');
    expect(g.buscar[0].pista).toBe('Anterior 3094 (07/12, final 496,8); siguiente 3095 (09/12, inicial 496,8)');
    expect(hojasGeneral(d, g).map((h) => h.nombre)).toEqual(['Resumen', 'Horas máquina', 'Recibos por buscar']);
  });
});

describe('reglas del reporte general', () => {
  it('sin marcar quién pagó no cuenta como pagado por H&N ni como por cobrar', () => {
    const [a, b, c] = tanqueos;
    const d = datos({ tanqueos: [{ ...a, pagado_hyn: true }, { ...b, pagado_hyn: false }, { ...c, pagado_hyn: null }] });
    const hojas = hojasGeneral(d, calcular(d, HOY));
    const totales = hojas.find((h) => h.nombre === 'Combustible')!.bloques[0].totales!;
    expect(totales.map((f) => f[0])).toEqual(['Total', 'Pagado por H&N', 'Por cobrar', 'Sin marcar quién pagó']);
    expect(totales[2][10]).toBe(`Recibos: ${b.recibo}`);
    expect(totales[3][10]).toBe(`Recibos: ${c.recibo}`);
    expect(totales[1][8] as number + (totales[2][8] as number) + (totales[3][8] as number)).toBe(totales[0][8]);
  });

  it('los anulados no cuentan y lo dudoso va a recibos por buscar; sin recibo en papel vale el número propio (HU-38)', () => {
    const [a, b, c] = tanqueos;
    const g = calcular(datos({ tanqueos: [{ ...a, estado: 'anulado' }, { ...b, recibo: null }, { ...c, estado: 'a_revisar', motivo_revision: 'recibo repetido' }] }), HOY);
    expect(g.pago.total.tanqueos).toBe(2);
    expect(g.buscar.map((x) => x.tipo).sort()).toEqual(['Dato por revisar']);
    expect(hojasGeneral(datos({}), g).find((h) => h.nombre === 'Combustible')!.bloques[0].filas[0][2]).toBe('T-0002');
  });

  it('no pide recibos de días que no han llegado ni de los que estuvo en otra obra', () => {
    const d = datos({ desde: '2026-12-07', hasta: '2026-12-31', controles, enOtraObra: new Map([['CP-01|2026-12-16', 'Mahates']]) });
    const g = calcular(d, '2026-12-17');
    expect(g.buscar.map((b) => b.fecha)).toEqual(['2026-12-08']);
    const filas = hojasGeneral(d, g).find((h) => h.nombre === 'Horas máquina')!.bloques[0].filas;
    expect(filas.find((f) => f[0] === '16/12/2026')![7]).toBe('En otra obra: Mahates');
  });

  it('no faltan los domingos, el día de hoy ni los días con la máquina parada, y la hoja dice por qué', () => {
    const d = datos({ desde: '2026-12-07', hasta: '2026-12-31', controles, paradas: new Set(['CP-01|2026-12-16', 'CP-01|2026-12-17']) });
    const g = calcular(d, '2026-12-19');
    expect(g.maquinas[0].sinRegistro).toEqual(['2026-12-08', '2026-12-18']);
    expect(g.buscar.map((b) => b.fecha)).toEqual(['2026-12-08', '2026-12-18']);
    const hojas = hojasGeneral(d, g);
    expect(hojas[0].bloques[0].filas[0][4]).toBe(2);
    const texto = (f: string) => hojas.find((h) => h.nombre === 'Horas máquina')!.bloques[0].filas.find((x) => x[0] === f)?.[7];
    expect([texto('13/12/2026'), texto('16/12/2026'), texto('18/12/2026'), texto('19/12/2026')]).toEqual(['Domingo', 'Máquina parada', 'Sin registro', undefined]);
  });

  it('a una volqueta elegida sin reportes no se le piden recibos de horas', () => {
    expect(calcular(datos({ maquina: { codigo: 'VOL-01', tipo: 'VOLQUETA', vehiculo: true } }), HOY).buscar).toEqual([]);
  });

  it('pide obra o máquina y máximo tres meses', () => {
    const f = { desde: '2026-12-01', hasta: '2026-12-21', obra: '', equipo: '' };
    expect(errorFiltros(f)).toBe('Elija una obra o una máquina.');
    expect(errorFiltros({ ...f, obra: 'x' })).toBeNull();
    expect(errorFiltros({ ...f, obra: 'x', desde: '2026-01-01' })).not.toBeNull();
  });
});

describe('festivos de Colombia', () => {
  it('fijos, de lunes y de Semana Santa', () => {
    const f = festivos(2026);
    expect(f.size).toBe(18);
    for (const x of ['2026-01-12', '2026-04-02', '2026-04-03', '2026-05-18', '2026-06-08', '2026-06-15', '2026-11-16', '2026-12-08'])
      expect(f.has(x), x).toBe(true);
    expect(descanso('2026-12-13')).toBe('Domingo');
    expect(descanso('2026-12-14')).toBeNull();
    expect(diaCorto('2026-12-16')).toBe('MIÉ');
  });
});
