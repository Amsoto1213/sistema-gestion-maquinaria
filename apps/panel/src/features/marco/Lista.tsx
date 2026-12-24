import { useEffect, useLayoutEffect, useRef, useState, type ComponentProps, type KeyboardEvent, type MouseEvent } from 'react';
import { createPortal } from 'react-dom';
import { buscar, mover, sitioDeLista, type OpcionLista, type Sitio } from './opcionesLista';

type Abierta = { sitio: Sitio; opciones: OpcionLista[]; valor: string; activa: number };

const PAUSA_ESCRITURA_MS = 700;
const TECLAS = ['Escape', 'Enter', 'ArrowDown', 'ArrowUp', 'Home', 'End'];

/**
 * Lista desplegable del panel (guía de UI §7). Se usa igual que `<select>`, y
 * por dentro lo es: guarda el valor y sirve con `register`. Lo que cambia es la
 * lista que se abre. La del navegador puede salir encima del campo y escoger la
 * opción que quedó bajo el mouse al soltar el clic. Esta se abre al lado del
 * campo, con un clic en cualquier parte, y no escoge nada hasta que se toca una
 * opción. En pantallas táctiles se deja la del equipo.
 */
export function Lista({ ref, onMouseDown, onPointerDown, onKeyDown, onBlur, ...props }: ComponentProps<'select'>) {
  const campo = useRef<HTMLSelectElement>(null);
  const caja = useRef<HTMLUListElement>(null);
  const tactil = useRef(false);
  const escrito = useRef({ texto: '', cuando: 0 });
  const [abierta, setAbierta] = useState<Abierta | null>(null);

  const cerrar = () => setAbierta(null);
  const abrir = () => {
    const s = campo.current;
    if (!s) return;
    const opciones = Array.from(s.options, (o) => ({ valor: o.value, texto: o.text, apagada: o.disabled }));
    const sitio = sitioDeLista(s.getBoundingClientRect(), window.innerHeight, opciones.length);
    setAbierta({ opciones, sitio, valor: s.value, activa: s.selectedIndex });
  };
  const escoger = (i: number) => {
    const s = campo.current;
    const o = abierta?.opciones[i];
    if (!s || !o || o.apagada) return;
    cerrar();
    if (s.value === o.valor) return;
    s.value = o.valor;
    s.dispatchEvent(new Event('change', { bubbles: true }));
  };

  // Si la página se mueve, la lista quedaría lejos de su campo.
  const estaAbierta = abierta !== null;
  useEffect(() => {
    if (!estaAbierta) return;
    const alMover = (e: Event) => {
      if (!(e.target instanceof Node && caja.current?.contains(e.target))) setAbierta(null);
    };
    window.addEventListener('scroll', alMover, true);
    window.addEventListener('resize', alMover);
    return () => {
      window.removeEventListener('scroll', alMover, true);
      window.removeEventListener('resize', alMover);
    };
  }, [estaAbierta]);

  const activa = abierta?.activa;
  useLayoutEffect(() => {
    if (activa !== undefined) caja.current?.children[activa]?.scrollIntoView({ block: 'nearest' });
  }, [activa]);

  const alPresionar = (e: MouseEvent<HTMLSelectElement>) => {
    onMouseDown?.(e);
    if (e.button !== 0 || tactil.current) return;
    e.preventDefault();
    campo.current?.focus();
    if (abierta) cerrar();
    else abrir();
  };

  const alTeclear = (e: KeyboardEvent<HTMLSelectElement>) => {
    onKeyDown?.(e);
    if (e.ctrlKey || e.metaKey) return;
    if (!abierta) {
      if (e.key === ' ' || e.key === 'ArrowDown' || e.key === 'ArrowUp') {
        e.preventDefault();
        abrir();
      }
      return;
    }
    const { opciones } = abierta;
    const ir = (i: number) => {
      if (i >= 0) setAbierta({ ...abierta, activa: i });
    };
    if (e.key === 'Tab') return cerrar();
    if (e.key.length > 1 && !TECLAS.includes(e.key)) return;
    e.preventDefault();
    const escribiendo = e.timeStamp - escrito.current.cuando < PAUSA_ESCRITURA_MS;
    if (e.key === 'Escape') {
      e.stopPropagation();
      cerrar();
    } else if (e.key === 'ArrowDown') ir(mover(opciones, abierta.activa, 1));
    else if (e.key === 'ArrowUp') ir(mover(opciones, abierta.activa, -1));
    else if (e.key === 'Home') ir(mover(opciones, -1, 1));
    else if (e.key === 'End') ir(mover(opciones, opciones.length, -1));
    else if (e.key === 'Enter' || (e.key === ' ' && !escribiendo)) escoger(abierta.activa);
    else {
      const texto = (escribiendo ? escrito.current.texto : '') + e.key;
      escrito.current = { texto, cuando: e.timeStamp };
      ir(buscar(opciones, texto));
    }
  };

  return (
    <>
      <select
        {...props}
        ref={(s) => {
          campo.current = s;
          if (typeof ref === 'function') ref(s);
          else if (ref) ref.current = s;
        }}
        onPointerDown={(e) => {
          tactil.current = e.pointerType === 'touch';
          onPointerDown?.(e);
        }}
        onMouseDown={alPresionar}
        onKeyDown={alTeclear}
        onBlur={(e) => {
          cerrar();
          onBlur?.(e);
        }}
      />
      {abierta &&
        createPortal(
          <ul
            ref={caja}
            role="listbox"
            style={abierta.sitio}
            // El campo conserva el foco: un clic por fuera se lo quita y cierra la lista.
            onMouseDown={(e) => e.preventDefault()}
            className="fixed z-50 max-w-[90vw] overflow-y-auto rounded-md border bg-white py-1 text-sm text-slate-900 shadow-lg"
          >
            {abierta.opciones.map((o, i) => (
              <li
                key={i}
                role="option"
                aria-selected={o.valor === abierta.valor}
                aria-disabled={o.apagada}
                onMouseMove={() => {
                  if (i !== abierta.activa && !o.apagada) setAbierta({ ...abierta, activa: i });
                }}
                onClick={(e) => {
                  e.stopPropagation();
                  escoger(i);
                }}
                className={`min-h-9 px-3 py-2 ${o.apagada ? 'text-slate-400' : 'cursor-pointer'} ${
                  i === abierta.activa ? 'bg-indigo-50' : ''
                } ${o.valor === abierta.valor ? 'font-semibold' : ''}`}
              >
                {o.texto}
              </li>
            ))}
          </ul>,
          document.body,
        )}
    </>
  );
}
