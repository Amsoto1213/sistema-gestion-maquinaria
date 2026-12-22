/**
 * Símbolo de H&N con el nombre del panel. Se usa solo el símbolo: el logo
 * completo que hay dice "CONTRUCTORES", sin la S.
 */
export function MarcaHyn({ grande = false }: { grande?: boolean }) {
  return (
    <span className={`flex items-center whitespace-nowrap ${grande ? 'gap-3' : 'gap-2'}`}>
      <img src="/simbolo-hyn.svg" alt="" className={grande ? 'h-14 w-auto' : 'h-8 w-auto'} />
      <span>
        H<span className="text-naranja">&amp;</span>N Maquinaria
      </span>
    </span>
  );
}
