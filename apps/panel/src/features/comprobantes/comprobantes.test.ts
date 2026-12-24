import { inflateRawSync } from 'node:zlib';
import { describe, expect, it } from 'vitest';
import type { ReporteDiarioFila } from '../reportes/consulta';
import type { TanqueoFila } from '../tanqueos/consulta';
import type { ViajeFila } from '../viajes/consulta';
import { avisosDe, claveFirma, conFirmasDePanel, correcciones, pieDe, reciboHoras, recibosDe, reciboTanqueo, reciboViaje, type Recibo } from './comprobantes';
import { armarWord, tamanoPng } from './word';

const control: ReporteDiarioFila = {
  id: 'r1', client_id: 'c1', fecha: '2026-12-21', lectura_inicial: 4961.7, lectura_final: 4963.5, trabajado: 1.8, hubo_standby: true,
  numero: 12, novedades: ['varado_combustible', 'lluvia'], novedad_otro: null, observaciones: null, estado: 'enviado', motivo_revision: null, firmado_en: null,
  representante_nombre: 'Ing. Mejía', representante_cedula: '123', representante_firmado_en: '2026-12-22T15:00:00Z', capturado_en: '2026-12-21T22:10:00Z',
  recibido_en: '2026-12-21T22:11:00Z', hecho_por: null, operario_firmado_en: null, operario_panel: null, obra_panel: null, actividad_otra: null, recibo: null, datos_extra: {}, cuenta_id: null, actividad: { nombre: 'Cargue de material' },
  equipo: { id: 'e', codigo: 'MN-05', tipo: 'MINICARGADOR', marca: null, linea: null, placa: null, serie: 'SN-9', unidad: 'h', tarifa: null },
  obra: { nombre: 'Mahates', direccion: 'Vía Mahates', responsable: null, contratista: null }, operador: { nombre: 'Operador Uno', usuario: 'op', cedula: null },
};
const viaje: ViajeFila = {
  id: 'v1', client_id: 'cv', fecha: '2026-12-19', material_otro: null, cantera: 'Obra', m3: 15, hora_cargue: '2026-12-19T13:10:00Z', hora_descargue: null,
  punto_cargue: null, punto_descargue: 'K2+300', receptor_nombre: 'Pedro', recibo: '2040', numero: 7, observaciones: 'Llovió (sin firma de quien recibe)', estado: 'a_revisar',
  motivo_revision: 'x', capturado_en: '2026-12-19T14:31:00Z', recibido_en: '2026-12-19T14:31:00Z', datos_extra: {}, cuenta_id: null,
  material: { nombre: 'Subbase' }, equipo: { id: 'v', codigo: 'VOL-02', tipo: 'VOLQUETA', placa: 'QJZ862' }, obra: { nombre: 'Mahates' }, conductor: { nombre: 'Conductor Uno', usuario: 'c' }, hecho_por: null,
};
const tanqueo: TanqueoFila = {
  id: 't1', client_id: 'ct', equipo_id: 'e1', obra_id: 'o1', fecha: '2026-12-21', lectura: 155.2, combustible: 'ACPM', galones: 14, precio_galon: 10840, ciudad: 'Mahates', valor_cop: null, recibo: null, numero: 3,
  pagado_hyn: null, entregado_a_nombre: 'Fredy (sin firma de quien recibe)', estado: 'enviado', motivo_revision: null, capturado_en: '2026-12-21T19:20:00Z', recibido_en: '2026-12-21T19:20:00Z',
  datos_extra: {}, equipo: { id: 'e', codigo: 'CP-01', tipo: 'VIBROCOMPACTADOR', placa: null, unidad: 'h' }, obra: { nombre: 'Mahates' }, despachador: { nombre: 'Encargado' }, receptor: null, hecho_por: null,
};
const casilla = (r: Recibo, etiqueta: string) => r.casillas.flat().find((c) => c.etiqueta === etiqueta)?.valor;

