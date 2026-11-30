import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import request from 'supertest';

const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'mostash-backend-'));
process.env.NODE_ENV = 'test';
process.env.MOSTASH_DATA_DIR = dir;
const { app } = await import('../src/server.js');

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
