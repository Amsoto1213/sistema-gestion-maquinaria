import { describe, expect, it } from 'vitest';
import { cambiaronFiltros, filtrosAUrl, filtrosDesdeUrl, mismoTipo, urlDelFormulario } from './filtros';

const OBRA = '0b5f3c1e-8a7d-4f2e-9c1b-2d3e4f5a6b7c';

describe('filtrosDesdeUrl', () => {
  it('sin parámetros: control diario, página 1, sin filtros', () => {
    expect(filtrosDesdeUrl(new URLSearchParams())).toEqual({
      tipo: 'control_diario',
      pagina: 1,
      obra: undefined,
      equipo: undefined,
      persona: undefined,
      desde: undefined,
      hasta: undefined,
      vobo: undefined,
      pago: undefined,
    });
  });

  it('lee los filtros válidos', () => {
    const f = filtrosDesdeUrl(new URLSearchParams(`obra=${OBRA}&desde=2026-11-01&hasta=2026-11-03&pagina=2`));
    expect(f.obra).toBe(OBRA);
    expect(f.desde).toBe('2026-11-01');
    expect(f.hasta).toBe('2026-11-03');
    expect(f.pagina).toBe(2);
  });

  it('descarta valores raros en vez de fallar', () => {
    const f = filtrosDesdeUrl(new URLSearchParams('obra=no-es-uuid&desde=ayer&pagina=-3&tipo=otro'));
    expect(f.obra).toBeUndefined();
    expect(f.desde).toBeUndefined();
    expect(f.pagina).toBe(1);
    expect(f.tipo).toBe('control_diario');
  });

  it('un rango al revés se corrige', () => {
    const f = filtrosDesdeUrl(new URLSearchParams('desde=2026-11-05&hasta=2026-11-01'));
    expect(f.desde).toBe('2026-11-01');
    expect(f.hasta).toBe('2026-11-05');
  });
});

describe('filtrosAUrl', () => {
  it('omite los valores por defecto', () => {
    expect(filtrosAUrl({ tipo: 'control_diario', pagina: 1 }).toString()).toBe('');
  });

  it('ida y vuelta conserva los filtros', () => {
    const params = filtrosAUrl({ obra: OBRA, desde: '2026-11-01', pagina: 3 });
    const f = filtrosDesdeUrl(params);
    expect(f.obra).toBe(OBRA);
    expect(f.desde).toBe('2026-11-01');
    expect(f.pagina).toBe(3);
  });
});

describe('filtro de Vo.Bo. (preoperacional)', () => {
  it('lee pendiente o dado y descarta lo demás', () => {
    expect(filtrosDesdeUrl(new URLSearchParams('tipo=preoperacional&vobo=pendiente')).vobo).toBe('pendiente');
    expect(filtrosDesdeUrl(new URLSearchParams('vobo=dado')).vobo).toBe('dado');
    expect(filtrosDesdeUrl(new URLSearchParams('vobo=quizas')).vobo).toBeUndefined();
  });

  it('viaja en la URL con el tipo', () => {
    expect(filtrosAUrl({ tipo: 'preoperacional', vobo: 'pendiente', pagina: 1 }).toString()).toBe(
      'tipo=preoperacional&vobo=pendiente',
    );
  });
});

describe('filtrado automático', () => {
  const vacio = filtrosDesdeUrl(new URLSearchParams());

  it('el formulario igual a la URL no cambia nada (no vuelve a la página 1)', () => {
    const actuales = filtrosDesdeUrl(new URLSearchParams(`obra=${OBRA}&pagina=3`));
    expect(cambiaronFiltros({ tipo: 'control_diario', obra: OBRA, equipo: '', persona: '', desde: '', hasta: '', vobo: '' }, actuales)).toBe(false);
  });

  it('un filtro nuevo cambia la URL y vuelve a la página 1', () => {
    const form = { tipo: 'control_diario', obra: OBRA, desde: '2026-12-01' };
    expect(cambiaronFiltros(form, vacio)).toBe(true);
    expect(urlDelFormulario(form).toString()).toBe(`obra=${OBRA}&desde=2026-12-01`);
  });

  it('el Vo.Bo. solo cuenta en el preoperacional', () => {
    expect(urlDelFormulario({ tipo: 'control_diario', vobo: 'pendiente' }).toString()).toBe('');
    expect(cambiaronFiltros({ tipo: 'control_diario', vobo: 'pendiente' }, vacio)).toBe(false);
    expect(urlDelFormulario({ tipo: 'preoperacional', vobo: 'pendiente' }).toString()).toBe('tipo=preoperacional&vobo=pendiente');
  });

  it('quién pagó solo cuenta en los tanqueos', () => {
    expect(urlDelFormulario({ tipo: 'tanqueos', pago: 'sin_marcar' }).toString()).toBe('tipo=tanqueos&pago=sin_marcar');
    expect(urlDelFormulario({ tipo: 'viajes', pago: 'hyn' }).toString()).toBe('tipo=viajes');
    expect(filtrosDesdeUrl(new URLSearchParams('tipo=tanqueos&pago=otro')).pago).toBeUndefined();
  });

  it('al cambiar de tipo no se reusan las filas del anterior', () => {
    const tanqueos = filtrosDesdeUrl(new URLSearchParams('tipo=tanqueos'));
    const control = filtrosDesdeUrl(new URLSearchParams());
    expect(mismoTipo(['reportes', tanqueos], control)).toBe(false);
    expect(mismoTipo(['reportes', { ...tanqueos, pagina: 2 }], tanqueos)).toBe(true);
    expect(mismoTipo(undefined, control)).toBe(false);
  });

  it('fechas al revés se intercambian igual que en la URL', () => {
    expect(urlDelFormulario({ desde: '2026-12-10', hasta: '2026-12-01' }).toString()).toBe('desde=2026-12-01&hasta=2026-12-10');
  });
});
