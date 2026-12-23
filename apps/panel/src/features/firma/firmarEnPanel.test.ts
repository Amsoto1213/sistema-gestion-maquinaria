import { beforeEach, describe, expect, it, vi } from 'vitest';

const pasos: string[] = [];
let representante: string | null = null;
let imagen: { subido_por: string } | null = null;
let subida: unknown = null;
const rpc = vi.fn<(f: string, p: unknown) => Promise<{ error: null }>>(async () => (pasos.push('rpc'), { error: null }));

vi.mock('../../lib/supabase', () => {
  const consulta = (data: () => unknown) => {
    const q = { select: () => q, eq: () => q, single: async () => ({ data: data(), error: null }), maybeSingle: async () => ({ data: data(), error: null }) };
    return q;
  };
  return {
    supabase: {
      from: (t: string) => consulta(() => (t === 'adjuntos' ? imagen : { representante_firmado_en: representante })),
      auth: { getSession: async () => ({ data: { session: { user: { id: 'admin' } } } }) },
      functions: { invoke: async (_: string, o: { body: FormData }) => (pasos.push(`imagen ${o.body.get('entidad')} ${o.body.get('orden')}`), { error: subida }) },
      rpc: (f: string, p: unknown) => rpc(f, p),
    },
  };
});

import { faltaParaFirmar, firmarEnPanel } from './firmarEnPanel';

const png = new Blob(['x'], { type: 'image/png' });
const obra = { reporteId: 'r', clientId: 'c', papel: 'obra' as const, nombre: ' Ing. Mejía ', cedula: '123', png };

describe('firmar en la pantalla del panel', () => {
  beforeEach(() => {
    pasos.length = 0;
    representante = null;
    imagen = null;
    subida = null;
    rpc.mockClear();
  });

  it('la obra firma con nombre y cédula; el operario solo con su firma', () => {
    expect(faltaParaFirmar({ ...obra, nombre: ' ' })).toMatch(/nombre/);
    expect(faltaParaFirmar({ ...obra, cedula: '' })).toMatch(/cédula/);
    expect(faltaParaFirmar({ ...obra, png: null })).toMatch(/recuadro/);
    expect(faltaParaFirmar({ papel: 'operario', nombre: '', cedula: '', png })).toBeNull();
  });
  it('sube la imagen y después deja escrito que se firmó aquí', async () => {
    await firmarEnPanel(obra);
    expect(pasos).toEqual(['imagen reporte_diario 2', 'rpc']);
    expect(rpc).toHaveBeenCalledWith('firmar_en_panel', { p_reporte: 'r', p_papel: 'obra', p_nombre: 'Ing. Mejía', p_cedula: '123' });
  });
  it('no pasa por encima de una firma que llegó del celular', async () => {
    representante = '2026-12-23T15:00:00Z';
    await expect(firmarEnPanel(obra)).rejects.toThrow(/ya llegó del celular/);
    imagen = { subido_por: 'operador' };
    await expect(firmarEnPanel({ ...obra, papel: 'operario' })).rejects.toThrow(/ya llegó del celular/);
    expect(pasos).toEqual([]);
  });
  it('si la imagen no sube no queda firmado, y se puede repetir', async () => {
    subida = new Error('red');
    await expect(firmarEnPanel(obra)).rejects.toThrow(/No se pudo subir/);
    expect(rpc).not.toHaveBeenCalled();
    subida = null;
    imagen = { subido_por: 'admin' };
    await firmarEnPanel(obra);
    expect(rpc).toHaveBeenCalledOnce();
  });
});
