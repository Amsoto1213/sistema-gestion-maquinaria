import { assertEquals } from 'jsr:@std/assert@1';
import { anioMesColombia, MAX_BYTES, rutaArchivo, validarSolicitud } from './adjuntos.ts';

const ID = '3f2b6c1e-8a7d-4f2e-9c1b-2d3e4f5a6b7c';
const base = { entidad: 'preoperacional_item', entidadClientId: ID, categoria: 'foto', orden: '1', mime: 'image/jpeg', bytes: 200_000 };

Deno.test('acepta una foto de un ítem del preoperacional', () => {
  const v = validarSolicitud(base);
  assertEquals(v.ok, true);
});

Deno.test('rechaza lo que un cliente correcto nunca manda', () => {
  assertEquals(validarSolicitud({ ...base, entidad: 'otra' }).ok, false);
  assertEquals(validarSolicitud({ ...base, entidadClientId: 'no-uuid' }).ok, false);
  assertEquals(validarSolicitud({ ...base, categoria: 'video' }).ok, false);
  assertEquals(validarSolicitud({ ...base, orden: '0' }).ok, false);
  assertEquals(validarSolicitud({ ...base, mime: 'application/pdf' }).ok, false);
  assertEquals(validarSolicitud({ ...base, bytes: 0 }).ok, false);
  assertEquals(validarSolicitud({ ...base, bytes: MAX_BYTES + 1 }).ok, false);
});

Deno.test('una foto algo mayor a 500 KB no se rechaza (regla 3)', () => {
  assertEquals(validarSolicitud({ ...base, bytes: 700_000 }).ok, true);
});

Deno.test('sin orden, es la 1', () => {
  const v = validarSolicitud({ ...base, orden: null });
  assertEquals(v.ok && v.solicitud.orden, 1);
});

Deno.test('año y mes de Colombia: las 23:00 del 31-dic en Colombia siguen en diciembre', () => {
  assertEquals(anioMesColombia(new Date('2027-01-01T04:00:00Z')), { anio: '2026', mes: '12' });
});

Deno.test('ruta: año / mes / equipo / nombre con el client_id', () => {
  const v = validarSolicitud(base);
  if (!v.ok) throw new Error(v.error);
  assertEquals(
    rutaArchivo(v.solicitud, 'EXC-1', new Date('2026-12-07T15:00:00Z')),
    `2026/12/EXC-1/preoperacional_item_${ID}_foto1.jpg`,
  );
  assertEquals(rutaArchivo(v.solicitud, null, new Date('2026-12-07T15:00:00Z')).split('/')[2], 'sin-equipo');
});

Deno.test('las firmas de perfil van a su carpeta', () => {
  const v = validarSolicitud({ ...base, entidad: 'firma_perfil', categoria: 'firma', mime: 'image/png' });
  if (!v.ok) throw new Error(v.error);
  assertEquals(rutaArchivo(v.solicitud, null, new Date('2026-12-07T15:00:00Z')), `2026/12/firmas/firma_perfil_${ID}_firma1.png`);
});