describe('HU-39: cada recibo con lo que dice el reporte', () => {
  it('horas: standby, novedades y las dos firmas; lo que no hay va en blanco', () => {
    expect(reciboHoras({ ...control, hecho_por: { nombre: 'Yomarys' } }).pie).toMatch(/^Control hecho en la oficina por Yomarys el /);
    const r = reciboHoras(control);
    expect(r.numero).toBe('H-0012');
    expect(casilla(r, 'Horas trabajadas')).toBe('1,8');
    expect(casilla(r, 'Standby')).toBe('Sí');
    expect(casilla(r, 'Varado')).toBe('☒');
    expect(casilla(r, 'Mantenimiento')).toBe('☐');
    expect(casilla(r, 'Otro')).toBe('☒ Lluvia');
    expect(casilla(r, 'Serie o placa')).toBe('SN-9');
    expect(casilla(r, 'Observaciones')).toBe('');
    expect(r.firmas.map((f) => [f.nombre, f.cedula])).toEqual([['Operador Uno', ''], ['Ing. Mejía', '123']]);
    expect(r.pie).toContain('La obra firmó el 22/12/2026.');
    expect(r.pie).not.toContain('En la oficina');
    expect(reciboHoras({ ...control, operario_panel: { nombre: 'Yomarys' } }).pie).toMatch(/En la oficina firmó el operario\.$/);
    expect(reciboHoras({ ...control, operario_panel: { nombre: 'Yomarys' }, obra_panel: { nombre: 'Yomarys' } }).pie).toMatch(/firmaron el operario y el representante de la obra\.$/);
    const sinFirma = reciboHoras({ ...control, representante_nombre: null, representante_cedula: null, representante_firmado_en: null });
    expect(sinFirma.firmas[1].nombre).toBe('');
  });

  it('viaje: manda la remisión en papel; "Obra" es la misma obra; nadie de la cantera firma', () => {
    const r = reciboViaje(viaje);
    expect(r.numero).toBe('2040');
    expect(casilla(r, 'Cantera')).toBe('Obra Mahates');
    expect(casilla(r, 'Hora de descargue')).toBe('');
    expect(casilla(r, 'Observaciones')).toBe('Llovió');
    expect(r.firmas[0]).toMatchObject({ rotulo: 'Despachado por', nombre: '', orden: null });
  });

  it('tanqueo: valor por galones × precio y la nota de "sin firma" no va en el nombre', () => {
    const r = reciboTanqueo(tanqueo);
    expect(casilla(r, 'Valor total')).toBe('$151.760');
    expect(casilla(r, 'Horómetro')).toBe('155,2');
    expect(casilla(r, 'Kilometraje')).toBe('');
    expect(casilla(r, 'Ciudad')).toBe('Mahates');
    expect(casilla(r, 'Precio del galón')).toMatch(/10\.840/);
    expect(r.firmas[1].nombre).toBe('Fredy');
    expect(casilla(reciboTanqueo({ ...tanqueo, equipo: null, lectura: null }), 'Equipo')).toBe('Bodega');
  });

  it('viaje y tanqueo creados en la oficina: el pie dice quién y cuándo, y sin hora va en blanco', () => {
    const hecho_por = { nombre: 'Yomarys' };
    expect(reciboViaje({ ...viaje, hecho_por, recibido_en: '2026-12-24T14:00:00Z' }).pie).toBe('Viaje hecho en la oficina por Yomarys el 24/12/2026.');
    const sinHora = { ...tanqueo, hecho_por, capturado_en: '2026-12-21T05:00:00+00:00', recibido_en: '2026-12-24T14:00:00Z' };
    const r = reciboTanqueo(sinHora);
    expect(r.pie).toBe('Tanqueo hecho en la oficina por Yomarys el 24/12/2026.');
    expect(casilla(r, 'Hora')).toBe('');
    expect(casilla(reciboTanqueo({ ...sinHora, capturado_en: '2026-12-21T19:20:00Z' }), 'Hora')).not.toBe('');
  });
});

