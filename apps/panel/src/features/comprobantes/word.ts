import type { Table as Tabla } from 'docx';
import { fechaCorta } from '../reportes/formato';
import { claveFirma, pieDe, type FirmaRecibo, type Recibo } from './comprobantes';

const EMPRESA = 'H&N Constructores';
const DATOS_EMPRESA = 'NIT 901.706.400-2 · Calle 50 CR 44-19, Barrio Bella Vista, Arjona, Bolívar · Cel. 311 340 9040';
const FUENTE = 'Arial';
const ANCHO = 10200; // carta con márgenes de 1,8 cm, en veinteavos de punto
const GRIS = '5B6472';
const FIRMA_MAX = { ancho: 170, alto: 46 };

/** Ancho y alto de un PNG, para no deformar la firma. */
export function tamanoPng(b: Uint8Array): { ancho: number; alto: number } | null {
  if (b.length < 24 || b[0] !== 0x89 || b[1] !== 0x50) return null;
  const v = new DataView(b.buffer, b.byteOffset, b.byteLength);
  return { ancho: v.getUint32(16), alto: v.getUint32(20) };
}

/** El Word con todos los recibos, uno tras otro; ninguno se parte entre dos hojas. */
export async function armarWord(recibos: Recibo[], corregidos: ReadonlyMap<string, string>, imagenes: ReadonlyMap<string, Uint8Array>, simbolo: Uint8Array) {
  // docx pesa: se carga solo al descargar.
  const { AlignmentType, BorderStyle, Document, ImageRun, Paragraph, Table, TableCell, TableRow, TextRun, VerticalAlignTable, WidthType } = await import('docx');

  const texto = (t: string, o: { tam?: number; negrita?: boolean; color?: string } = {}) =>
    new TextRun({ text: t, font: FUENTE, size: o.tam ?? 18, bold: o.negrita, color: o.color });
  // keepNext une el recibo: Word lo pasa entero a la otra hoja si no cabe.
  const parrafo = (hijos: (InstanceType<typeof TextRun> | InstanceType<typeof ImageRun>)[], o: { derecha?: boolean; antes?: number; despues?: number; ultimo?: boolean } = {}) =>
    new Paragraph({
      children: hijos, alignment: o.derecha ? AlignmentType.RIGHT : undefined,
      spacing: { before: o.antes ?? 0, after: o.despues ?? 0 }, keepNext: !o.ultimo, keepLines: true,
    });
  const sin = { style: BorderStyle.NONE, size: 0, color: 'FFFFFF' };
  const linea = { style: BorderStyle.SINGLE, size: 4, color: '8A93A3' };
  const celda = (hijos: InstanceType<typeof Paragraph>[], ancho: number, o: { borde?: boolean; columnas?: number; abajo?: boolean } = {}) => {
    const b = o.borde ? linea : sin;
    return new TableCell({
      children: hijos, columnSpan: o.columnas, width: { size: ancho, type: WidthType.DXA }, borders: { top: b, bottom: b, left: b, right: b },
      margins: { top: 50, bottom: 50, left: 90, right: 90 }, verticalAlign: o.abajo ? VerticalAlignTable.BOTTOM : VerticalAlignTable.CENTER,
    });
  };
  const tabla = (filas: InstanceType<typeof TableCell>[][], anchos: number[]) =>
    new Table({
      rows: filas.map((f) => new TableRow({ children: f, cantSplit: true })), columnWidths: anchos,
      width: { size: ANCHO, type: WidthType.DXA },
    });

  const firma = (r: Recibo, f: FirmaRecibo, ancho: number) => {
    const png = f.orden === null ? undefined : imagenes.get(claveFirma(r.clientId, f.orden));
    const t = png && tamanoPng(png);
    const escala = t ? Math.min(FIRMA_MAX.ancho / t.ancho, FIRMA_MAX.alto / t.alto) : 0;
    return celda([
      png && t
        ? parrafo([new ImageRun({
            type: 'png', data: png, transformation: { width: Math.round(t.ancho * escala), height: Math.round(t.alto * escala) },
            altText: { name: f.rotulo, title: f.rotulo, description: `${f.rotulo}: ${f.nombre}` },
          })])
        : parrafo([texto(' ', { tam: 56 })]),
      parrafo([texto('_____________________________', { color: '8A93A3' })]),
      parrafo([texto(f.rotulo, { tam: 16, negrita: true })]),
      parrafo([texto(`Nombre: ${f.nombre}`, { tam: 16 })]),
      ...(f.cedula === null ? [] : [parrafo([texto(`C.C.: ${f.cedula}`, { tam: 16 })])]),
    ], ancho, { abajo: true });
  };

  const hijos: (InstanceType<typeof Paragraph> | Tabla)[] = [];
  recibos.forEach((r, i) => {
    if (i > 0) hijos.push(parrafo([texto('- '.repeat(84), { tam: 12, color: 'B8BFCA' })], { antes: 140, despues: 140, ultimo: true }));
    const col = ANCHO / 12;
    const anchoFirma = ANCHO / r.firmas.length;
    hijos.push(
      tabla([[
        celda([parrafo([new ImageRun({ type: 'png', data: simbolo, transformation: { width: 44, height: 44 }, altText: { name: 'H&N', title: 'H&N', description: 'Símbolo de H&N Constructores' } })])], 1000),
        celda([
          parrafo([texto(EMPRESA, { tam: 24, negrita: true })]),
          parrafo([texto(DATOS_EMPRESA, { tam: 13, color: GRIS })]),
          parrafo([texto(r.titulo, { tam: 19, negrita: true })], { antes: 50 }),
        ], 6500),
        celda([
          parrafo([texto(`No. ${r.numero}`, { tam: 26, negrita: true, color: 'B42318' })], { derecha: true }),
          parrafo([texto(fechaCorta(r.fecha))], { derecha: true }),
        ], 2700),
      ]], [1000, 6500, 2700]),
      tabla(
        r.casillas.map((f) => f.map((x) => celda(
          [parrafo([texto(`${x.etiqueta}  `, { tam: 15, color: GRIS }), texto(x.valor, { negrita: true })])],
          x.ancho * col, { borde: true, columnas: x.ancho },
        ))),
        Array.from({ length: 12 }, () => col),
      ),
      tabla([r.firmas.map((f) => firma(r, f, anchoFirma))], r.firmas.map(() => anchoFirma)),
      parrafo([texto(pieDe(r, corregidos.get(r.id)), { tam: 13, color: GRIS })], { antes: 60, ultimo: true }),
    );
  });
  return new Document({
    creator: EMPRESA, title: 'Comprobantes',
    sections: [{
      properties: { page: { size: { width: 12240, height: 15840 }, margin: { top: 700, bottom: 600, left: 1020, right: 1020 } } },
      children: hijos,
    }],
  });
}
