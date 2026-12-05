import { Link } from 'react-router';
import type { Resultado } from './firma';

/** Resultado de un Vo.Bo. o de una firma en lote; si falta la firma, lleva a guardarla. */
export function MensajeResultado({ resultado }: { resultado: Resultado | null }) {
  if (!resultado) return null;
  return (
    <p className={`w-full text-sm ${resultado.ok ? 'text-emerald-700' : 'text-red-600'}`}>
      {resultado.texto}
      {resultado.sinFirma && (
        <Link to="/firma" className="ml-2 font-medium text-indigo-700 underline">
          Ir a Mi firma
        </Link>
      )}
    </p>
  );
}
