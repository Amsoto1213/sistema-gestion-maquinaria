import { describe, expect, it, vi } from 'vitest';

vi.mock('../../lib/supabase', () => ({ supabase: {} }));

import { armarEquipo, avisoCambio, desdeCambio, diasAbierta, esVehiculo, filtrarEquipos, formVacio, proponerCodigo, puedeManejar, type Equipo } from './equipos';
import { errorObra } from '../catalogos/catalogos';

const base: Equipo = {
  id: 'e1', codigo: 'EXC-01', tipo: 'EXCAVADORA', tipoNombre: 'Excavadora', clase: 'mayor', vehiculo: false, unidad: 'h',
  marca: 'Caterpillar', linea: '320', placa: 'MC0123', modeloAnio: 2019, motor: null, serie: 'CAT0320X',
  estado: 'operativo', estadoManual: 'operativo', lecturaBase: 1000, notas: null, activo: true,
  obraId: 'o1', obra: 'Mahates', operador: 'Fredy Pérez', operadorId: 'p1', tarifa: 140000,
};

describe('proponerCodigo', () => {
  it('propone el siguiente libre del prefijo', () => {
    expect(proponerCodigo('RAN', ['RAN-01', 'RAN-02', 'EXC-09'])).toBe('RAN-03');
    expect(proponerCodigo('CAN', ['RAN-01'])).toBe('CAN-01');
    expect(proponerCodigo('EXC', ['EXC-1', 'EXC-04'])).toBe('EXC-05');
  });
  it('sin prefijo no propone', () => {
    expect(proponerCodigo(null, ['RAN-01'])).toBe('');
  });
});

describe('filtrarEquipos', () => {
  const lista = [base, { ...base, id: 'e2', codigo: 'RAN-01', tipo: 'RANA', obraId: null, obra: null, operador: null, placa: null },
                 { ...base, id: 'e3', codigo: 'VOL-01', activo: false }];
  it('busca sin tildes por operador, placa y serie', () => {
    expect(filtrarEquipos(lista, { texto: 'perez', tipo: '', obra: '', verInactivos: false }).map((e) => e.id)).toEqual(['e1']);
    expect(filtrarEquipos(lista, { texto: 'mc0123', tipo: '', obra: '', verInactivos: false })).toHaveLength(1);
  });
  it('filtra sin obra y oculta los desactivados', () => {
    expect(filtrarEquipos(lista, { texto: '', tipo: '', obra: 'sin', verInactivos: false }).map((e) => e.id)).toEqual(['e2']);
    expect(filtrarEquipos(lista, { texto: '', tipo: '', obra: '', verInactivos: true })).toHaveLength(3);
  });
});

describe('armarEquipo', () => {
  it('normaliza código y placa y convierte números', () => {
    const r = armarEquipo({ ...formVacio(), codigo: ' ran-03 ', tipo: 'RANA', unidad: 'ninguna', placa: 'abc', modelo_anio: '2020', tarifa_hora: '25.000' });
    expect(r.ok).toBe(true);
    if (!r.ok) return;
    expect(r.datos).toMatchObject({ codigo: 'RAN-03', placa: 'ABC', modelo_anio: 2020, tarifa_hora: '25000', marca: null });
    expect(r.datos).toHaveProperty('obra_id', ''); // sin obra fija
  });
  it('lleva el id y la obra al editar', () => {
    const r = armarEquipo({ ...formVacio(), codigo: 'EXC-01', tipo: 'EXCAVADORA', obra_id: 'o1' }, 'e1');
    expect(r.ok && r.datos).toMatchObject({ id: 'e1', obra_id: 'o1', tarifa_hora: '' });
  });
  it('dice qué está mal', () => {
    expect(armarEquipo({ ...formVacio(), codigo: 'EXCAVADORA', tipo: 'EXCAVADORA' })).toEqual({
      ok: false, error: 'El código va como EXC-01: de 2 a 4 letras, guion y número.' });
    expect(armarEquipo({ ...formVacio(), codigo: 'EXC-01', tipo: '' })).toMatchObject({ error: 'Escoja el tipo de equipo.' });
    expect(armarEquipo({ ...formVacio(), codigo: 'EXC-01', tipo: 'EXCAVADORA', modelo_anio: '19' })).toMatchObject({ error: 'Revise el año del modelo.' });
    expect(armarEquipo({ ...formVacio(), codigo: 'EXC-01', tipo: 'EXCAVADORA', tarifa_hora: '12,5' })).toMatchObject({ ok: false });
  });
});

