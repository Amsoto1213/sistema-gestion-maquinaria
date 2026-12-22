import { describe, expect, it } from 'vitest';
import { filtrosGeneral } from './consulta';
import { CORTE_INICIAL, errorCorte, periodoDelCorte, ultimosPeriodos } from './cortes';

describe('cortes del reporte general', () => {
  it('por defecto: del 1 al 15 y del 16 a fin de mes; el que está en curso va hasta hoy', () => {
    expect(ultimosPeriodos(4, CORTE_INICIAL, new Date('2026-12-22T17:00:00Z'))).toEqual([
      { desde: '2026-12-16', hasta: '2026-12-22' },
      { desde: '2026-12-01', hasta: '2026-12-15' },
      { desde: '2026-11-16', hasta: '2026-11-30' },
      { desde: '2026-11-01', hasta: '2026-11-15' },
    ]);
  });

  it('pasa de año, respeta febrero y usa el día de Colombia', () => {
    // 1-ene a las 3 a. m. UTC todavía es 31-dic en Colombia.
    expect(ultimosPeriodos(1, CORTE_INICIAL, new Date('2027-01-01T03:00:00Z'))[0]).toEqual({ desde: '2026-12-16', hasta: '2026-12-31' });
    expect(periodoDelCorte('2027-01-01', CORTE_INICIAL)).toEqual({ desde: '2027-01-01', hasta: '2027-01-15' });
    expect(periodoDelCorte('2028-02-20', CORTE_INICIAL)).toEqual({ desde: '2028-02-16', hasta: '2028-02-29' });
  });

  it('otros dos cierres al mes, en cualquier orden y en meses cortos', () => {
    const c = { modo: 'mes' as const, cierres: [20, 5] as [number, number] };
    expect(periodoDelCorte('2026-12-22', c)).toEqual({ desde: '2026-12-21', hasta: '2027-01-05' });
    expect(periodoDelCorte('2026-12-05', c)).toEqual({ desde: '2026-11-21', hasta: '2026-12-05' });
    // 29 y último caen el mismo 28 de febrero: un solo corte.
    expect(periodoDelCorte('2027-02-10', { modo: 'mes', cierres: [29, 31] })).toEqual({ desde: '2027-02-01', hasta: '2027-02-28' });
  });

  it('cada tantos días desde una fecha, hacia adelante y hacia atrás', () => {
    const c = { modo: 'dias' as const, cada: 15, inicio: '2026-12-07' };
    expect(periodoDelCorte('2026-12-21', c)).toEqual({ desde: '2026-12-07', hasta: '2026-12-21' });
    expect(periodoDelCorte('2026-12-22', c)).toEqual({ desde: '2026-12-22', hasta: '2027-01-05' });
    expect(periodoDelCorte('2026-12-06', c)).toEqual({ desde: '2026-11-22', hasta: '2026-12-06' });
  });

  it('no deja guardar un corte que no se entiende', () => {
    expect(errorCorte(CORTE_INICIAL)).toBeNull();
    expect(errorCorte({ modo: 'mes', cierres: [15, 15] })).toMatch('mismo día');
    expect(errorCorte({ modo: 'dias', cada: NaN, inicio: '2026-12-07' })).toMatch('cuántos días');
    expect(errorCorte({ modo: 'dias', cada: 0, inicio: '2026-12-07' })).not.toBeNull();
    expect(errorCorte({ modo: 'dias', cada: 15, inicio: '' })).toMatch('fecha');
  });

  it('el reporte general abre en el corte en curso y respeta las fechas de la URL', () => {
    const ahora = new Date('2026-12-22T17:00:00Z');
    expect(filtrosGeneral(new URLSearchParams(), undefined, ahora)).toMatchObject({ desde: '2026-12-16', hasta: '2026-12-22' });
    expect(filtrosGeneral(new URLSearchParams('desde=2026-12-03&hasta=2026-12-09'), undefined, ahora))
      .toMatchObject({ desde: '2026-12-03', hasta: '2026-12-09' });
  });
});
