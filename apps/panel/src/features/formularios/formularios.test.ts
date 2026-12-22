import { describe, expect, it, vi } from 'vitest';

vi.mock('../../lib/supabase', () => ({ supabase: {} }));

import { cambiosDeItems } from '../correcciones/correcciones';
import {
  armarRespuestas,
  CAMPO_NUEVO,
  camposDelReporte,
  errorCampo,
  itemsParaExcel,
  mover,
  sinResponder,
  type Campo,
} from './formularios';

const campo = (id: string, otros: Partial<Campo> = {}): Campo => ({
  id, formulario: 'tanqueo', etiqueta: `Ítem ${id}`, tipo: 'texto', opciones: [], obligatorio: false, llena: 'celular',
  tipos_equipo: [], equipos: [], orden: 1, activo: true, creado_en: '2026-12-22T12:00:00Z', ...otros,
});
const tanqueo = (datos_extra: unknown, otros = {}) => ({
  datos_extra, capturado_en: '2026-12-23T12:00:00Z', equipo: { tipo: 'EXCAVADORA' }, ...otros,
});

describe('HU-33: ítems configurables', () => {
  it('pide nombre y, si es lista, dos opciones distintas', () => {
    expect(errorCampo(CAMPO_NUEVO)).toBe('Escriba el nombre del ítem.');
    expect(errorCampo({ ...CAMPO_NUEVO, etiqueta: 'Bomba' })).toBeNull();
    expect(errorCampo({ ...CAMPO_NUEVO, etiqueta: 'Bomba', tipo: 'lista', opciones: 'Uno\n Uno \n' })).not.toBeNull();
    expect(errorCampo({ ...CAMPO_NUEVO, etiqueta: 'Bomba', tipo: 'lista', opciones: 'Uno\nDos' })).toBeNull();
  });

  it('corre un ítem un lugar, sin salirse de la lista', () => {
    expect(mover(['a', 'b', 'c'], 1, -1)).toEqual(['b', 'a', 'c']);
    expect(mover(['a', 'b'], 1, 1)).toBeNull();
    expect(mover(['a', 'b'], 0, -1)).toBeNull();
  });

  it('un ítem puede ser de una máquina concreta, sola o además de un tipo', () => {
    const campos = [
      campo('todas'), campo('exc02', { equipos: ['e2'] }), campo('mixto', { equipos: ['e2'], tipos_equipo: ['VOLQUETA'] }),
    ];
    const ids = (equipo: { id?: string; tipo?: string } | null) =>
      camposDelReporte(campos, 'tanqueo', tanqueo({}, { equipo })).map((c) => c.id);
    expect(ids({ id: 'e2', tipo: 'EXCAVADORA' })).toEqual(['todas', 'exc02', 'mixto']);
    expect(ids({ id: 'e1', tipo: 'EXCAVADORA' })).toEqual(['todas']);
    expect(ids({ id: 'v1', tipo: 'VOLQUETA' })).toEqual(['todas', 'mixto']);
    expect(ids(null)).toEqual(['todas']);
    expect(sinResponder({ ...campos[1], obligatorio: true }, tanqueo({}, { equipo: { id: 'e1' } }))).toBe(false);
  });

  it('un reporte muestra los ítems que le aplican y los quitados que ya respondió', () => {
    const campos = [
      campo('a'), campo('b', { tipos_equipo: ['VOLQUETA'] }), campo('c', { activo: false }), campo('d', { activo: false }),
      campo('e', { formulario: 'viaje' }),
    ];
    expect(camposDelReporte(campos, 'tanqueo', tanqueo({ c: 'x' })).map((c) => c.id)).toEqual(['a', 'c']);
  });

  it('sin responder: solo lo obligatorio que ya existía cuando se hizo el reporte', () => {
    const c = campo('a', { obligatorio: true });
    expect(sinResponder(c, tanqueo({}))).toBe(true);
    expect(sinResponder(c, tanqueo({ a: false }))).toBe(false);
    expect(sinResponder(c, tanqueo({}, { capturado_en: '2026-12-01T12:00:00Z' }))).toBe(false);
    expect(sinResponder({ ...c, tipos_equipo: ['VOLQUETA'] }, tanqueo({}))).toBe(false);
    expect(sinResponder({ ...c, obligatorio: false }, tanqueo({}))).toBe(false);
  });

  it('la corrección manda solo lo que cambió; vacío borra', () => {
    const campos = [campo('t'), campo('n', { tipo: 'numero' }), campo('s', { tipo: 'si_no' })];
    const r = tanqueo({ t: 'hola', n: 12.5, s: true });
    expect(armarRespuestas(campos, r, { t: 'hola', n: '12,5', s: 'si' })).toEqual({ ok: true, cambios: {} });
    expect(armarRespuestas(campos, r, { t: ' ', n: '13', s: 'no' })).toEqual({ ok: true, cambios: { t: null, n: 13, s: false } });
    expect(armarRespuestas(campos, r, { n: 'doce' })).toEqual({ ok: false, error: 'Revise Ítem n: solo números.' });
  });

  it('el Excel agrega una columna por ítem', () => {
    const campos = [
      campo('a', { obligatorio: true }), campo('n', { tipo: 'numero' }), campo('s', { tipo: 'si_no', activo: false }),
      campo('z', { activo: false }),
    ];
    const filas = [tanqueo({ a: 'Mahates', n: 3, s: true }), tanqueo({})];
    const x = itemsParaExcel(campos, 'tanqueo', filas);
    expect(x.columnas.map((c) => c.titulo)).toEqual(['Ítem a', 'Ítem n', 'Ítem s']);
    expect(filas.map(x.celdas)).toEqual([['Mahates', 3, 'Sí'], ['Sin responder', '', '']]);
  });

  it('el historial dice qué ítem cambió, no todo el grupo', () => {
    expect(cambiosDeItems({ a: 1, b: 'x' }, { a: 2, b: 'x', c: true })).toEqual([
      { campo: 'a', antes: 1, despues: 2 },
      { campo: 'c', antes: undefined, despues: true },
    ]);
  });
});
