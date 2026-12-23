import { describe, expect, it, vi } from 'vitest';

const rpc = vi.fn();
vi.mock('../../lib/supabase', () => ({ supabase: { rpc: (f: string) => rpc(f) } }));

import { filtrosDesdeUrl } from '../reportes/filtros';
import { enlacePedido, traerPedidos } from './pedidos';

const pedido = { id: 'r1', fecha: '2026-12-20', persona_id: 'a3bb189e-8bf9-4888-9912-ace4e6543002', persona: 'Fredy', equipo: 'EXC-02', nota: 'La final era 1007' };

describe('HU-40: pedidos de corrección', () => {
  it('el enlace abre ese reporte, con los filtros que la página entiende', () => {
    const url = enlacePedido({ ...pedido, tipo: 'viajes' });
    const params = new URLSearchParams(url.split('?')[1]);
    expect(params.get('abrir')).toBe('r1');
    expect(filtrosDesdeUrl(params)).toMatchObject({ tipo: 'viajes', persona: pedido.persona_id, desde: '2026-12-20', hasta: '2026-12-20' });
  });
  it('un tipo que el panel no conoce no rompe la lista', async () => {
    rpc.mockResolvedValue({ data: [{ ...pedido, tipo: 'tanqueos' }, { ...pedido, tipo: 'otro' }], error: null });
    expect((await traerPedidos()).map((p) => p.tipo)).toEqual(['tanqueos']);
  });
});
