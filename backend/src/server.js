import express from 'express';
import cors from 'cors';
import helmet from 'helmet';
import multer from 'multer';
import Database from 'better-sqlite3';
import { OAuth2Client } from 'google-auth-library';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const DATA_DIR = process.env.MOSTASH_DATA_DIR || path.join(ROOT, 'data');
const RECEIPT_DIR = path.join(DATA_DIR, 'receipts');
const ARTIFACT_DIR = path.join(DATA_DIR, 'ipa-artifacts');
const MEDIA_DIR = path.join(DATA_DIR, 'product-media');
fs.mkdirSync(RECEIPT_DIR, { recursive: true });
fs.mkdirSync(ARTIFACT_DIR, { recursive: true });
fs.mkdirSync(MEDIA_DIR, { recursive: true });
const rateBuckets = new Map();
export const db = new Database(path.join(DATA_DIR, 'mostash.sqlite'));
db.pragma('foreign_keys = ON');
for (const migration of fs.readdirSync(path.join(ROOT, 'migrations')).filter((name) => name.endsWith('.sql')).sort()) {
  try {
    db.exec(fs.readFileSync(path.join(ROOT, 'migrations', migration), 'utf8'));
  } catch (error) {
    // SQLite has no ALTER TABLE ... ADD COLUMN IF NOT EXISTS. Re-running the
    // additive bank-transfer migration is safe when those columns already exist.
    if (migration !== '007_bank_transfer.sql' || !/duplicate column name/i.test(String(error?.message))) throw error;
  }
}
const now = () => new Date().toISOString();
const TERMS_VERSION = process.env.MOSTASH_TERMS_VERSION || '2026-12-01';
const PRIMARY_OWNER_EMAIL = String(process.env.MOSTASH_PRIMARY_OWNER_EMAIL || '').trim().toLowerCase();
const PRIMARY_OWNER_PASSWORD = process.env.MOSTASH_PRIMARY_OWNER_PASSWORD || '';
const id = (prefix) => `${prefix}_${crypto.randomUUID()}`;
const hash = (value) => crypto.createHash('sha256').update(value).digest('hex');
function requestHash(req, header) { return hash(String(req.get(header) || req.ip || '')); }
function acceptTerms(userId, req) {
  db.prepare('INSERT INTO terms_acceptances (id,user_id,terms_version,accepted_at,ip_hash,user_agent_hash) VALUES (?,?,?,?,?,?)').run(id('terms'), userId, TERMS_VERSION, now(), requestHash(req, 'x-forwarded-for'), requestHash(req, 'user-agent'));
}
function auditLogin(req, userId, identifier, method, outcome) {
  db.prepare('INSERT INTO login_audit (user_id,identifier,method,outcome,ip_hash,user_agent_hash,created_at) VALUES (?,?,?,?,?,?,?)').run(userId || null, String(identifier || '').slice(0, 200), method, outcome, requestHash(req, 'x-forwarded-for'), requestHash(req, 'user-agent'), now());
}
function passwordHash(password, salt = crypto.randomBytes(16).toString('hex')) {
  return `${salt}:${crypto.scryptSync(password, salt, 64).toString('hex')}`;
}
function passwordMatches(password, encoded) {
  const [salt, digest] = String(encoded || '').split(':');
  if (!salt || !digest) return false;
  const actual = crypto.scryptSync(password, salt, 64).toString('hex');
  return crypto.timingSafeEqual(Buffer.from(actual, 'hex'), Buffer.from(digest, 'hex'));
}
function ensurePrimaryOwner() {
  if (!PRIMARY_OWNER_EMAIL && !PRIMARY_OWNER_PASSWORD) return;
  if (!PRIMARY_OWNER_EMAIL || PRIMARY_OWNER_PASSWORD.length < 8 || !/^\S+@\S+\.\S+$/.test(PRIMARY_OWNER_EMAIL)) {
    throw new Error('MOSTASH_PRIMARY_OWNER_EMAIL and MOSTASH_PRIMARY_OWNER_PASSWORD must both be valid when configuring the primary owner');
  }
  const timestamp = now();
  const user = db.prepare('SELECT * FROM users WHERE email=?').get(PRIMARY_OWNER_EMAIL);
  if (!user) {
    const userId = id('usr');
    db.prepare('INSERT INTO users (id,google_sub,email,name,role,created_at,updated_at) VALUES (?,?,?,?,?,?,?)')
      .run(userId, `local:${PRIMARY_OWNER_EMAIL}`, PRIMARY_OWNER_EMAIL, 'MOSTASH Royal Admin', 'owner', timestamp, timestamp);
    db.prepare('INSERT INTO local_credentials (user_id,password_hash,created_at,updated_at) VALUES (?,?,?,?)')
      .run(userId, passwordHash(PRIMARY_OWNER_PASSWORD), timestamp, timestamp);
    return;
  }
  if (user.role !== 'owner') db.prepare('UPDATE users SET role=?,updated_at=? WHERE id=?').run('owner', timestamp, user.id);
  const credential = db.prepare('SELECT user_id FROM local_credentials WHERE user_id=?').get(user.id);
  if (!credential) db.prepare('INSERT INTO local_credentials (user_id,password_hash,created_at,updated_at) VALUES (?,?,?,?)').run(user.id, passwordHash(PRIMARY_OWNER_PASSWORD), timestamp, timestamp);
}
ensurePrimaryOwner();
function issueSession(userId) {
  const token = crypto.randomBytes(32).toString('base64url');
  db.prepare('INSERT INTO sessions (id,user_id,token_hash,expires_at,created_at) VALUES (?,?,?,?,?)').run(id('ses'), userId, hash(token), new Date(Date.now() + 7 * 86400000).toISOString(), now());
  return token;
}
const google = new OAuth2Client(process.env.GOOGLE_CLIENT_ID);
const upload = multer({ storage: multer.memoryStorage(), limits: { fileSize: 5 * 1024 * 1024 }, fileFilter: (_, file, cb) => cb(null, ['image/png', 'image/jpeg', 'application/pdf'].includes(file.mimetype)) });
const ipaUpload = multer({
  storage: multer.diskStorage({
    destination: ARTIFACT_DIR,
    filename: (_, file, cb) => cb(null, `${crypto.randomUUID()}.ipa`),
  }),
  limits: { fileSize: 250 * 1024 * 1024 },
  fileFilter: (_, file, cb) => cb(null, path.extname(file.originalname).toLowerCase() === '.ipa'),
});
const mediaUpload = multer({
  storage: multer.diskStorage({
    destination: MEDIA_DIR,
    filename: (_, file, cb) => cb(null, `${crypto.randomUUID()}${path.extname(file.originalname).toLowerCase()}`),
  }),
  limits: { fileSize: 500 * 1024 * 1024 },
  fileFilter: (_, file, cb) => cb(null, /^(image|video)\//.test(file.mimetype) || ['application/pdf', 'application/zip', 'text/plain', 'text/csv'].includes(file.mimetype)),
});

function audit(actor, action, type, entity, metadata = {}) {
  db.prepare('INSERT INTO audit_logs (actor_user_id,action,entity_type,entity_id,metadata_json,created_at) VALUES (?,?,?,?,?,?)')
    .run(actor.id, action, type, entity, JSON.stringify(metadata), now());
}
function notify(userId, message) {
  db.prepare('INSERT INTO notifications (id,user_id,message,created_at) VALUES (?,?,?,?)').run(id('ntf'), userId, message, now());
}
function auth(req, res, next) {
  const raw = req.get('authorization')?.replace(/^Bearer\s+/i, '');
  if (!raw) return res.status(401).json({ error: 'authentication_required' });
  const row = db.prepare(`SELECT u.* FROM sessions s JOIN users u ON u.id=s.user_id WHERE s.token_hash=? AND s.expires_at>?`).get(hash(raw), now());
  if (!row) return res.status(401).json({ error: 'invalid_or_expired_session' });
  const access = db.prepare('SELECT blocked,blocked_reason FROM user_access WHERE user_id=?').get(row.id);
  if (access?.blocked) return res.status(403).json({ error: 'account_blocked', reason: access.blocked_reason });
  req.user = row; next();
}
function owner(req, res, next) { if (req.user?.role !== 'owner') return res.status(403).json({ error: 'owner_only' }); next(); }
function rateLimit(limit = 120, windowMs = 60000) {
  return (req, res, next) => {
    const key = `${req.ip}:${req.path}`;
    const current = rateBuckets.get(key) || { count: 0, reset: Date.now() + windowMs };
    if (Date.now() > current.reset) { current.count = 0; current.reset = Date.now() + windowMs; }
    current.count += 1; rateBuckets.set(key, current);
    if (current.count > limit) return res.status(429).json({ error: 'rate_limit_exceeded', retryAfterSeconds: Math.ceil((current.reset - Date.now()) / 1000) });
    next();
  };
}
function publicProduct(row) { return { ...row, published: Boolean(row.published), offer: Boolean(row.offer) }; }
function artifactView(row) { return row ? { id: row.id, original_name: row.original_name, size_bytes: row.size_bytes, sha256: row.sha256, bundle_id: row.bundle_id, version: row.version, signing_status: row.signing_status, created_at: row.created_at, updated_at: row.updated_at } : null; }
function mediaView(row) { return row ? { id: row.id, product_id: row.product_id, media_type: row.media_type, original_name: row.original_name, mime_type: row.mime_type, size_bytes: row.size_bytes, sha256: row.sha256, created_at: row.created_at } : null; }
function transferSettings() {
  return db.prepare('SELECT bank_name,account_holder,iban,updated_at FROM bank_transfer_settings WHERE id=1').get() || { bank_name: '', account_holder: '', iban: '', updated_at: null };
}
function sendRangedFile(req, res, filePath, mimeType, downloadName = '') {
  const stat = fs.statSync(filePath);
  const range = req.headers.range;
  res.setHeader('Accept-Ranges', 'bytes');
  res.setHeader('Cache-Control', 'private, max-age=60');
  res.type(mimeType || 'application/octet-stream');
  if (!range) {
    res.setHeader('Content-Length', stat.size);
    if (downloadName) res.setHeader('Content-Disposition', `attachment; filename="${downloadName.replace(/"/g, '')}"`);
    return fs.createReadStream(filePath).pipe(res);
  }
  const match = /^bytes=(\d*)-(\d*)$/.exec(range);
  if (!match) return res.status(416).set('Content-Range', `bytes */${stat.size}`).end();
  const start = match[1] ? Number(match[1]) : Math.max(0, stat.size - Number(match[2] || 0));
  const end = match[2] ? Number(match[2]) : stat.size - 1;
  if (!Number.isSafeInteger(start) || !Number.isSafeInteger(end) || start < 0 || end < start || end >= stat.size) return res.status(416).set('Content-Range', `bytes */${stat.size}`).end();
  res.status(206).set({ 'Content-Range': `bytes ${start}-${end}/${stat.size}`, 'Content-Length': end - start + 1 });
  if (downloadName) res.setHeader('Content-Disposition', `attachment; filename="${downloadName.replace(/"/g, '')}"`);
  return fs.createReadStream(filePath, { start, end }).pipe(res);
}

export const app = express();
app.use(helmet());
app.use(cors({ origin: process.env.CORS_ORIGIN?.split(',') || false }));
app.use(express.json({ limit: '1mb' }));
app.use('/api/auth', rateLimit(30, 60000));
app.get('/health', (_, res) => res.json({ ok: true, database: 'sqlite', time: now() }));
app.get('/api/device-profile', (_, res) => {
  const profile = path.resolve(ROOT, '..', 'MOSTASH_DEVICE_PROFILE.mobileconfig');
  if (!fs.existsSync(profile)) return res.sendStatus(404);
  res.type('application/x-apple-aspen-config').sendFile(profile);
});

app.post('/api/auth/google', async (req, res) => {
  if (!process.env.GOOGLE_CLIENT_ID) return res.status(503).json({ error: 'google_oauth_not_configured' });
  try {
    const ticket = await google.verifyIdToken({ idToken: req.body?.idToken, audience: process.env.GOOGLE_CLIENT_ID });
    const payload = ticket.getPayload();
    if (!payload?.sub || !payload.email || payload.email_verified !== true) return res.status(401).json({ error: 'google_identity_not_verified' });
    const timestamp = now();
    const existing = db.prepare('SELECT * FROM users WHERE google_sub=?').get(payload.sub);
    const user = existing || { id: id('usr'), google_sub: payload.sub, email: payload.email, name: payload.name || payload.email };
    db.prepare(`INSERT INTO users (id,google_sub,email,name,role,created_at,updated_at) VALUES (?,?,?,?,?,?,?) ON CONFLICT(google_sub) DO UPDATE SET email=excluded.email,name=excluded.name,updated_at=excluded.updated_at`)
      .run(user.id, user.google_sub, user.email, user.name, existing?.role || 'customer', existing?.created_at || timestamp, timestamp);
    const token = crypto.randomBytes(32).toString('base64url');
    db.prepare('INSERT INTO sessions (id,user_id,token_hash,expires_at,created_at) VALUES (?,?,?,?,?)')
      .run(id('ses'), user.id, hash(token), new Date(Date.now() + 7 * 86400000).toISOString(), timestamp);
    res.json({ token, user: db.prepare('SELECT id,email,name,role,created_at FROM users WHERE id=?').get(user.id) });
  } catch { res.status(401).json({ error: 'invalid_google_token' }); }
});
app.post('/api/auth/register', (req, res) => {
  const email = String(req.body?.email || '').trim().toLowerCase();
  const password = String(req.body?.password || '');
  const name = String(req.body?.name || email.split('@')[0] || '').trim();
  if (req.body?.termsAccepted !== true) return res.status(400).json({ error: 'terms_acceptance_required', termsVersion: TERMS_VERSION });
  if (!/^\S+@\S+\.\S+$/.test(email) || password.length < 8 || !name) return res.status(400).json({ error: 'valid_name_email_and_password_required' });
  if (db.prepare('SELECT id FROM users WHERE email=?').get(email)) return res.status(409).json({ error: 'email_already_registered' });
  const userId = id('usr'); const timestamp = now();
  db.prepare('INSERT INTO users (id,google_sub,email,name,role,created_at,updated_at) VALUES (?,?,?,?,?,?,?)').run(userId, `local:${email}`, email, name.slice(0, 120), 'customer', timestamp, timestamp);
  db.prepare('INSERT INTO local_credentials (user_id,password_hash,created_at,updated_at) VALUES (?,?,?,?)').run(userId, passwordHash(password), timestamp, timestamp);
  acceptTerms(userId, req); auditLogin(req, userId, email, 'local_password', 'success');
  res.status(201).json({ token: issueSession(userId), user: db.prepare('SELECT id,email,name,role,created_at FROM users WHERE id=?').get(userId), termsVersion: TERMS_VERSION });
});
app.post('/api/auth/login', (req, res) => {
  const email = String(req.body?.email || '').trim().toLowerCase();
  const password = String(req.body?.password || '');
  if (req.body?.termsAccepted !== true) return res.status(400).json({ error: 'terms_acceptance_required', termsVersion: TERMS_VERSION });
  const user = db.prepare('SELECT u.*,c.password_hash FROM users u JOIN local_credentials c ON c.user_id=u.id WHERE u.email=?').get(email);
  if (!user || !passwordMatches(password, user.password_hash)) { auditLogin(req, null, email, 'local_password', 'failure'); return res.status(401).json({ error: 'invalid_email_or_password' }); }
  acceptTerms(user.id, req); auditLogin(req, user.id, email, 'local_password', 'success');
  res.json({ token: issueSession(user.id), user: { id: user.id, email: user.email, name: user.name, role: user.role, created_at: user.created_at }, termsVersion: TERMS_VERSION });
});
app.post('/api/auth/logout', auth, (req, res) => { const raw = req.get('authorization').replace(/^Bearer\s+/i, ''); db.prepare('DELETE FROM sessions WHERE token_hash=?').run(hash(raw)); auditLogin(req, req.user.id, req.user.email, 'session', 'logout'); res.status(204).end(); });
app.get('/api/me', auth, (req, res) => res.json({ user: req.user }));
app.get('/api/products', (req, res) => {
  const rows = db.prepare(`SELECT p.*, c.name category, a.id ipa_artifact_id, a.signing_status ipa_signing_status, a.bundle_id ipa_bundle_id, a.version ipa_version FROM products p LEFT JOIN categories c ON c.id=p.category_id LEFT JOIN product_artifacts a ON a.product_id=p.id WHERE p.published=1 AND (c.published IS NULL OR c.published=1) ORDER BY p.created_at DESC`).all();
  res.json({ products: rows.map(publicProduct) });
});
app.get('/api/categories', (_, res) => res.json({ categories: db.prepare('SELECT * FROM categories WHERE published=1 ORDER BY name').all() }));
app.get('/api/payment-info', (_, res) => res.json({ paymentMethod: 'bank_transfer', bank: transferSettings() }));
app.get('/api/carousel', (_, res) => res.json({ slides: db.prepare(`SELECT id,title,subtitle,image_path,link_product_id,sort_order FROM carousel_slides WHERE published=1 ORDER BY sort_order,id`).all() }));
app.get('/api/products/:id/reviews', (req, res) => {
  const reviews = db.prepare(`SELECT r.id,r.product_id,r.rating,r.review,r.created_at,u.name author_name
    FROM product_reviews r JOIN users u ON u.id=r.user_id
    WHERE r.product_id=? AND r.status='published' ORDER BY r.created_at DESC`).all(req.params.id);
  const summary = db.prepare(`SELECT COUNT(*) count,COALESCE(AVG(rating),0) average FROM product_reviews WHERE product_id=? AND status='published'`).get(req.params.id);
  res.json({ reviews, summary: { count: summary.count, average: Number(summary.average) } });
});
app.post('/api/products/:id/reviews', auth, (req, res) => {
  const product = db.prepare('SELECT id FROM products WHERE id=? AND published=1').get(req.params.id);
  const rating = Number(req.body?.rating);
  const review = String(req.body?.review || '').trim();
  if (!product || !Number.isInteger(rating) || rating < 1 || rating > 5 || review.length > 2000) return res.status(400).json({ error: 'valid_product_rating_and_review_required' });
  if (!canReceiveProduct(req.user, product.id)) return res.status(403).json({ error: 'purchase_required_to_review' });
  const timestamp = now();
  db.prepare(`INSERT INTO product_reviews (id,product_id,user_id,rating,review,status,created_at,updated_at) VALUES (?,?,?,?,?,?,?,?)
    ON CONFLICT(product_id,user_id) DO UPDATE SET rating=excluded.rating,review=excluded.review,status='published',updated_at=excluded.updated_at`)
    .run(id('rev'), product.id, req.user.id, rating, review, 'published', timestamp, timestamp);
  audit(req.user, 'product.review.upsert', 'product', product.id, { rating });
  res.status(201).json({ ok: true });
});
app.get('/api/products/:id/media', (req, res) => res.json({ media: db.prepare('SELECT id,product_id,media_type,original_name,mime_type,size_bytes,sha256,created_at FROM product_media WHERE product_id=? ORDER BY created_at').all(req.params.id) }));
app.get('/api/products/:id/media/:mediaId', (req, res) => {
  const media = db.prepare('SELECT m.*,p.published FROM product_media m JOIN products p ON p.id=m.product_id WHERE m.id=? AND m.product_id=?').get(req.params.mediaId, req.params.id);
  if (!media || !media.published || !fs.existsSync(media.storage_path)) return res.sendStatus(404);
  return sendRangedFile(req, res, media.storage_path, media.mime_type, media.media_type === 'video' ? '' : media.original_name);
});
function canReceiveProduct(user, productId) {
  return user.role === 'owner' || Boolean(db.prepare(`SELECT 1 FROM orders o
    JOIN order_items oi ON oi.order_id=o.id
    WHERE o.user_id=? AND oi.product_id=? AND o.status IN ('accepted','completed')
    LIMIT 1`).get(user.id, productId));
}
app.get('/api/products/:id/ipa', auth, (req, res) => {
  const artifact = db.prepare('SELECT a.*,p.published FROM product_artifacts a JOIN products p ON p.id=a.product_id WHERE a.product_id=?').get(req.params.id);
  if (!artifact || (!artifact.published && req.user.role !== 'owner') || !canReceiveProduct(req.user, req.params.id) || !fs.existsSync(artifact.storage_path)) return res.sendStatus(404);
  return sendRangedFile(req, res, artifact.storage_path, 'application/octet-stream', artifact.original_name);
});
app.get('/api/products/:id/ipa/meta', auth, (req, res) => {
  const artifact = db.prepare('SELECT a.*,p.published FROM product_artifacts a JOIN products p ON p.id=a.product_id WHERE a.product_id=?').get(req.params.id);
  if (!artifact || (!artifact.published && req.user.role !== 'owner') || !canReceiveProduct(req.user, req.params.id)) return res.sendStatus(404);
  res.json({ artifact: artifactView(artifact) });
});
app.get('/api/devices', auth, (req, res) => {
  const devices = db.prepare('SELECT id,display_name,platform,profile_identifier,status,consented_at,self_reported_at,verified_at,unlinked_at,created_at,updated_at FROM customer_devices WHERE user_id=? ORDER BY created_at DESC').all(req.user.id);
  res.json({ devices });
});
app.post('/api/devices', auth, (req, res) => {
  const displayName = String(req.body?.displayName || '').trim();
  if (!displayName || req.body?.consent !== true) return res.status(400).json({ error: 'display_name_and_explicit_consent_required' });
  const timestamp = now();
  const deviceId = id('dev');
  db.prepare('INSERT INTO customer_devices (id,user_id,display_name,platform,profile_identifier,status,consented_at,created_at,updated_at) VALUES (?,?,?,?,?,?,?,?,?)')
    .run(deviceId, req.user.id, displayName.slice(0, 80), 'iOS', 'com.mostash.royal.device-profile', 'awaiting_verification', timestamp, timestamp, timestamp);
  res.status(201).json({ device: db.prepare('SELECT id,display_name,platform,profile_identifier,status,consented_at,created_at,updated_at FROM customer_devices WHERE id=?').get(deviceId), verification: 'A regular configuration profile cannot prove installation. Status remains awaiting_verification until a supported attestation is implemented.' });
});
app.post('/api/devices/:id/self-report', auth, (req, res) => {
  const device = db.prepare('SELECT * FROM customer_devices WHERE id=? AND user_id=?').get(req.params.id, req.user.id);
  if (!device || device.status === 'unlinked') return res.sendStatus(404);
  const timestamp = now();
  db.prepare("UPDATE customer_devices SET status='self_reported',self_reported_at=?,updated_at=? WHERE id=?").run(timestamp, timestamp, device.id);
  res.json({ device: db.prepare('SELECT id,display_name,platform,profile_identifier,status,consented_at,self_reported_at,verified_at,created_at,updated_at FROM customer_devices WHERE id=?').get(device.id), verified: false });
});
app.delete('/api/devices/:id', auth, (req, res) => {
  const device = db.prepare('SELECT id FROM customer_devices WHERE id=? AND user_id=?').get(req.params.id, req.user.id);
  if (!device) return res.sendStatus(404);
  const timestamp = now();
  db.prepare("UPDATE customer_devices SET status='unlinked',unlinked_at=?,updated_at=? WHERE id=?").run(timestamp, timestamp, device.id);
  res.status(204).end();
});

app.post('/api/orders', auth, (req, res) => {
  const items = Array.isArray(req.body?.items) ? req.body.items : [];
  const paymentMethod = String(req.body?.paymentMethod || '');
  const transferName = String(req.body?.transferName || '').trim();
  const bankReference = String(req.body?.bankReference || '').trim();
  if (!items.length || !paymentMethod) return res.status(400).json({ error: 'items_and_payment_method_required' });
  if (paymentMethod === 'bank_transfer' && (!transferName || !bankReference)) return res.status(400).json({ error: 'transfer_name_and_bank_reference_required' });
  try {
    const create = db.transaction(() => {
      let total = 0; const snapshots = [];
      for (const item of items) {
        const product = db.prepare('SELECT * FROM products WHERE id=? AND published=1').get(item.productId);
        const quantity = Number(item.quantity);
        if (!product || !Number.isInteger(quantity) || quantity < 1 || quantity > product.stock) throw new Error('product_unavailable');
        total += product.price * quantity; snapshots.push({ product, quantity });
      }
      const orderId = id('ord');
      db.prepare('INSERT INTO orders (id,user_id,payment_method,total,transfer_name,bank_reference,created_at,updated_at) VALUES (?,?,?,?,?,?,?,?)').run(orderId, req.user.id, paymentMethod, total, transferName, bankReference, now(), now());
      const addItem = db.prepare('INSERT INTO order_items (order_id,product_id,name_snapshot,description_snapshot,price_snapshot,quantity) VALUES (?,?,?,?,?,?)');
      const reduce = db.prepare('UPDATE products SET stock=stock-?,updated_at=? WHERE id=?');
      for (const x of snapshots) { addItem.run(orderId, x.product.id, x.product.name, x.product.description, x.product.price, x.quantity); reduce.run(x.quantity, now(), x.product.id); }
      notify(req.user.id, `تم إنشاء الطلب ${orderId} بانتظار الدفع`);
      audit(req.user, 'order.create', 'order', orderId, { total });
      return orderId;
    });
    const orderId = create();
    res.status(201).json({ order: getOrder(orderId, req.user.id) });
  } catch (e) { res.status(409).json({ error: e.message === 'product_unavailable' ? e.message : 'order_creation_failed' }); }
});
function getOrder(orderId, userId) {
  const order = db.prepare('SELECT * FROM orders WHERE id=? AND user_id=?').get(orderId, userId);
  if (!order) return null; order.items = db.prepare('SELECT * FROM order_items WHERE order_id=?').all(orderId); order.receipt = db.prepare('SELECT id,media_type,size_bytes,created_at FROM payment_receipts WHERE order_id=?').get(orderId) || null; return order;
}
app.get('/api/orders', auth, (req, res) => res.json({ orders: db.prepare('SELECT * FROM orders WHERE user_id=? ORDER BY created_at DESC').all(req.user.id).map(o => ({ ...o, items: db.prepare('SELECT * FROM order_items WHERE order_id=?').all(o.id) })) }));
app.get('/api/orders/:id', auth, (req, res) => { const order = req.user.role === 'owner' ? db.prepare('SELECT * FROM orders WHERE id=?').get(req.params.id) : db.prepare('SELECT * FROM orders WHERE id=? AND user_id=?').get(req.params.id, req.user.id); if (!order) return res.sendStatus(404); order.items = db.prepare('SELECT * FROM order_items WHERE order_id=?').all(order.id); res.json({ order }); });
app.get('/api/orders/:id/delivery', auth, (req, res) => {
  const order = req.user.role === 'owner'
    ? db.prepare('SELECT * FROM orders WHERE id=?').get(req.params.id)
    : db.prepare('SELECT * FROM orders WHERE id=? AND user_id=?').get(req.params.id, req.user.id);
  if (!order) return res.sendStatus(404);
  if (!['accepted', 'completed'].includes(order.status)) return res.status(409).json({ error: 'order_not_accepted_for_delivery' });
  const codes = db.prepare(`SELECT id,product_id,code,redeemed_at FROM product_codes
    WHERE order_id=? AND redeemed_by=? ORDER BY redeemed_at`).all(order.id, order.user_id);
  res.json({ orderId: order.id, status: order.status, codes });
});
app.post('/api/orders/:id/receipt', auth, upload.single('receipt'), (req, res) => {
  const order = db.prepare('SELECT * FROM orders WHERE id=? AND user_id=?').get(req.params.id, req.user.id);
  if (!order || !req.file) return res.status(400).json({ error: 'order_and_receipt_required' });
  const receiptId = id('rcp'); const filename = `${receiptId}${path.extname(req.file.originalname).toLowerCase()}`; const target = path.join(RECEIPT_DIR, filename); fs.writeFileSync(target, req.file.buffer);
  db.prepare('INSERT OR REPLACE INTO payment_receipts (id,order_id,storage_path,media_type,size_bytes,sha256,created_at) VALUES (?,?,?,?,?,?,?)').run(receiptId, order.id, target, req.file.mimetype, req.file.size, hash(req.file.buffer.toString('base64')), now());
  db.prepare('UPDATE orders SET status=?,updated_at=? WHERE id=?').run('under_review', now(), order.id); notify(req.user.id, `تم رفع إيصال الطلب ${order.id} وهو قيد المراجعة`); audit(req.user, 'receipt.upload', 'order', order.id, { size: req.file.size, type: req.file.mimetype }); res.status(201).json({ ok: true, status: 'under_review' });
});

app.get('/api/complaints', auth, (req, res) => {
  res.json({ complaints: db.prepare('SELECT id,title,content,image_type,status,owner_reply,created_at,updated_at FROM complaints WHERE user_id=? ORDER BY created_at DESC').all(req.user.id) });
});
app.post('/api/complaints', auth, upload.single('image'), (req, res) => {
  const title = String(req.body?.title || '').trim();
  const content = String(req.body?.content || '').trim();
  if (!title || !content) return res.status(400).json({ error: 'title_and_content_required' });
  const complaintId = id('cmp');
  let imagePath = '';
  let imageType = '';
  if (req.file) {
    imagePath = path.join(RECEIPT_DIR, `${complaintId}${path.extname(req.file.originalname).toLowerCase()}`);
    fs.writeFileSync(imagePath, req.file.buffer);
    imageType = req.file.mimetype;
  }
  const timestamp = now();
  db.prepare('INSERT INTO complaints (id,user_id,title,content,image_path,image_type,status,owner_reply,created_at,updated_at) VALUES (?,?,?,?,?,?,?,?,?,?)')
    .run(complaintId, req.user.id, title.slice(0, 200), content.slice(0, 5000), imagePath, imageType, 'open', '', timestamp, timestamp);
  notify(req.user.id, `تم استلام الشكوى ${complaintId}`);
  res.status(201).json({ complaint: db.prepare('SELECT id,title,content,image_type,status,owner_reply,created_at,updated_at FROM complaints WHERE id=?').get(complaintId) });
});
app.get('/api/complaints/:id', auth, (req, res) => {
  const complaint = req.user.role === 'owner'
    ? db.prepare('SELECT c.*,u.email,u.name FROM complaints c JOIN users u ON u.id=c.user_id WHERE c.id=?').get(req.params.id)
    : db.prepare('SELECT id,title,content,image_type,status,owner_reply,created_at,updated_at FROM complaints WHERE id=? AND user_id=?').get(req.params.id, req.user.id);
  if (!complaint) return res.sendStatus(404);
  res.json({ complaint });
});

app.use('/api/owner', auth, owner);
app.get('/api/owner/stats', (req, res) => {
  const sales = db.prepare("SELECT COALESCE(SUM(total),0) total,COUNT(*) count FROM orders WHERE status IN ('accepted','completed')").get();
  const customers = db.prepare("SELECT COUNT(*) count FROM users WHERE role='customer'").get();
  const pending = db.prepare("SELECT COUNT(*) count FROM orders WHERE status IN ('pending_payment','under_review')").get();
  const products = db.prepare('SELECT COUNT(*) count FROM products').get();
  const byStatus = db.prepare('SELECT status,COUNT(*) count FROM orders GROUP BY status').all();
  res.json({ sales: { total: Number(sales.total), orders: sales.count }, customers: customers.count, pendingOrders: pending.count, products: products.count, ordersByStatus: byStatus });
});
app.get('/api/owner/login-audit', (req, res) => res.json({ entries: db.prepare(`SELECT l.id,l.user_id,l.identifier,l.method,l.outcome,l.created_at,u.name,u.email FROM login_audit l LEFT JOIN users u ON u.id=l.user_id ORDER BY l.created_at DESC LIMIT 500`).all() }));
app.get('/api/owner/carousel', (req, res) => res.json({ slides: db.prepare('SELECT * FROM carousel_slides ORDER BY sort_order,id').all() }));
app.post('/api/owner/carousel', (req, res) => {
  const b = req.body || {}; const imagePath = String(b.imagePath || '').trim();
  if (!imagePath) return res.status(400).json({ error: 'image_path_required' });
  const slideId = id('slide'); const timestamp = now();
  db.prepare('INSERT INTO carousel_slides (id,title,subtitle,image_path,link_product_id,sort_order,published,created_at,updated_at) VALUES (?,?,?,?,?,?,?,?,?)').run(slideId, String(b.title || '').slice(0, 200), String(b.subtitle || '').slice(0, 500), imagePath, b.linkProductId || null, Number.isInteger(b.sortOrder) ? b.sortOrder : 0, b.published === false ? 0 : 1, timestamp, timestamp);
  audit(req.user, 'carousel.create', 'carousel_slide', slideId); res.status(201).json({ slide: db.prepare('SELECT * FROM carousel_slides WHERE id=?').get(slideId) });
});
app.patch('/api/owner/carousel/:id', (req, res) => {
  const existing = db.prepare('SELECT * FROM carousel_slides WHERE id=?').get(req.params.id); if (!existing) return res.sendStatus(404); const b = req.body || {};
  db.prepare('UPDATE carousel_slides SET title=?,subtitle=?,image_path=?,link_product_id=?,sort_order=?,published=?,updated_at=? WHERE id=?').run(String(b.title ?? existing.title), String(b.subtitle ?? existing.subtitle), String(b.imagePath ?? existing.image_path), b.linkProductId === undefined ? existing.link_product_id : (b.linkProductId || null), Number.isInteger(b.sortOrder) ? b.sortOrder : existing.sort_order, b.published === undefined ? existing.published : (b.published ? 1 : 0), now(), existing.id);
  audit(req.user, 'carousel.update', 'carousel_slide', existing.id); res.json({ slide: db.prepare('SELECT * FROM carousel_slides WHERE id=?').get(existing.id) });
});
app.delete('/api/owner/carousel/:id', (req, res) => { const existing = db.prepare('SELECT id FROM carousel_slides WHERE id=?').get(req.params.id); if (!existing) return res.sendStatus(404); db.prepare('DELETE FROM carousel_slides WHERE id=?').run(existing.id); audit(req.user, 'carousel.delete', 'carousel_slide', existing.id); res.status(204).end(); });
app.get('/api/owner/orders', (req, res) => res.json({ orders: db.prepare(`SELECT o.*,u.email,u.name FROM orders o JOIN users u ON u.id=o.user_id ORDER BY o.created_at DESC`).all() }));
app.get('/api/owner/payment-info', (req, res) => res.json({ bank: transferSettings() }));
app.patch('/api/owner/payment-info', (req, res) => {
  const bankName = String(req.body?.bankName || '').trim();
  const accountHolder = String(req.body?.accountHolder || '').trim();
  const iban = String(req.body?.iban || '').replace(/\s+/g, ' ').trim();
  if (!bankName || !accountHolder || !/^([A-Z]{2}\d{2}[A-Z0-9 ]{10,34})$/.test(iban)) return res.status(400).json({ error: 'valid_bank_name_account_holder_and_iban_required' });
  db.prepare('UPDATE bank_transfer_settings SET bank_name=?,account_holder=?,iban=?,updated_at=? WHERE id=1').run(bankName.slice(0, 120), accountHolder.slice(0, 160), iban.slice(0, 64), now());
  audit(req.user, 'payment.settings.update', 'bank_transfer_settings', '1');
  res.json({ bank: transferSettings() });
});
app.patch('/api/owner/orders/:id/status', (req, res) => {
  const allowed = ['under_review','accepted','rejected','completed']; const { status, reason = '' } = req.body || {}; if (!allowed.includes(status)) return res.status(400).json({ error: 'invalid_status' });
  const order = db.prepare('SELECT * FROM orders WHERE id=?').get(req.params.id); if (!order) return res.sendStatus(404);
  if (order.status === status && order.rejection_reason === reason) return res.json({ ok: true, unchanged: true });
  db.prepare('UPDATE orders SET status=?,rejection_reason=?,updated_at=? WHERE id=?').run(status, reason, now(), order.id); notify(order.user_id, `تحديث الطلب ${order.id}: ${status}${reason ? ` — ${reason}` : ''}`); audit(req.user, 'order.status.update', 'order', order.id, { status, reason }); res.json({ ok: true, unchanged: false });
});
app.get('/api/owner/receipts/:orderId', (req, res) => { const receipt = db.prepare('SELECT * FROM payment_receipts WHERE order_id=?').get(req.params.orderId); if (!receipt || !fs.existsSync(receipt.storage_path)) return res.sendStatus(404); audit(req.user, 'receipt.view', 'order', req.params.orderId); res.type(receipt.media_type).sendFile(path.resolve(receipt.storage_path)); });
app.post('/api/owner/products', (req, res) => { const b=req.body||{}; if (!b.name || !Number.isFinite(Number(b.price))) return res.status(400).json({error:'name_and_price_required'}); const productId=id('prd'); db.prepare('INSERT INTO products (id,name,description,price,category_id,stock,published,offer,created_at,updated_at) VALUES (?,?,?,?,?,?,?,?,?,?)').run(productId,b.name,b.description||'',Number(b.price),b.categoryId||null,Number(b.stock||0),b.published?1:0,b.offer?1:0,now(),now()); audit(req.user,'product.create','product',productId); res.status(201).json({ product: db.prepare('SELECT * FROM products WHERE id=?').get(productId) }); });
app.patch('/api/owner/products/:id', (req, res) => { const b=req.body||{}; const existing=db.prepare('SELECT * FROM products WHERE id=?').get(req.params.id); if(!existing)return res.sendStatus(404); db.prepare('UPDATE products SET name=?,description=?,price=?,category_id=?,stock=?,published=?,offer=?,updated_at=? WHERE id=?').run(b.name??existing.name,b.description??existing.description,Number(b.price??existing.price),b.categoryId??existing.category_id,Number(b.stock??existing.stock),b.published===undefined?existing.published:(b.published?1:0),b.offer===undefined?existing.offer:(b.offer?1:0),now(),existing.id); audit(req.user,'product.update','product',existing.id); res.json({ok:true}); });
app.delete('/api/owner/products/:id', (req,res)=>{const p=db.prepare('SELECT id FROM products WHERE id=?').get(req.params.id);if(!p)return res.sendStatus(404);db.prepare('DELETE FROM products WHERE id=?').run(p.id);audit(req.user,'product.delete','product',p.id);res.status(204).end();});
app.post('/api/owner/products/:id/ipa', ipaUpload.single('ipa'), (req, res) => {
  const product = db.prepare('SELECT id FROM products WHERE id=?').get(req.params.id);
  if (!product || !req.file) return res.status(400).json({ error: 'product_and_ipa_required' });
  const timestamp = now();
  const bytes = fs.readFileSync(req.file.path);
  const artifactId = id('ipa');
  const body = req.body || {};
  db.prepare('INSERT OR REPLACE INTO product_artifacts (id,product_id,original_name,storage_path,media_type,size_bytes,sha256,bundle_id,version,signing_status,created_at,updated_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)')
    .run(artifactId, product.id, path.basename(req.file.originalname), req.file.path, req.file.mimetype || 'application/octet-stream', req.file.size, hash(bytes), String(body.bundleId || '').slice(0, 200), String(body.version || '').slice(0, 80), 'unsigned', timestamp, timestamp);
  audit(req.user, 'product.ipa.upload', 'product', product.id, { artifactId, size: req.file.size });
  res.status(201).json({ artifact: artifactView(db.prepare('SELECT * FROM product_artifacts WHERE product_id=?').get(product.id)) });
});
app.post('/api/owner/products/:id/media', mediaUpload.single('media'), (req, res) => {
  const product = db.prepare('SELECT id FROM products WHERE id=?').get(req.params.id);
  if (!product || !req.file) return res.status(400).json({ error: 'product_and_media_required' });
  const type = req.file.mimetype.startsWith('image/') ? 'image' : req.file.mimetype.startsWith('video/') ? 'video' : 'file';
  const bytes = fs.readFileSync(req.file.path); const timestamp = now(); const mediaId = id('med');
  db.prepare('INSERT INTO product_media (id,product_id,media_type,original_name,storage_path,mime_type,size_bytes,sha256,created_at,updated_at) VALUES (?,?,?,?,?,?,?,?,?,?)').run(mediaId, product.id, type, path.basename(req.file.originalname), req.file.path, req.file.mimetype || 'application/octet-stream', req.file.size, hash(bytes), timestamp, timestamp);
  audit(req.user, 'product.media.upload', 'product', product.id, { mediaId, type, size: req.file.size });
  res.status(201).json({ media: mediaView(db.prepare('SELECT * FROM product_media WHERE id=?').get(mediaId)) });
});
app.post('/api/owner/media/:id/thumbnail', upload.single('thumbnail'), (req, res) => {
  const media = db.prepare('SELECT * FROM product_media WHERE id=?').get(req.params.id);
  if (!media || media.media_type !== 'video' || !req.file || !req.file.mimetype.startsWith('image/')) return res.status(400).json({ error: 'video_media_and_image_thumbnail_required' });
  const thumbnailId = id('thumb'); const target = path.join(MEDIA_DIR, `${thumbnailId}${path.extname(req.file.originalname).toLowerCase() || '.jpg'}`);
  fs.writeFileSync(target, req.file.buffer);
  db.prepare('INSERT OR REPLACE INTO media_thumbnails (id,media_id,storage_path,mime_type,size_bytes,created_at) VALUES (?,?,?,?,?,?)').run(thumbnailId, media.id, target, req.file.mimetype, req.file.size, now());
  audit(req.user, 'product.media.thumbnail.upload', 'product_media', media.id);
  res.status(201).json({ thumbnail: { id: thumbnailId, media_id: media.id, mime_type: req.file.mimetype, size_bytes: req.file.size } });
});
app.get('/api/products/:id/media/:mediaId/thumbnail', (req, res) => {
  const thumbnail = db.prepare('SELECT t.* FROM media_thumbnails t JOIN product_media m ON m.id=t.media_id JOIN products p ON p.id=m.product_id WHERE t.media_id=? AND m.product_id=? AND p.published=1').get(req.params.mediaId, req.params.id);
  if (!thumbnail || !fs.existsSync(thumbnail.storage_path)) return res.sendStatus(404);
  return sendRangedFile(req, res, thumbnail.storage_path, thumbnail.mime_type);
});
app.delete('/api/owner/media/:id', (req, res) => {
  const media = db.prepare('SELECT * FROM product_media WHERE id=?').get(req.params.id);
  if (!media) return res.sendStatus(404);
  if (fs.existsSync(media.storage_path)) fs.rmSync(media.storage_path, { force: true });
  db.prepare('DELETE FROM product_media WHERE id=?').run(media.id); audit(req.user, 'product.media.delete', 'product_media', media.id); res.status(204).end();
});
app.post('/api/owner/products/:id/codes', (req, res) => {
  const product = db.prepare('SELECT id FROM products WHERE id=?').get(req.params.id);
  if (!product) return res.sendStatus(404);
  const raw = String(req.body?.codes || '').split(/[\r\n,;]+/).map((code) => code.trim()).filter(Boolean);
  if (!raw.length || raw.length > 10000) return res.status(400).json({ error: 'codes_required_or_too_many' });
  const insert = db.prepare('INSERT OR IGNORE INTO product_codes (id,product_id,code,created_at) VALUES (?,?,?,?)');
  db.transaction(() => raw.forEach((code) => insert.run(id('code'), product.id, code.slice(0, 500), now())))();
  audit(req.user, 'product.codes.import', 'product', product.id, { count: raw.length });
  res.status(201).json({ available: db.prepare("SELECT COUNT(*) AS count FROM product_codes WHERE product_id=? AND status='available'").get(product.id).count });
});
app.get('/api/owner/products/:id/codes', (req, res) => res.json({ codes: db.prepare('SELECT id,code,status,order_id,redeemed_by,redeemed_at,created_at FROM product_codes WHERE product_id=? ORDER BY created_at DESC').all(req.params.id) }));
app.delete('/api/owner/codes/:id', (req, res) => { const code = db.prepare('SELECT id,status FROM product_codes WHERE id=?').get(req.params.id); if (!code) return res.sendStatus(404); if (code.status === 'redeemed') return res.status(409).json({ error: 'redeemed_code_cannot_be_deleted' }); db.prepare('DELETE FROM product_codes WHERE id=?').run(code.id); audit(req.user, 'product.code.delete', 'product_code', code.id); res.status(204).end(); });
app.post('/api/orders/:id/codes/redeem', auth, (req, res) => {
  const order = req.user.role === 'owner' ? db.prepare('SELECT * FROM orders WHERE id=?').get(req.params.id) : db.prepare('SELECT * FROM orders WHERE id=? AND user_id=?').get(req.params.id, req.user.id);
  if (!order || !['accepted', 'completed'].includes(order.status)) return res.status(409).json({ error: 'order_not_paid_or_completed' });
  const delivered = db.transaction(() => { const items = db.prepare('SELECT product_id,quantity FROM order_items WHERE order_id=?').all(order.id); const codes = []; for (const item of items) for (let i = 0; i < item.quantity; i += 1) { const code = db.prepare("SELECT * FROM product_codes WHERE product_id=? AND status='available' ORDER BY created_at LIMIT 1").get(item.product_id); if (!code) continue; db.prepare("UPDATE product_codes SET status='redeemed',order_id=?,redeemed_by=?,redeemed_at=? WHERE id=? AND status='available'").run(order.id, order.user_id, now(), code.id); codes.push(code.code); } return codes; })();
  if (!delivered.length) return res.status(409).json({ error: 'no_available_codes' });
  notify(order.user_id, `تم تسليم ${delivered.length} كود للطلب ${order.id}`); audit(req.user, 'order.codes.redeem', 'order', order.id, { count: delivered.length }); res.json({ codes: delivered });
});
app.patch('/api/owner/ipa/:id/status', (req, res) => {
  const allowed = ['unsigned', 'ready_for_windows_signing', 'signed', 'installed', 'needs_refresh', 'expired'];
  const status = String(req.body?.status || '');
  if (!allowed.includes(status)) return res.status(400).json({ error: 'invalid_ipa_status' });
  const artifact = db.prepare('SELECT * FROM product_artifacts WHERE id=?').get(req.params.id);
  if (!artifact) return res.sendStatus(404);
  db.prepare('UPDATE product_artifacts SET signing_status=?,updated_at=? WHERE id=?').run(status, now(), artifact.id);
  audit(req.user, 'product.ipa.status', 'product_artifact', artifact.id, { status });
  res.json({ artifact: artifactView(db.prepare('SELECT * FROM product_artifacts WHERE id=?').get(artifact.id)) });
});
app.get('/api/owner/reviews', (req,res)=>res.json({reviews:db.prepare(`SELECT r.*,u.email,u.name,p.name product_name FROM product_reviews r JOIN users u ON u.id=r.user_id JOIN products p ON p.id=r.product_id ORDER BY r.created_at DESC`).all()}));
app.patch('/api/owner/reviews/:id', (req,res)=>{const status=String(req.body?.status||'');if(!['published','hidden'].includes(status))return res.status(400).json({error:'invalid_review_status'});const result=db.prepare('UPDATE product_reviews SET status=?,updated_at=? WHERE id=?').run(status,now(),req.params.id);if(!result.changes)return res.sendStatus(404);audit(req.user,'review.status.update','product_review',req.params.id,{status});res.json({ok:true});});
app.get('/api/owner/users', (req,res)=>res.json({users:db.prepare(`SELECT u.id,u.email,u.name,u.role,u.created_at,COALESCE(a.blocked,0) blocked,COALESCE(a.blocked_reason,'') blocked_reason FROM users u LEFT JOIN user_access a ON a.user_id=u.id ORDER BY u.created_at DESC`).all()}));
app.patch('/api/owner/users/:id/access',(req,res)=>{const user=db.prepare('SELECT id FROM users WHERE id=?').get(req.params.id);if(!user)return res.sendStatus(404);const blocked=Boolean(req.body?.blocked);const reason=String(req.body?.reason||'').slice(0,500);db.prepare(`INSERT INTO user_access (user_id,blocked,blocked_reason,updated_at) VALUES (?,?,?,?) ON CONFLICT(user_id) DO UPDATE SET blocked=excluded.blocked,blocked_reason=excluded.blocked_reason,updated_at=excluded.updated_at`).run(user.id,blocked?1:0,reason,now());audit(req.user,blocked?'user.block':'user.unblock','user',user.id,{reason});res.json({ok:true,blocked,reason});});
app.patch('/api/owner/users/:id/permissions',(req,res)=>{const user=db.prepare('SELECT id FROM users WHERE id=?').get(req.params.id);const permissions=Array.isArray(req.body?.permissions)?[...new Set(req.body.permissions.map(String).filter(Boolean))].slice(0,50):null;if(!user||!permissions)return res.status(400).json({error:'user_and_permissions_required'});db.transaction(()=>{db.prepare('DELETE FROM user_permissions WHERE user_id=?').run(user.id);const add=db.prepare('INSERT INTO user_permissions (user_id,permission,created_at) VALUES (?,?,?)');for(const permission of permissions)add.run(user.id,permission.slice(0,100),now());})();audit(req.user,'user.permissions.update','user',user.id,{permissions});res.json({userId:user.id,permissions});});
app.get('/api/owner/users/:id/permissions',(req,res)=>res.json({userId:req.params.id,permissions:db.prepare('SELECT permission FROM user_permissions WHERE user_id=? ORDER BY permission').all(req.params.id).map((row)=>row.permission)}));
app.get('/api/owner/devices', (req,res)=>res.json({devices:db.prepare('SELECT d.id,d.display_name,d.platform,d.profile_identifier,d.status,d.consented_at,d.self_reported_at,d.verified_at,d.unlinked_at,d.created_at,d.updated_at,u.email,u.name FROM customer_devices d JOIN users u ON u.id=d.user_id ORDER BY d.created_at DESC').all()}));
app.get('/api/owner/audit', (req,res)=>res.json({logs:db.prepare('SELECT a.*,u.email actor_email FROM audit_logs a JOIN users u ON u.id=a.actor_user_id ORDER BY a.created_at DESC LIMIT 500').all()}));
app.get('/api/owner/complaints', (req,res)=>res.json({complaints:db.prepare('SELECT c.id,c.title,c.content,c.image_type,c.status,c.owner_reply,c.created_at,c.updated_at,u.email,u.name FROM complaints c JOIN users u ON u.id=c.user_id ORDER BY c.created_at DESC').all()}));
app.patch('/api/owner/complaints/:id', (req,res)=>{
  const status = String(req.body?.status || '');
  const allowed = ['open','in_review','resolved','closed'];
  if (!allowed.includes(status)) return res.status(400).json({ error: 'invalid_complaint_status' });
  const complaint = db.prepare('SELECT * FROM complaints WHERE id=?').get(req.params.id);
  if (!complaint) return res.sendStatus(404);
  const reply = String(req.body?.ownerReply || '').slice(0, 5000);
  db.prepare('UPDATE complaints SET status=?,owner_reply=?,updated_at=? WHERE id=?').run(status, reply, now(), complaint.id);
  notify(complaint.user_id, `تحديث الشكوى ${complaint.id}: ${status}`);
  audit(req.user, 'complaint.update', 'complaint', complaint.id, { status });
  res.json({ complaint: db.prepare('SELECT id,title,content,image_type,status,owner_reply,created_at,updated_at FROM complaints WHERE id=?').get(complaint.id) });
});
app.get('/api/notifications', auth, (req, res) => {
  const notifications = db.prepare('SELECT * FROM notifications WHERE user_id=? ORDER BY created_at DESC').all(req.user.id);
  const unreadCount = db.prepare('SELECT COUNT(*) AS count FROM notifications WHERE user_id=? AND read_at IS NULL').get(req.user.id).count;
  res.json({ notifications, unreadCount });
});
app.patch('/api/notifications/read-all', auth, (req, res) => {
  const result = db.prepare('UPDATE notifications SET read_at=? WHERE user_id=? AND read_at IS NULL').run(now(), req.user.id);
  const unreadCount = db.prepare('SELECT COUNT(*) AS count FROM notifications WHERE user_id=? AND read_at IS NULL').get(req.user.id).count;
  res.json({ ok: true, markedRead: result.changes, unreadCount });
});
app.patch('/api/notifications/:id/read', auth, (req, res) => {
  const notification = db.prepare('SELECT id FROM notifications WHERE id=? AND user_id=?').get(req.params.id, req.user.id);
  if (!notification) return res.sendStatus(404);
  db.prepare('UPDATE notifications SET read_at=COALESCE(read_at,?) WHERE id=? AND user_id=?').run(now(), notification.id, req.user.id);
  const unreadCount = db.prepare('SELECT COUNT(*) AS count FROM notifications WHERE user_id=? AND read_at IS NULL').get(req.user.id).count;
  res.json({ ok: true, unreadCount });
});

if (process.env.NODE_ENV !== 'test') app.listen(Number(process.env.PORT || 8080), () => console.log('MOSTASH backend listening on port', process.env.PORT || 8080));