describe('errorObra', () => {
  const ok = { nombre: 'Mahates', direccion: '', contratista: '', responsable: '', inicio: '' };
  it('exige el nombre', () => {
    expect(errorObra({ ...ok, nombre: '  ' })).toBe('Escriba el nombre de la obra.');
    expect(errorObra(ok)).toBeNull();
  });
  it('revisa la fecha', () => {
    expect(errorObra({ ...ok, inicio: '2026-12-17' })).toBeNull();
    expect(errorObra({ ...ok, inicio: '17/12/2026' })).toBe('Revise la fecha de inicio.');
  });
});

describe('HU-06: cambiar el operador', () => {
  const wilson = { id: 'p2', nombre: 'Wilson', rol: 'operador' as const, maquina: 'MT-01' };
  it('avisa quién deja su máquina y quién queda sin máquina', () => {
    expect(avisoCambio(base, wilson)).toBe('Wilson pasa a manejar EXC-01. MT-01 queda sin operador. Fredy Pérez queda sin máquina.');
    expect(avisoCambio({ ...base, operador: null, operadorId: null }, { ...wilson, maquina: null })).toBe('Wilson pasa a manejar EXC-01.');
  });
  it('sin operador', () => {
    expect(avisoCambio(base, null)).toBe('EXC-01 queda sin operador y Fredy Pérez queda sin máquina.');
  });
  it('hoy es ahora mismo; otro día, desde las 00:00 en Colombia', () => {
    expect(desdeCambio('2026-12-17', '2026-12-17')).toBeNull();
    expect(desdeCambio('2026-12-15', '2026-12-17')).toBe('2026-12-15T00:00:00-05:00');
  });
});

describe('HU-28: días de una novedad', () => {
  const n = { item: '3. Frenos', tipo: 'Crítica (NO APTO)', nota: null, abiertaEn: '2026-12-10T12:00:00Z', vecesReportada: 1, abierta: false, ordenTrabajo: 'OT-1', mecanico: 'Luis', corregidaEn: '2026-12-13T15:00:00Z' };
  it('cerrada: de abierta a corregida', () => {
    expect(diasAbierta(n)).toBe(3);
  });
  it('abierta: hasta hoy', () => {
    expect(diasAbierta({ ...n, abierta: true, corregidaEn: null }, new Date('2026-12-17T12:00:00Z'))).toBe(7);
  });
});

describe('puedeManejar', () => {
  it('el mecánico puede tener un vehículo o una máquina', () => {
    expect(puedeManejar({ vehiculo: true }, { rol: 'mecanico' }) && puedeManejar({ vehiculo: false }, { rol: 'mecanico' })).toBe(true);
  });
  it('los vehículos los maneja un conductor y las máquinas un operador', () => {
    expect(puedeManejar({ vehiculo: true }, { rol: 'volquetero' })).toBe(true);
    expect(puedeManejar({ vehiculo: true }, { rol: 'operador' })).toBe(false);
    expect(puedeManejar({ vehiculo: false }, { rol: 'operador' })).toBe(true);
    expect(puedeManejar({ vehiculo: false }, { rol: 'volquetero' })).toBe(false);
    expect(esVehiculo('VL') && esVehiculo('VC') && !esVehiculo('EX') && !esVehiculo(null)).toBe(true);
  });
});
