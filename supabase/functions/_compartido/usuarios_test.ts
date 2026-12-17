import { assertEquals, assertMatch } from 'jsr:@std/assert@1';
import { generarClave, validarClave, validarSolicitud } from './usuarios.ts';

const OBRA = '3f2b6c1e-8a7d-4f2e-9c1b-2d3e4f5a6b7c';
const crear = { accion: 'crear', usuario: 'Gabriel.Reyes ', nombre: 'Gabriel Reyes', rol: 'combustible', obra_id: OBRA };

Deno.test('la clave generada es legible y de 8', () => {
  for (let i = 0; i < 50; i++) assertMatch(generarClave(), /^[A-HJKMNP-Z2-9]{8}$/);
});

Deno.test('política de clave', () => {
  assertEquals(validarClave('abc12'), 'La clave debe tener al menos 6 caracteres.');
  assertEquals(validarClave('abc 123'), 'La clave no puede tener espacios.');
  assertEquals(validarClave('Abc123'), null);
});

Deno.test('crear un encargado de combustible con su obra', () => {
  const v = validarSolicitud(crear);
  assertEquals(v.ok, true);
  if (v.ok && v.solicitud.accion === 'crear') {
    assertEquals(v.solicitud.usuario, 'gabriel.reyes');
    assertEquals(v.solicitud.obraId, OBRA);
    assertEquals(v.solicitud.clave, null);
  }
});

Deno.test('el encargado sin obra no se crea', () => {
  const v = validarSolicitud({ ...crear, obra_id: '' });
  assertEquals(v.ok ? '' : v.error, 'Escoja la obra donde trabaja.');
});

Deno.test('al operador no se le guarda obra: la obra es la de su máquina', () => {
  const v = validarSolicitud({ ...crear, rol: 'operador' });
  assertEquals(v.ok && v.solicitud.accion === 'crear' && v.solicitud.obraId, null);
});

Deno.test('rechaza datos mal formados', () => {
  assertEquals(validarSolicitud({ ...crear, usuario: 'ga' }).ok, false);
  assertEquals(validarSolicitud({ ...crear, usuario: 'gabriel reyes' }).ok, false);
  assertEquals(validarSolicitud({ ...crear, nombre: '  ' }).ok, false);
  assertEquals(validarSolicitud({ ...crear, rol: 'jefe' }).ok, false);
  assertEquals(validarSolicitud({ ...crear, clave: '123' }).ok, false);
  assertEquals(validarSolicitud({ accion: 'borrar', perfil_id: OBRA }).ok, false);
  assertEquals(validarSolicitud({ accion: 'desactivar', perfil_id: 'x' }).ok, false);
  assertEquals(validarSolicitud(null).ok, false);
});

Deno.test('nueva clave escrita por la administradora', () => {
  const v = validarSolicitud({ accion: 'nueva_clave', perfil_id: OBRA, clave: 'Fredy2026' });
  assertEquals(v.ok && v.solicitud.clave, 'Fredy2026');
});
