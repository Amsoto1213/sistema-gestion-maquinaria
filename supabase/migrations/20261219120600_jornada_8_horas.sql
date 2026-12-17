-- Jornada de 8 horas (Amilcar, 17-dic-2026): la utilización de Rendimiento y del
-- resumen R7 se calcula sobre días lun–sáb × 8 h. El valor sigue en `parametros`.
update public.parametros set valor = '8'::jsonb where clave = 'horas_jornada';
