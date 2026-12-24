import { descargarHoja, type Celda } from '../reportes/excel';
import { ESTADOS, fechaCorta, horaColombia } from '../reportes/formato';
import type { PreoperacionalFila } from './consulta';
import { CONCEPTOS, esperaVobo, itemsMalos, textoItemsMalos } from './formato';

export const COLUMNAS_EXCEL_PREOP = [
  { titulo: 'Fecha', ancho: 11 },
  { titulo: 'Obra', ancho: 20 },
  { titulo: 'Equipo', ancho: 10 },
  { titulo: 'Tipo de equipo', ancho: 22 },
  { titulo: 'Formato', ancho: 15 },
  { titulo: 'Operador', ancho: 24 },
  { titulo: 'Licencia', ancho: 14 },
  { titulo: 'Unidad', ancho: 7 },
  { titulo: 'Lectura inicial', ancho: 14 },
  { titulo: 'Lectura corregida', ancho: 10 },
  { titulo: 'Concepto', ancho: 10 },
  { titulo: 'Ítems en M', ancho: 50 },
  { titulo: 'Estado', ancho: 10 },
  { titulo: 'Motivo de revisión', ancho: 30 },
  { titulo: 'Vo.Bo.', ancho: 16 },
  { titulo: 'Autorizado por teléfono', ancho: 16 },
  { titulo: 'Recibido', ancho: 16 },
] as const;


export function filasParaExcelPreop(preops: PreoperacionalFila[]): Celda[][] {
  return preops.map((p) => [
    fechaCorta(p.fecha),
    p.obra?.nombre ?? '',
    p.equipo?.codigo ?? '',
    p.equipo?.tipo ?? '',
    p.plantilla?.codigo_formato ?? '',
    p.operador?.nombre ?? '',
    p.licencia_numero ?? '',
    p.equipo?.unidad ?? '',
    p.lectura_inicial,
    p.lectura_corregida ? 'Sí' : 'No',
    CONCEPTOS[p.concepto]?.etiqueta ?? p.concepto,
    textoItemsMalos(itemsMalos(p)),
    ESTADOS[p.estado] ?? p.estado,
    p.motivo_revision ?? '',
    p.vobo_en ? horaColombia(p.vobo_en) : esperaVobo(p) ? 'Pendiente' : '',
    p.autorizado_en ? horaColombia(p.autorizado_en) : '',
    horaColombia(p.recibido_en),
  ]);
}

export function descargarExcelPreop(preops: PreoperacionalFila[], nombreArchivo: string) {
  return descargarHoja('Preoperacional', COLUMNAS_EXCEL_PREOP, filasParaExcelPreop(preops), nombreArchivo);
}
