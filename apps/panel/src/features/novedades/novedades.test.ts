import { describe, expect, it } from 'vitest';
import { cierreSchema } from './cierre';
import { diaSiguiente, filtrosAUrl, filtrosDesdeUrl, resultadoDe, textoDecision, textoOrigen, tituloNovedad } from './historial';
import { agruparPorEquipo, porDecidir, textoAntiguedad, textoPlazo, textoReportadaPor, type Novedad } from './novedades';

const nov = (p: Partial<Novedad> & { equipo: Novedad['equipo'] }): Novedad =>
  ({
    id: Math.random().toString(),
    origen: 'preoperacional',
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

describe('HU-41: novedades de campo', () => {
  const ope = { id: 'e3', codigo: 'MN-1', tipo: 'MN', estado: 'operativo' as const };
  const campo = nov({ equipo: ope, origen: 'campo', tipo: 'dano', descripcion: 'Manguera rota', item: null, reporta: { nombre: 'Fredy Pérez' } });

  it('las que esperan decisión van después de los No apto y antes de los demás', () => {
    const g = agruparPorEquipo([nov({ equipo: exc }), campo, nov({ equipo: vol, critico: true })]);
    expect(g.map((x) => x.codigo)).toEqual(['VOL-1', 'MN-1', 'EXC-1']);
    expect([porDecidir(campo), porDecidir({ ...campo, critico: true }), porDecidir(nov({ equipo: exc }))]).toEqual([true, false, false]);
  });

  it('dice qué pasó, de dónde viene y quién la reportó', () => {
    expect(tituloNovedad(campo)).toBe('Manguera rota');
    expect(tituloNovedad(nov({ equipo: exc }))).toBe('1. x');
    expect(textoOrigen(campo)).toBe('Daño');
    expect(textoReportadaPor(campo)).toBe('Reportó Fredy Pérez');
  });

  it('resultado y decisión', () => {
    expect(resultadoDe({ estado: 'abierta', cierre: null })).toBe('abierta');
    expect(resultadoDe({ estado: 'cerrada', cierre: 'descartada' })).toBe('descartada');
    expect(textoDecision({ nota_cierre: 'Ya abrieron', orden_trabajo: null, mecanico_nombre: null })).toBe('Ya abrieron');
    expect(textoDecision({ nota_cierre: null, orden_trabajo: 'OT-4', mecanico_nombre: 'Luis' })).toBe('Orden de trabajo OT-4 · Luis');
  });

  it('los filtros del historial viajan en la URL; un valor raro se descarta', () => {
    const f = filtrosDesdeUrl(new URLSearchParams('vista=historial&resultado=resuelta&origen=x&desde=2026-12-20&hasta=2026-12-01&pagina=2'));
    expect(f).toMatchObject({ resultado: 'resuelta', origen: undefined, desde: '2026-12-01', hasta: '2026-12-20', pagina: 2 });
    expect(filtrosAUrl(f, f.pagina).toString()).toBe('vista=historial&resultado=resuelta&desde=2026-12-01&hasta=2026-12-20&pagina=2');
    expect(diaSiguiente('2026-12-31')).toBe('2027-01-01');
  });
});
