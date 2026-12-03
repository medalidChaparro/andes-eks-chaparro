const express = require('express');
const crypto = require('crypto');
const os = require('os');
const { Pool } = require('pg');

const app = express();
app.use(express.json());

const PORT = Number(process.env.PORT || 3000);
const APP_VERSION = process.env.APP_VERSION || 'v1.1.0';
const RELEASE_VERSION = 'v1.1.0';
const RELEASE_NOTE = 'Actualizacion sin cortes v1.1.0 (Cyber Wow)';
const POD_NAME = os.hostname();

const pool = new Pool({
  host: process.env.DB_HOST || 'db',
  port: Number(process.env.DB_PORT || 5432),
  database: process.env.DB_NAME || 'andesmarket',
  user: process.env.DB_USER || 'andes',
  password: process.env.DB_PASSWORD || '',
  max: 10,
  idleTimeoutMillis: 30000,
  connectionTimeoutMillis: 5000
});

let dbReady = false;

function log(level, message, extra = {}) {
  console.log(
    JSON.stringify({
      timestamp: new Date().toISOString(),
      level,
      service: 'andes-api',
      version: APP_VERSION,
      pod: POD_NAME,
      message,
      ...extra
    })
  );
}

async function initDatabase() {
  const maxAttempts = 20;
  for (let attempt = 1; attempt <= maxAttempts; attempt++) {
    try {
      await pool.query(`
        CREATE TABLE IF NOT EXISTS products (
          id SERIAL PRIMARY KEY,
          name VARCHAR(150) NOT NULL,
          category VARCHAR(80) NOT NULL DEFAULT 'General',
          price NUMERIC(10,2) NOT NULL,
          stock INTEGER NOT NULL DEFAULT 10,
          created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
        );
      `);

      const { rows } = await pool.query('SELECT COUNT(*)::int AS total FROM products');
      if (rows[0].total === 0) {
        await pool.query(`
          INSERT INTO products (name, category, price, stock) VALUES
            ('Café Orgánico de Villa Rica 500g', 'Cafetería', 34.90, 45),
            ('Quinua Real Tricolor de Puno 1kg', 'Granos Andinos', 18.50, 80),
            ('Chocolate 70% Cacao de Amazonas', 'Chocolatería', 22.00, 60);
        `);
        log('info', 'Catálogo inicial de Andes Market sembrado en PostgreSQL');
      }

      dbReady = true;
      log('info', 'Conexión a PostgreSQL establecida y tabla products lista');
      return;
    } catch (err) {
      log('warn', `Esperando PostgreSQL (intento ${attempt}/${maxAttempts})`, {
        error: err.message
      });
      await new Promise((resolve) => setTimeout(resolve, 3000));
    }
  }
  log('error', 'No se pudo inicializar PostgreSQL después de múltiples intentos');
}

// Liveness probe y healthcheck de ALB
app.get('/api/healthz', (_req, res) => {
  res.status(200).json({
    status: 'ok',
    service: 'andes-api',
    version: APP_VERSION,
    pod: POD_NAME
  });
});

// Readiness probe (verifica que PostgreSQL responde)
app.get('/api/readyz', async (_req, res) => {
  try {
    await pool.query('SELECT 1');
    dbReady = true;
    res.status(200).json({ status: 'ready', version: APP_VERSION, pod: POD_NAME });
  } catch (err) {
    dbReady = false;
    log('error', 'Readiness probe falló', { error: err.message });
    res.status(503).json({ status: 'not_ready', error: err.message });
  }
});

// GET /api/products - Lista productos desde PostgreSQL
app.get('/api/products', async (req, res) => {
  try {
    const { rows } = await pool.query(
      'SELECT id, name, category, price::float AS price, stock, created_at FROM products ORDER BY id DESC'
    );

    // Cálculo ligero de integridad del catálogo (permite probar carga real de CPU para HPA)
    const iterations = req.query.stress === '1' ? 12000 : 100;
    const digest = crypto
      .pbkdf2Sync(JSON.stringify(rows), 'andes-market-salt', iterations, 16, 'sha256')
      .toString('hex');

    log('info', 'GET /api/products', { count: rows.length, stress: req.query.stress === '1' });

    res.status(200).json({
      store: 'Andes Market',
      version: RELEASE_VERSION,
      configVersion: APP_VERSION,
      releaseNote: RELEASE_NOTE,
      pod: POD_NAME,
      catalogHash: digest,
      count: rows.length,
      products: rows
    });
  } catch (err) {
    log('error', 'Error listando productos', { error: err.message });
    res.status(500).json({ error: 'Error consultando el catálogo de productos' });
  }
});

// POST /api/products - Crea un producto nuevo en PostgreSQL
app.post('/api/products', async (req, res) => {
  const { name, category = 'General', price, stock = 10 } = req.body || {};

  if (!name || typeof name !== 'string' || name.trim().length < 2) {
    return res.status(400).json({ error: 'El campo name es obligatorio (mínimo 2 caracteres)' });
  }
  const numericPrice = Number(price);
  if (Number.isNaN(numericPrice) || numericPrice <= 0) {
    return res.status(400).json({ error: 'El campo price debe ser un número mayor a 0' });
  }
  const numericStock = Number.isInteger(Number(stock)) ? Number(stock) : 10;

  try {
    const { rows } = await pool.query(
      `INSERT INTO products (name, category, price, stock)
       VALUES ($1, $2, $3, $4)
       RETURNING id, name, category, price::float AS price, stock, created_at`,
      [name.trim(), String(category).trim() || 'General', numericPrice, numericStock]
    );

    log('info', 'POST /api/products creado', { productId: rows[0].id, name: rows[0].name });

    res.status(201).json({
      version: APP_VERSION,
      pod: POD_NAME,
      product: rows[0]
    });
  } catch (err) {
    log('error', 'Error creando producto', { error: err.message });
    res.status(500).json({ error: 'Error guardando producto en la base de datos' });
  }
});

const server = app.listen(PORT, '0.0.0.0', () => {
  log('info', `Andes Market API escuchando en puerto ${PORT}`);
  initDatabase();
});

// Apagado elegante para despliegues sin cortes (Zero-Downtime RollingUpdate)
process.on('SIGTERM', () => {
  log('info', 'Recibido SIGTERM, drenando conexiones activas...');
  server.close(async () => {
    await pool.end();
    log('info', 'Servidor cerrado limpiamente');
    process.exit(0);
  });
});
