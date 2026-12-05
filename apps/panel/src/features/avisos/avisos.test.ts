import { describe, expect, it } from 'vitest';
import { resumenDatos, textoEstadoAviso, textoTipo } from './avisos';

describe('avisos de envío', () => {
  it('estado: reintentando con el intento, o detenido', () => {
    expect(textoEstadoAviso(2, false)).toBe('Reintentando (2 de 5)');
    expect(textoEstadoAviso(5, true)).toBe('Detenido: el operador debe pulsar Reintentar');
  });

  it('resume lo que llenó el operador en el control diario', () => {
    expect(
      resumenDatos('reporte_diario', {
        lectura_final: 1234.5,
        novedades: ['mantenimiento', 'otro'],
        novedad_otro: 'llanta',
        observaciones: ' PRUEBA ',
      }),
    ).toBe('Final 1.234,5 · Mantenimiento, Otro: llanta · “PRUEBA”');
  });

  it('datos vacíos o de un tipo sin resumen no rompen', () => {
    expect(resumenDatos('reporte_diario', {})).toBe('');
    expect(resumenDatos('reporte_diario', null)).toBe('');
    expect(resumenDatos('tanqueo', { galones: 3 })).toBe('');
  });

  it('nombre del tipo, o el código si no se conoce', () => {
    expect(textoTipo('reporte_diario')).toBe('Control diario');
    expect(textoTipo('tanqueo')).toBe('tanqueo');
  });
});

describe('aviso de un preoperacional', () => {
  it('muestra el concepto del celular y los ítems en M', () => {
    expect(resumenDatos('preoperacional', { concepto_celular: 'NO_APTO', items_malos: [{}, {}] })).toBe('NO APTO · 2 ítems en M');
    expect(textoTipo('preoperacional')).toBe('Preoperacional');
  });
});
