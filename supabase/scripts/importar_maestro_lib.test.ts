import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  generarClave,
  planificar,
  tipoDeEquipo,
  usuarioBase,
  validarClave,
  type FilaMaestro,
} from './importar_maestro_lib.ts';

function fila(p: Partial<FilaMaestro>): FilaMaestro {
  return {
    codigo: '', equipo: '', marca: '', linea: '', placa: '', modelo: '2020',
    motor: 'M1', serie: '', operador: '', notas: '', ...p,
  };
}

test('tipoDeEquipo reconoce los textos de la hoja', () => {
  assert.equal(tipoDeEquipo('CAMIONETA NAVARA'), 'CAMIONETA');
  assert.equal(tipoDeEquipo('CAMIÓN'), 'CAMION');
  assert.equal(tipoDeEquipo('MINIEXCAVADORA'), 'MINIEXCAVADORA');
  assert.equal(tipoDeEquipo('RETROEXCAVADORA'), 'RETROEXCAVADORA');
  assert.equal(tipoDeEquipo('RODILLO TÁNDEM (BENITÍN)'), 'RODILLO_TANDEM');
  assert.equal(tipoDeEquipo('GRÚA'), null);
});

test('usuarioBase: sin tildes ni espacios y cumple el patrón de la base', () => {
  assert.equal(usuarioBase('JAVIER SARMIENTO'), 'javier.sarmiento');
  assert.equal(usuarioBase('FREDY'), 'fredy');
  assert.match(usuarioBase('LI'), /^[a-z0-9._-]{3,30}$/);
});

test('generarClave: 8 caracteres sin los ambiguos', () => {
  for (let i = 0; i < 50; i++) assert.match(generarClave(), /^[A-HJKMNP-Z2-9]{8}$/);
});

test('serie duplicada: ambos equipos quedan sin serie y se reporta', () => {
  const plan = planificar([
    fila({ codigo: 'MN-04', equipo: 'MINICARGADOR', serie: 'CAT0236DHR4D01598', operador: 'OSWALDO ZAPATA' }),
    fila({ codigo: 'RC-03', equipo: 'RETROEXCAVADORA', serie: 'cat0236dhr4d01598', operador: 'LUIS RODELO' }),
  ]);
  assert.equal(plan.equipos.length, 2);
  assert.ok(plan.equipos.every((e) => e.serie === null));
  const a = plan.avisos.find((x) => x.nivel === 'bloqueante');
  assert.match(a!.codigo, /MN-04/);
  assert.match(a!.codigo, /RC-03/);
});

test('placa pendiente solo en vehículos con placa; motor faltante en todos', () => {
  const plan = planificar([
    fila({ codigo: 'VOL-02', equipo: 'VOLQUETA', operador: 'LUIS JIMENEZ' }),
    fila({ codigo: 'EXC-1', equipo: 'EXCAVADORA', operador: 'ANA PEREZ' }),
    fila({ codigo: 'MN-01', equipo: 'MINICARGADOR', motor: '', operador: 'SEBASTIAN PALACIN' }),
  ]);
  const msgs = plan.avisos.map((a) => `${a.codigo}:${a.mensaje}`);
  assert.ok(msgs.includes('VOL-02:Placa pendiente por registrar.'));
  assert.ok(!msgs.some((m) => m.startsWith('EXC-1:Placa')));
  assert.ok(msgs.includes('MN-01:Falta el número de motor.'));
});

test('operadores: rol por tipo, sin operador, sin apellido y usuario único', () => {
  const plan = planificar([
    fila({ codigo: 'VOL-01', equipo: 'VOLQUETA', operador: 'BALDOMERO TORRES' }),
    fila({ codigo: 'EXC-1', equipo: 'EXCAVADORA', operador: 'FREDY' }),
    fila({ codigo: 'RC-01', equipo: 'RETROEXCAVADORA', operador: 'SIN ASIGNAR' }),
    fila({ codigo: 'MEX-01', equipo: 'MINIEXCAVADORA', operador: 'LUIS PEREZ' }),
    fila({ codigo: 'MEX-02', equipo: 'MINIEXCAVADORA', operador: 'Luis  Perez' }),
  ]);
  const por = Object.fromEntries(plan.operadores.map((o) => [o.equipo, o]));
  assert.equal(por['VOL-01'].rol, 'volquetero');
  assert.equal(por['EXC-1'].rol, 'operador');
  assert.equal(por['EXC-1'].usuario, 'fredy');
  assert.equal(por['RC-01'], undefined);
  // la misma persona en dos equipos: gana el primero y se avisa
  assert.equal(plan.operadores.filter((o) => o.nombre === 'Luis Perez').length, 1);
  assert.ok(plan.avisos.some((a) => a.codigo === 'MEX-02' && /ya está asignado a MEX-01/.test(a.mensaje)));
  assert.ok(plan.avisos.some((a) => a.codigo === 'EXC-1' && /sin apellido/.test(a.mensaje)));
});

test('tipo desconocido no se carga y es bloqueante', () => {
  const plan = planificar([fila({ codigo: 'GR-01', equipo: 'GRÚA' })]);
  assert.equal(plan.equipos.length, 0);
  assert.equal(plan.avisos[0].nivel, 'bloqueante');
});

test('validarClave: mínimo 6 y sin espacios', () => {
  assert.equal(validarClave('abc123'), null);
  assert.match(validarClave('abc12')!, /al menos 6/);
  assert.match(validarClave('abc 123')!, /espacios/);
  assert.equal(validarClave(generarClave()), null);
});
