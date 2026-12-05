import { describe, expect, it } from 'vitest';
import { SIN_FIRMA, errorAlFirmar, formularioAdjunto, resultadoDeError } from './firma';

describe('errorAlFirmar', () => {
  it('sin firma guardada (P0002) lleva a guardarla', () => {
    const e = errorAlFirmar({ code: 'P0002' }, 'otro');
    expect(e.message).toBe(SIN_FIRMA);
    expect(e.sinFirma).toBe(true);
    expect(resultadoDeError(e, 'x')).toEqual({ ok: false, texto: SIN_FIRMA, sinFirma: true });
  });

  it('cualquier otro error da el mensaje de respaldo, sin enlace', () => {
    const e = errorAlFirmar({ code: '42501' }, 'No se pudo.');
    expect(e.message).toBe('No se pudo.');
    expect(resultadoDeError(e, 'x').sinFirma).toBeUndefined();
  });
});

describe('formularioAdjunto', () => {
  it('arma los campos que espera subir-adjunto', async () => {
    const png = new Blob(['firma'], { type: 'image/png' });
    const f = formularioAdjunto({
      archivo: png,
      nombre: 'firma.png',
      entidad: 'firma_perfil',
      entidadClientId: '0b6a2f9e-1c3d-4e5f-8a9b-0c1d2e3f4a5b',
      categoria: 'firma',
    });
    expect(f.get('entidad')).toBe('firma_perfil');
    expect(f.get('entidad_client_id')).toBe('0b6a2f9e-1c3d-4e5f-8a9b-0c1d2e3f4a5b');
    expect(f.get('categoria')).toBe('firma');
    expect(f.get('orden')).toBe('1');
    const archivo = f.get('archivo') as File;
    expect(archivo.name).toBe('firma.png');
    expect(archivo.type).toBe('image/png');
    expect(await archivo.text()).toBe('firma');
  });
});
