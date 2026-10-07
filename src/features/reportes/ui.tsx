import type { ComponentProps, ReactNode } from "react";

const base =
  "w-full rounded-xl border-2 border-tinta/25 bg-white px-3 text-lg text-tinta placeholder:text-tinta/40 focus:border-naranja focus:outline-none focus:ring-4 focus:ring-naranja/30";
export const inputCls = `h-12 ${base}`;
export const areaCls = `min-h-24 py-2 ${base}`;

// Botón principal: forma de cápsula (como la marca) y degradé naranja del logo
export const btnPrimario =
  "marca h-14 w-full rounded-full bg-gradient-to-r from-naranja to-ambar text-lg text-tinta focus-visible:ring-4 focus-visible:ring-tinta/40 active:translate-y-px disabled:opacity-60";

export function Seccion({ titulo, children }: { titulo: string; children: ReactNode }) {
  return (
    <section className="bg-white px-4 pb-5 pt-4">
      <h2 className="marca mb-4 flex items-center gap-2.5 text-xl text-tinta">
        <span aria-hidden className="h-6 w-2 rounded-full bg-gradient-to-b from-ambar to-naranja" />
        {titulo}
      </h2>
      <div className="grid gap-4">{children}</div>
    </section>
  );
}

type CampoProps = {
  etiqueta: string;
  error?: string;
  ayuda?: string;
  como?: "label" | "div";
  children: ReactNode;
};

export function Campo({ etiqueta, error, ayuda, como: Tag = "label", children }: CampoProps) {
  return (
    <Tag className="grid gap-1.5">
      <span className="text-[15px] font-semibold">{etiqueta}</span>
      {children}
      {error ? (
        <span role="alert" className="text-sm font-semibold text-error">{error}</span>
      ) : (
        ayuda && <span className="text-sm text-tinta/60">{ayuda}</span>
      )}
    </Tag>
  );
}

// Dato de solo lectura (encabezado del talonario)
export function Ficha({ etiqueta, valor }: { etiqueta: string; valor?: string | null }) {
  return (
    <div>
      <dt className="text-sm text-tinta/60">{etiqueta}</dt>
      <dd className="font-semibold">{valor || "Sin dato"}</dd>
    </div>
  );
}

// Casilla grande, pensada para dedos con guantes
export function Toggle({ etiqueta, ...rest }: ComponentProps<"input"> & { etiqueta: string }) {
  return (
    <label className="relative block">
      <input type="checkbox" className="peer sr-only" {...rest} />
      <span className="flex min-h-14 items-center justify-center rounded-xl border-2 border-tinta/25 bg-white px-2 text-center text-lg font-semibold leading-tight peer-checked:border-tinta peer-checked:bg-tinta peer-checked:text-naranja peer-focus-visible:ring-4 peer-focus-visible:ring-naranja/40">
        {etiqueta}
      </span>
    </label>
  );
}
