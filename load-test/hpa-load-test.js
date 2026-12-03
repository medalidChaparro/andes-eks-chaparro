import http from 'k6/http';
import { check, sleep } from 'k6';

// Uso:
// k6 run -e BASE_URL=http://<ALB_DNS> load-test/hpa-load-test.js

const BASE_URL = __ENV.BASE_URL || 'http://localhost:3000';

export const options = {
  stages: [
    { duration: '30s', target: 20 },  // Calentamiento progresivo
    { duration: '2m30s', target: 45 }, // Carga sostenida (> 3 min total) para disparar HPA
    { duration: '30s', target: 0 }    // Enfriamiento
  ],
  thresholds: {
    http_req_failed: ['rate<0.02'],
    http_req_duration: ['p(95)<2000']
  }
};

export default function () {
  const res = http.get(`${BASE_URL}/api/products?stress=1`);
  check(res, {
    'HTTP status es 200': (r) => r.status === 200,
    'Respuesta contiene productos': (r) => r.body && r.body.includes('products')
  });
  sleep(0.1);
}
