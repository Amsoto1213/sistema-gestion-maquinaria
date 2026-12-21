import { describe, expect, it, vi } from 'vitest';

vi.mock('../../lib/supabase', () => ({ supabase: {} }));

import { filtrarPersonas, finDelDia, maquinasParaPermiso, sugerirUsuario, type MaquinaPermiso, type Persona } from './usuarios';

const base: Persona = { id: '1', usuario: 'gabriel.reyes', nombre: 'Gabriel Reyes', cedula: '1047', telefono: null, rol: 'combustible', activo: true, obra: 'Obra Prueba', equipo: null, permisos: [] };
const personas: Persona[] = [
  base,
  { ...base, id: '2', usuario: 'fredy', nombre: 'Fredy Muñoz', rol: 'operador', obra: 'Mahates', equipo: 'EXC-01', cedula: null },
  { ...base, id: '3', usuario: 'calixto', nombre: 'Calixto Pérez', rol: 'volquetero', activo: false, equipo: 'VH-02' },
];

describe('sugerirUsuario', () => {
  it('nombre y primer apellido, sin tildes ni eñes', () => {
    expect(sugerirUsuario('Gabriel Reyes Pérez')).toBe('gabriel.reyes');
    expect(sugerirUsuario('  José  Muñoz ')).toBe('jose.munoz');
    expect(sugerirUsuario('Dilia')).toBe('dilia');
  });
});

describe('filtrarPersonas', () => {
  it('oculta las desactivadas salvo que se pidan', () => {
    expect(filtrarPersonas(personas, '', '', false).map((p) => p.id)).toEqual(['1', '2']);
    expect(filtrarPersonas(personas, '', '', true)).toHaveLength(3);
  });

  it('busca por nombre sin tildes, máquina o cédula, y por rol', () => {
    expect(filtrarPersonas(personas, 'munoz', '', false).map((p) => p.id)).toEqual(['2']);
    expect(filtrarPersonas(personas, 'exc-01', '', false).map((p) => p.id)).toEqual(['2']);
    expect(filtrarPersonas(personas, '1047', '', false).map((p) => p.id)).toEqual(['1']);
    expect(filtrarPersonas(personas, '', 'combustible', false).map((p) => p.id)).toEqual(['1']);
  });
});

describe('finDelDia', () => {
  it('fin del día en Colombia o sin fecha', () => {
    expect(finDelDia('2027-01-31')).toBe('2027-01-31T23:59:59-05:00');
    expect(finDelDia('')).toBeNull();
    expect(() => finDelDia('31/01/2027')).toThrow('Fecha inválida.');
  });
});

describe('maquinasParaPermiso', () => {
  const maquinas: MaquinaPermiso[] = [
    { id: 'a', codigo: 'EXC-01', tipoNombre: 'Excavadora', placa: null, obra: 'Mahates', activo: true },
    { id: 'b', codigo: 'VL-02', tipoNombre: 'Camioneta', placa: 'UEX240', obra: null, activo: true },
    { id: 'c', codigo: 'MN-03', tipoNombre: 'Minicargador', placa: null, obra: 'Mahates', activo: false },
  ];

  it('solo las activas que aún no tiene', () => {
    const permisos = [{ id: 'p', equipoId: 'a', equipo: 'EXC-01', hasta: null }];
    expect(maquinasParaPermiso(maquinas, permisos, '').map((m) => m.id)).toEqual(['b']);
    expect(maquinasParaPermiso(maquinas, [], '').map((m) => m.id)).toEqual(['a', 'b']);
  });

  it('busca por código, tipo, placa u obra, sin tildes', () => {
    expect(maquinasParaPermiso(maquinas, [], 'uex').map((m) => m.id)).toEqual(['b']);
    expect(maquinasParaPermiso(maquinas, [], 'MAHATES').map((m) => m.id)).toEqual(['a']);
    expect(maquinasParaPermiso(maquinas, [], 'sin obra').map((m) => m.id)).toEqual(['b']);
    expect(maquinasParaPermiso(maquinas, [], 'excavadora').map((m) => m.id)).toEqual(['a']);
  });
});
