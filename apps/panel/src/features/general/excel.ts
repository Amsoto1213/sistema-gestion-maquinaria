import { bajarLibro } from '../reportes/excel';
import type { HojaGeneral } from './general';

const FORMATOS = { pesos: '"$"#,##0', numero: '#,##0.###' } as const;
const GRIS = { type: 'pattern', pattern: 'solid', fgColor: { argb: 'FFE2E8F0' } } as const;

/** Un .xlsx con las mismas hojas de la pantalla, encabezado y firmas en la primera, como los que H&N ya entrega. */
export async function descargarBloques(
  hojas: HojaGeneral[],
  titulo: (hoja: string) => string,
  subtitulo: string,
  nombreArchivo: string,
  firmas: string[],
) {
  const { default: ExcelJS } = await import('exceljs');
  const libro = new ExcelJS.Workbook();
  for (const h of hojas) {
    const hoja = libro.addWorksheet(h.nombre, { pageSetup: { orientation: 'landscape', fitToPage: true, fitToWidth: 1, fitToHeight: 0 } });
    const anchos: number[] = [];
    hoja.addRow([titulo(h.nombre)]).font = { bold: true, size: 14 };
    hoja.addRow([subtitulo]);
    for (const b of h.bloques) {
      hoja.addRow([]);
      if (b.titulo) hoja.addRow([b.titulo]).font = { bold: true };
      const titulos = hoja.addRow(b.columnas.map((c) => c.titulo));
      titulos.eachCell((c) => {
        c.font = { bold: true };
        c.fill = GRIS;
        c.alignment = { wrapText: true, vertical: 'middle' };
      });
      const poner = (celdas: (string | number | null)[], negrita: boolean) => {
        const fila = hoja.addRow(celdas);
        b.columnas.forEach((c, i) => {
          if (c.formato && typeof celdas[i] === 'number') fila.getCell(i + 1).numFmt = FORMATOS[c.formato];
        });
        if (negrita) fila.font = { bold: true };
      };
      for (const f of b.filas) poner(f, false);
      if (b.filas.length === 0 && b.vacio) hoja.addRow([b.vacio]);
      for (const f of b.totales ?? []) poner(f, true);
      b.columnas.forEach((c, i) => (anchos[i] = Math.max(anchos[i] ?? 0, c.ancho ?? 12)));
    }
    anchos.forEach((a, i) => (hoja.getColumn(i + 1).width = a));
    if (h === hojas[0]) {
      hoja.addRow([]);
      hoja.addRow([]);
      hoja.addRow(firmas.flatMap(() => ['____________________', '', '']));
      hoja.addRow(firmas.flatMap((f) => [`${f}:`, '', '']));
    }
  }
  await bajarLibro(libro, nombreArchivo);
}
