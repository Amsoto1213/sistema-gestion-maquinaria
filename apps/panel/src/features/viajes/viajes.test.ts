import { describe, expect, it } from 'vitest';
import { resumirViajes } from './consulta';
import { filasViajesParaExcel } from './excel';
import { textoMaterial } from './formato';

const v = (fecha: string, conductor: string, obra: string, m3: number, estado = 'enviado') => ({
  fecha,
  m3,
  estado,
  conductor: { nombre: conductor },
  obra: { nombre: obra },
});

describe('resumirViajes', () => {
  it('suma viajes y m³ por día, conductor y obra, sin anulados', () => {
    const r = resumirViajes([
      v('2026-12-16', 'Orlando', 'Vía Turbaco', 7.5),
      v('2026-12-16', 'Orlando', 'Vía Turbaco', 6.25),
      v('2026-12-16', 'Orlando', 'Obra Prueba', 7),
      v('2026-12-16', 'Ana', 'Vía Turbaco', 7, 'anulado'),
      v('2026-12-15', 'Ana', 'Vía Turbaco', 8, 'a_revisar'),
    ]);
    expect(r).toEqual([
      { fecha: '2026-12-16', conductor: 'Orlando', obra: 'Obra Prueba', viajes: 1, m3: 7 },
      { fecha: '2026-12-16', conductor: 'Orlando', obra: 'Vía Turbaco', viajes: 2, m3: 13.75 },
      { fecha: '2026-12-15', conductor: 'Ana', obra: 'Vía Turbaco', viajes: 1, m3: 8 },
    ]);
  });
});

describe('textoMaterial', () => {
  it('usa la lista o el texto de Otro', () => {
    expect(textoMaterial({ material: { nombre: 'Zahorra' }, material_otro: null })).toBe('Zahorra');
    expect(textoMaterial({ material: null, material_otro: 'Recebo' })).toBe('Otro: Recebo');
    expect(textoMaterial({ material: null, material_otro: null })).toBe('—');
  });
});

describe('filasViajesParaExcel', () => {
  it('una fila por viaje con m³ como número y la fecha en formato local', () => {
    const [fila] = filasViajesParaExcel([
      {
        id: '1',
        client_id: 'c1',
        fecha: '2026-12-16',
        material_otro: null,
        cantera: 'Turbaco',
        m3: 7.5,
        hora_cargue: null,
        hora_descargue: null,
        punto_cargue: 'K0+100',
        punto_descargue: null,
        receptor_nombre: 'Pedro',
        recibo: 'R-2040',
        numero: 1,
        observaciones: null,
        estado: 'enviado',
        motivo_revision: null,
        capturado_en: '2026-12-16T15:00:00Z',
        recibido_en: '2026-12-16T15:00:05Z',
        material: { nombre: 'Zahorra' },
        datos_extra: {},
        cuenta_id: null,
        equipo: { id: 'v1', codigo: 'VOL-01', tipo: 'VOLQUETA', placa: 'ABC123' },
        obra: { nombre: 'Vía Turbaco' },
        conductor: { nombre: 'Orlando', usuario: 'orlando' },
        hecho_por: { nombre: 'Yomarys' },
      },
    ]);
    expect(fila.slice(0, 8)).toEqual(['16/12/2026', 'Vía Turbaco', 'VOL-01', 'ABC123', 'Orlando', 'Zahorra', 'Turbaco', 7.5]);
    expect(fila[12]).toBe('Pedro');
    expect(fila[14]).toBe('Enviado');
    expect(fila[17]).toBe('R-2040');
    expect(fila[18]).toBe('Yomarys');
  });
});
