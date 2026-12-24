
export type Json = string | number | boolean | null | { [key: string]: Json | undefined } | Json[]

export type Database = {
  
  "public": {
          Tables: {
            "actividades": {
                  Row: {
                    "activo": boolean,"id": number,"nombre": string,"orden": number
                  }
                  ComputedFields: never
                  Insert: {
                    "activo"?: boolean,"id"?: never,"nombre": string,"orden"?: number
                  }
                  Update: {
                    "activo"?: boolean,"id"?: never,"nombre"?: string,"orden"?: number
                  }
                  Relationships: [
                    
                  ]
                },"adjuntos": {
                  Row: {
                    "categoria": Database["public"]['Enums']["categoria_adjunto"],"creado_en": string,"drive_id": string | null,"entidad": Database["public"]['Enums']["entidad_adjunto"],"entidad_client_id": string,"id": string,"item_id": string | null,"mime": string | null,"nombre_archivo": string | null,"orden": number,"proveedor": Database["public"]['Enums']["proveedor_archivo"],"ruta_storage": string | null,"subido_por": string | null,"tamano_bytes": number | null,"web_url": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "categoria": Database["public"]['Enums']["categoria_adjunto"],"creado_en"?: string,"drive_id"?: string | null,"entidad": Database["public"]['Enums']["entidad_adjunto"],"entidad_client_id": string,"id"?: string,"item_id"?: string | null,"mime"?: string | null,"nombre_archivo"?: string | null,"orden"?: number,"proveedor": Database["public"]['Enums']["proveedor_archivo"],"ruta_storage"?: string | null,"subido_por"?: string | null,"tamano_bytes"?: number | null,"web_url"?: string | null
                  }
                  Update: {
                    "categoria"?: Database["public"]['Enums']["categoria_adjunto"],"creado_en"?: string,"drive_id"?: string | null,"entidad"?: Database["public"]['Enums']["entidad_adjunto"],"entidad_client_id"?: string,"id"?: string,"item_id"?: string | null,"mime"?: string | null,"nombre_archivo"?: string | null,"orden"?: number,"proveedor"?: Database["public"]['Enums']["proveedor_archivo"],"ruta_storage"?: string | null,"subido_por"?: string | null,"tamano_bytes"?: number | null,"web_url"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "adjuntos_subido_por_fkey"
      columns: ["subido_por"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    }
                  ]
                },"alertas": {
                  Row: {
                    "creada_en": string,"equipo_id": string,"id": number,"mensaje": string,"novedad_id": string | null,"preoperacional_id": string | null,"tipo": Database["public"]['Enums']["tipo_alerta"],"vista_en": string | null,"vista_por": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "creada_en"?: string,"equipo_id": string,"id"?: never,"mensaje": string,"novedad_id"?: string | null,"preoperacional_id"?: string | null,"tipo": Database["public"]['Enums']["tipo_alerta"],"vista_en"?: string | null,"vista_por"?: string | null
                  }
                  Update: {
                    "creada_en"?: string,"equipo_id"?: string,"id"?: never,"mensaje"?: string,"novedad_id"?: string | null,"preoperacional_id"?: string | null,"tipo"?: Database["public"]['Enums']["tipo_alerta"],"vista_en"?: string | null,"vista_por"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "alertas_equipo_id_fkey"
      columns: ["equipo_id"]
isOneToOne: false
      referencedRelation: "equipos"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "alertas_novedad_id_fkey"
      columns: ["novedad_id"]
isOneToOne: false
      referencedRelation: "novedades"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "alertas_preoperacional_id_fkey"
      columns: ["preoperacional_id"]
isOneToOne: false
      referencedRelation: "preoperacionales"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "alertas_vista_por_fkey"
      columns: ["vista_por"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    }
                  ]
                },"asignaciones": {
                  Row: {
                    "creado_en": string,"creado_por": string | null,"desde": string,"equipo_id": string | null,"hasta": string | null,"id": string,"obra_id": string | null,"perfil_id": string,"vigencia": unknown
                  }
                  ComputedFields: never
                  Insert: {
                    "creado_en"?: string,"creado_por"?: string | null,"desde"?: string,"equipo_id"?: string | null,"hasta"?: string | null,"id"?: string,"obra_id"?: string | null,"perfil_id": string,"vigencia"?: never
                  }
                  Update: {
                    "creado_en"?: string,"creado_por"?: string | null,"desde"?: string,"equipo_id"?: string | null,"hasta"?: string | null,"id"?: string,"obra_id"?: string | null,"perfil_id"?: string,"vigencia"?: never
                  }
                  Relationships: [
                    {
      foreignKeyName: "asignaciones_creado_por_fkey"
      columns: ["creado_por"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "asignaciones_equipo_id_fkey"
      columns: ["equipo_id"]
isOneToOne: false
      referencedRelation: "equipos"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "asignaciones_obra_id_fkey"
      columns: ["obra_id"]
isOneToOne: false
      referencedRelation: "obras"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "asignaciones_perfil_id_fkey"
      columns: ["perfil_id"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    }
                  ]
                },"auditoria": {
                  Row: {
                    "antes": Json | null,"despues": Json | null,"hecho_en": string,"hecho_por": string | null,"id": number,"motivo": string | null,"operacion": string,"registro_id": string,"tabla": string
                  }
                  ComputedFields: never
                  Insert: {
                    "antes"?: Json | null,"despues"?: Json | null,"hecho_en"?: string,"hecho_por"?: string | null,"id"?: never,"motivo"?: string | null,"operacion": string,"registro_id": string,"tabla": string
                  }
                  Update: {
                    "antes"?: Json | null,"despues"?: Json | null,"hecho_en"?: string,"hecho_por"?: string | null,"id"?: never,"motivo"?: string | null,"operacion"?: string,"registro_id"?: string,"tabla"?: string
                  }
                  Relationships: [
                    
                  ]
                },"campos_formulario": {
                  Row: {
                    "activo": boolean,"actualizado_en": string,"creado_en": string,"equipos": (string)[],"etiqueta": string,"formulario": string,"id": string,"llena": string,"obligatorio": boolean,"opciones": (string)[],"orden": number,"tipo": string,"tipos_equipo": (string)[]
                  }
                  ComputedFields: never
                  Insert: {
                    "activo"?: boolean,"actualizado_en"?: string,"creado_en"?: string,"equipos"?: (string)[],"etiqueta": string,"formulario": string,"id"?: string,"llena"?: string,"obligatorio"?: boolean,"opciones"?: (string)[],"orden"?: number,"tipo": string,"tipos_equipo"?: (string)[]
                  }
                  Update: {
                    "activo"?: boolean,"actualizado_en"?: string,"creado_en"?: string,"equipos"?: (string)[],"etiqueta"?: string,"formulario"?: string,"id"?: string,"llena"?: string,"obligatorio"?: boolean,"opciones"?: (string)[],"orden"?: number,"tipo"?: string,"tipos_equipo"?: (string)[]
                  }
                  Relationships: [
                    
                  ]
                },"canteras": {
                  Row: {
                    "activo": boolean,"id": number,"nombre": string,"orden": number
                  }
                  ComputedFields: never
                  Insert: {
                    "activo"?: boolean,"id"?: never,"nombre": string,"orden"?: number
                  }
                  Update: {
                    "activo"?: boolean,"id"?: never,"nombre"?: string,"orden"?: number
                  }
                  Relationships: [
                    
                  ]
                },"cuentas_cobro": {
                  Row: {
                    "anulada_en": string | null,"cobrar_a": string,"combustible": NonNullable<Json>,"creada_en": string,"creada_por": string,"desde": string,"equipo_id": string | null,"hasta": string,"id": string,"motivo_anulacion": string | null,"nit": string | null,"notas": string | null,"numero": number,"obra_id": string | null,"renglones": NonNullable<Json>,"reportes": (string)[],"total": number
                  }
                  ComputedFields: never
                  Insert: {
                    "anulada_en"?: string | null,"cobrar_a": string,"combustible": NonNullable<Json>,"creada_en"?: string,"creada_por": string,"desde": string,"equipo_id"?: string | null,"hasta": string,"id": string,"motivo_anulacion"?: string | null,"nit"?: string | null,"notas"?: string | null,"numero": number,"obra_id"?: string | null,"renglones": NonNullable<Json>,"reportes"?: (string)[],"total": number
                  }
                  Update: {
                    "anulada_en"?: string | null,"cobrar_a"?: string,"combustible"?: NonNullable<Json>,"creada_en"?: string,"creada_por"?: string,"desde"?: string,"equipo_id"?: string | null,"hasta"?: string,"id"?: string,"motivo_anulacion"?: string | null,"nit"?: string | null,"notas"?: string | null,"numero"?: number,"obra_id"?: string | null,"renglones"?: NonNullable<Json>,"reportes"?: (string)[],"total"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "cuentas_cobro_creada_por_fkey"
      columns: ["creada_por"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "cuentas_cobro_equipo_id_fkey"
      columns: ["equipo_id"]
isOneToOne: false
      referencedRelation: "equipos"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "cuentas_cobro_obra_id_fkey"
      columns: ["obra_id"]
isOneToOne: false
      referencedRelation: "obras"
      referencedColumns: ["id"]
    }
                  ]
                },"envios_fallidos": {
                  Row: {
                    "capturado_en": string,"client_id": string,"datos": NonNullable<Json>,"detenido": boolean,"equipo_id": string | null,"error": string,"intentos": number,"obra_id": string | null,"perfil_id": string,"primer_aviso_en": string,"tipo": string,"ultimo_aviso_en": string
                  }
                  ComputedFields: never
                  Insert: {
                    "capturado_en": string,"client_id": string,"datos"?: NonNullable<Json>,"detenido"?: boolean,"equipo_id"?: string | null,"error": string,"intentos": number,"obra_id"?: string | null,"perfil_id": string,"primer_aviso_en"?: string,"tipo": string,"ultimo_aviso_en"?: string
                  }
                  Update: {
                    "capturado_en"?: string,"client_id"?: string,"datos"?: NonNullable<Json>,"detenido"?: boolean,"equipo_id"?: string | null,"error"?: string,"intentos"?: number,"obra_id"?: string | null,"perfil_id"?: string,"primer_aviso_en"?: string,"tipo"?: string,"ultimo_aviso_en"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "envios_fallidos_equipo_id_fkey"
      columns: ["equipo_id"]
isOneToOne: false
      referencedRelation: "equipos"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "envios_fallidos_obra_id_fkey"
      columns: ["obra_id"]
isOneToOne: false
      referencedRelation: "obras"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "envios_fallidos_perfil_id_fkey"
      columns: ["perfil_id"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    }
                  ]
                },"equipos": {
                  Row: {
                    "activo": boolean,"actualizado_en": string,"codigo": string,"creado_en": string,"dispositivo_externo_id": string | null,"estado": Database["public"]['Enums']["estado_equipo"],"estado_manual": Database["public"]['Enums']["estado_equipo"],"id": string,"lectura_base": number | null,"linea": string | null,"marca": string | null,"modelo_anio": number | null,"motor": string | null,"notas": string | null,"placa": string | null,"proximo_mant_lectura": number | null,"serie": string | null,"tipo": string,"ultima_lectura": number | null,"ultima_lectura_en": string | null,"ultimo_mant_fecha": string | null,"unidad": Database["public"]['Enums']["unidad_lectura"]
                  }
                  ComputedFields: never
                  Insert: {
                    "activo"?: boolean,"actualizado_en"?: string,"codigo": string,"creado_en"?: string,"dispositivo_externo_id"?: string | null,"estado"?: Database["public"]['Enums']["estado_equipo"],"estado_manual"?: Database["public"]['Enums']["estado_equipo"],"id"?: string,"lectura_base"?: number | null,"linea"?: string | null,"marca"?: string | null,"modelo_anio"?: number | null,"motor"?: string | null,"notas"?: string | null,"placa"?: string | null,"proximo_mant_lectura"?: number | null,"serie"?: string | null,"tipo": string,"ultima_lectura"?: number | null,"ultima_lectura_en"?: string | null,"ultimo_mant_fecha"?: string | null,"unidad": Database["public"]['Enums']["unidad_lectura"]
                  }
                  Update: {
                    "activo"?: boolean,"actualizado_en"?: string,"codigo"?: string,"creado_en"?: string,"dispositivo_externo_id"?: string | null,"estado"?: Database["public"]['Enums']["estado_equipo"],"estado_manual"?: Database["public"]['Enums']["estado_equipo"],"id"?: string,"lectura_base"?: number | null,"linea"?: string | null,"marca"?: string | null,"modelo_anio"?: number | null,"motor"?: string | null,"notas"?: string | null,"placa"?: string | null,"proximo_mant_lectura"?: number | null,"serie"?: string | null,"tipo"?: string,"ultima_lectura"?: number | null,"ultima_lectura_en"?: string | null,"ultimo_mant_fecha"?: string | null,"unidad"?: Database["public"]['Enums']["unidad_lectura"]
                  }
                  Relationships: [
                    {
      foreignKeyName: "equipos_tipo_fkey"
      columns: ["tipo"]
isOneToOne: false
      referencedRelation: "tipos_equipo"
      referencedColumns: ["codigo"]
    }
                  ]
                },"firmas": {
                  Row: {
                    "client_id": string,"creada_en": string,"id": string,"perfil_id": string,"vigente": boolean
                  }
                  ComputedFields: never
                  Insert: {
                    "client_id"?: string,"creada_en"?: string,"id"?: string,"perfil_id"?: string,"vigente"?: boolean
                  }
                  Update: {
                    "client_id"?: string,"creada_en"?: string,"id"?: string,"perfil_id"?: string,"vigente"?: boolean
                  }
                  Relationships: [
                    {
      foreignKeyName: "firmas_perfil_id_fkey"
      columns: ["perfil_id"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    }
                  ]
                },"firmas_obra": {
                  Row: {
                    "cedula": string | null,"client_id": string,"firmado_en": string,"nombre": string,"operador_id": string,"recibido_en": string,"reportes": (string)[]
                  }
                  ComputedFields: never
                  Insert: {
                    "cedula"?: string | null,"client_id": string,"firmado_en": string,"nombre": string,"operador_id": string,"recibido_en"?: string,"reportes": (string)[]
                  }
                  Update: {
                    "cedula"?: string | null,"client_id"?: string,"firmado_en"?: string,"nombre"?: string,"operador_id"?: string,"recibido_en"?: string,"reportes"?: (string)[]
                  }
                  Relationships: [
                    {
      foreignKeyName: "firmas_obra_operador_id_fkey"
      columns: ["operador_id"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    }
                  ]
                },"materiales": {
                  Row: {
                    "activo": boolean,"id": number,"nombre": string
                  }
                  ComputedFields: never
                  Insert: {
                    "activo"?: boolean,"id"?: never,"nombre": string
                  }
                  Update: {
                    "activo"?: boolean,"id"?: never,"nombre"?: string
                  }
                  Relationships: [
                    
                  ]
                },"novedades": {
                  Row: {
                    "abierta_en": string,"alerta_vencida_en": string | null,"bloqueada_en": string | null,"bloqueada_por": string | null,"cerrada_en": string | null,"cerrada_por": string | null,"cierre": string | null,"client_id": string | null,"corregida_en": string | null,"critico": boolean,"descripcion": string | null,"equipo_id": string,"estado": Database["public"]['Enums']["estado_novedad"],"id": string,"mecanico_id": string | null,"mecanico_nombre": string | null,"nota_cierre": string | null,"obra_id": string | null,"orden_trabajo": string | null,"origen": string,"plantilla_item_id": string | null,"preoperacional_id": string | null,"recibida_en": string | null,"reportada_por": string | null,"tipo": string | null,"ultimo_preoperacional_id": string | null,"veces_reportada": number,"vence_en": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "abierta_en": string,"alerta_vencida_en"?: string | null,"bloqueada_en"?: string | null,"bloqueada_por"?: string | null,"cerrada_en"?: string | null,"cerrada_por"?: string | null,"cierre"?: string | null,"client_id"?: string | null,"corregida_en"?: string | null,"critico": boolean,"descripcion"?: string | null,"equipo_id": string,"estado"?: Database["public"]['Enums']["estado_novedad"],"id"?: string,"mecanico_id"?: string | null,"mecanico_nombre"?: string | null,"nota_cierre"?: string | null,"obra_id"?: string | null,"orden_trabajo"?: string | null,"origen"?: string,"plantilla_item_id"?: string | null,"preoperacional_id"?: string | null,"recibida_en"?: string | null,"reportada_por"?: string | null,"tipo"?: string | null,"ultimo_preoperacional_id"?: string | null,"veces_reportada"?: number,"vence_en"?: string | null
                  }
                  Update: {
                    "abierta_en"?: string,"alerta_vencida_en"?: string | null,"bloqueada_en"?: string | null,"bloqueada_por"?: string | null,"cerrada_en"?: string | null,"cerrada_por"?: string | null,"cierre"?: string | null,"client_id"?: string | null,"corregida_en"?: string | null,"critico"?: boolean,"descripcion"?: string | null,"equipo_id"?: string,"estado"?: Database["public"]['Enums']["estado_novedad"],"id"?: string,"mecanico_id"?: string | null,"mecanico_nombre"?: string | null,"nota_cierre"?: string | null,"obra_id"?: string | null,"orden_trabajo"?: string | null,"origen"?: string,"plantilla_item_id"?: string | null,"preoperacional_id"?: string | null,"recibida_en"?: string | null,"reportada_por"?: string | null,"tipo"?: string | null,"ultimo_preoperacional_id"?: string | null,"veces_reportada"?: number,"vence_en"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "novedades_bloqueada_por_fkey"
      columns: ["bloqueada_por"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "novedades_cerrada_por_fkey"
      columns: ["cerrada_por"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "novedades_equipo_id_fkey"
      columns: ["equipo_id"]
isOneToOne: false
      referencedRelation: "equipos"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "novedades_mecanico_id_fkey"
      columns: ["mecanico_id"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "novedades_obra_id_fkey"
      columns: ["obra_id"]
isOneToOne: false
      referencedRelation: "obras"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "novedades_plantilla_item_id_fkey"
      columns: ["plantilla_item_id"]
isOneToOne: false
      referencedRelation: "plantilla_items"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "novedades_preoperacional_id_fkey"
      columns: ["preoperacional_id"]
isOneToOne: false
      referencedRelation: "preoperacionales"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "novedades_reportada_por_fkey"
      columns: ["reportada_por"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "novedades_ultimo_preoperacional_id_fkey"
      columns: ["ultimo_preoperacional_id"]
isOneToOne: false
      referencedRelation: "preoperacionales"
      referencedColumns: ["id"]
    }
                  ]
                },"obras": {
                  Row: {
                    "activa": boolean,"actualizado_en": string,"cierre": string | null,"contratista": string | null,"creado_en": string,"direccion": string | null,"id": string,"inicio": string | null,"nombre": string,"responsable": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "activa"?: boolean,"actualizado_en"?: string,"cierre"?: string | null,"contratista"?: string | null,"creado_en"?: string,"direccion"?: string | null,"id"?: string,"inicio"?: string | null,"nombre": string,"responsable"?: string | null
                  }
                  Update: {
                    "activa"?: boolean,"actualizado_en"?: string,"cierre"?: string | null,"contratista"?: string | null,"creado_en"?: string,"direccion"?: string | null,"id"?: string,"inicio"?: string | null,"nombre"?: string,"responsable"?: string | null
                  }
                  Relationships: [
                    
                  ]
                },"parametros": {
                  Row: {
                    "actualizado_en": string,"clave": string,"descripcion": string | null,"valor": NonNullable<Json>
                  }
                  ComputedFields: never
                  Insert: {
                    "actualizado_en"?: string,"clave": string,"descripcion"?: string | null,"valor": NonNullable<Json>
                  }
                  Update: {
                    "actualizado_en"?: string,"clave"?: string,"descripcion"?: string | null,"valor"?: NonNullable<Json>
                  }
                  Relationships: [
                    
                  ]
                },"perfiles": {
                  Row: {
                    "activo": boolean,"actualizado_en": string,"cedula": string | null,"creado_en": string,"debe_cambiar_clave": boolean,"id": string,"licencia_categoria": string | null,"licencia_numero": string | null,"licencia_vence": string | null,"nombre": string,"rol": Database["public"]['Enums']["rol_usuario"],"telefono": string | null,"usuario": string
                  }
                  ComputedFields: never
                  Insert: {
                    "activo"?: boolean,"actualizado_en"?: string,"cedula"?: string | null,"creado_en"?: string,"debe_cambiar_clave"?: boolean,"id": string,"licencia_categoria"?: string | null,"licencia_numero"?: string | null,"licencia_vence"?: string | null,"nombre": string,"rol": Database["public"]['Enums']["rol_usuario"],"telefono"?: string | null,"usuario": string
                  }
                  Update: {
                    "activo"?: boolean,"actualizado_en"?: string,"cedula"?: string | null,"creado_en"?: string,"debe_cambiar_clave"?: boolean,"id"?: string,"licencia_categoria"?: string | null,"licencia_numero"?: string | null,"licencia_vence"?: string | null,"nombre"?: string,"rol"?: Database["public"]['Enums']["rol_usuario"],"telefono"?: string | null,"usuario"?: string
                  }
                  Relationships: [
                    
                  ]
                },"permisos_tanqueo": {
                  Row: {
                    "creado_en": string,"creado_por": string | null,"desde": string,"equipo_id": string | null,"hasta": string | null,"id": string,"obra_id": string | null,"perfil_id": string,"vigencia": unknown
                  }
                  ComputedFields: never
                  Insert: {
                    "creado_en"?: string,"creado_por"?: string | null,"desde"?: string,"equipo_id"?: string | null,"hasta"?: string | null,"id"?: string,"obra_id"?: string | null,"perfil_id": string,"vigencia"?: never
                  }
                  Update: {
                    "creado_en"?: string,"creado_por"?: string | null,"desde"?: string,"equipo_id"?: string | null,"hasta"?: string | null,"id"?: string,"obra_id"?: string | null,"perfil_id"?: string,"vigencia"?: never
                  }
                  Relationships: [
                    {
      foreignKeyName: "permisos_tanqueo_creado_por_fkey"
      columns: ["creado_por"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "permisos_tanqueo_equipo_id_fkey"
      columns: ["equipo_id"]
isOneToOne: false
      referencedRelation: "equipos"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "permisos_tanqueo_obra_id_fkey"
      columns: ["obra_id"]
isOneToOne: false
      referencedRelation: "obras"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "permisos_tanqueo_perfil_id_fkey"
      columns: ["perfil_id"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    }
                  ]
                },"plantilla_items": {
                  Row: {
                    "aplica_a": (string)[] | null,"critico": boolean,"id": string,"numero": number,"plantilla_id": string,"seccion": string,"seccion_orden": number,"texto": string
                  }
                  ComputedFields: never
                  Insert: {
                    "aplica_a"?: (string)[] | null,"critico"?: boolean,"id"?: string,"numero": number,"plantilla_id": string,"seccion": string,"seccion_orden": number,"texto": string
                  }
                  Update: {
                    "aplica_a"?: (string)[] | null,"critico"?: boolean,"id"?: string,"numero"?: number,"plantilla_id"?: string,"seccion"?: string,"seccion_orden"?: number,"texto"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "plantilla_items_plantilla_id_fkey"
      columns: ["plantilla_id"]
isOneToOne: false
      referencedRelation: "plantillas_inspeccion"
      referencedColumns: ["id"]
    }
                  ]
                },"plantillas_inspeccion": {
                  Row: {
                    "activa": boolean,"codigo_formato": string,"creado_en": string,"familia": Database["public"]['Enums']["familia_formato"],"id": string,"titulo": string,"version": number,"vigente_desde": string
                  }
                  ComputedFields: never
                  Insert: {
                    "activa"?: boolean,"codigo_formato": string,"creado_en"?: string,"familia": Database["public"]['Enums']["familia_formato"],"id"?: string,"titulo": string,"version": number,"vigente_desde": string
                  }
                  Update: {
                    "activa"?: boolean,"codigo_formato"?: string,"creado_en"?: string,"familia"?: Database["public"]['Enums']["familia_formato"],"id"?: string,"titulo"?: string,"version"?: number,"vigente_desde"?: string
                  }
                  Relationships: [
                    
                  ]
                },"preferencias_tablero": {
                  Row: {
                    "actualizado_en": string,"dia_inicio": number,"modo_semana": Database["public"]['Enums']["modo_semana"],"perfil_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "actualizado_en"?: string,"dia_inicio"?: number,"modo_semana"?: Database["public"]['Enums']["modo_semana"],"perfil_id"?: string
                  }
                  Update: {
                    "actualizado_en"?: string,"dia_inicio"?: number,"modo_semana"?: Database["public"]['Enums']["modo_semana"],"perfil_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "preferencias_tablero_perfil_id_fkey"
      columns: ["perfil_id"]
isOneToOne: true
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    }
                  ]
                },"preoperacional_items": {
                  Row: {
                    "calificacion": Database["public"]['Enums']["calificacion"],"client_id": string,"id": string,"observacion": string | null,"plantilla_item_id": string,"preoperacional_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "calificacion": Database["public"]['Enums']["calificacion"],"client_id": string,"id"?: string,"observacion"?: string | null,"plantilla_item_id": string,"preoperacional_id": string
                  }
                  Update: {
                    "calificacion"?: Database["public"]['Enums']["calificacion"],"client_id"?: string,"id"?: string,"observacion"?: string | null,"plantilla_item_id"?: string,"preoperacional_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "preoperacional_items_plantilla_item_id_fkey"
      columns: ["plantilla_item_id"]
isOneToOne: false
      referencedRelation: "plantilla_items"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "preoperacional_items_preoperacional_id_fkey"
      columns: ["preoperacional_id"]
isOneToOne: false
      referencedRelation: "preoperacionales"
      referencedColumns: ["id"]
    }
                  ]
                },"preoperacionales": {
                  Row: {
                    "autorizado_en": string | null,"capturado_en": string,"client_id": string,"concepto": Database["public"]['Enums']["concepto_preop"],"equipo_id": string,"estado": Database["public"]['Enums']["estado_reporte"],"fecha": string,"id": string,"lectura_corregida": boolean,"lectura_esperada": number | null,"lectura_inicial": number | null,"liberado_en": string | null,"liberado_por": string | null,"licencia_numero": string | null,"licencia_vence": string | null,"motivo_revision": string | null,"obra_id": string | null,"operador_id": string,"plantilla_id": string,"recibido_en": string,"turno": string | null,"vobo_en": string | null,"vobo_firma_id": string | null,"vobo_por": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "autorizado_en"?: string | null,"capturado_en": string,"client_id": string,"concepto": Database["public"]['Enums']["concepto_preop"],"equipo_id": string,"estado"?: Database["public"]['Enums']["estado_reporte"],"fecha": string,"id"?: string,"lectura_corregida"?: boolean,"lectura_esperada"?: number | null,"lectura_inicial"?: number | null,"liberado_en"?: string | null,"liberado_por"?: string | null,"licencia_numero"?: string | null,"licencia_vence"?: string | null,"motivo_revision"?: string | null,"obra_id"?: string | null,"operador_id": string,"plantilla_id": string,"recibido_en"?: string,"turno"?: string | null,"vobo_en"?: string | null,"vobo_firma_id"?: string | null,"vobo_por"?: string | null
                  }
                  Update: {
                    "autorizado_en"?: string | null,"capturado_en"?: string,"client_id"?: string,"concepto"?: Database["public"]['Enums']["concepto_preop"],"equipo_id"?: string,"estado"?: Database["public"]['Enums']["estado_reporte"],"fecha"?: string,"id"?: string,"lectura_corregida"?: boolean,"lectura_esperada"?: number | null,"lectura_inicial"?: number | null,"liberado_en"?: string | null,"liberado_por"?: string | null,"licencia_numero"?: string | null,"licencia_vence"?: string | null,"motivo_revision"?: string | null,"obra_id"?: string | null,"operador_id"?: string,"plantilla_id"?: string,"recibido_en"?: string,"turno"?: string | null,"vobo_en"?: string | null,"vobo_firma_id"?: string | null,"vobo_por"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "preoperacionales_equipo_id_fkey"
      columns: ["equipo_id"]
isOneToOne: false
      referencedRelation: "equipos"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "preoperacionales_liberado_por_fkey"
      columns: ["liberado_por"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "preoperacionales_obra_id_fkey"
      columns: ["obra_id"]
isOneToOne: false
      referencedRelation: "obras"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "preoperacionales_operador_id_fkey"
      columns: ["operador_id"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "preoperacionales_plantilla_id_fkey"
      columns: ["plantilla_id"]
isOneToOne: false
      referencedRelation: "plantillas_inspeccion"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "preoperacionales_vobo_firma_id_fkey"
      columns: ["vobo_firma_id"]
isOneToOne: false
      referencedRelation: "firmas"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "preoperacionales_vobo_por_fkey"
      columns: ["vobo_por"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    }
                  ]
                },"reportes_diarios": {
                  Row: {
                    "actividad_id": number | null,"actividad_otra": string | null,"capturado_en": string,"client_id": string,"cuenta_id": string | null,"datos_extra": NonNullable<Json>,"equipo_id": string,"estado": Database["public"]['Enums']["estado_reporte"],"fecha": string,"firma_id": string | null,"firma_obra_panel_por": string | null,"firma_operario_panel_por": string | null,"firmado_en": string | null,"firmado_por": string | null,"hecho_por": string | null,"horas_standby": number | null,"hubo_standby": boolean,"id": string,"lectura_final": number,"lectura_inicial": number | null,"motivo_revision": string | null,"novedad_otro": string | null,"novedades": (Database["public"]['Enums']["novedad_diaria"])[],"numero": number,"obra_id": string | null,"observaciones": string | null,"operador_id": string,"operario_firmado_en": string | null,"preoperacional_id": string | null,"recibido_en": string,"recibo": string | null,"representante_cedula": string | null,"representante_firmado_en": string | null,"representante_nombre": string | null,"trabajado": number | null
                  }
                  ComputedFields: never
                  Insert: {
                    "actividad_id"?: number | null,"actividad_otra"?: string | null,"capturado_en": string,"client_id": string,"cuenta_id"?: string | null,"datos_extra"?: NonNullable<Json>,"equipo_id": string,"estado"?: Database["public"]['Enums']["estado_reporte"],"fecha": string,"firma_id"?: string | null,"firma_obra_panel_por"?: string | null,"firma_operario_panel_por"?: string | null,"firmado_en"?: string | null,"firmado_por"?: string | null,"hecho_por"?: string | null,"horas_standby"?: number | null,"hubo_standby"?: boolean,"id"?: string,"lectura_final": number,"lectura_inicial"?: number | null,"motivo_revision"?: string | null,"novedad_otro"?: string | null,"novedades"?: (Database["public"]['Enums']["novedad_diaria"])[],"numero": number,"obra_id"?: string | null,"observaciones"?: string | null,"operador_id": string,"operario_firmado_en"?: string | null,"preoperacional_id"?: string | null,"recibido_en"?: string,"recibo"?: string | null,"representante_cedula"?: string | null,"representante_firmado_en"?: string | null,"representante_nombre"?: string | null,"trabajado"?: never
                  }
                  Update: {
                    "actividad_id"?: number | null,"actividad_otra"?: string | null,"capturado_en"?: string,"client_id"?: string,"cuenta_id"?: string | null,"datos_extra"?: NonNullable<Json>,"equipo_id"?: string,"estado"?: Database["public"]['Enums']["estado_reporte"],"fecha"?: string,"firma_id"?: string | null,"firma_obra_panel_por"?: string | null,"firma_operario_panel_por"?: string | null,"firmado_en"?: string | null,"firmado_por"?: string | null,"hecho_por"?: string | null,"horas_standby"?: number | null,"hubo_standby"?: boolean,"id"?: string,"lectura_final"?: number,"lectura_inicial"?: number | null,"motivo_revision"?: string | null,"novedad_otro"?: string | null,"novedades"?: (Database["public"]['Enums']["novedad_diaria"])[],"numero"?: number,"obra_id"?: string | null,"observaciones"?: string | null,"operador_id"?: string,"operario_firmado_en"?: string | null,"preoperacional_id"?: string | null,"recibido_en"?: string,"recibo"?: string | null,"representante_cedula"?: string | null,"representante_firmado_en"?: string | null,"representante_nombre"?: string | null,"trabajado"?: never
                  }
                  Relationships: [
                    {
      foreignKeyName: "reportes_diarios_actividad_id_fkey"
      columns: ["actividad_id"]
isOneToOne: false
      referencedRelation: "actividades"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "reportes_diarios_cuenta_id_fkey"
      columns: ["cuenta_id"]
isOneToOne: false
      referencedRelation: "cuentas_cobro"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "reportes_diarios_equipo_id_fkey"
      columns: ["equipo_id"]
isOneToOne: false
      referencedRelation: "equipos"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "reportes_diarios_firma_id_fkey"
      columns: ["firma_id"]
isOneToOne: false
      referencedRelation: "firmas"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "reportes_diarios_firma_obra_panel_por_fkey"
      columns: ["firma_obra_panel_por"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "reportes_diarios_firma_operario_panel_por_fkey"
      columns: ["firma_operario_panel_por"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "reportes_diarios_firmado_por_fkey"
      columns: ["firmado_por"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "reportes_diarios_hecho_por_fkey"
      columns: ["hecho_por"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "reportes_diarios_obra_id_fkey"
      columns: ["obra_id"]
isOneToOne: false
      referencedRelation: "obras"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "reportes_diarios_operador_id_fkey"
      columns: ["operador_id"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "reportes_diarios_preoperacional_id_fkey"
      columns: ["preoperacional_id"]
isOneToOne: false
      referencedRelation: "preoperacionales"
      referencedColumns: ["id"]
    }
                  ]
                },"resumenes": {
                  Row: {
                    "activo": boolean,"clave": string,"columnas": NonNullable<Json>,"creado_en": string,"descripcion": string | null,"funcion": string,"nombre": string,"orden": number
                  }
                  ComputedFields: never
                  Insert: {
                    "activo"?: boolean,"clave": string,"columnas"?: NonNullable<Json>,"creado_en"?: string,"descripcion"?: string | null,"funcion": string,"nombre": string,"orden": number
                  }
                  Update: {
                    "activo"?: boolean,"clave"?: string,"columnas"?: NonNullable<Json>,"creado_en"?: string,"descripcion"?: string | null,"funcion"?: string,"nombre"?: string,"orden"?: number
                  }
                  Relationships: [
                    
                  ]
                },"solicitudes_combustible": {
                  Row: {
                    "atendida_en": string | null,"atendida_por_tanqueo_id": string | null,"capturado_en": string,"client_id": string,"equipo_id": string,"estado": Database["public"]['Enums']["estado_solicitud"],"id": string,"nota": string | null,"obra_id": string | null,"recibido_en": string,"solicitante_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "atendida_en"?: string | null,"atendida_por_tanqueo_id"?: string | null,"capturado_en": string,"client_id": string,"equipo_id": string,"estado"?: Database["public"]['Enums']["estado_solicitud"],"id"?: string,"nota"?: string | null,"obra_id"?: string | null,"recibido_en"?: string,"solicitante_id": string
                  }
                  Update: {
                    "atendida_en"?: string | null,"atendida_por_tanqueo_id"?: string | null,"capturado_en"?: string,"client_id"?: string,"equipo_id"?: string,"estado"?: Database["public"]['Enums']["estado_solicitud"],"id"?: string,"nota"?: string | null,"obra_id"?: string | null,"recibido_en"?: string,"solicitante_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "solicitudes_combustible_equipo_id_fkey"
      columns: ["equipo_id"]
isOneToOne: false
      referencedRelation: "equipos"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "solicitudes_combustible_obra_id_fkey"
      columns: ["obra_id"]
isOneToOne: false
      referencedRelation: "obras"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "solicitudes_combustible_solicitante_id_fkey"
      columns: ["solicitante_id"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "solicitudes_tanqueo_fk"
      columns: ["atendida_por_tanqueo_id"]
isOneToOne: false
      referencedRelation: "tanqueos"
      referencedColumns: ["id"]
    }
                  ]
                },"tanqueos": {
                  Row: {
                    "capturado_en": string,"ciudad": string | null,"client_id": string,"combustible": Database["public"]['Enums']["tipo_combustible"],"cuenta_id": string | null,"datos_extra": NonNullable<Json>,"despachado_por": string,"entregado_a_id": string | null,"entregado_a_nombre": string | null,"equipo_id": string | null,"estado": Database["public"]['Enums']["estado_reporte"],"fecha": string,"galones": number,"hecho_por": string | null,"id": string,"lectura": number | null,"motivo_revision": string | null,"numero": number,"obra_id": string | null,"pagado_hyn": boolean | null,"precio_galon": number | null,"recibido_en": string,"recibo": string | null,"valor_cop": number | null,"valor_tanqueo": number | null
                  }
                  ComputedFields: "valor_tanqueo"
                  Insert: {
                    "capturado_en": string,"ciudad"?: string | null,"client_id": string,"combustible": Database["public"]['Enums']["tipo_combustible"],"cuenta_id"?: string | null,"datos_extra"?: NonNullable<Json>,"despachado_por": string,"entregado_a_id"?: string | null,"entregado_a_nombre"?: string | null,"equipo_id"?: string | null,"estado"?: Database["public"]['Enums']["estado_reporte"],"fecha": string,"galones": number,"hecho_por"?: string | null,"id"?: string,"lectura"?: number | null,"motivo_revision"?: string | null,"numero": number,"obra_id"?: string | null,"pagado_hyn"?: boolean | null,"precio_galon"?: number | null,"recibido_en"?: string,"recibo"?: string | null,"valor_cop"?: number | null
                  }
                  Update: {
                    "capturado_en"?: string,"ciudad"?: string | null,"client_id"?: string,"combustible"?: Database["public"]['Enums']["tipo_combustible"],"cuenta_id"?: string | null,"datos_extra"?: NonNullable<Json>,"despachado_por"?: string,"entregado_a_id"?: string | null,"entregado_a_nombre"?: string | null,"equipo_id"?: string | null,"estado"?: Database["public"]['Enums']["estado_reporte"],"fecha"?: string,"galones"?: number,"hecho_por"?: string | null,"id"?: string,"lectura"?: number | null,"motivo_revision"?: string | null,"numero"?: number,"obra_id"?: string | null,"pagado_hyn"?: boolean | null,"precio_galon"?: number | null,"recibido_en"?: string,"recibo"?: string | null,"valor_cop"?: number | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "tanqueos_cuenta_id_fkey"
      columns: ["cuenta_id"]
isOneToOne: false
      referencedRelation: "cuentas_cobro"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "tanqueos_despachado_por_fkey"
      columns: ["despachado_por"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "tanqueos_entregado_a_id_fkey"
      columns: ["entregado_a_id"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "tanqueos_equipo_id_fkey"
      columns: ["equipo_id"]
isOneToOne: false
      referencedRelation: "equipos"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "tanqueos_hecho_por_fkey"
      columns: ["hecho_por"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "tanqueos_obra_id_fkey"
      columns: ["obra_id"]
isOneToOne: false
      referencedRelation: "obras"
      referencedColumns: ["id"]
    }
                  ]
                },"tarifas_equipo": {
                  Row: {
                    "actualizado_en": string,"equipo_id": string,"tarifa_hora": number
                  }
                  ComputedFields: never
                  Insert: {
                    "actualizado_en"?: string,"equipo_id": string,"tarifa_hora": number
                  }
                  Update: {
                    "actualizado_en"?: string,"equipo_id"?: string,"tarifa_hora"?: number
                  }
                  Relationships: [
                    {
      foreignKeyName: "tarifas_equipo_equipo_id_fkey"
      columns: ["equipo_id"]
isOneToOne: true
      referencedRelation: "equipos"
      referencedColumns: ["id"]
    }
                  ]
                },"tarifas_viaje": {
                  Row: {
                    "actualizado_en": string,"destino": string,"id": string,"origen": string,"valor": number
                  }
                  ComputedFields: never
                  Insert: {
                    "actualizado_en"?: string,"destino": string,"id"?: string,"origen": string,"valor": number
                  }
                  Update: {
                    "actualizado_en"?: string,"destino"?: string,"id"?: string,"origen"?: string,"valor"?: number
                  }
                  Relationships: [
                    
                  ]
                },"tipos_equipo": {
                  Row: {
                    "clase": Database["public"]['Enums']["clase_equipo"],"codigo": string,"familia": Database["public"]['Enums']["familia_formato"] | null,"nombre": string,"prefijo_codigo": string | null,"unidad": Database["public"]['Enums']["unidad_lectura"]
                  }
                  ComputedFields: never
                  Insert: {
                    "clase": Database["public"]['Enums']["clase_equipo"],"codigo": string,"familia"?: Database["public"]['Enums']["familia_formato"] | null,"nombre": string,"prefijo_codigo"?: string | null,"unidad": Database["public"]['Enums']["unidad_lectura"]
                  }
                  Update: {
                    "clase"?: Database["public"]['Enums']["clase_equipo"],"codigo"?: string,"familia"?: Database["public"]['Enums']["familia_formato"] | null,"nombre"?: string,"prefijo_codigo"?: string | null,"unidad"?: Database["public"]['Enums']["unidad_lectura"]
                  }
                  Relationships: [
                    
                  ]
                },"ubicaciones_equipo": {
                  Row: {
                    "creado_en": string,"creado_por": string | null,"desde": string,"equipo_id": string,"hasta": string | null,"id": string,"obra_id": string,"vigencia": unknown
                  }
                  ComputedFields: never
                  Insert: {
                    "creado_en"?: string,"creado_por"?: string | null,"desde"?: string,"equipo_id": string,"hasta"?: string | null,"id"?: string,"obra_id": string,"vigencia"?: never
                  }
                  Update: {
                    "creado_en"?: string,"creado_por"?: string | null,"desde"?: string,"equipo_id"?: string,"hasta"?: string | null,"id"?: string,"obra_id"?: string,"vigencia"?: never
                  }
                  Relationships: [
                    {
      foreignKeyName: "ubicaciones_equipo_creado_por_fkey"
      columns: ["creado_por"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "ubicaciones_equipo_equipo_id_fkey"
      columns: ["equipo_id"]
isOneToOne: false
      referencedRelation: "equipos"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "ubicaciones_equipo_obra_id_fkey"
      columns: ["obra_id"]
isOneToOne: false
      referencedRelation: "obras"
      referencedColumns: ["id"]
    }
                  ]
                },"viajes_material": {
                  Row: {
                    "cantera": string | null,"capturado_en": string,"client_id": string,"conductor_id": string,"cuenta_id": string | null,"datos_extra": NonNullable<Json>,"equipo_id": string,"estado": Database["public"]['Enums']["estado_reporte"],"fecha": string,"hecho_por": string | null,"hora_cargue": string | null,"hora_descargue": string | null,"id": string,"m3": number,"material_id": number | null,"material_otro": string | null,"motivo_revision": string | null,"numero": number,"obra_id": string | null,"observaciones": string | null,"punto_cargue": string | null,"punto_descargue": string | null,"receptor_nombre": string | null,"recibido_en": string,"recibo": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "cantera"?: string | null,"capturado_en": string,"client_id": string,"conductor_id": string,"cuenta_id"?: string | null,"datos_extra"?: NonNullable<Json>,"equipo_id": string,"estado"?: Database["public"]['Enums']["estado_reporte"],"fecha": string,"hecho_por"?: string | null,"hora_cargue"?: string | null,"hora_descargue"?: string | null,"id"?: string,"m3": number,"material_id"?: number | null,"material_otro"?: string | null,"motivo_revision"?: string | null,"numero": number,"obra_id"?: string | null,"observaciones"?: string | null,"punto_cargue"?: string | null,"punto_descargue"?: string | null,"receptor_nombre"?: string | null,"recibido_en"?: string,"recibo"?: string | null
                  }
                  Update: {
                    "cantera"?: string | null,"capturado_en"?: string,"client_id"?: string,"conductor_id"?: string,"cuenta_id"?: string | null,"datos_extra"?: NonNullable<Json>,"equipo_id"?: string,"estado"?: Database["public"]['Enums']["estado_reporte"],"fecha"?: string,"hecho_por"?: string | null,"hora_cargue"?: string | null,"hora_descargue"?: string | null,"id"?: string,"m3"?: number,"material_id"?: number | null,"material_otro"?: string | null,"motivo_revision"?: string | null,"numero"?: number,"obra_id"?: string | null,"observaciones"?: string | null,"punto_cargue"?: string | null,"punto_descargue"?: string | null,"receptor_nombre"?: string | null,"recibido_en"?: string,"recibo"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "viajes_material_conductor_id_fkey"
      columns: ["conductor_id"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "viajes_material_cuenta_id_fkey"
      columns: ["cuenta_id"]
isOneToOne: false
      referencedRelation: "cuentas_cobro"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "viajes_material_equipo_id_fkey"
      columns: ["equipo_id"]
isOneToOne: false
      referencedRelation: "equipos"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "viajes_material_hecho_por_fkey"
      columns: ["hecho_por"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "viajes_material_material_id_fkey"
      columns: ["material_id"]
isOneToOne: false
      referencedRelation: "materiales"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "viajes_material_obra_id_fkey"
      columns: ["obra_id"]
isOneToOne: false
      referencedRelation: "obras"
      referencedColumns: ["id"]
    }
                  ]
                }
          }
          Views: {
            "envios_sin_resolver": {
                  Row: {
                    "capturado_en": string | null,"client_id": string | null,"datos": Json | null,"detenido": boolean | null,"equipo_codigo": string | null,"equipo_id": string | null,"error": string | null,"intentos": number | null,"obra_id": string | null,"obra_nombre": string | null,"operador_nombre": string | null,"operador_usuario": string | null,"perfil_id": string | null,"primer_aviso_en": string | null,"tipo": string | null,"ultimo_aviso_en": string | null
                  }
                  ComputedFields: never
                  Relationships: [
                    {
      foreignKeyName: "envios_fallidos_equipo_id_fkey"
      columns: ["equipo_id"]
isOneToOne: false
      referencedRelation: "equipos"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "envios_fallidos_obra_id_fkey"
      columns: ["obra_id"]
isOneToOne: false
      referencedRelation: "obras"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "envios_fallidos_perfil_id_fkey"
      columns: ["perfil_id"]
isOneToOne: false
      referencedRelation: "perfiles"
      referencedColumns: ["id"]
    }
                  ]
                },"viajes_por_cobrar": {
                  Row: {
                    "capturado_en": string | null,"cuenta_id": string | null,"destino": string | null,"equipo_id": string | null,"estado": Database["public"]['Enums']["estado_reporte"] | null,"fecha": string | null,"id": string | null,"m3": number | null,"material": string | null,"numero": number | null,"obra_id": string | null,"origen": string | null,"recibo": string | null
                  }
                  ComputedFields: never
                  Relationships: [
                    {
      foreignKeyName: "viajes_material_cuenta_id_fkey"
      columns: ["cuenta_id"]
isOneToOne: false
      referencedRelation: "cuentas_cobro"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "viajes_material_equipo_id_fkey"
      columns: ["equipo_id"]
isOneToOne: false
      referencedRelation: "equipos"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "viajes_material_obra_id_fkey"
      columns: ["obra_id"]
isOneToOne: false
      referencedRelation: "obras"
      referencedColumns: ["id"]
    }
                  ]
                }
          }
          Functions: {
            "anular_cuenta_cobro":
{ Args: { "p_id": string,"p_motivo": string }; Returns: undefined
                           },
"asignar":
{ Args: { "p_desde"?: string,"p_equipo"?: string,"p_obra": string,"p_perfil": string }; Returns: string
                           },
"asignar_operador":
{ Args: { "p_desde"?: string,"p_equipo": string,"p_perfil": string }; Returns: string
                           },
"bloquear_por_novedad":
{ Args: { "p_id": string }; Returns: undefined
                           },
"cambiar_operador":
{ Args: { "p_desde"?: string,"p_equipo": string,"p_perfil": string }; Returns: string
                           },
"cambios_reporte":
{ Args: { "p_id": string,"p_tabla": string }; Returns: {
              "cambios": Json,"hecho_en": string,"hecho_por": string,"motivo": string
            }[]
                           },
"cerrar_novedad":
{ Args: { "p_corregida_en"?: string,"p_id": string,"p_mecanico_id"?: string,"p_mecanico_nombre": string,"p_orden_trabajo": string }; Returns: undefined
                           },
"cobro_pendiente":
{ Args: { "p_desde": string,"p_equipo"?: string,"p_hasta": string,"p_obra"?: string }; Returns: Json
                           },
"combustible_cuenta":
{ Args: { "p_desde": string,"p_equipo": string,"p_hasta": string,"p_obra": string }; Returns: Json
                           },
"contexto_control":
{ Args: { "p_equipo": string,"p_fecha": string }; Returns: Json
                           },
"contexto_oficina":
{ Args: { "p_equipo": string,"p_fecha": string }; Returns: Json
                           },
"controles_faltantes":
{ Args: { "p_desde": string,"p_hasta": string }; Returns: Json
                           },
"correcciones_pedidas":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"corregir_reporte":
{ Args: { "p_cambios": Json,"p_id": string,"p_motivo": string,"p_tabla": string }; Returns: undefined
                           },
"crear_control_admin":
{ Args: { "p": Json }; Returns: string
                           },
"crear_cuenta_cobro":
{ Args: { "p": Json }; Returns: string
                           },
"crear_tanqueo_admin":
{ Args: { "p": Json }; Returns: string
                           },
"crear_viaje_admin":
{ Args: { "p": Json }; Returns: string
                           },
"cuentas_de":
{ Args: { "p_reporte": string }; Returns: Json
                           },
"dar_vobo_preoperacionales":
{ Args: { "p_autorizado_en"?: string,"p_ids": (string)[] }; Returns: number
                           },
"datos_campo":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"dias_laborables":
{ Args: { "p_desde": string,"p_hasta": string }; Returns: {
              "dia": string,"rango": unknown
            }[]
                           },
"dias_parados":
{ Args: { "p_desde": string,"p_equipos": (string)[],"p_hasta": string }; Returns: Json
                           },
"ejecutar_resumen":
{ Args: { "p_clave": string,"p_desde": string,"p_dia_inicio"?: number,"p_hasta": string }; Returns: Json
                           },
"enviar_preoperacional":
{ Args: { "p": Json }; Returns: Json
                           },
"equipo_parado":
{ Args: { "p_equipo": string,"p_rango": unknown }; Returns: boolean
                           },
"equipos_de_tanqueo":
{ Args: { "p_perfil": string,"p_ts"?: string }; Returns: (string)[]
                           },
"es_admin":
{ Args: Record<PropertyKey, never>; Returns: boolean
                           },
"es_vehiculo":
{ Args: { "p_equipo": string }; Returns: boolean
                           },
"estado_calculado":
{ Args: { "p_equipo": string,"p_manual": Database["public"]['Enums']["estado_equipo"] }; Returns: Database["public"]['Enums']["estado_equipo"]
                           },
"fecha_local":
{ Args: { "p_ts": string }; Returns: string
                           },
"firma_vigente":
{ Args: Record<PropertyKey, never>; Returns: string
                           },
"firmar_en_panel":
{ Args: { "p_cedula"?: string,"p_nombre"?: string,"p_papel": string,"p_reporte": string }; Returns: undefined
                           },
"firmar_por_obra":
{ Args: { "p": Json }; Returns: Json
                           },
"firmar_reportes_diarios":
{ Args: { "p_ids": (string)[] }; Returns: number
                           },
"firmas_de_reporte":
{ Args: { "p_client_id": string,"p_tipo": string }; Returns: Json
                           },
"guardar_campo_formulario":
{ Args: { "p": Json }; Returns: string
                           },
"guardar_equipo":
{ Args: { "p": Json }; Returns: string
                           },
"guardar_obra":
{ Args: { "p": Json }; Returns: string
                           },
"historial_equipo":
{ Args: { "p_equipo": string }; Returns: {
              "desde": string,"detalle": string,"hasta": string,"hecho_por": string,"tipo": string
            }[]
                           },
"inicio_semana":
{ Args: { "p_dia_inicio"?: number,"p_fecha": string }; Returns: string
                           },
"items_aplicables":
{ Args: { "p_equipo": string,"p_plantilla": string }; Returns: {
              "aplica_a": (string)[] | null,
"critico": boolean,
"id": string,
"numero": number,
"plantilla_id": string,
"seccion": string,
"seccion_orden": number,
"texto": string
            }[]
                          SetofOptions: {
        from: "*"
        to: "plantilla_items"
        isOneToOne: false
        isSetofReturn: true
      } },
"lectura_anterior":
{ Args: { "p_equipo": string,"p_fecha": string }; Returns: number
                           },
"liberar_equipo":
{ Args: { "p_corregida_en"?: string,"p_equipo": string,"p_mecanico_nombre": string,"p_orden_trabajo": string }; Returns: number
                           },
"lugar_normal":
{ Args: { "p": string }; Returns: string
                           },
"marcar_novedades_vencidas":
{ Args: Record<PropertyKey, never>; Returns: number
                           },
"marcar_pago_tanqueos":
{ Args: { "p_ids": (string)[],"p_pagado": boolean }; Returns: number
                           },
"marcar_preop_liberados":
{ Args: { "p_equipo": string }; Returns: number
                           },
"mi_rol":
{ Args: Record<PropertyKey, never>; Returns: Database["public"]['Enums']["rol_usuario"]
                           },
"mis_novedades":
{ Args: { "p_dias"?: number }; Returns: Json
                           },
"mis_reportes":
{ Args: { "p_dias"?: number }; Returns: Json
                           },
"nota_correccion":
{ Args: { "p_estado": Database["public"]['Enums']["estado_reporte"],"p_motivo": string }; Returns: string
                           },
"obra_del_equipo":
{ Args: { "p_en"?: string,"p_equipo": string }; Returns: string
                           },
"obras_de_tanqueo":
{ Args: { "p_perfil": string,"p_ts"?: string }; Returns: (string)[]
                           },
"ordenar_campos_formulario":
{ Args: { "p_ids": (string)[] }; Returns: undefined
                           },
"param":
{ Args: { "p_clave": string }; Returns: Json
                           },
"pedir_correccion":
{ Args: { "p_client_id": string,"p_nota": string }; Returns: undefined
                           },
"pedir_correccion_de":
{ Args: { "p_client_id": string,"p_nota": string,"p_tipo": string }; Returns: undefined
                           },
"prioridad_estado":
{ Args: { "p": Database["public"]['Enums']["estado_equipo"] }; Returns: number
                           },
"puede_guardar_tanqueos":
{ Args: Record<PropertyKey, never>; Returns: boolean
                           },
"recalcular_estado_equipo":
{ Args: { "p_equipo": string }; Returns: undefined
                           },
"recibo_normal":
{ Args: { "p": string }; Returns: string
                           },
"rendimiento_equipos":
{ Args: { "p_desde": string,"p_hasta": string,"p_obra"?: string }; Returns: {
              "a_revisar": number,"ciclo_min": number,"clase": Database["public"]['Enums']["clase_equipo"],"codigo": string,"costo_combustible": number,"costo_hora": number,"costo_km": number,"dias_novedad": number,"dias_reportados": number,"dias_standby": number,"equipo_id": string,"gal_dia": number,"gal_hora": number,"galones": number,"galones_sin_costo": number,"horas": number,"km": number,"km_gal": number,"m3": number,"obra": string,"tanqueos": number,"tarifa_hora": number,"tipo": string,"tipo_nombre": string,"tramos": number,"unidad": Database["public"]['Enums']["unidad_lectura"],"utilizacion": number,"valor_cobrado": number,"viajes": number
            }[]
                           },
"reportar_novedad":
{ Args: { "p": Json }; Returns: Json
                           },
"resolver_novedad":
{ Args: { "p_cierre": string,"p_id": string,"p_nota": string }; Returns: undefined
                           },
"resumen_r1_flota_por_obra":
{ Args: { "p_desde": string,"p_dia_inicio": number,"p_hasta": string }; Returns: {
              "apto": number,"maquinas": Json,"no_apto": number,"obra": string,"restringido": number,"total": number,"varado_mant": number
            }[]
                           },
"resumen_r2_novedades_abiertas":
{ Args: { "p_desde": string,"p_dia_inicio": number,"p_hasta": string }; Returns: {
              "dias_abierta": number,"equipo": string,"item": string,"obra": string,"tipo": string,"vence_en": string,"vence_pronto": boolean
            }[]
                           },
"resumen_r3_cumplimiento_operador":
{ Args: { "p_desde": string,"p_dia_inicio": number,"p_hasta": string }; Returns: {
              "dias_con_maquina": number,"dias_control": number,"dias_preoperacional": number,"equipo": string,"le_falta": boolean,"operador": string,"pct_control": number,"pct_preoperacional": number
            }[]
                           },
"resumen_r4_consumo_equipo":
{ Args: { "p_desde": string,"p_dia_inicio": number,"p_hasta": string }; Returns: {
              "consumo": number,"consumo_anterior": number,"costo": number,"equipo": string,"galones": number,"horas_km": number,"tipo": string,"unidad_consumo": string,"variacion": number
            }[]
                           },
"resumen_r5_semana_obra":
{ Args: { "p_desde": string,"p_dia_inicio": number,"p_hasta": string }; Returns: {
              "galones": number,"horas": number,"m3": number,"novedades_abiertas": number,"novedades_cerradas": number,"obra": string,"viajes": number
            }[]
                           },
"resumen_r6_disciplina_vobo":
{ Args: { "p_desde": string,"p_dia_inicio": number,"p_hasta": string }; Returns: {
              "controles": number,"controles_sin_firma": number,"firmados_tarde": number,"hay_atraso": boolean,"obra": string,"preoperacionales": number,"sin_vobo": number,"vobo_tarde": number
            }[]
                           },
"resumen_r7_utilizacion":
{ Args: { "p_desde": string,"p_dia_inicio": number,"p_hasta": string }; Returns: {
              "dias_standby": number,"equipo": string,"horas": number,"horas_disponibles": number,"obra": string,"tipo": string,"utilizacion": number
            }[]
                           },
"resumen_r8_combustible_despachado":
{ Args: { "p_desde": string,"p_dia_inicio": number,"p_hasta": string }; Returns: {
              "combustible": string,"costo": number,"equipo": string,"galones": number,"galones_anterior": number,"obra": string,"tanqueos": number,"variacion": number
            }[]
                           },
"revisar_creacion_admin":
{ Args: { "p_fecha": string }; Returns: undefined
                           },
"siguiente_codigo":
{ Args: { "p_prefijo": string }; Returns: string
                           },
"sumar_motivo":
{ Args: { "p_actual": string,"p_nuevo": string }; Returns: string
                           },
"tablero_hoy":
{ Args: { "p_obra"?: string }; Returns: Json
                           },
"ubicar_equipo":
{ Args: { "p_desde"?: string,"p_equipo": string,"p_obra": string }; Returns: string
                           },
"ultima_cuenta":
{ Args: { "p_reporte": string }; Returns: string
                           },
"valor_tanqueo":
{ Args: { "t": Omit<Database["public"]['Tables']["tanqueos"]['Row'], Database["public"]['Tables']["tanqueos"]['ComputedFields']> }; Returns: number
                           },
"ver_alertas_novedad":
{ Args: { "p_id": string }; Returns: undefined
                           }
          }
          Enums: {
            "calificacion": "B"|"M"|"NA","categoria_adjunto": "foto"|"firma"|"adjunto","clase_equipo": "mayor"|"menor","concepto_preop": "APTO"|"RESTR"|"NO_APTO","entidad_adjunto": "preoperacional"|"preoperacional_item"|"reporte_diario"|"tanqueo"|"viaje_material"|"firma_perfil"|"novedad","estado_equipo": "operativo"|"restringido"|"varado"|"mantenimiento"|"no_apto"|"fuera_servicio","estado_novedad": "abierta"|"cerrada","estado_reporte": "enviado"|"a_revisar"|"anulado","estado_solicitud": "pendiente"|"atendida"|"cancelada","familia_formato": "VC"|"VL"|"EX"|"ML"|"CP","modo_semana": "calendario"|"dia_inicio"|"rango","novedad_diaria": "varado"|"varado_combustible"|"pinchado"|"mantenimiento"|"otro"|"lluvia"|"sin_acceso"|"sin_frente","proveedor_archivo": "sharepoint"|"supabase","rol_usuario": "admin"|"operador"|"combustible"|"volquetero"|"mecanico","tipo_alerta": "no_apto"|"restringido"|"novedad_vencida"|"novedad_campo","tipo_combustible": "ACPM"|"gasolina","unidad_lectura": "h"|"km"|"ninguna"
          }
          CompositeTypes: {
            [_ in never]: never
          }
        }
}

type DatabaseWithoutInternals = Omit<Database, '__InternalSupabase'>

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
  ? (DefaultSchema["Tables"] & DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
      Row: infer R
    }
    ? R
    : never
  : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
  ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
      Insert: infer I
    }
    ? I
    : never
  : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
  ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
      Update: infer U
    }
    ? U
    : never
  : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never = never
> = DefaultSchemaEnumNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
  ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
  : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never = never
> = PublicCompositeTypeNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
  ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
  : never

export const Constants = {
  "public": {
          Enums: {
            "calificacion": ["B", "M", "NA"],"categoria_adjunto": ["foto", "firma", "adjunto"],"clase_equipo": ["mayor", "menor"],"concepto_preop": ["APTO", "RESTR", "NO_APTO"],"entidad_adjunto": ["preoperacional", "preoperacional_item", "reporte_diario", "tanqueo", "viaje_material", "firma_perfil", "novedad"],"estado_equipo": ["operativo", "restringido", "varado", "mantenimiento", "no_apto", "fuera_servicio"],"estado_novedad": ["abierta", "cerrada"],"estado_reporte": ["enviado", "a_revisar", "anulado"],"estado_solicitud": ["pendiente", "atendida", "cancelada"],"familia_formato": ["VC", "VL", "EX", "ML", "CP"],"modo_semana": ["calendario", "dia_inicio", "rango"],"novedad_diaria": ["varado", "varado_combustible", "pinchado", "mantenimiento", "otro", "lluvia", "sin_acceso", "sin_frente"],"proveedor_archivo": ["sharepoint", "supabase"],"rol_usuario": ["admin", "operador", "combustible", "volquetero", "mecanico"],"tipo_alerta": ["no_apto", "restringido", "novedad_vencida", "novedad_campo"],"tipo_combustible": ["ACPM", "gasolina"],"unidad_lectura": ["h", "km", "ninguna"]
          }
        }
} as const
