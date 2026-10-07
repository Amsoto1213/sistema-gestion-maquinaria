import { useEffect, useMemo, useState } from "react";
import { useForm } from "react-hook-form";
import { zodResolver } from "@hookform/resolvers/zod";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import type { Session } from "@supabase/supabase-js";
import { supabase } from "../../lib/supabase";
import { adjuntosHabilitados, subirAdjuntos } from "../../lib/adjuntos";
import {
  controlDiarioSchema,
  toRow,
  type ControlDiarioInput,
  type ControlDiarioValues,
} from "../../forms/controlDiario.schema";
import { obtenerMedicion } from "../../lib/equipos";
import { EquipoSelect, type Equipo } from "./EquipoSelect";
import { Firma } from "./Firma";
import { Fotos } from "./Fotos";
import { Campo, Ficha, Seccion, Toggle, areaCls, btnPrimario, inputCls } from "./ui";

type Obra = { id: string; nombre: string; direccion: string | null };

const hoyBogota = () => new Intl.DateTimeFormat("en-CA", { timeZone: "America/Bogota" }).format(new Date());

const aNumero = (v: unknown) => {
  if (v === "" || v == null) return null;
  const n = Number(String(v).replace(",", "."));
  return Number.isFinite(n) ? n : null;
};

const nuevoFormulario = (): ControlDiarioInput => ({
  client_uuid: crypto.randomUUID(),
  obra_id: "",
  equipo_id: "",
  fecha: hoyBogota(),
  horometro_inicial: "",
  horometro_final: "",
  km_inicial: "",
  km_final: "",
  horas_standby: 0,
  combustible: "",
  aceite: "",
  ubicacion_labor: "",
  varado: false,
  varado_combustible: false,
  pinchado: false,
  mantenimiento: false,
  otro: "",
  observaciones: "",
  receptor_nombre: "",
  receptor_cargo: "",
});

