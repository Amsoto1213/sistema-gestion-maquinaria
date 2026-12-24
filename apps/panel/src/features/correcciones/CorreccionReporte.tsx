import { Lista } from '../marco/Lista';
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import {
  armarRespuestas,
  camposDelReporte,
  consultaCampos,
  respuestasDe,
  sinResponder,
  textoEntrada,
  type Campo as Item,
  type ConItems,
  type Formulario,
} from "../formularios/formularios";
import { traerCatalogos } from "../reportes/consulta";
import {
  armarCambios,
  CAMPOS,
  conValorTotal,
  corregir,
  etiquetaCampo,
  pidioCorreccion,
  textoValor,
  traerCambios,
  validarMotivo,
  valorAMano,
  valoresDe,
  type Original,
  type TablaReporte,
} from "./correcciones";

const entrada = "w-full rounded-md border border-slate-300 px-2 py-1 text-sm";
const boton =
  "w-36 shrink-0 rounded-md border border-slate-300 bg-white px-3 py-1 text-sm text-slate-700 not-disabled:hover:border-indigo-500 not-disabled:hover:bg-indigo-50 disabled:opacity-40";
const botonPrincipal =
  "w-40 shrink-0 rounded-md bg-indigo-600 not-disabled:hover:bg-indigo-500 px-3 py-1 text-sm text-white disabled:opacity-40";
const fechaHora = new Intl.DateTimeFormat("es-CO", {
  day: "numeric",
  month: "short",
  hour: "numeric",
  minute: "2-digit",
  timeZone: "America/Bogota",
});

/** El preoperacional no lleva ítems configurables: tiene su plantilla. */
const FORMULARIO: Partial<Record<TablaReporte, Formulario>> = {
  reportes_diarios: "control_diario",
  tanqueos: "tanqueo",
  viajes_material: "viaje",
};

const consultaCatalogos = {
  queryKey: ["catalogos"],
  queryFn: traerCatalogos,
  staleTime: 5 * 60_000,
};

/** Un ítem configurable (HU-33): lo que respondieron, editable con motivo. */
function EntradaItem({
  item,
  valor,
  falta,
  anulado,
  onCambio,
}: {
  item: Item;
  valor: string;
  falta: boolean;
  anulado: boolean;
  onCambio: (v: string) => void;
}) {
  // Una opción que ya no está en la lista se sigue viendo en lo respondido.
  const opciones =
    item.tipo === "si_no"
      ? [
          ["si", "Sí"],
          ["no", "No"],
        ]
      : [
          ...new Set([...item.opciones, ...(valor === "" ? [] : [valor])]),
        ].map((o) => [o, o]);
  return (
    <label className="text-sm">
      {item.etiqueta}
      {item.tipo === "si_no" || item.tipo === "lista" ? (
        <Lista
          className={entrada}
          disabled={anulado}
          value={valor}
          onChange={(e) => onCambio(e.target.value)}
        >
          <option value="" />
          {opciones.map(([v, t]) => (
            <option key={v} value={v}>
              {t}
            </option>
          ))}
        </Lista>
      ) : (
        <input
          className={entrada}
          disabled={anulado}
          inputMode={item.tipo === "numero" ? "decimal" : undefined}
          value={valor}
          onChange={(e) => onCambio(e.target.value)}
        />
      )}
      {falta && <span className="text-xs text-red-600">Sin responder</span>}
    </label>
  );
}

