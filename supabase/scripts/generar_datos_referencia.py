"""Genera la migración de datos de referencia desde el Excel FT-SST-001 v2.

Uso:
    # migración inicial (parámetros, tipos, materiales, resúmenes y plantillas v2)
    python supabase/scripts/generar_datos_referencia.py <Formato.xlsx> <salida.sql>
    # formato nuevo de H&N: solo plantillas, versión N, desactiva la anterior
    python supabase/scripts/generar_datos_referencia.py <Formato.xlsx> <salida.sql> --version 3

Las plantillas son datos, no código (HU-10): si H&N cambia el formato, se genera
una migración nueva con version + 1 y la anterior queda inactiva.
"""
import re
import sys

import openpyxl

HOJAS = {
    'VOLQUETAS-CAMIONES': 'VC',
    'VEHÍCULOS LIVIANOS': 'VL',
    'EXCAVADORAS': 'EX',
    'MAQ. SOBRE LLANTAS': 'ML',
    'COMPACTADORES': 'CP',
}

# Ítems que solo aplican a un tipo de máquina dentro de su familia
APLICA_A = [
    (r'^Motocarro:', ['MOTOCARRO']),
    (r'\(miniexcavadora', ['MINIEXCAVADORA']),
    (r'^Minicargador:', ['MINICARGADOR']),
    (r'^Retroexcavadora:', ['RETROEXCAVADORA']),
    (r'^Motoniveladora:', ['MOTONIVELADORA']),
    (r'\(rodillo tándem\)', ['RODILLO_TANDEM']),
    (r'\(vibrocompactador\)', ['VIBROCOMPACTADOR']),
]

TIPOS = [
    # codigo, nombre, clase, familia, unidad, prefijo
    ('VOLQUETA', 'Volqueta', 'mayor', 'VC', 'km', 'VOL'),
    ('CAMION', 'Camión', 'mayor', 'VC', 'km', 'VH'),
    ('CAMIONETA', 'Camioneta', 'mayor', 'VL', 'km', 'VH'),
    ('MOTOCARRO', 'Motocarro', 'mayor', 'VL', 'km', 'VH'),
    ('EXCAVADORA', 'Excavadora', 'mayor', 'EX', 'h', 'EXC'),
    ('MINIEXCAVADORA', 'Miniexcavadora', 'mayor', 'EX', 'h', 'MEX'),
    ('MINICARGADOR', 'Minicargador', 'mayor', 'ML', 'h', 'MN'),
    ('RETROEXCAVADORA', 'Retroexcavadora', 'mayor', 'ML', 'h', 'RC'),
    ('MOTONIVELADORA', 'Motoniveladora', 'mayor', 'ML', 'h', 'MT'),
    ('RODILLO_TANDEM', 'Rodillo tándem (benitín)', 'mayor', 'CP', 'h', 'CP'),
    ('VIBROCOMPACTADOR', 'Vibrocompactador', 'mayor', 'CP', 'h', 'CP'),
    ('RANA', 'Rana (vibrocompactadora)', 'menor', None, 'ninguna', 'RAN'),
    ('CANGURO', 'Canguro (apisonador)', 'menor', None, 'ninguna', 'CAN'),
    ('TROMPO', 'Trompo (mezcladora)', 'menor', None, 'ninguna', 'TRO'),
]

# Del talonario de suministro de materiales; la administradora los edita.
MATERIALES = ['Arena lavada', 'Arena de Colombia', 'Arena de Rotinet', 'Arena de cantera', 'Zahorra',
              'Piedra', 'Triturado', 'Relleno arenoso', 'China', 'Piedra de enchape', 'Relleno Bayunca',
              'Tierra negra', 'Polvillo', 'Retiro de escombros']

PARAMETROS = [
    ('zona_horaria', '"America/Bogota"', 'Zona horaria para la fecha de cada reporte'),
    ('plazo_restr_horas', '72', 'Plazo de corrección de una novedad no crítica (RESTR.)'),
    ('max_horas_dia', '24', 'Máximo de horas de horómetro entre dos controles diarios'),
    ('exigir_preoperacional', 'false', 'El control diario exige el preoperacional del día (activar en S3)'),
    ('dominio_usuarios', '"hyn.local"', 'Dominio del correo sintético de Auth (usuario@dominio)'),
    ('foto_max_kb', '500', 'Tamaño máximo de una foto comprimida en el celular'),
]

RESUMENES = [
    ('r1_flota_por_obra', 'Flota por obra', 'Equipos APTO / RESTR. / NO APTO en cada obra activa', 1),
    ('r2_novedades_abiertas', 'Novedades abiertas', 'Antigüedad y tipo; resalta las que vencen en menos de 24 h', 2),
    ('r3_cumplimiento_operador', 'Cumplimiento por operador', '% de días con preoperacional y control diario', 3),
    ('r4_consumo_equipo', 'Consumo por equipo', 'Galones, horas o km, gal/h o km/gal contra el periodo anterior', 4),
    ('r5_semana_obra', 'Semana por obra', 'Horas, galones, viajes, m3, novedades cerradas vs. abiertas', 5),
    ('r6_disciplina_vobo', 'Disciplina de Vo.Bo.', 'Reportes sin firma y firmados fuera de plazo', 6),
    ('r7_utilizacion', 'Utilización de flota', 'Horas trabajadas / horas disponibles por equipo', 7),
    ('r8_combustible_despachado', 'Combustible despachado', 'Galones por obra y equipo contra el periodo anterior', 8),
]


