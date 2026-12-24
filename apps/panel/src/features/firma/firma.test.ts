import { describe, expect, it } from 'vitest';
import { formularioAdjunto } from './firma';

describe('formularioAdjunto', () => {
  it('arma los campos que espera subir-adjunto', async () => {
    const png = new Blob(['firma'], { type: 'image/png' });
    const f = formularioAdjunto({
      archivo: png,
      nombre: 'firma.png',
      entidad: 'reporte_diario',
      entidadClientId: '0b6a2f9e-1c3d-4e5f-8a9b-0c1d2e3f4a5b',
      categoria: 'firma',
    });
    expect(f.get('entidad')).toBe('reporte_diario');
    expect(f.get('entidad_client_id')).toBe('0b6a2f9e-1c3d-4e5f-8a9b-0c1d2e3f4a5b');
    expect(f.get('categoria')).toBe('firma');
    expect(f.get('orden')).toBe('1');
    const archivo = f.get('archivo') as File;
    expect(archivo.name).toBe('firma.png');
    expect(archivo.type).toBe('image/png');
    expect(await archivo.text()).toBe('firma');
  });
});
