import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import {
  armarCambios,
  CAMPOS,
  corregir,
  etiquetaCampo,
  textoValor,
  traerCambios,
  validarMotivo,
  valoresDe,
  type Original,
  type TablaReporte,
} from "./correcciones";

const entrada = "w-full rounded-md border border-slate-300 px-2 py-1 text-sm";
const boton =
  "w-36 shrink-0 rounded-md border border-slate-300 px-3 py-1 text-sm text-slate-700 hover:bg-slate-50 disabled:opacity-40";
const botonPrincipal =
  "w-40 shrink-0 rounded-md bg-indigo-600 px-3 py-1 text-sm text-white disabled:opacity-40";
const fechaHora = new Intl.DateTimeFormat("es-CO", {
  day: "numeric",
  month: "short",
  hour: "numeric",
  minute: "2-digit",
  timeZone: "America/Bogota",
});

/** Cambios hechos al reporte: quién, cuándo, el motivo y qué había antes. */
function HistorialCambios({ tabla, id }: { tabla: TablaReporte; id: string }) {
  const c = useQuery({
    queryKey: ["cambios", tabla, id],
    queryFn: () => traerCambios(tabla, id),
  });
  if (c.isPending)
    return <p className="text-xs text-slate-500">Cargando cambios…</p>;
  if (c.isError)
    return <p className="text-xs text-red-600">{c.error.message}</p>;
  if (c.data.length === 0)
    return (
      <p className="text-xs text-slate-500">
        Sin cambios: está como llegó del celular.
      </p>
    );
  return (
    <ul className="space-y-1 text-xs text-slate-600">
      {c.data.map((x, i) => (
        <li key={i}>
          <span className="font-medium text-slate-700">
            {fechaHora.format(new Date(x.hechoEn))} · {x.hechoPor}
          </span>
          {x.motivo && <> · “{x.motivo}”</>}:{" "}
          {x.campos
            .map(
              (f) =>
                `${etiquetaCampo(tabla, f.campo)} de ${textoValor(f.campo, f.antes)} a ${textoValor(f.campo, f.despues)}`,
            )
            .join("; ")}
        </li>
      ))}
    </ul>
  );
}

/**
 * HU-23: la administradora corrige, da por revisado o anula un reporte, siempre
 * con motivo. Nada se borra: queda el valor anterior, quién y cuándo.
 */
export function CorreccionReporte({
  tabla,
  reporte,
}: {
  tabla: TablaReporte;
  reporte: Original & { id: string; estado: string };
}) {
  const cliente = useQueryClient();
  const [valores, setValores] = useState(() => valoresDe(tabla, reporte));
  const [motivo, setMotivo] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [hecho, setHecho] = useState<string | null>(null);
  const anulado = reporte.estado === "anulado";

  const m = useMutation({
    mutationFn: async (accion: "corregir" | "revisado" | "anular") => {
      const errMotivo = validarMotivo(motivo);
      if (errMotivo) throw new Error(errMotivo);
      let cambios: Record<string, unknown> = {};
      if (accion === "corregir") {
        const r = armarCambios(tabla, reporte, valores);
        if (!r.ok) throw new Error(r.error);
        if (Object.keys(r.cambios).length === 0)
          throw new Error("No hay cambios para guardar.");
        cambios = r.cambios;
      } else if (accion === "revisado")
        cambios = { estado: "enviado", motivo_revision: null };
      else cambios = { estado: "anulado" };
      await corregir(tabla, reporte.id, cambios, motivo);
      return accion;
    },
    onSuccess: (accion) => {
      setHecho(
        accion === "anular"
          ? "Reporte anulado."
          : accion === "revisado"
            ? "Reporte dado por revisado."
            : "Corrección guardada.",
      );
      setMotivo("");
      void cliente.invalidateQueries({ queryKey: ["reportes"] });
      void cliente.invalidateQueries({
        queryKey: ["cambios", tabla, reporte.id],
      });
    },
    onError: (e) => (
      setHecho(null),
      setError(e instanceof Error ? e.message : "No se pudo guardar.")
    ),
  });

  const poner = (campo: string, v: string) => (
    setError(null),
    setHecho(null),
    setValores((x) => ({ ...x, [campo]: v }))
  );

  return (
    <div className="space-y-3 rounded-md border border-slate-300 bg-white p-3">
      <p className="text-sm font-medium">Corregir o anular</p>
      <div className="grid grid-cols-2 gap-3 md:grid-cols-5">
        {CAMPOS[tabla].map((c) => (
          <label key={c.campo} className="text-sm">
            {c.etiqueta}
            {c.tipo === "si_no" ? (
              <select
                className={entrada}
                disabled={anulado}
                value={valores[c.campo]}
                onChange={(e) => poner(c.campo, e.target.value)}
              >
                <option value="si">Sí</option>
                <option value="no">No</option>
              </select>
            ) : c.tipo === "pago" ? (
              <select
                className={entrada}
                disabled={anulado}
                value={valores[c.campo]}
                onChange={(e) => poner(c.campo, e.target.value)}
              >
                <option value="">Sin marcar</option>
                <option value="si">H&N</option>
                <option value="no">Por cobrar</option>
              </select>
            ) : (
              <input
                className={entrada}
                disabled={anulado}
                inputMode={c.tipo === "numero" ? "decimal" : undefined}
                value={valores[c.campo]}
                onChange={(e) => poner(c.campo, e.target.value)}
              />
            )}
          </label>
        ))}
      </div>
      <div className="flex flex-wrap items-end gap-2">
        <label className="flex-1 text-sm">
          Motivo del cambio
          <input
            className={entrada}
            placeholder="Por ejemplo: el operador confirmó por teléfono que la lectura final es 1030"
            value={motivo}
            onChange={(e) => (
              setError(null),
              setHecho(null),
              setMotivo(e.target.value)
            )}
          />
        </label>
        <button
          type="button"
          className={boton}
          disabled={anulado || m.isPending}
          onClick={() => m.mutate("anular")}
        >
          Anular
        </button>
        <button
          type="button"
          className={boton}
          disabled={reporte.estado !== "a_revisar" || m.isPending}
          onClick={() => m.mutate("revisado")}
        >
          Dar por revisado
        </button>
        <button
          type="button"
          className={botonPrincipal}
          disabled={anulado || m.isPending}
          onClick={() => m.mutate("corregir")}
        >
          {m.isPending ? "Guardando" : "Guardar corrección"}
        </button>
      </div>
      {error && <p className="text-right text-sm text-red-600">{error}</p>}
      {hecho && <p className="text-right text-sm text-emerald-700">{hecho}</p>}
      <HistorialCambios tabla={tabla} id={reporte.id} />
    </div>
  );
}
