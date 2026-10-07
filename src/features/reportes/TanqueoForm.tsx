import { useEffect, useMemo, useState } from "react";
import { useForm } from "react-hook-form";
import { zodResolver } from "@hookform/resolvers/zod";
import type { Session } from "@supabase/supabase-js";
import { tanqueoSchema, toRowTanqueo, type TanqueoInput, type TanqueoValues } from "../../forms/tanqueo.schema";
import { esVehiculo, type EquipoConKm } from "../../lib/equipos";
import { BarraEnvio, PantallaResultado, SeccionEquipoObra } from "./compartidos";
import { Fotos } from "./Fotos";
import { useAutoSeleccion, useCatalogos } from "./useCatalogos";
import { useEnvio } from "./useEnvio";
import { Campo, Seccion, Toggle, inputCls } from "./ui";

// "2026-10-06T15:04" en hora de Bogotá, formato del input datetime-local
const ahoraBogota = () =>
  new Intl.DateTimeFormat("sv-SE", { timeZone: "America/Bogota", dateStyle: "short", timeStyle: "short" })
    .format(new Date())
    .replace(" ", "T");

const nuevo = (recibidoPor = ""): TanqueoInput => ({
  client_uuid: crypto.randomUUID(),
  obra_id: "",
  equipo_id: "",
  fecha_hora: ahoraBogota(),
  ciudad: "",
  horometro: "",
  kilometraje: "",
  tipo: "",
  galones: "",
  valor: "",
  despachado_por: "",
  recibido_por: recibidoPor,
});

export function TanqueoForm({ session }: { session: Session }) {
  const userId = session.user.id;
  const { equipos, obras, perfil } = useCatalogos(userId);
  const envio = useEnvio("tanqueos", "tanqueo");

  const [equipo, setEquipo] = useState<EquipoConKm | null>(null);
  const [fotos, setFotos] = useState<File[]>([]);

  const valoresIniciales = useMemo(() => nuevo(), []);
  const {
    register,
    handleSubmit,
    watch,
    setValue,
    getValues,
    setError,
    reset,
    formState: { errors },
  } = useForm<TanqueoInput, unknown, TanqueoValues>({
    resolver: zodResolver(tanqueoSchema),
    defaultValues: valoresIniciales,
  });

  const vehiculo = esVehiculo(equipo);
  const obraId = watch("obra_id") as string;

  function elegirEquipo(eq: EquipoConKm) {
    setEquipo(eq);
    setValue("equipo_id", eq.id, { shouldValidate: true });
    setValue("horometro", "");
    setValue("kilometraje", "");
    if (eq.obra_id) setValue("obra_id", eq.obra_id, { shouldValidate: true });
  }
  useAutoSeleccion(equipos, userId, equipo, elegirEquipo);

  // "Recibido por" = el propio operador, salvo que lo cambie
  useEffect(() => {
    if (perfil && !getValues("recibido_por")) setValue("recibido_por", perfil.nombre_completo);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [perfil]);

  function reiniciar() {
    reset(nuevo(perfil?.nombre_completo));
    setEquipo(null);
    setFotos([]);
    envio.reiniciar();
  }

  const onSubmit = handleSubmit(async (v) => {
    const medida = vehiculo ? v.kilometraje : v.horometro;
    if (medida == null) {
      setError(vehiculo ? "kilometraje" : "horometro", { message: "Obligatorio" });
      return;
    }
    await envio.enviar(toRowTanqueo(v, userId), fotos);
  });

  if (envio.resultado) {
    return <PantallaResultado numero={envio.resultado.numero} advertencia={envio.resultado.advertencia} onNuevo={reiniciar} />;
  }

  const ultimo = equipo ? (vehiculo ? equipo.km_actual : equipo.horometro_actual) : null;
  const ayudaMedida = ultimo != null ? `Último valor registrado: ${ultimo}` : undefined;

  return (
    <form onSubmit={onSubmit} noValidate className="mx-auto mt-2 grid max-w-xl gap-2 pb-32">
      <SeccionEquipoObra
        equipos={equipos}
        equipo={equipo}
        onSelect={elegirEquipo}
        userId={userId}
        nombreOperador={perfil?.nombre_completo}
        obras={obras}
        obraRegistro={register("obra_id")}
        obraId={obraId}
        errorEquipo={errors.equipo_id?.message}
        errorObra={errors.obra_id?.message}
      >
        <Campo etiqueta="Fecha y hora" error={errors.fecha_hora?.message}>
          <input type="datetime-local" className={inputCls} {...register("fecha_hora")} />
        </Campo>
        <Campo etiqueta="Ciudad" error={errors.ciudad?.message}>
          <input className={inputCls} {...register("ciudad")} />
        </Campo>
      </SeccionEquipoObra>

      <Seccion titulo="Combustible">
        <Campo como="div" etiqueta="Tipo de combustible" error={errors.tipo?.message}>
          <div className="grid grid-cols-2 gap-3">
            <Toggle etiqueta="ACPM" type="radio" value="ACPM" {...register("tipo")} />
            <Toggle etiqueta="Gasolina" type="radio" value="GASOLINA" {...register("tipo")} />
          </div>
        </Campo>
        <div className="grid grid-cols-2 gap-3">
          <Campo etiqueta="Galones" error={errors.galones?.message}>
            <input inputMode="decimal" className={inputCls} placeholder="0" {...register("galones")} />
          </Campo>
          <Campo etiqueta="Valor total (COP)" error={errors.valor?.message}>
            <input inputMode="numeric" className={inputCls} placeholder="0" {...register("valor")} />
          </Campo>
        </div>
      </Seccion>

      <Seccion titulo={vehiculo ? "Kilometraje" : "Horómetro"}>
        {vehiculo ? (
          <Campo etiqueta="Kilometraje actual" error={errors.kilometraje?.message} ayuda={ayudaMedida}>
            <input inputMode="decimal" className={inputCls} placeholder="0.0" {...register("kilometraje")} />
          </Campo>
        ) : (
          <Campo etiqueta="Horómetro actual" error={errors.horometro?.message} ayuda={ayudaMedida}>
            <input inputMode="decimal" className={inputCls} placeholder="0.0" {...register("horometro")} />
          </Campo>
        )}
      </Seccion>

      <Seccion titulo="Despacho">
        <Campo etiqueta="Despachado por" error={errors.despachado_por?.message}>
          <input className={inputCls} {...register("despachado_por")} />
        </Campo>
        <Campo etiqueta="Recibido por" error={errors.recibido_por?.message}>
          <input className={inputCls} {...register("recibido_por")} />
        </Campo>
      </Seccion>

      <Seccion titulo="Fotos">
        <Fotos value={fotos} onChange={setFotos} />
      </Seccion>

      <BarraEnvio enviando={envio.enviando} errorEnvio={envio.errorEnvio} hayErrores={Object.keys(errors).length > 0} />
    </form>
  );
}
