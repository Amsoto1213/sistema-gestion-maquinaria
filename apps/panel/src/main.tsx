import { MutationCache, QueryCache, QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { App } from './App';
import { aclararError } from './lib/errores';
import './index.css';

const queryClient = new QueryClient({
  // Toda consulta o cambio que falle llega a la pantalla con un mensaje claro.
  queryCache: new QueryCache({ onError: aclararError }),
  mutationCache: new MutationCache({ onError: aclararError }),
  defaultOptions: { queries: { retry: 1, refetchOnWindowFocus: false } },
});

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <QueryClientProvider client={queryClient}>
      <App />
    </QueryClientProvider>
  </StrictMode>,
);
