import { useEffect, useImperativeHandle, useRef } from 'react';

export type PadFirmaHandle = {
  /** PNG con fondo transparente, o null si no hay trazos. */
  aPng: () => Promise<Blob | null>;
  borrar: () => void;
};

const ANCHO = 480;
const ALTO = 180;

/** Recuadro para firmar con mouse, lápiz o dedo. */
export function PadFirma({ onCambio, ref }: { onCambio: (vacio: boolean) => void; ref: React.Ref<PadFirmaHandle> }) {
  const lienzo = useRef<HTMLCanvasElement>(null);
  const dibujando = useRef(false);
  const conTrazos = useRef(false);

  useEffect(() => {
    const c = lienzo.current;
    if (!c) return;
    // Nitidez en pantallas de alta densidad.
    const escala = window.devicePixelRatio || 1;
    c.width = ANCHO * escala;
    c.height = ALTO * escala;
    const ctx = c.getContext('2d');
    if (!ctx) return;
    ctx.scale(escala, escala);
    ctx.lineWidth = 2.2;
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.strokeStyle = '#0f172a';
  }, []);

  const punto = (e: React.PointerEvent<HTMLCanvasElement>) => {
    const r = e.currentTarget.getBoundingClientRect();
    return { x: ((e.clientX - r.left) * ANCHO) / r.width, y: ((e.clientY - r.top) * ALTO) / r.height };
  };

  function empezar(e: React.PointerEvent<HTMLCanvasElement>) {
    const ctx = e.currentTarget.getContext('2d');
    if (!ctx) return;
    e.currentTarget.setPointerCapture(e.pointerId);
    dibujando.current = true;
    const { x, y } = punto(e);
    ctx.beginPath();
    ctx.moveTo(x, y);
    ctx.lineTo(x + 0.1, y + 0.1);
    ctx.stroke();
  }

  function mover(e: React.PointerEvent<HTMLCanvasElement>) {
    if (!dibujando.current) return;
    const ctx = e.currentTarget.getContext('2d');
    if (!ctx) return;
    const { x, y } = punto(e);
    ctx.lineTo(x, y);
    ctx.stroke();
    if (!conTrazos.current) {
      conTrazos.current = true;
      onCambio(false);
    }
  }

  function terminar() {
    dibujando.current = false;
  }

  useImperativeHandle(ref, () => ({
    aPng: () =>
      new Promise((resolver) => {
        const c = lienzo.current;
        if (!c || !conTrazos.current) return resolver(null);
        c.toBlob((b) => resolver(b), 'image/png');
      }),
    borrar: () => {
      const c = lienzo.current;
      const ctx = c?.getContext('2d');
      if (!c || !ctx) return;
      ctx.clearRect(0, 0, ANCHO, ALTO);
      conTrazos.current = false;
      onCambio(true);
    },
  }));

  return (
    <canvas
      ref={lienzo}
      aria-label="Recuadro para firmar"
      onPointerDown={empezar}
      onPointerMove={mover}
      onPointerUp={terminar}
      onPointerCancel={terminar}
      className="w-full max-w-[480px] touch-none rounded-md border-2 border-dashed border-slate-300 bg-white"
      style={{ aspectRatio: `${ANCHO} / ${ALTO}` }}
    />
  );
}