def q(v):
    if v is None:
        return 'null'
    return "'" + str(v).replace("'", "''") + "'"


def leer_plantillas(ruta):
    wb = openpyxl.load_workbook(ruta)
    plantillas = {}
    for hoja, familia in HOJAS.items():
        ws = wb[hoja]
        codigo = (ws['J1'].value or '').replace('Código:', '').strip()
        titulo = ws['C3'].value.strip()
        seccion, orden, items = None, 0, []
        for fila in ws.iter_rows(min_row=21, values_only=True):
            a, b, c = fila[0], fila[1], fila[2]
            if isinstance(a, str) and re.match(r'^\d+\.\s', a):
                if 'RESULTADO' in a:
                    break
                seccion = re.sub(r'^\d+\.\s+', '', a).strip()
                orden += 1
            elif isinstance(a, (int, float)) and b:
                texto = b.strip()
                aplica = next((tipos for patron, tipos in APLICA_A if re.search(patron, texto, re.I)), None)
                items.append((int(a), seccion, orden, texto, c == 'SÍ', aplica))
        plantillas[familia] = (codigo, titulo, items)
    return plantillas


def main(ruta_xlsx, salida, version=None):
    pl = leer_plantillas(ruta_xlsx)
    total = sum(len(v[2]) for v in pl.values())
    criticos = sum(sum(1 for i in v[2] if i[4]) for v in pl.values())
    if version is None:
        assert (total, criticos) == (234, 92), (total, criticos)
    solo_plantillas = version is not None
    version = version or 2
    vigente = "current_date" if solo_plantillas else "'2026-10-01'"

    out = ['-- =============================================================================',
           '-- 0800 · Datos de referencia (generado por supabase/scripts/generar_datos_referencia.py)',
           f'-- FT-SST-001 v{version}: {total} ítems, {criticos} críticos. No editar a mano.',
           '-- =============================================================================', '']
    if solo_plantillas:
        out.append(f'update public.plantillas_inspeccion set activa = false where activa;\n')
    else:
        out.append('insert into public.parametros (clave, valor, descripcion) values')
        out.append(',\n'.join(f"  ({q(k)}, '{v}'::jsonb, {q(d)})" for k, v, d in PARAMETROS) + ';\n')

        out.append('insert into public.tipos_equipo (codigo, nombre, clase, familia, unidad, prefijo_codigo) values')
        out.append(',\n'.join(f'  ({q(c)}, {q(n)}, {q(cl)}, {q(f)}, {q(u)}, {q(p)})' for c, n, cl, f, u, p in TIPOS) + ';\n')

        out.append('insert into public.materiales (nombre) values')
        out.append(',\n'.join(f'  ({q(m)})' for m in MATERIALES) + ';\n')

        out.append('insert into public.resumenes (clave, nombre, descripcion, funcion, orden) values')
        out.append(',\n'.join(f"  ({q(k)}, {q(n)}, {q(d)}, {q('resumen_' + k)}, {o})" for k, n, d, o in RESUMENES)
                   + ';\n-- activo = false hasta que exista su función (HU-29 / HU-30).\n')

    for familia, (codigo, titulo, items) in pl.items():
        out.append(f'-- {familia}: {titulo} ({len(items)} ítems, {sum(1 for i in items if i[4])} críticos)')
        out.append('with p as (\n  insert into public.plantillas_inspeccion (familia, codigo_formato, version, titulo, vigente_desde)')
        out.append(f"  values ({q(familia)}, {q(codigo)}, {version}, {q(titulo)}, {vigente}) returning id\n)")
        out.append('insert into public.plantilla_items (plantilla_id, numero, seccion, seccion_orden, texto, critico, aplica_a)')
        out.append('select p.id, v.* from p, (values')
        filas = []
        for n, sec, so, texto, crit, aplica in items:
            arr = 'null::text[]' if aplica is None else "array[" + ', '.join(q(t) for t in aplica) + "]"
            filas.append(f"  ({n}, {q(sec)}, {so}, {q(texto)}, {'true' if crit else 'false'}, {arr})")
        out.append(',\n'.join(filas) + '\n) v(numero, seccion, seccion_orden, texto, critico, aplica_a);\n')

    open(salida, 'w', encoding='utf-8').write('\n'.join(out))
    print(f'OK: {total} ítems, {criticos} críticos -> {salida}')


if __name__ == '__main__':
    v = int(sys.argv[sys.argv.index('--version') + 1]) if '--version' in sys.argv else None
    main(sys.argv[1], sys.argv[2], v)
