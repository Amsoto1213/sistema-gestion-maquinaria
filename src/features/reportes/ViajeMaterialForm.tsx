import { useEffect, useMemo, useState } from "react";
import { useForm } from "react-hook-form";
import { zodResolver } from "@hookform/resolvers/zod";
import type { Session } from "@supabase/supabase-js";
import { aNumero } from "../../forms/comunes";
import {
  MATERIALES,
  OTRO_MATERIAL,
  toRowViaje,
  viajeMaterialSchema,
  type ViajeMaterialInput,
  type ViajeMaterialValues,
} from "../../forms/viajeMaterial.schema";
import type { EquipoConKm } from "../../lib/equipos";
import { BarraEnvio, Medidor, PantallaResultado, SeccionEquipoObra } from "./compartidos";
import { Fotos } from "./Fotos";
import { useAutoSeleccion, useCatalogos } from "./useCatalogos";
import { useEnvio } from "./useEnvio";
import { Campo, Seccion, inputCls } from "./ui";

const hoyBogota = () => new Intl.DateTimeFormat("en-CA", { timeZone: "America/Bogota" }).format(new Date());

const nuevo = (transportadoPor = ""): ViajeMaterialInput => ({
  client_uuid: crypto.randomUUID(),
  obra_id: "",
  equipo_id: "",
  fecha: hoyBogota(),
  material: "",
  material_otro: "",
  cantera: "",
  m3: "",
  total_viajes: 1,
  hora_inicial: "",
  hora_final: "",
  abscisa_cargue: "",
  abscisa_descargue: "",
  despachado_por: "",
  transportado_por: transportadoPor,
  recibido_por: "",
});

export function ViajeMaterialForm({ session }: { session: Session }) {
  const userId = session.user.id;
  const { equipos, obras, perfil } = useCatalogos(userId);
  const envio = useEnvio("viajes_material", "viaje_material");

  const [equipo, setEquipo] = useState<EquipoConKm | null>(null);
  const [fotos, setFotos] = useState<File[]>([]);

  const valoresIniciales = useMemo(() => nuevo(), []);
  const {
    register,
    handleSubmit,
    watch,
    setValue,
    getValues,
    reset,
    formState: { errors },
  } = useForm<ViajeMaterialInput, unknown, ViajeMaterialValues>({
    resolver: zodResolver(viajeMaterialSchema),
    defaultValues: valoresIniciales,
  });

  const [obraId, material, m3, viajes] = watch(["obra_id", "material", "m3", "total_viajes"]) as [string, string, unknown, unknown];

  const m3Num = aNumero(m3);
  const viajesNum = aNumero(viajes);
  const totalM3 = m3Num != null && viajesNum != null ? Math.round(m3Num * viajesNum * 100) / 100 : null;

  function elegirEquipo(eq: EquipoConKm) {
    setEquipo(eq);
    setValue("equipo_id", eq.id, { shouldValidate: true });
    if (eq.obra_id) setValue("obra_id", eq.obra_id, { shouldValidate: true });
  }
  useAutoSeleccion(equipos, userId, equipo, elegirEquipo);

  // "Transportado por" = el propio conductor, salvo que lo cambie
  useEffect(() => {
    if (perfil && !getValues("transportado_por")) setValue("transportado_por", perfil.nombre_completo);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [perfil]);

  function reiniciar() {
    reset(nuevo(perfil?.nombre_completo));
    setEquipo(null);
    setFotos([]);
    envio.reiniciar();
  }

  const onSubmit = handleSubmit(async (v) => {
    await envio.enviar(toRowViaje(v, userId), fotos);
  });

  if (envio.resultado) {
    return <PantallaResultado numero={envio.resultado.numero} advertencia={envio.resultado.advertencia} onNuevo={reiniciar} />;
  }

  return (
    <form onSubmit={onSubmit} noValidate className="mx-auto mt-2 grid max-w-xl gap-2 pb-32">
      <SeccionEquipoObra
        etiquetaEquipo="Vehículo"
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
        <Campo etiqueta="Fecha" error={errors.fecha?.message}>
          <input type="date" className={inputCls} {...register("fecha")} />
        </Campo>
      </SeccionEquipoObra>

      <Seccion titulo="Material">
        <Campo etiqueta="Material" error={errors.material?.message}>
          <select className={inputCls} {...register("material")}>
            <option value="">Selecciona el material</option>
            {MATERIALES.map((m) => (
              <option key={m} value={m}>
                {m}
              </option>
            ))}
            <option value={OTRO_MATERIAL}>Otro material</option>
          </select>
        </Campo>
        {material === OTRO_MATERIAL && (
          <Campo etiqueta="¿Cuál material?" error={errors.material_otro?.message}>
            <input className={inputCls} {...register("material_otro")} />
          </Campo>
        )}
        <Campo etiqueta="Cantera" error={errors.cantera?.message}>
          <input className={inputCls} {...register("cantera")} />
        </Campo>

        <Medidor etiqueta="Total transportado" valor={totalM3 == null ? null : totalM3.toFixed(2)} unidad="m³" />

        <div className="grid grid-cols-2 gap-3">
          <Campo etiqueta="m³ por viaje" error={errors.m3?.message}>
            <input inputMode="decimal" className={inputCls} placeholder="0" {...register("m3")} />
          </Campo>
          <Campo etiqueta="Número de viajes" error={errors.total_viajes?.message}>
            <input inputMode="numeric" className={inputCls} {...register("total_viajes")} />
          </Campo>
        </div>
      </Seccion>

      <Seccion titulo="Recorrido">
        <div className="grid grid-cols-2 gap-3">
          <Campo etiqueta="Hora inicial" error={errors.hora_inicial?.message}>
            <input type="time" className={inputCls} {...register("hora_inicial")} />
          </Campo>
          <Campo etiqueta="Hora final" error={errors.hora_final?.message}>
            <input type="time" className={inputCls} {...register("hora_final")} />
          </Campo>
        </div>
        <Campo etiqueta="Abscisa de cargue" error={errors.abscisa_cargue?.message}>
          <input className={inputCls} {...register("abscisa_cargue")} />
        </Campo>
        <Campo etiqueta="Abscisa de descargue" error={errors.abscisa_descargue?.message}>
          <input className={inputCls} {...register("abscisa_descargue")} />
        </Campo>
      </Seccion>

      <Seccion titulo="Responsables">
        <Campo etiqueta="Despachado por" error={errors.despachado_por?.message}>
          <input className={inputCls} {...register("despachado_por")} />
        </Campo>
        <Campo etiqueta="Transportado por" error={errors.transportado_por?.message}>
          <input className={inputCls} {...register("transportado_por")} />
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
