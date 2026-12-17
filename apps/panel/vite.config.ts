import tailwindcss from '@tailwindcss/vite';
import react from '@vitejs/plugin-react';
import { defineConfig } from 'vitest/config';

export default defineConfig({
  plugins: [react(), tailwindcss()],
  test: {
    // Las pruebas son de lógica pura (filtros, Excel, correo): sin navegador.
    environment: 'node',
    // tema.test.ts lee este CSS como texto para revisar la cobertura del modo oscuro.
    css: { include: [/tema-oscuro\.css/] },
    env: {
      VITE_SUPABASE_URL: 'http://127.0.0.1:54321',
      VITE_SUPABASE_PUBLISHABLE_KEY: 'prueba',
    },
  },
});
