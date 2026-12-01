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
process.env.MOSTASH_PRIMARY_OWNER_EMAIL = 'primary-owner@example.test';
process.env.MOSTASH_PRIMARY_OWNER_PASSWORD = 'owner-bootstrap-pass';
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

test('local registration and login use a hashed password and persistent session', async () => {
  const registered = await request(app).post('/api/auth/register').send({ name: 'Local User', email: 'local@example.test', password: 'strong-pass-123', termsAccepted: true });
  assert.equal(registered.status, 201);
  assert.match(registered.body.token, /^\S+$/);
  const credential = db.prepare('SELECT password_hash FROM local_credentials WHERE user_id=?').get(registered.body.user.id);
  assert.match(credential.password_hash, /^[^:]+:[a-f0-9]{128}$/);
  assert.notEqual(credential.password_hash, 'strong-pass-123');
  const wrong = await request(app).post('/api/auth/login').send({ email: 'local@example.test', password: 'wrong-pass', termsAccepted: true });
  assert.equal(wrong.status, 401);
  const login = await request(app).post('/api/auth/login').send({ email: 'local@example.test', password: 'strong-pass-123', termsAccepted: true });
  assert.equal(login.status, 200);
  const me = await request(app).get('/api/me').set('Authorization', `Bearer ${login.body.token}`);
  assert.equal(me.status, 200);
  assert.equal(me.body.user.email, 'local@example.test');
  assert.equal(db.prepare('SELECT COUNT(*) count FROM terms_acceptances WHERE user_id=?').get(registered.body.user.id).count >= 2, true);
  assert.equal(db.prepare("SELECT COUNT(*) count FROM login_audit WHERE user_id=? AND outcome='success'").get(registered.body.user.id).count >= 2, true);
});

