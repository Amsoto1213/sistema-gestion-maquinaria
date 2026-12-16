import { describe, expect, it, vi } from 'vitest';

vi.mock('../../lib/supabase', () => ({ supabase: {} }));

import { leerPesos } from './catalogos';
import { textoActividad, valorHoras } from '../reportes/formato';

describe('leerPesos', () => {
  it('acepta puntos de miles y signo de pesos', () => {
    expect(leerPesos('125.000')).toBe(125000);
    expect(leerPesos('$ 90000')).toBe(90000);
  });

  it('rechaza decimales, negativos y texto', () => {
    expect(leerPesos('125000,5')).toBeNull();
    expect(leerPesos('-5')).toBeNull();
    expect(leerPesos('mil')).toBeNull();
    expect(leerPesos('')).toBeNull();
  });
});

describe('textoActividad y valorHoras', () => {
  it('actividad de la lista, escrita o ambas', () => {
    expect(textoActividad({ nombre: 'Compactación' }, null)).toBe('Compactación');
    expect(textoActividad(null, 'Riego')).toBe('Otra: Riego');
    expect(textoActividad(null, null)).toBe('');
  });

  it('valor solo para horas con tarifa', () => {
    expect(valorHoras(8.5, 'h', 100000)).toBe(850000);
    expect(valorHoras(120, 'km', 100000)).toBeNull();
    expect(valorHoras(8, 'h', null)).toBeNull();
    expect(valorHoras(null, 'h', 100000)).toBeNull();
  });
});
