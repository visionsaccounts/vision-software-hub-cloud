const express = require('express');
const cors = require('cors');
const jwt = require('jsonwebtoken');
const bcrypt = require('bcryptjs');
const { Pool } = require('pg');
const fs = require('fs');
const path = require('path');
require('dotenv').config();

const app = express();
app.use(cors());
app.use(express.json({ limit: '10mb' }));
app.use(express.static(path.join(__dirname, 'public')));

const pool = new Pool({
  connectionString: process.env.DATABASE_URL,
  ssl: process.env.DATABASE_URL && process.env.DATABASE_URL.includes('render.com')
    ? { rejectUnauthorized: false }
    : false
});

const JWT_SECRET = process.env.JWT_SECRET || 'vision-software-house-secret-2026';
const SUPER_ADMIN_KEY = process.env.SUPER_ADMIN_KEY || 'VISION-MASTER-2026';

async function initDatabase() {
  try {
    const check = await pool.query("SELECT to_regclass('public.organizations') AS tbl");
    if (!check.rows[0].tbl) {
      console.log('Initializing Vision Software House database tables...');
      const sql = fs.readFileSync(path.join(__dirname, 'schema.sql'), 'utf8');
      await pool.query(sql);
      console.log('Database tables & plans created successfully!');
    }
  } catch (err) {
    console.error('Database init notice:', err.message);
  }
}

app.get('/api/health', async (req, res) => {
  try {
    const r = await pool.query('SELECT COUNT(*)::int AS orgs FROM organizations');
    res.json({ status: 'LIVE', company: 'Vision Software House', slogan: 'The Software Hub', organizations: r.rows[0].orgs });
  } catch (e) {
    res.status(500).json({ status: 'DB_ERROR', error: e.message });
  }
});

app.post('/api/auth/register-demo', async (req, res) => {
  const client = await pool.connect();
  try {
    const { org_id, org_name, city_address, phone, plan_code, billing_cycle, admin_username, admin_password } = req.body;
    await client.query('BEGIN');
    const expiry = new Date();
    expiry.setDate(expiry.getDate() + 14);
    const cleanOrgId = (org_id || ('ORG-' + Math.floor(1000 + Math.random() * 9000))).toUpperCase();

    await client.query(
      `INSERT INTO organizations (org_id, org_name, city_address, phone, plan_code, billing_cycle, status, expiry_date)
       VALUES ($1, $2, $3, $4, $5, $6, 'TRIAL', $7)`,
      [cleanOrgId, org_name, city_address || '', phone || '', plan_code || 'STANDARD', billing_cycle || 'MONTHLY', expiry.toISOString().slice(0, 10)]
    );

    const hash = await bcrypt.hash(admin_password || '1234', 10);
    await client.query(
      `INSERT INTO org_users (org_id, username, password_hash, full_name, role) VALUES ($1, $2, $3, $4, 'ADMIN')`,
      [cleanOrgId, (admin_username || 'admin').toLowerCase(), hash, org_name + ' Admin']
    );

    await client.query('COMMIT');
    res.json({ success: true, org_id: cleanOrgId, expiry_date: expiry.toISOString().slice(0, 10) });
  } catch (err) {
    await client.query('ROLLBACK');
    res.status(400).json({ error: err.message });
  } finally {
    client.release();
  }
});

app.post('/api/billing/submit-tid', async (req, res) => {
  try {
    const { org_id, plan_code, billing_cycle, amount_pkr, gateway, transaction_id, sender_mobile } = req.body;
    const result = await pool.query(
      `INSERT INTO subscription_payments (org_id, plan_code, billing_cycle, amount_pkr, gateway, transaction_id, sender_mobile)
       VALUES ($1, $2, $3, $4, $5, $6, $7) RETURNING *`,
      [org_id.toUpperCase(), plan_code, billing_cycle, amount_pkr, gateway, transaction_id, sender_mobile || '']
    );
    res.json({ success: true, payment: result.rows[0] });
  } catch (err) {
    res.status(400).json({ error: err.message });
  }
});

app.get('/api/super-admin/overview', async (req, res) => {
  if (req.headers['x-master-key'] !== SUPER_ADMIN_KEY) return res.status(403).json({ error: 'Invalid Master Key' });
  const orgs = await pool.query('SELECT * FROM organizations ORDER BY created_at DESC');
  const plans = await pool.query('SELECT * FROM subscription_plans ORDER BY monthly_price_pkr ASC');
  const payments = await pool.query('SELECT * FROM subscription_payments ORDER BY submitted_at DESC LIMIT 100');
  res.json({ organizations: orgs.rows, plans: plans.rows, payments: payments.rows });
});

const PORT = process.env.PORT || 4000;
initDatabase().then(() => {
  app.listen(PORT, () => console.log(`Vision Software House (The Software Hub) LIVE on port ${PORT}`));
});
