import { describe, expect, it, vi } from 'vitest';
import { aclararError, mensajeClaro } from './errores';

describe('mensajes de error', () => {
  it('los del servidor en español pasan igual', () => {
    for (const m of ['Los tanqueos cambiaron mientras armaba la cuenta. Revísela otra vez.', 'Solo la administradora corrige', 'El motivo es obligatorio'])
      expect(mensajeClaro(new Error(m))).toBe(m);
  });

  it('los técnicos dicen qué pasó y qué hacer', () => {
    expect(mensajeClaro(new TypeError('Failed to fetch'))).toContain('internet');
    expect(mensajeClaro({ message: 'JWT expired' })).toContain('sesión');
    expect(mensajeClaro(new Error('new row violates row-level security policy for table "obras"'))).toContain('permiso');
    expect(mensajeClaro(new TypeError('Failed to fetch dynamically imported module: https://x/a.js'))).toContain('Recargue');
    expect(mensajeClaro(new TypeError("Cannot read properties of undefined (reading 'toLocaleString')"))).toContain('Algo falló');
    expect(mensajeClaro(undefined)).toContain('Algo falló');
  });

  it('cambia el mensaje del mismo error que muestra la pantalla', () => {
    const consola = vi.spyOn(console, 'error').mockImplementation(() => {});
    const e = new TypeError('Failed to fetch');
    aclararError(e);
    expect(e.message).toContain('internet');
    expect(consola).toHaveBeenCalledOnce();
    consola.mockRestore();
  });
});