test('primary owner is bootstrapped with owner role and customer access is denied', async () => {
  const ownerLogin = await request(app).post('/api/auth/login').send({ email: 'primary-owner@example.test', password: 'owner-bootstrap-pass', termsAccepted: true });
  assert.equal(ownerLogin.status, 200);
  assert.equal(ownerLogin.body.user.role, 'owner');
  assert.equal(db.prepare('SELECT role FROM users WHERE email=?').get('primary-owner@example.test').role, 'owner');
  const ownerPanel = await request(app).get('/api/owner/stats').set('Authorization', `Bearer ${ownerLogin.body.token}`);
  assert.equal(ownerPanel.status, 200);

  const customerLogin = await request(app).post('/api/auth/login').send({ email: 'local@example.test', password: 'strong-pass-123', termsAccepted: true });
  assert.equal(customerLogin.status, 200);
  assert.equal(customerLogin.body.user.role, 'customer');
  const denied = await request(app).get('/api/owner/stats').set('Authorization', `Bearer ${customerLogin.body.token}`);
  assert.equal(denied.status, 403);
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

test('bank transfer metadata is required and payment info is public', async () => {
  const info = await request(app).get('/api/payment-info');
  assert.equal(info.status, 200);
  assert.equal(info.body.paymentMethod, 'bank_transfer');
  assert.deepEqual(info.body.bank.bank_name, '');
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

test('product media and digital codes are persisted and deduplicated', async () => {
  const timestamp = new Date().toISOString();
  const token = 'test-media-owner-token';
  db.prepare('INSERT INTO users (id,google_sub,email,name,role,created_at,updated_at) VALUES (?,?,?,?,?,?,?)').run('usr_test_media_owner', 'google-test-media-owner', 'media-owner@example.test', 'Media Owner', 'owner', timestamp, timestamp);
  db.prepare('INSERT INTO sessions (id,user_id,token_hash,expires_at,created_at) VALUES (?,?,?,?,?)').run('ses_test_media_owner', 'usr_test_media_owner', crypto.createHash('sha256').update(token).digest('hex'), new Date(Date.now() + 3600000).toISOString(), timestamp);
  db.prepare('INSERT INTO products (id,name,description,price,stock,published,offer,created_at,updated_at) VALUES (?,?,?,?,?,?,?,?,?)').run('prd_test_media', 'Media Product', 'test', 20, 2, 1, 0, timestamp, timestamp);
  const media = await request(app).post('/api/owner/products/prd_test_media/media').set('Authorization', `Bearer ${token}`).attach('media', Buffer.from('png bytes'), 'cover.png');
  assert.equal(media.status, 201);
  assert.equal(media.body.media.media_type, 'image');
  const codes = await request(app).post('/api/owner/products/prd_test_media/codes').set('Authorization', `Bearer ${token}`).send({ codes: 'CODE-A\nCODE-B\nCODE-A' });
  assert.equal(codes.status, 201);
  assert.equal(codes.body.available, 2);
});

test('complaints are scoped to the customer and owner can update status', async () => {
  const timestamp = new Date().toISOString();
  const customerToken = 'test-complaint-customer-token';
  const otherToken = 'test-complaint-other-token';
  const ownerToken = 'test-complaint-owner-token';
  for (const [userId, googleSub, email, name, role, token] of [
    ['usr_complaint_customer', 'google-complaint-customer', 'customer@example.test', 'Customer', 'customer', customerToken],
    ['usr_complaint_other', 'google-complaint-other', 'other@example.test', 'Other', 'customer', otherToken],
    ['usr_complaint_owner', 'google-complaint-owner', 'complaint-owner@example.test', 'Complaint Owner', 'owner', ownerToken],
  ]) {
    db.prepare('INSERT INTO users (id,google_sub,email,name,role,created_at,updated_at) VALUES (?,?,?,?,?,?,?)').run(userId, googleSub, email, name, role, timestamp, timestamp);
    db.prepare('INSERT INTO sessions (id,user_id,token_hash,expires_at,created_at) VALUES (?,?,?,?,?)').run(`ses_${userId}`, userId, crypto.createHash('sha256').update(token).digest('hex'), new Date(Date.now() + 3600000).toISOString(), timestamp);
  }
  const created = await request(app).post('/api/complaints').set('Authorization', `Bearer ${customerToken}`).field('title', 'مشكلة في الطلب').field('content', 'أحتاج مساعدة');
  assert.equal(created.status, 201);
  const complaintId = created.body.complaint.id;
  const otherView = await request(app).get(`/api/complaints/${complaintId}`).set('Authorization', `Bearer ${otherToken}`);
  assert.equal(otherView.status, 404);
  const ownerUpdate = await request(app).patch(`/api/owner/complaints/${complaintId}`).set('Authorization', `Bearer ${ownerToken}`).send({ status: 'resolved', ownerReply: 'تمت المعالجة' });
  assert.equal(ownerUpdate.status, 200);
  assert.equal(ownerUpdate.body.complaint.status, 'resolved');
});

test('notification counts and read actions are persistent and user-scoped', async () => {
  const timestamp = new Date().toISOString();
  const token = 'notification-customer-token';
  const otherToken = 'notification-other-token';
  for (const [userId, googleSub, email, tokenValue] of [
    ['usr_notification_customer', 'google-notification-customer', 'notifications@example.test', token],
    ['usr_notification_other', 'google-notification-other', 'other-notifications@example.test', otherToken],
  ]) {
    db.prepare('INSERT INTO users (id,google_sub,email,name,role,created_at,updated_at) VALUES (?,?,?,?,?,?,?)')
      .run(userId, googleSub, email, 'Notification User', 'customer', timestamp, timestamp);
    db.prepare('INSERT INTO sessions (id,user_id,token_hash,expires_at,created_at) VALUES (?,?,?,?,?)')
      .run(`ses_${userId}`, userId, crypto.createHash('sha256').update(tokenValue).digest('hex'), new Date(Date.now() + 3600000).toISOString(), timestamp);
  }
  db.prepare('INSERT INTO notifications (id,user_id,message,created_at) VALUES (?,?,?,?)')
    .run('ntf_notification_one', 'usr_notification_customer', 'تم قبول الطلب', timestamp);
  db.prepare('INSERT INTO notifications (id,user_id,message,created_at) VALUES (?,?,?,?)')
    .run('ntf_notification_two', 'usr_notification_customer', 'تم استلام إيصال الدفع', timestamp);
  db.prepare('INSERT INTO notifications (id,user_id,message,created_at) VALUES (?,?,?,?)')
    .run('ntf_notification_other', 'usr_notification_other', 'خاص بمستخدم آخر', timestamp);

  const listed = await request(app).get('/api/notifications').set('Authorization', `Bearer ${token}`);
  assert.equal(listed.status, 200);
  assert.equal(listed.body.unreadCount, 2);
  assert.equal(listed.body.notifications.length, 2);

  const denied = await request(app).patch('/api/notifications/ntf_notification_other/read').set('Authorization', `Bearer ${token}`);
  assert.equal(denied.status, 404);

  const readOne = await request(app).patch('/api/notifications/ntf_notification_one/read').set('Authorization', `Bearer ${token}`);
  assert.equal(readOne.status, 200);
  assert.equal(readOne.body.unreadCount, 1);

  const read = await request(app).patch('/api/notifications/read-all').set('Authorization', `Bearer ${token}`);
  assert.equal(read.status, 200);
  assert.equal(read.body.unreadCount, 0);
  assert.equal(db.prepare('SELECT read_at FROM notifications WHERE id=?').get('ntf_notification_one').read_at != null, true);
  assert.equal(db.prepare('SELECT read_at FROM notifications WHERE id=?').get('ntf_notification_two').read_at != null, true);
  assert.equal(db.prepare('SELECT read_at FROM notifications WHERE id=?').get('ntf_notification_other').read_at, null);
});

test('purchase delivery requires an accepted order and IPA access is owner-scoped', async () => {
  const timestamp = new Date().toISOString();
  const ownerToken = 'delivery-owner-token';
  const customerToken = 'delivery-customer-token';
  const otherToken = 'delivery-other-token';
  for (const [userId, googleSub, email, role, token] of [
    ['usr_delivery_owner', 'google-delivery-owner', 'delivery-owner@example.test', 'owner', ownerToken],
    ['usr_delivery_customer', 'google-delivery-customer', 'delivery-customer@example.test', 'customer', customerToken],
    ['usr_delivery_other', 'google-delivery-other', 'delivery-other@example.test', 'customer', otherToken],
  ]) {
    db.prepare('INSERT INTO users (id,google_sub,email,name,role,created_at,updated_at) VALUES (?,?,?,?,?,?,?)')
      .run(userId, googleSub, email, email, role, timestamp, timestamp);
    db.prepare('INSERT INTO sessions (id,user_id,token_hash,expires_at,created_at) VALUES (?,?,?,?,?)')
      .run(`ses_${userId}`, userId, crypto.createHash('sha256').update(token).digest('hex'), new Date(Date.now() + 3600000).toISOString(), timestamp);
  }
  const productId = 'prd_delivery_ipa';
  db.prepare('INSERT INTO products (id,name,description,price,stock,published,offer,created_at,updated_at) VALUES (?,?,?,?,?,?,?,?,?)')
    .run(productId, 'منتج التسليم', 'اختبار دورة الشراء', 25, 2, 1, 0, timestamp, timestamp);

  const uploaded = await request(app)
    .post(`/api/owner/products/${productId}/ipa`)
    .set('Authorization', `Bearer ${ownerToken}`)
    .field('bundleId', 'com.example.delivery')
    .field('version', '1.0.0')
    .attach('ipa', Buffer.from('test ipa payload'), 'delivery.ipa');
  assert.equal(uploaded.status, 201);

  const prePurchaseDownload = await request(app).get(`/api/products/${productId}/ipa`).set('Authorization', `Bearer ${customerToken}`);
  assert.equal(prePurchaseDownload.status, 404);

  const created = await request(app)
    .post('/api/orders')
    .set('Authorization', `Bearer ${customerToken}`)
    .send({ paymentMethod: 'bank_transfer', transferName: 'عميل الاختبار', bankReference: 'REF-001', items: [{ productId, quantity: 1 }] });
  assert.equal(created.status, 201);
  const orderId = created.body.order.id;
  const pendingDelivery = await request(app).get(`/api/orders/${orderId}/delivery`).set('Authorization', `Bearer ${customerToken}`);
  assert.equal(pendingDelivery.status, 409);

  const receipt = await request(app)
    .post(`/api/orders/${orderId}/receipt`)
    .set('Authorization', `Bearer ${customerToken}`)
    .attach('receipt', Buffer.from('fake transfer receipt'), 'receipt.png');
  assert.equal(receipt.status, 201);
  const codes = await request(app)
    .post(`/api/owner/products/${productId}/codes`)
    .set('Authorization', `Bearer ${ownerToken}`)
    .send({ codes: 'ROYAL-DELIVERY-01' });
  assert.equal(codes.status, 201);

  const accepted = await request(app)
    .patch(`/api/owner/orders/${orderId}/status`)
    .set('Authorization', `Bearer ${ownerToken}`)
    .send({ status: 'accepted' });
  assert.equal(accepted.status, 200);
  const repeatedAcceptance = await request(app)
    .patch(`/api/owner/orders/${orderId}/status`)
    .set('Authorization', `Bearer ${ownerToken}`)
    .send({ status: 'accepted' });
  assert.equal(repeatedAcceptance.body.unchanged, true);
  const orderRow = db.prepare('SELECT transfer_name,bank_reference FROM orders WHERE id=?').get(orderId);
  assert.equal(orderRow.transfer_name, 'عميل الاختبار');
  assert.equal(orderRow.bank_reference, 'REF-001');

  const redeemed = await request(app).post(`/api/orders/${orderId}/codes/redeem`).set('Authorization', `Bearer ${customerToken}`);
  assert.equal(redeemed.status, 200);
  assert.deepEqual(redeemed.body.codes, ['ROYAL-DELIVERY-01']);
  const delivery = await request(app).get(`/api/orders/${orderId}/delivery`).set('Authorization', `Bearer ${customerToken}`);
  assert.equal(delivery.status, 200);
  assert.equal(delivery.body.codes[0].code, 'ROYAL-DELIVERY-01');

  const authorizedDownload = await request(app).get(`/api/products/${productId}/ipa`).set('Authorization', `Bearer ${customerToken}`);
  assert.equal(authorizedDownload.status, 200);
  assert.equal(authorizedDownload.body.toString(), 'test ipa payload');
  const rangedDownload = await request(app).get(`/api/products/${productId}/ipa`).set('Authorization', `Bearer ${customerToken}`).set('Range', 'bytes=0-3');
  assert.equal(rangedDownload.status, 206);
  assert.equal(rangedDownload.body.toString(), 'test');
  const otherCustomerDownload = await request(app).get(`/api/products/${productId}/ipa`).set('Authorization', `Bearer ${otherToken}`);
  assert.equal(otherCustomerDownload.status, 404);
  const otherCustomerOrder = await request(app).get(`/api/orders/${orderId}`).set('Authorization', `Bearer ${otherToken}`);
  assert.equal(otherCustomerOrder.status, 404);
  const acceptanceNotifications = db.prepare('SELECT COUNT(*) AS count FROM notifications WHERE user_id=? AND message LIKE ?')
    .get('usr_delivery_customer', `%${orderId}: accepted%`);
  assert.equal(acceptanceNotifications.count, 1);
});
