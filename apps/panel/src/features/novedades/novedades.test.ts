import { describe, expect, it } from 'vitest';
import { cierreSchema } from './cierre';
import { agruparPorEquipo, textoAntiguedad, textoPlazo, textoReportadaPor, type Novedad } from './novedades';

const nov = (p: Partial<Novedad> & { equipo: Novedad['equipo'] }): Novedad =>
  ({
    id: Math.random().toString(),
    critico: false,
    descripcion: null,
    abierta_en: '2026-12-07T10:00:00Z',
    vence_en: null,
    veces_reportada: 1,
    alerta_vencida_en: null,
    item: { numero: 1, texto: 'x' },
    ...p,
  }) as Novedad;

const exc = { id: 'e1', codigo: 'EXC-1', tipo: 'EXC', estado: 'restringido' as const };
const vol = { id: 'e2', codigo: 'VOL-1', tipo: 'VOL', estado: 'no_apto' as const };

describe('agruparPorEquipo', () => {
  it('No apto primero; dentro del equipo, las críticas y las más viejas primero', () => {
    const g = agruparPorEquipo([
      nov({ equipo: exc, abierta_en: '2026-12-05T10:00:00Z' }),
      nov({ equipo: vol, abierta_en: '2026-12-07T10:00:00Z' }),
      nov({ equipo: vol, critico: true, abierta_en: '2026-12-07T11:00:00Z' }),
      nov({ equipo: vol, abierta_en: '2026-12-06T10:00:00Z' }),
    ]);
    expect(g.map((x) => x.codigo)).toEqual(['VOL-1', 'EXC-1']);
    expect(g[0].novedades.map((n) => [n.critico, n.abierta_en.slice(0, 10)])).toEqual([
      [true, '2026-12-07'],
      [false, '2026-12-06'],
      [false, '2026-12-07'],
    ]);
  });
});

describe('plazos', () => {
  const ahora = new Date('2026-12-07T12:00:00Z');
  it('crítica bloquea; RESTR. vence o venció', () => {
    expect(textoPlazo({ critico: true, vence_en: null }, ahora)).toBe('Bloquea el equipo');
    expect(textoPlazo({ critico: false, vence_en: '2026-12-07T17:00:00Z' }, ahora)).toBe('Vence en 5 h');
    expect(textoPlazo({ critico: false, vence_en: '2026-12-10T12:00:00Z' }, ahora)).toBe('Vence en 3 días');
    expect(textoPlazo({ critico: false, vence_en: '2026-12-07T10:00:00Z' }, ahora)).toBe('Venció hace 2 h');
  });
  it('antigüedad en horas y luego en días', () => {
    expect(textoAntiguedad('2026-12-07T09:00:00Z', ahora)).toBe('3 h');
    expect(textoAntiguedad('2026-12-06T09:00:00Z', ahora)).toBe('1 día');
    expect(textoAntiguedad('2026-12-01T09:00:00Z', ahora)).toBe('6 días');
  });
});

describe('cierreSchema', () => {
  it('pide orden de trabajo y mecánico', () => {
    expect(cierreSchema.safeParse({ ordenTrabajo: ' ', mecanico: 'Juan', corregidaEn: '' }).success).toBe(false);
    expect(cierreSchema.safeParse({ ordenTrabajo: 'OT-12', mecanico: 'Juan', corregidaEn: '' }).success).toBe(true);
  });
});

describe('textoReportadaPor', () => {
  const de = (nombre: string) => ({ operador: { nombre } });

  it('quien la abrió', () => {
    expect(textoReportadaPor({ apertura: de('Fredy Pérez'), ultimo: null })).toBe('Reportó Fredy Pérez');
    expect(textoReportadaPor({ apertura: de('Fredy Pérez'), ultimo: de('Fredy Pérez') })).toBe('Reportó Fredy Pérez');
  });

  it('si otro la volvió a reportar, también el último', () => {
    expect(textoReportadaPor({ apertura: de('Fredy Pérez'), ultimo: de('Wilson Díaz') })).toBe(
      'Reportó Fredy Pérez · último reporte: Wilson Díaz',
    );
  });

  it('sin datos del operador (RLS o dato viejo) no muestra nada', () => {
    expect(textoReportadaPor({ apertura: null, ultimo: null } as unknown as Parameters<typeof textoReportadaPor>[0])).toBe('');
  });
});
