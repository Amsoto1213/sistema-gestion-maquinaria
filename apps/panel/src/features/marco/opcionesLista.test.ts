import { describe, expect, it } from 'vitest';
import { buscar, mover, sitioDeLista } from './opcionesLista';

const o = (texto: string, apagada = false) => ({ valor: texto, texto, apagada });

describe('lista desplegable', () => {
  it('se abre debajo del campo, o encima si abajo no cabe, y nunca lo tapa', () => {
    expect(sitioDeLista({ left: 10, top: 100, bottom: 134, width: 160 }, 800, 40)).toEqual({ left: 10, minWidth: 160, top: 138, maxHeight: 320 });
    expect(sitioDeLista({ left: 10, top: 700, bottom: 734, width: 160 }, 800, 40)).toEqual({ left: 10, minWidth: 160, bottom: 104, maxHeight: 320 });
    expect(sitioDeLista({ left: 10, top: 700, bottom: 734, width: 160 }, 800, 1).top).toBe(738);
  });

  it('las flechas saltan las apagadas y se quedan en los extremos', () => {
    const lista = [o('Escoja', true), o('EXC-01'), o('EXC-02', true), o('VOL-01')];
    expect(mover(lista, 1, 1)).toBe(3);
    expect(mover(lista, 1, -1)).toBe(1);
    expect(mover(lista, 3, 1)).toBe(3);
  });

  it('busca por lo que se escribe, sin tildes', () => {
    const lista = [o('Todas'), o('EXC-01 · Excavadora'), o('Óscar')];
    expect(buscar(lista, 'exc')).toBe(1);
    expect(buscar(lista, 'os')).toBe(2);
    expect(buscar(lista, 'z')).toBe(-1);
  });
});
