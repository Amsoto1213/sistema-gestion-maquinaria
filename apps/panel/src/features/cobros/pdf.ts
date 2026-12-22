import { num, pesos } from '../rendimiento/rendimiento';
import { fechaCorta } from '../reportes/formato';
import { alcanceDe, hojasCuenta, periodoDe, type Cuenta } from './cobros';

const fechaColombia = (iso: string) =>
  fechaCorta(new Date(iso).toLocaleDateString('en-CA', { timeZone: 'America/Bogota' }));

/** La cuenta en una hoja carta, con el detalle de los reportes en las siguientes. */
export async function descargarPdf(c: Cuenta) {
  const [{ jsPDF }, { default: autoTable }] = await Promise.all([import('jspdf'), import('jspdf-autotable')]);
  const pdf = new jsPDF({ format: 'letter', unit: 'mm' });
  const X = 18;
  let y = 22;
  const linea = (texto: string, tam = 10, negrita = false) => {
    pdf.setFont('helvetica', negrita ? 'bold' : 'normal').setFontSize(tam);
    const partes: string[] = pdf.splitTextToSize(texto, 180);
    pdf.text(partes, X, y);
    y += partes.length * tam * 0.45 + 1.5;
  };
  linea('H&N Constructores', 14, true);
  linea(`Cuenta de cobro N.º ${c.numero}`, 13, true);
  linea(`Fecha: ${fechaColombia(c.creada_en)}`);
  y += 3;
  linea(`Cobrar a: ${c.cobrar_a}`, 11, true);
  if (c.nit) linea(`NIT o cédula: ${c.nit}`);
  linea([alcanceDe(c), periodoDe(c)].filter(Boolean).join(' · '));
  if (c.anulada_en) {
    pdf.setTextColor(200, 0, 0);
    linea(`ANULADA el ${fechaColombia(c.anulada_en)}: ${c.motivo_anulacion}`, 12, true);
    pdf.setTextColor(0, 0, 0);
  }

  hojasCuenta(c).forEach((h, i) => {
    if (i > 0) {
      pdf.addPage();
      y = 20;
      linea(`Detalle de la cuenta de cobro N.º ${c.numero}`, 12, true);
    }
    for (const b of h.bloques) {
      y += 4;
      if (y > 245) {
        pdf.addPage();
        y = 20;
      }
      if (b.titulo) linea(b.titulo, 10, true);
      const fila = (f: (string | number | null)[]) =>
        f.map((v, k) => (typeof v === 'number' ? (b.columnas[k].formato === 'pesos' ? pesos(v) : num(v, 3)) : (v ?? '')));
      const derecha = Object.fromEntries(
        b.columnas.map((col, k) => [k, { halign: col.formato || typeof b.filas[0]?.[k] === 'number' ? ('right' as const) : ('left' as const) }]),
      );
      autoTable(pdf, {
        startY: y,
        margin: { left: X, right: X },
        head: [b.columnas.map((col) => col.titulo)],
        body: b.filas.map(fila),
        foot: b.totales?.map(fila),
        showFoot: 'lastPage',
        theme: 'grid',
        styles: { fontSize: 9, textColor: 20 },
        headStyles: { fillColor: [226, 232, 240], textColor: 20 },
        footStyles: { fillColor: [241, 245, 249], textColor: 20 },
        columnStyles: derecha,
        didParseCell: (d) => {
          if (d.section !== 'body') d.cell.styles.halign = derecha[d.column.index]?.halign ?? 'left';
        },
        didDrawPage: (d) => {
          y = d.cursor?.y ?? y;
        },
      });
      y = (pdf as unknown as { lastAutoTable: { finalY: number } }).lastAutoTable.finalY + 2;
    }
    if (i === 0) {
      y += 4;
      if (c.notas) linea(`Notas: ${c.notas}`);
      if (y > 235) {
        pdf.addPage();
        y = 20;
      }
      y += 22;
      pdf.line(X, y, X + 70, y);
      y += 5;
      linea('Firma');
    }
  });
  pdf.save(`cuenta-de-cobro_${c.numero}.pdf`);
}
