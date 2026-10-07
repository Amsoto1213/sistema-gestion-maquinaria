import imageCompression from "browser-image-compression";
import { useEffect, useMemo, useRef, useState } from "react";

const MAX_FOTOS = 6;

export function Fotos({ value, onChange }: { value: File[]; onChange: (f: File[]) => void }) {
  const inputRef = useRef<HTMLInputElement>(null);
  const [procesando, setProcesando] = useState(false);

  const urls = useMemo(() => value.map((f) => URL.createObjectURL(f)), [value]);
  useEffect(() => () => urls.forEach((u) => URL.revokeObjectURL(u)), [urls]);

  async function agregar(files: FileList | null) {
    if (!files) return;
    setProcesando(true);
    try {
      const comprimidas = await Promise.all(
        Array.from(files)
          .slice(0, MAX_FOTOS - value.length)
          .map((f) => imageCompression(f, { maxSizeMB: 0.4, maxWidthOrHeight: 1600, useWebWorker: true }))
      );
      onChange([...value, ...comprimidas]);
    } finally {
      setProcesando(false);
      if (inputRef.current) inputRef.current.value = "";
    }
  }

  return (
    <div className="grid gap-3">
      {urls.length > 0 && (
        <ul className="grid grid-cols-3 gap-2">
          {urls.map((u, i) => (
            <li key={u} className="relative aspect-square overflow-hidden rounded-lg border-2 border-tinta/25">
              <img src={u} alt={`Foto ${i + 1}`} className="h-full w-full object-cover" />
              <button
                type="button"
                aria-label={`Quitar foto ${i + 1}`}
                onClick={() => onChange(value.filter((_, j) => j !== i))}
                className="absolute right-0 top-0 h-9 w-9 bg-tinta text-xl font-bold text-naranja"
              >
                ×
              </button>
            </li>
          ))}
        </ul>
      )}
      <input
        ref={inputRef}
        type="file"
        accept="image/*"
        capture="environment"
        multiple
        className="sr-only"
        id="fotos"
        onChange={(e) => agregar(e.target.files)}
      />
      <label
        htmlFor="fotos"
        className={`flex h-14 items-center justify-center rounded-xl border-2 border-dashed border-naranja text-lg font-semibold ${
          value.length >= MAX_FOTOS ? "opacity-40" : "cursor-pointer active:bg-naranja/15"
        }`}
      >
        {procesando ? "Procesando…" : value.length >= MAX_FOTOS ? "Máximo 6 fotos" : "Tomar foto"}
      </label>
    </div>
  );
}
