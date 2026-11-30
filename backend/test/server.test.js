import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import request from 'supertest';

const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'mostash-backend-'));
process.env.NODE_ENV = 'test';
process.env.MOSTASH_DATA_DIR = dir;
const { app, db } = await import('../src/server.js');

test('health endpoint confirms persistent sqlite backend', async () => {
  const response = await request(app).get('/health');
  assert.equal(response.status, 200);
  assert.equal(response.body.ok, true);
  assert.equal(response.body.database, 'sqlite');
});

test('google authentication refuses to pretend when OAuth is not configured', async () => {
  const response = await request(app).post('/api/auth/google').send({ idToken: 'not-a-token' });
  assert.equal(response.status, 503);
  assert.equal(response.body.error, 'google_oauth_not_configured');
});

test('owner endpoints require a session', async () => {
  const response = await request(app).get('/api/owner/orders');
  assert.equal(response.status, 401);
});

test('public catalog is empty until owner publishes products', async () => {
  const response = await request(app).get('/api/products');
  assert.equal(response.status, 200);
  assert.deepEqual(response.body.products, []);
});

test('device profile is downloadable without claiming device registration', async () => {
  const response = await request(app).get('/api/device-profile');
  assert.equal(response.status, 200);
  assert.match(response.headers['content-type'], /application\/x-apple-aspen-config/);
  assert.match(response.text, /MOSTASH DEVICE PROFILE/);
  assert.match(response.text, /PayloadContent/);
});

test('IPA upload is owner-only and stores immutable metadata', async () => {
  const denied = await request(app).post('/api/owner/products/not-a-product/ipa').attach('ipa', Buffer.from('fake ipa'), 'demo.ipa');
  assert.equal(denied.status, 401);

  const timestamp = new Date().toISOString();
  const userId = 'usr_test_owner';
  const productId = 'prd_test_ipa';
  const token = 'test-owner-token';
  db.prepare('INSERT INTO users (id,google_sub,email,name,role,created_at,updated_at) VALUES (?,?,?,?,?,?,?)').run(userId, 'google-test-owner', 'owner@example.test', 'Owner', 'owner', timestamp, timestamp);
  db.prepare('INSERT INTO sessions (id,user_id,token_hash,expires_at,created_at) VALUES (?,?,?,?,?)').run('ses_test_owner', userId, crypto.createHash('sha256').update(token).digest('hex'), new Date(Date.now() + 3600000).toISOString(), timestamp);
  db.prepare('INSERT INTO products (id,name,description,price,stock,published,offer,created_at,updated_at) VALUES (?,?,?,?,?,?,?,?,?)').run(productId, 'Test IPA', 'test', 10, 5, 1, 0, timestamp, timestamp);

  const uploaded = await request(app).post(`/api/owner/products/${productId}/ipa`).set('Authorization', `Bearer ${token}`).field('bundleId', 'com.example.demo').field('version', '1.0.0').attach('ipa', Buffer.from('fake ipa content'), 'demo.ipa');
  assert.equal(uploaded.status, 201);
  assert.equal(uploaded.body.artifact.bundle_id, 'com.example.demo');
  assert.equal(uploaded.body.artifact.signing_status, 'unsigned');
  assert.match(uploaded.body.artifact.sha256, /^[a-f0-9]{64}$/);

  const downloaded = await request(app).get(`/api/products/${productId}/ipa`).set('Authorization', `Bearer ${token}`);
  assert.equal(downloaded.status, 200);
  assert.equal(downloaded.body.toString(), 'fake ipa content');
});
