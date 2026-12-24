import { itemsParaExcel, type Campo } from '../formularios/formularios';
import { descargarHoja, type Celda } from '../reportes/excel';
import { ESTADOS, fechaCorta, horaColombia, textoRecibo } from '../reportes/formato';
import { horaTanqueo, textoDestino, textoPago, textoReceptor, type TanqueoFila } from './consulta';

export const COLUMNAS_EXCEL_TANQUEOS = [
  { titulo: 'Fecha', ancho: 11 },
  { titulo: 'Recibo', ancho: 9 },
  { titulo: 'Obra', ancho: 20 },
  { titulo: 'Equipo', ancho: 10 },
  { titulo: 'Tipo de equipo', ancho: 22 },
  { titulo: 'Placa', ancho: 9 },
  { titulo: 'Lectura', ancho: 10 },
  { titulo: 'Unidad', ancho: 7 },
  { titulo: 'Combustible', ancho: 11 },
  { titulo: 'Galones', ancho: 9 },
  { titulo: 'Precio galón', ancho: 11 },
  { titulo: 'Valor total', ancho: 12 },
  { titulo: 'Despachó', ancho: 22 },
  { titulo: 'Recibió', ancho: 22 },
  { titulo: 'Estado', ancho: 10 },
  { titulo: 'Motivo de revisión', ancho: 30 },
  { titulo: 'Hora', ancho: 16 },
  { titulo: 'Quién pagó', ancho: 12 },
  { titulo: 'Ciudad', ancho: 14 },
  { titulo: 'Hecho en el panel por', ancho: 22 },
] as const;

export function filasTanqueosParaExcel(tanqueos: TanqueoFila[]): Celda[][] {
  return tanqueos.map((t) => [
    fechaCorta(t.fecha),
    textoRecibo('tanqueo', t),
    t.obra?.nombre ?? '',
    textoDestino(t),
    t.equipo?.tipo ?? '',
    t.equipo?.placa ?? '',
    t.lectura === null ? null : Number(t.lectura),
    t.equipo?.unidad ?? '',
    t.combustible === 'gasolina' ? 'Gasolina' : 'ACPM',
    Number(t.galones),
    t.precio_galon === null ? null : Number(t.precio_galon),
    t.valor_cop === null ? null : Number(t.valor_cop),
    t.despachador?.nombre ?? '',
    textoReceptor(t),
    ESTADOS[t.estado] ?? t.estado,
    t.motivo_revision ?? '',
    horaColombia(horaTanqueo(t)),
    textoPago(t.pagado_hyn),
    t.ciudad ?? '',
    t.hecho_por?.nombre ?? '',
  ]);
}

/** Los ítems configurables (HU-33) van al final, una columna por ítem. */
export function descargarExcelTanqueos(tanqueos: TanqueoFila[], nombreArchivo: string, campos: Campo[]) {
  const items = itemsParaExcel(campos, 'tanqueo', tanqueos);
  const filas = filasTanqueosParaExcel(tanqueos).map((f, i) => [...f, ...items.celdas(tanqueos[i])]);
  return descargarHoja('Tanqueos', [...COLUMNAS_EXCEL_TANQUEOS, ...items.columnas], filas, nombreArchivo);
}
