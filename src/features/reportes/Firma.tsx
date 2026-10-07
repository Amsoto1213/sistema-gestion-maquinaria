import { useEffect, useRef } from "react";
import SignaturePad from "signature_pad";

export function Firma({ etiqueta, onChange }: { etiqueta: string; onChange: (b: Blob | null) => void }) {
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const padRef = useRef<SignaturePad | null>(null);

  useEffect(() => {
    const canvas = canvasRef.current!;
    const ratio = Math.max(window.devicePixelRatio || 1, 1);
    canvas.width = canvas.offsetWidth * ratio;
    canvas.height = canvas.offsetHeight * ratio;
    canvas.getContext("2d")!.scale(ratio, ratio);
    const pad = new SignaturePad(canvas, { penColor: "#0a2342", minWidth: 1, maxWidth: 3 });
    pad.addEventListener("endStroke", () => canvas.toBlob((b) => onChange(b), "image/png"));
    padRef.current = pad;
    return () => pad.off();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  return (
    <div className="grid gap-1">
      <div className="flex items-center justify-between">
        <span className="text-[15px] font-semibold">{etiqueta}</span>
        <button
          type="button"
          onClick={() => {
            padRef.current?.clear();
            onChange(null);
          }}
          className="h-10 px-3 text-sm font-semibold underline"
        >
          Borrar firma
        </button>
      </div>
      <canvas ref={canvasRef} className="h-36 w-full touch-none rounded-xl border-2 border-tinta/25 bg-white" />
    </div>
  );
}
