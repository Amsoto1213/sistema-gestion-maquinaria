import { itemsParaExcel, type Campo } from '../formularios/formularios';
import type { Workbook } from 'exceljs';
import type { ReporteDiarioFila } from './consulta';
import { ESTADOS, fechaCorta, horaColombia, textoActividad, textoNovedades, textoRecibo, valorHoras } from './formato';

export const COLUMNAS_EXCEL = [
  { titulo: 'Fecha', ancho: 11 },
  { titulo: 'Obra', ancho: 20 },
  { titulo: 'Ingeniero / responsable', ancho: 22 },
  { titulo: 'Contratista', ancho: 18 },
  { titulo: 'Equipo', ancho: 10 },
  { titulo: 'Tipo de equipo', ancho: 22 },
  { titulo: 'Operador', ancho: 24 },
  { titulo: 'Unidad', ancho: 7 },
  { titulo: 'Lectura inicial', ancho: 14 },
  { titulo: 'Lectura final', ancho: 13 },
  { titulo: 'Trabajado', ancho: 10 },
  { titulo: 'Standby', ancho: 8 },
  { titulo: 'Actividad', ancho: 26 },
  { titulo: 'Novedades', ancho: 30 },
  { titulo: 'Observaciones', ancho: 30 },
  { titulo: 'Estado', ancho: 10 },
  { titulo: 'Motivo de revisión', ancho: 30 },
  { titulo: 'Firmó por la obra', ancho: 24 },
  { titulo: 'Cédula', ancho: 14 },
  { titulo: 'Fecha de firma', ancho: 16 },
  { titulo: 'Recibido', ancho: 16 },
  { titulo: 'Tarifa hora', ancho: 12 },
  { titulo: 'Valor horas', ancho: 13 },
  { titulo: 'Recibo', ancho: 9 },
  { titulo: 'Hecho en el panel por', ancho: 22 },
] as const;

export type Celda = string | number | null;

/** Una fila por reporte, en el orden de [COLUMNAS_EXCEL]. Los números van como números. */
export function filasParaExcel(reportes: ReporteDiarioFila[]): Celda[][] {
  return reportes.map((r) => [
    fechaCorta(r.fecha),
    r.obra?.nombre ?? '',
    r.obra?.responsable ?? '',
    r.obra?.contratista ?? '',
    r.equipo?.codigo ?? '',
    r.equipo?.tipo ?? '',
    r.operador?.nombre ?? '',
    r.equipo?.unidad ?? '',
    r.lectura_inicial,
    r.lectura_final,
    r.trabajado,
    r.hubo_standby ? 'Sí' : 'No',
    textoActividad(r.actividad, r.actividad_otra),
    textoNovedades(r.novedades, r.novedad_otro),
    r.observaciones ?? '',
    ESTADOS[r.estado] ?? r.estado,
    r.motivo_revision ?? '',
    r.representante_nombre ?? 'Sin firma',
    r.representante_cedula ?? '',
    r.representante_firmado_en ? horaColombia(r.representante_firmado_en) : '',
    horaColombia(r.recibido_en),
    r.equipo?.tarifa?.tarifa_hora ?? null,
    valorHoras(r.trabajado, r.equipo?.unidad, r.equipo?.tarifa?.tarifa_hora),
    textoRecibo('control', r),
    r.hecho_por?.nombre ?? '',
  ]);
}

export type Hoja = { nombre: string; columnas: readonly { titulo: string; ancho: number }[]; filas: Celda[][] };

/** Genera el .xlsx en el navegador, con una o varias hojas. exceljs pesa: se carga solo al exportar. */
export async function descargarLibro(hojas: Hoja[], nombreArchivo: string) {
  const { default: ExcelJS } = await import('exceljs');
  const libro = new ExcelJS.Workbook();
  for (const h of hojas) {
    const hoja = libro.addWorksheet(h.nombre);
    hoja.columns = h.columnas.map((c) => ({ header: c.titulo, width: c.ancho }));
    hoja.getRow(1).font = { bold: true };
    hoja.views = [{ state: 'frozen', ySplit: 1 }];
    hoja.addRows(h.filas);
  }
  await bajarLibro(libro, nombreArchivo);
}

/** Entrega el libro como descarga del navegador. */
export async function bajarLibro(libro: Workbook, nombreArchivo: string) {
  const buffer = await libro.xlsx.writeBuffer();
  const enlace = document.createElement('a');
  enlace.href = URL.createObjectURL(
    new Blob([buffer], { type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' }),
  );
  enlace.download = nombreArchivo;
  enlace.click();
  URL.revokeObjectURL(enlace.href);
}

export function descargarHoja(
  nombreHoja: string,
  columnas: readonly { titulo: string; ancho: number }[],
  filas: Celda[][],
  nombreArchivo: string,
) {
  return descargarLibro([{ nombre: nombreHoja, columnas, filas }], nombreArchivo);
}

/** Los ítems configurables (HU-33) van al final, una columna por ítem. */
export function descargarExcel(reportes: ReporteDiarioFila[], nombreArchivo: string, campos: Campo[]) {
  const items = itemsParaExcel(campos, 'control_diario', reportes);
  const filas = filasParaExcel(reportes).map((f, i) => [...f, ...items.celdas(reportes[i])]);
  return descargarHoja('Control diario', [...COLUMNAS_EXCEL, ...items.columnas], filas, nombreArchivo);
}