/** Cambios hechos al reporte: quién, cuándo, el motivo y qué había antes. */
function HistorialCambios({
  tabla,
  id,
  items,
  nombres,
}: {
  tabla: TablaReporte;
  id: string;
  items: Item[];
  nombres: ReadonlyMap<string, string>;
}) {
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
                `${items.find((x) => x.id === f.campo)?.etiqueta ?? etiquetaCampo(tabla, f.campo)} de ${textoValor(f.campo, f.antes, nombres)} a ${textoValor(f.campo, f.despues, nombres)}`,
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
  reporte: Original & ConItems & { id: string; estado: string };
}) {
  const cliente = useQueryClient();
  const [valores, setValores] = useState(() => valoresDe(tabla, reporte));
  const todos = useQuery(consultaCampos);
  // Máquinas y obras solo se piden si este reporte las deja corregir.
  const catalogos = useQuery({
    ...consultaCatalogos,
    enabled: CAMPOS[tabla].some((c) => typeof c.opciones === "string"),
  });
  const nombres = new Map(
    [
      ...(catalogos.data?.equipos ?? []),
      ...(catalogos.data?.obras ?? []),
    ].map((o) => [o.id, o.etiqueta]),
  );
  // Un valor total escrito a mano no se toca al cambiar galones o precio.
  const [aMano, setAMano] = useState(() => valorAMano(reporte));
  const formulario = FORMULARIO[tabla];
  const items = formulario
    ? camposDelReporte(todos.data ?? [], formulario, reporte)
    : [];
  // Anular una inspección tocaría sus novedades y el estado de la máquina.
  const seAnula = tabla !== "preoperacionales";
  // Solo lo que la persona cambió; lo demás se lee del reporte.
  const [editados, setEditados] = useState<Record<string, string>>({});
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
        const extra = armarRespuestas(items, reporte, editados);
        if (!extra.ok) throw new Error(extra.error);
        cambios = r.cambios;
        if (Object.keys(extra.cambios).length > 0)
          cambios.datos_extra = extra.cambios;
        if (Object.keys(cambios).length === 0)
          throw new Error("No hay cambios para guardar.");
        // Corregirlo atiende el pedido: sale de la lista sin otro paso.
        if (pidioCorreccion(reporte))
          cambios = { ...cambios, estado: "enviado", motivo_revision: null };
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

  const poner = (campo: string, v: string) => {
    setError(null);
    setHecho(null);
    if (campo === "valor_cop") setAMano(v.trim() !== "");
    const recalcular =
      tabla === "tanqueos" &&
      !aMano &&
      (campo === "galones" || campo === "precio_galon");
    setValores((x) => {
      const n = { ...x, [campo]: v };
      return recalcular ? conValorTotal(n) : n;
    });
  };

  return (
    <div className="space-y-3 rounded-md border border-slate-300 bg-white p-3">
      <p className="text-sm font-medium">
        {seAnula ? "Corregir o anular" : "Corregir"}
      </p>
      <div className="grid grid-cols-2 gap-3 md:grid-cols-5">
        {CAMPOS[tabla].map((c) => (
          <label key={c.campo} className="text-sm">
            {c.etiqueta}
            {c.tipo === "si_no" ? (
              <Lista
                className={entrada}
                disabled={anulado}
                value={valores[c.campo]}
                onChange={(e) => poner(c.campo, e.target.value)}
              >
                <option value="si">Sí</option>
                <option value="no">No</option>
              </Lista>
            ) : c.tipo === "pago" ? (
              <Lista
                className={entrada}
                disabled={anulado}
                value={valores[c.campo]}
                onChange={(e) => poner(c.campo, e.target.value)}
              >
                <option value="">Sin marcar</option>
                <option value="si">H&N</option>
                <option value="no">Por cobrar</option>
              </Lista>
            ) : c.tipo === "lista" ? (
              <Lista
                className={entrada}
                disabled={
                  anulado ||
                  (typeof c.opciones === "string" && !catalogos.data)
                }
                value={valores[c.campo]}
                onChange={(e) => poner(c.campo, e.target.value)}
              >
                {c.vacio && <option value="">{c.vacio}</option>}
                {(typeof c.opciones === "string"
                  ? (catalogos.data?.[c.opciones] ?? []).map((o) => [
                      o.id,
                      o.etiqueta,
                    ])
                  : (c.opciones ?? [])
                ).map(([v, t]) => (
                  <option key={v} value={v}>
                    {t}
                  </option>
                ))}
              </Lista>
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
      {catalogos.isError && (
        <p className="text-sm text-red-600">
          No se pudieron cargar las máquinas y las obras.
        </p>
      )}
      {todos.isError && (
        <p className="text-sm text-red-600">{todos.error.message}</p>
      )}
      {items.length > 0 && (
        <div className="space-y-1 border-t pt-3">
          <p className="text-sm font-medium">Ítems del formulario</p>
          <div className="grid grid-cols-2 gap-3 md:grid-cols-5">
            {items.map((i) => (
              <EntradaItem
                key={i.id}
                item={i}
                valor={
                  editados[i.id] ?? textoEntrada(respuestasDe(reporte)[i.id])
                }
                falta={sinResponder(i, reporte)}
                anulado={anulado}
                onCambio={(v) => (
                  setError(null),
                  setHecho(null),
                  setEditados((x) => ({ ...x, [i.id]: v }))
                )}
              />
            ))}
          </div>
        </div>
      )}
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
        {seAnula && (
          <button
            type="button"
            className={boton}
            disabled={anulado || m.isPending}
            onClick={() => m.mutate("anular")}
          >
            Anular
          </button>
        )}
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
      <HistorialCambios
        tabla={tabla}
        id={reporte.id}
        items={todos.data ?? []}
        nombres={nombres}
      />
    </div>
  );
}
