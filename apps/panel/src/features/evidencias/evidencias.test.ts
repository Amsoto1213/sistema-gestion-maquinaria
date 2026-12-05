import { describe, expect, it } from 'vitest';
import { indexarEvidencias } from './evidencias';

describe('indexarEvidencias', () => {
  it('separa la foto del ítem de la firma del reporte', () => {
    const i = indexarEvidencias([
      { entidadClientId: 'item-1', categoria: 'foto', url: 'u1' },
      { entidadClientId: 'preop-1', categoria: 'firma', url: 'u2' },
    ]);
    expect(i.get('item-1:foto')?.url).toBe('u1');
    expect(i.get('preop-1:firma')?.url).toBe('u2');
    expect(i.get('preop-1:foto')).toBeUndefined();
  });
});
