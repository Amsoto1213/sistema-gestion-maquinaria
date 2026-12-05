import type { PreoperacionalFila } from './consulta';

export const CONCEPTOS: Record<string, { etiqueta: string; clase: string; orden: number }> = {
  NO_APTO: { etiqueta: 'NO APTO', clase: 'bg-red-600 text-white', orden: 0 },
  RESTR: { etiqueta: 'RESTR.', clase: 'bg-amber-500 text-white', orden: 1 },
  APTO: { etiqueta: 'APTO', clase: 'bg-emerald-600 text-white', orden: 2 },
};

export type ItemMalo = { clientId?: string; numero: number; texto: string; critico: boolean; observacion: string | null };

/** Ítems en M de un preoperacional, por número. */
export function itemsMalos(p: Pick<PreoperacionalFila, 'items'>): ItemMalo[] {
  return (p.items ?? [])
    .filter((i) => i.calificacion === 'M' && i.item)
    .map((i) => ({
      clientId: i.client_id,
      numero: i.item!.numero,
      texto: i.item!.texto,
      critico: i.item!.critico,
      observacion: i.observacion,
    }))
    .sort((a, b) => a.numero - b.numero);
}

/** "2. Frenos (CRÍTICO): no frena · 7. Luces: fundida" — para la celda y el Excel. */
export function textoItemsMalos(items: ItemMalo[]): string {
  return items
    .map((i) => `${i.numero}. ${i.texto}${i.critico ? ' (CRÍTICO)' : ''}${i.observacion ? `: ${i.observacion}` : ''}`)
    .join(' · ');
}

/**
 * Orden para dar Vo.Bo.: pendientes primero; entre ellos NO APTO y RESTR.
 * antes que APTO (HU-22: "los RESTR. primero"); luego lo más reciente.
 */
export function ordenarParaVobo<T extends { vobo_en: string | null; concepto: string; fecha: string; capturado_en: string }>(
  filas: T[],
): T[] {
  return [...filas].sort((a, b) => {
    const pa = a.vobo_en === null ? 0 : 1;
    const pb = b.vobo_en === null ? 0 : 1;
    if (pa !== pb) return pa - pb;
    const ca = CONCEPTOS[a.concepto]?.orden ?? 9;
    const cb = CONCEPTOS[b.concepto]?.orden ?? 9;
    if (ca !== cb) return ca - cb;
    if (a.fecha !== b.fecha) return a.fecha < b.fecha ? 1 : -1;
    return a.capturado_en < b.capturado_en ? 1 : -1;
  });
}

/** 'YYYY-MM-DDTHH:mm' del input (hora de Colombia) → ISO con -05:00. */
export function horaLocalAIso(valor: string): string | undefined {
  return /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(valor) ? `${valor}:00-05:00` : undefined;
}
