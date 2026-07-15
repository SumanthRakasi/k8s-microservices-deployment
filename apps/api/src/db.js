const { Pool } = require('pg');

// pg reads PGHOST/PGPORT/PGUSER/PGPASSWORD/PGDATABASE from the environment
// automatically, but we pass them explicitly so it's obvious where the
// connection info comes from (the Helm chart's Secret/env, or docker-compose).
const pool = new Pool({
  host: process.env.PGHOST || 'localhost',
  port: Number(process.env.PGPORT) || 5432,
  user: process.env.PGUSER || 'postgres',
  password: process.env.PGPASSWORD || 'postgres',
  database: process.env.PGDATABASE || 'appdb',
  max: 5,
  idleTimeoutMillis: 30000,
  connectionTimeoutMillis: 2000,
});

module.exports = { pool };
