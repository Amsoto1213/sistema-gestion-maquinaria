import { itemsParaExcel, type Campo } from '../formularios/formularios';
import { descargarHoja, type Celda } from '../reportes/excel';
import { ESTADOS, fechaCorta, horaColombia, textoRecibo } from '../reportes/formato';
import type { ViajeFila } from './consulta';
import { horaSola, textoMaterial } from './formato';

export const COLUMNAS_EXCEL_VIAJES = [
  { titulo: 'Fecha', ancho: 11 },
  { titulo: 'Obra', ancho: 20 },
  { titulo: 'Volqueta', ancho: 10 },
  { titulo: 'Placa', ancho: 9 },
  { titulo: 'Conductor', ancho: 24 },
  { titulo: 'Material', ancho: 20 },
  { titulo: 'Cantera', ancho: 16 },
  { titulo: 'm³', ancho: 7 },
  { titulo: 'Cargue', ancho: 8 },
  { titulo: 'Punto de cargue', ancho: 16 },
  { titulo: 'Descargue', ancho: 9 },
  { titulo: 'Punto de descargue', ancho: 16 },
  { titulo: 'Recibió', ancho: 20 },
  { titulo: 'Observaciones', ancho: 30 },
  { titulo: 'Estado', ancho: 10 },
  { titulo: 'Motivo de revisión', ancho: 30 },
  { titulo: 'Recibido', ancho: 16 },
  { titulo: 'Remisión N.º', ancho: 12 },
  { titulo: 'Hecho en el panel por', ancho: 22 },
] as const;

export function filasViajesParaExcel(viajes: ViajeFila[]): Celda[][] {
  return viajes.map((v) => [
    fechaCorta(v.fecha),
    v.obra?.nombre ?? '',
    v.equipo?.codigo ?? '',
    v.equipo?.placa ?? '',
    v.conductor?.nombre ?? '',
    textoMaterial(v),
    v.cantera ?? '',
    Number(v.m3),
    v.hora_cargue ? horaSola(v.hora_cargue) : '',
    v.punto_cargue ?? '',
    v.hora_descargue ? horaSola(v.hora_descargue) : '',
    v.punto_descargue ?? '',
    v.receptor_nombre ?? '',
    v.observaciones ?? '',
    ESTADOS[v.estado] ?? v.estado,
    v.motivo_revision ?? '',
    horaColombia(v.recibido_en),
    textoRecibo('viaje', v),
    v.hecho_por?.nombre ?? '',
  ]);
}

/** Los ítems configurables (HU-33) van al final, una columna por ítem. */
export function descargarExcelViajes(viajes: ViajeFila[], nombreArchivo: string, campos: Campo[]) {
  const items = itemsParaExcel(campos, 'viaje', viajes);
  const filas = filasViajesParaExcel(viajes).map((f, i) => [...f, ...items.celdas(viajes[i])]);
  return descargarHoja('Viajes', [...COLUMNAS_EXCEL_VIAJES, ...items.columnas], filas, nombreArchivo);
}
