import { describe, expect, it } from 'vitest';
import { correoSintetico, normalizarUsuario } from './correo';

describe('normalizarUsuario', () => {
  it('quita espacios de los bordes y pasa a minúsculas', () => {
    expect(normalizarUsuario('  Admin.Obra ')).toBe('admin.obra');
  });

  it('rechaza lo que la base no acepta', () => {
    expect(normalizarUsuario('')).toBeNull();
    expect(normalizarUsuario('ab')).toBeNull();
    expect(normalizarUsuario('con espacio')).toBeNull();
    expect(normalizarUsuario('ñandú')).toBeNull();
    expect(normalizarUsuario('a'.repeat(31))).toBeNull();
  });
});

describe('correoSintetico', () => {
  it('arma usuario@dominio', () => {
    expect(correoSintetico('admin', 'hyn.local')).toBe('admin@hyn.local');
  });
});