describe('firmas hechas en el panel', () => {
  it('el pie del viaje y del tanqueo dice quién firmó en la oficina', () => {
    const r = conFirmasDePanel(recibosDe({ controles: [control], viajes: [viaje], tanqueos: [tanqueo] }), new Set([claveFirma('cv', 1), claveFirma('cv', 2), claveFirma('ct', 2), claveFirma('c1', 1)]));
    expect(r[0].pie).not.toContain('En la oficina');
    expect(r[1].pie).toMatch(/En la oficina firmaron el conductor y quien recibió\.$/);
    expect(r[2].pie).toMatch(/En la oficina firmó quien despachó\.$/);
  });
});

describe('HU-39: avisos antes de descargar', () => {
  const recibos = recibosDe({ controles: [control], viajes: [viaje], tanqueos: [tanqueo] });
  it('cuenta lo que va sin firma, lo que está por revisar y los días sin reporte', () => {
    const firmas = new Map([[claveFirma('c1', 1), 'a'], [claveFirma('cv', 1), 'b'], [claveFirma('cv', 2), 'c'], [claveFirma('ct', 2), 'd']]);
    expect(avisosDe(recibos, firmas, [{ equipo: 'MN-05', dias: ['2026-12-18', '2026-12-19'] }])).toEqual([
      '1 recibo de horas va sin la firma del representante de la obra.',
      '1 recibo va sin la firma del operario, del conductor, del encargado o de quien recibe.',
      '1 recibo está por revisar.',
      'MN-05 no tiene control diario los días 18/12, 19/12.',
    ]);
  });
  it('sin recibos de horas no habla de días sin control, y con todo firmado no avisa', () => {
    expect(avisosDe([reciboTanqueo(tanqueo)], new Map([[claveFirma('ct', 1), 'a'], [claveFirma('ct', 2), 'b']]), [{ equipo: 'X', dias: ['2026-12-18'] }])).toEqual([]);
  });
});

describe('HU-39: corregidos', () => {
  it('solo cuenta lo que cambia el recibo, con la última fecha', () => {
    const m = correcciones('horas', [
      { registro_id: 'r1', hecho_en: '2026-12-21T15:00:00Z', despues: { lectura_final: 1 } },
      { registro_id: 'r1', hecho_en: '2026-12-22T15:00:00Z', despues: { observaciones: 'x' } },
      { registro_id: 'r1', hecho_en: '2026-12-23T15:00:00Z', despues: { cuenta_id: 'x' } },
      { registro_id: 'r2', hecho_en: '2026-12-23T15:00:00Z', despues: { representante_nombre: 'x' } },
    ]);
    expect([...m.keys()]).toEqual(['r1']);
    expect(pieDe(reciboHoras(control), m.get('r1'))).toMatch(/Corregido el 22\/12\/2026\.$/);
  });
});

describe('HU-39: el Word', () => {
  const PNG = new Uint8Array(Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAIAAAABCAQAAABeK7cBAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=', 'base64'));
  /** El texto del documento dentro del .docx (un zip). */
  const documento = (docx: Buffer) => {
    const nombre = docx.indexOf('word/document.xml');
    const inicio = nombre + docx.readUInt16LE(nombre - 4) + docx.readUInt16LE(nombre - 2);
    return inflateRawSync(docx.subarray(inicio)).toString('utf8');
  };
  it('lee el tamaño de la firma para no deformarla', () => {
    expect(tamanoPng(PNG)).toEqual({ ancho: 2, alto: 1 });
    expect(tamanoPng(new Uint8Array([1, 2, 3]))).toBeNull();
  });
  it('lleva los tres recibos y solo las firmas que existen', async () => {
    const { Packer } = await import('docx');
    const recibos = recibosDe({ controles: [control], viajes: [viaje], tanqueos: [tanqueo] });
    const xml = documento(await Packer.toBuffer(await armarWord(recibos, new Map(), new Map([[claveFirma('c1', 1), PNG]]), PNG)));
    for (const t of ['H-0012', '2040', 'T-0003', 'Conductor Uno', 'NIT 901.706.400-2']) expect(xml).toContain(t);
    // Tres símbolos de H&N y una firma.
    expect(xml.match(/<w:drawing>/g)).toHaveLength(4);
    expect(xml).toContain('Firma operario: Operador Uno');
  });
});
