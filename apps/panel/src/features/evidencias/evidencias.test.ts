import { describe, expect, it } from 'vitest';
import { firmaDe, indexarEvidencias } from './evidencias';

describe('indexarEvidencias', () => {
  it('separa la foto del ítem de la firma del reporte', () => {
    const i = indexarEvidencias([
      { entidadClientId: 'item-1', categoria: 'foto', orden: 1, url: 'u1' },
      { entidadClientId: 'preop-1', categoria: 'firma', orden: 1, url: 'u2' },
    ]);
    expect(i.get('item-1:foto')?.url).toBe('u1');
    expect(i.get('preop-1:firma')?.url).toBe('u2');
    expect(i.get('preop-1:foto')).toBeUndefined();
  });
});

describe('firmaDe (HU-37)', () => {
  it('no confunde la firma del operario con la de la obra', () => {
    const solo = [{ entidadClientId: 'r', categoria: 'firma', orden: 2, url: 'obra' }];
    expect(firmaDe(solo, 'operario')).toBeNull();
    expect(firmaDe(solo, 'representante')).toBe('obra');
    expect(firmaDe(solo, 'recibe')).toBeNull();
    expect(firmaDe(solo, 'reporta')).toBe('obra');
  });
});
