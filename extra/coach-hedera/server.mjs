commit 7b4fe1d471423b320836a0f9437bbf323ea70306
Author: bori7 <32014655+bori7@users.noreply.github.com>
Date:   Mon Dec 7 13:45:04 2026 +0100

    clientIp: skip forwarded hops that aren't IP addresses
    
    Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>

diff --git a/server.mjs b/server.mjs
index be75d23..5ba8808 100644
--- a/server.mjs
+++ b/server.mjs
@@ -2,6 +2,7 @@
 // Payment proof is a Hedera transaction id, verified against the public Hedera mirror node.
 // The server holds no Hedera keys; it uses the SDK only to verify the payer's signature.
 import http from "node:http";
+import { isIP } from "node:net";
 import { createHmac, randomBytes, timingSafeEqual } from "node:crypto";
 import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
 import { dirname } from "node:path";
@@ -251,7 +252,7 @@ export function allowProof(ip, now = nowSec()) {
 const PRIVATE_IP = /^(10\.|127\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.|169\.254\.|::1$|f[cd][0-9a-f]{2}:|fe80:|::ffff:(10\.|127\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.))/i;
 export function clientIp(xff, remote) {
   const hops = String(xff || "").split(",").map((s) => s.trim()).filter(Boolean);
-  for (let i = hops.length - 1; i >= 0; i--) if (!PRIVATE_IP.test(hops[i])) return hops[i];
+  for (let i = hops.length - 1; i >= 0; i--) if (isIP(hops[i]) && !PRIVATE_IP.test(hops[i])) return hops[i]; // junk tokens are skipped
   return remote;
 }
 
diff --git a/test.mjs b/test.mjs
index 885db17..2ca02ae 100644
--- a/test.mjs
+++ b/test.mjs
@@ -226,6 +226,7 @@ await check("rate-limit key is the rightmost public X-Forwarded-For hop", () =>
   assert.equal(S.clientIp("203.0.113.7, 172.20.0.5, 100.64.1.1", "::1"), "203.0.113.7");
   assert.equal(S.clientIp("", "198.51.100.9"), "198.51.100.9");               // no proxy: socket address
   assert.equal(S.clientIp("10.0.0.1, 192.168.1.1", "10.9.9.9"), "10.9.9.9");   // all private: socket address
+  assert.equal(S.clientIp("203.0.113.7, notanip", "10.9.9.9"), "203.0.113.7");  // junk hops skipped
 });
 
 rmSync(dir, { recursive: true, force: true });