export function ControlDiarioForm({ session }: { session: Session }) {
  const userId = session.user.id;
  const queryClient = useQueryClient();

  const [equipo, setEquipo] = useState<Equipo | null>(null);
  const [fotos, setFotos] = useState<File[]>([]);
  const [firmaOp, setFirmaOp] = useState<Blob | null>(null);
  const [enviando, setEnviando] = useState(false);
  const [errorEnvio, setErrorEnvio] = useState<string | null>(null);
  const [resultado, setResultado] = useState<{ numero: number; advertencia: string | null } | null>(null);

  const valoresIniciales = useMemo(nuevoFormulario, []);

  const {
    register,
    handleSubmit,
    watch,
    setValue,
    reset,
    formState: { errors },
  } = useForm<ControlDiarioInput, unknown, ControlDiarioValues>({
    resolver: zodResolver(controlDiarioSchema),
    defaultValues: valoresIniciales,
  });

  const { data: equipos = [] } = useQuery({
    queryKey: ["equipos"],
    queryFn: async () => {
      const { data, error } = await supabase
        .from("equipos")
        .select("id,codigo,nombre,marca,linea,placa,no_serie,obra_id,operador_habitual_id,horometro_actual,km_actual,tipos_equipo(nombre,medicion)")
        .eq("activo", true)
        .order("codigo");
      if (error) throw error;
      return data as unknown as Equipo[];
    },
  });

  const { data: obras = [] } = useQuery({
    queryKey: ["obras"],
    queryFn: async () => {
      const { data, error } = await supabase.from("obras").select("id,nombre,direccion").eq("activa", true).order("nombre");
      if (error) throw error;
      return data as Obra[];
    },
  });

  const { data: perfil } = useQuery({
    queryKey: ["perfil", userId],
    queryFn: async () => {
      const { data, error } = await supabase.from("perfiles").select("nombre_completo").eq("id", userId).single();
      if (error) throw error;
      return data;
    },
  });

  // Determinar unidad de medida según el equipo seleccionado
  const unidadMedida = obtenerMedicion(equipo);
  const esVehiculo = unidadMedida === "kilometros";

  const [iniH, finH, iniK, finK, obraId] = watch([
    "horometro_inicial",
    "horometro_final",
    "km_inicial",
    "km_final",
    "obra_id",
  ]);

  // Cálculo dinámico de horas o kilómetros recorridos
  const a = aNumero(esVehiculo ? iniK : iniH);
  const b = aNumero(esVehiculo ? finK : finH);
  const totalRecorrido = a != null && b != null ? Math.round((b - a) * 10) / 10 : null;
  const esInvalido = totalRecorrido != null && (totalRecorrido < 0 || (!esVehiculo && totalRecorrido > 24));
  const obra = obras.find((o) => o.id === obraId);

  function elegirEquipo(eq: Equipo) {
    setEquipo(eq);
    setValue("equipo_id", eq.id, { shouldValidate: true });

    const equipoEsVehiculo = obtenerMedicion(eq) === "kilometros";
    if (equipoEsVehiculo) {
      setValue("km_inicial", (eq as any).km_actual ?? "", { shouldValidate: true });
      setValue("horometro_inicial", "");
    } else {
      setValue("horometro_inicial", (eq as any).horometro_actual ?? "", { shouldValidate: true });
      setValue("km_inicial", "");
    }

    if (eq.obra_id) setValue("obra_id", eq.obra_id, { shouldValidate: true });
  }

  function reiniciar() {
    reset(nuevoFormulario());
    setEquipo(null);
    setFotos([]);
    setFirmaOp(null);
    setErrorEnvio(null);
    setResultado(null);
  }

  const propios = equipos.filter((e) => e.operador_habitual_id === userId);
  useEffect(() => {
    if (!equipo && propios.length === 1) elegirEquipo(propios[0]);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [equipo, propios.length]);

  const onSubmit = handleSubmit(async (values) => {
    setEnviando(true);
    setErrorEnvio(null);

    const { data, error } = await supabase
      .from("reportes_diarios")
      .insert(toRow(values, userId))
      .select("id, numero")
      .single();

    if (error) {
      setErrorEnvio(error.code === "23505" ? "Este reporte ya se envió." : error.message);
      queryClient.invalidateQueries({ queryKey: ["equipos"] });
      setEnviando(false);
      return;
    }

    let advertencia: string | null = null;
    if (fotos.length > 0 || firmaOp) {
      if (!adjuntosHabilitados) {
        advertencia = "Las fotos y firmas todavía no se guardan: falta activar la subida a SharePoint.";
      } else {
        try {
          await subirAdjuntos({
            entidad: "reporte_diario",
            entidadId: data.id,
            fotos,
            firmaOperador: firmaOp,
          });
        } catch {
          advertencia = "El reporte se envió, pero no se pudieron subir las fotos o firmas.";
        }
      }
    }

    await queryClient.invalidateQueries({ queryKey: ["equipos"] });
    setResultado({ numero: data.numero, advertencia });
    setEnviando(false);
  });

  if (resultado) {
    return (
      <div className="mx-auto grid max-w-xl gap-4 p-4">
        <div className="bg-medidor p-5 text-white [clip-path:polygon(0_0,100%_0,100%_78%,94%_100%,0_100%)]">
          <p className="text-sm font-semibold text-white/70">Reporte enviado</p>
          <p className="marca pb-3 text-5xl tabular-nums text-naranja">N.° {resultado.numero}</p>
        </div>
        {resultado.advertencia && (
          <p role="status" className="rounded-xl border-2 border-tinta/25 bg-white p-3 font-semibold">
            {resultado.advertencia}
          </p>
        )}
        <button type="button" onClick={reiniciar} className={btnPrimario}>
          Nuevo reporte
        </button>
      </div>
    );
  }

  const hayErrores = Object.keys(errors).length > 0;

  return (
    <form onSubmit={onSubmit} noValidate className="mx-auto mt-2 grid max-w-xl gap-2 pb-32">
      <Seccion titulo="Equipo y obra">
        <Campo como="div" etiqueta="Equipo" error={errors.equipo_id?.message}>
          <EquipoSelect equipos={equipos} seleccionado={equipo} onSelect={elegirEquipo} userId={userId} />
        </Campo>

        {equipo && !equipo.operador_habitual_id && (
          <p role="note" className="rounded-xl border-2 border-naranja bg-naranja/10 p-3 text-sm font-semibold">
            Este equipo aún no tiene operador. Al enviar el reporte quedará asignado a ti.
          </p>
        )}

        <dl className="grid grid-cols-2 gap-3">
          <Ficha etiqueta="Serie o placa" valor={equipo ? equipo.placa ?? equipo.no_serie : null} />
          <Ficha etiqueta="Operador" valor={perfil?.nombre_completo} />
        </dl>

        <Campo etiqueta="Obra" error={errors.obra_id?.message}>
          <select className={inputCls} {...register("obra_id")}>
            <option value="">Selecciona la obra</option>
            {obras.map((o) => (
              <option key={o.id} value={o.id}>
                {o.nombre}
              </option>
            ))}
          </select>
        </Campo>
        <dl>
          <Ficha etiqueta="Dirección de la obra" valor={obra?.direccion} />
        </dl>

        <Campo etiqueta="Fecha" error={errors.fecha?.message}>
          <input type="date" className={inputCls} {...register("fecha")} />
        </Campo>
      </Seccion>

      <Seccion titulo={esVehiculo ? "Kilometraje del vehículo" : "Horómetro"}>
        <div
          className="relative -mx-4 overflow-hidden bg-medidor px-4 pb-7 pt-4 [clip-path:polygon(0_0,100%_0,100%_78%,94%_100%,0_100%)]"
          aria-live="polite"
        >
          <span aria-hidden className="absolute -top-2 bottom-0 right-14 w-3 -skew-x-[22deg] bg-naranja" />
          <span aria-hidden className="absolute -top-2 bottom-0 right-24 w-1.5 -skew-x-[22deg] bg-ambar" />
          <p className="text-sm font-semibold text-white/70">
            {esVehiculo ? "Kilómetros recorridos" : "Horas trabajadas"}
          </p>
          <p className={`marca tabular-nums ${esInvalido ? "text-4xl leading-[1.5] text-white" : "text-6xl text-naranja"}`}>
            {totalRecorrido == null ? "—" : esInvalido ? "Revisar" : totalRecorrido.toFixed(1)}
            {totalRecorrido != null && !esInvalido && (
              <span className="ml-1 text-2xl text-white/60">{esVehiculo ? "km" : "h"}</span>
            )}
          </p>
        </div>

        <div className="grid grid-cols-2 gap-3">
          {esVehiculo ? (
            <>
              <Campo
                etiqueta="Kilometraje inicial"
                error={errors.km_inicial?.message}
                ayuda={equipo ? "Último valor registrado" : undefined}
              >
                <input inputMode="decimal" className={inputCls} placeholder="0.0" {...register("km_inicial")} />
              </Campo>
              <Campo etiqueta="Kilometraje final" error={errors.km_final?.message}>
                <input inputMode="decimal" className={inputCls} placeholder="0.0" {...register("km_final")} />
              </Campo>
            </>
          ) : (
            <>
              <Campo
                etiqueta="Hora inicial"
                error={errors.horometro_inicial?.message}
                ayuda={equipo ? "Último valor registrado" : undefined}
              >
                <input inputMode="decimal" className={inputCls} placeholder="0.0" {...register("horometro_inicial")} />
              </Campo>
              <Campo etiqueta="Hora final" error={errors.horometro_final?.message}>
                <input inputMode="decimal" className={inputCls} placeholder="0.0" {...register("horometro_final")} />
              </Campo>
            </>
          )}
        </div>

        {!esVehiculo && (
          <Campo etiqueta="Horas en espera (standby)" error={errors.horas_standby?.message}>
            <input inputMode="decimal" className={inputCls} {...register("horas_standby")} />
          </Campo>
        )}
      </Seccion>

      <Seccion titulo="Consumos del día">
        <div className="grid grid-cols-2 gap-3">
          <Campo etiqueta="Combustible (galones)" error={errors.combustible?.message}>
            <input inputMode="decimal" className={inputCls} placeholder="0" {...register("combustible")} />
          </Campo>
          <Campo etiqueta="Aceite" error={errors.aceite?.message}>
            <input inputMode="decimal" className={inputCls} placeholder="0" {...register("aceite")} />
          </Campo>
        </div>
      </Seccion>

      <Seccion titulo="Labor ejecutada">
        <Campo etiqueta="Ubicación y trabajo realizado" error={errors.ubicacion_labor?.message}>
          <textarea className={areaCls} {...register("ubicacion_labor")} />
        </Campo>
      </Seccion>

      <Seccion titulo="Novedades del equipo">
        <div className="grid grid-cols-2 gap-3">
          <Toggle etiqueta="Equipo varado" {...register("varado")} />
          <Toggle etiqueta="Varado por combustible" {...register("varado_combustible")} />
          <Toggle etiqueta="Equipo pinchado" {...register("pinchado")} />
          <Toggle etiqueta="Mantenimiento" {...register("mantenimiento")} />
        </div>
        <Campo etiqueta="Otra novedad" error={errors.otro?.message}>
          <input className={inputCls} {...register("otro")} />
        </Campo>
        <Campo etiqueta="Observaciones" error={errors.observaciones?.message}>
          <textarea className={areaCls} {...register("observaciones")} />
        </Campo>
      </Seccion>

      <Seccion titulo="Recepción en obra">
        <div className="grid grid-cols-2 gap-3">
          <Campo etiqueta="Nombre del receptor" error={errors.receptor_nombre?.message}>
            <input className={inputCls} placeholder="Ej: Juan Pérez" {...register("receptor_nombre")} />
          </Campo>
          <Campo etiqueta="Cargo del receptor" error={errors.receptor_cargo?.message}>
            <input className={inputCls} placeholder="Ej: Residente / Interventor" {...register("receptor_cargo")} />
          </Campo>
        </div>
      </Seccion>

      <Seccion titulo="Fotos">
        <Fotos value={fotos} onChange={setFotos} />
      </Seccion>

      <Seccion titulo="Firma">
        <Firma etiqueta="Firma del operador" onChange={setFirmaOp} />
      </Seccion>

      <div className="fixed inset-x-0 bottom-0 border-t border-tinta/15 bg-white px-4 pb-[calc(0.75rem+env(safe-area-inset-bottom))] pt-3 shadow-[0_-8px_24px_rgba(10,35,66,0.10)]">
        <div className="mx-auto max-w-xl">
          {errorEnvio && (
            <p role="alert" className="mb-2 text-sm font-semibold text-error">
              {errorEnvio}
            </p>
          )}
          {hayErrores && !errorEnvio && (
            <p role="alert" className="mb-2 text-sm font-semibold text-error">
              Revisa los campos marcados en rojo.
            </p>
          )}
          <button type="submit" disabled={enviando} className={btnPrimario}>
            {enviando ? "Enviando…" : "Enviar reporte"}
          </button>
        </div>
      </div>
    </form>
  );
}