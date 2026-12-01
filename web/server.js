/**
 * 悦和园物业派单 · 网页版服务
 * 单端口：静态托管 index.html/app.js/style.css + /api 代理转发到 CloudBase paibanApi
 * 解决：① 绕开 CloudBase 免费默认域名的"访问量上限"拦截页 ② 同源代理规避浏览器 CORS
 * 零依赖，仅 Node 原生模块。
 */
const http = require('http');
const https = require('https');
const fs = require('fs');
const path = require('path');

const PORT = process.env.PORT || 3000;
const UPSTREAM = 'yueheyuan-app-d5ghab1v885d5f838-1456028104.ap-shanghai.app.tcloudbase.com';
const UPSTREAM_PATH = '/api';

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.ico': 'image/x-icon',
};

const STATIC_DIR = __dirname;

const server = http.createServer((req, res) => {
  // ---- /api 代理：转发到 CloudBase paibanApi ----
  if (req.method === 'POST' && (req.url === '/api' || req.url.startsWith('/api?'))) {
    let body = '';
    req.on('data', chunk => {
      body += chunk;
      if (body.length > 8 * 1024 * 1024) { req.destroy(); } // 8MB 上限保护
    });
    req.on('end', () => {
      const options = {
        hostname: UPSTREAM,
        path: UPSTREAM_PATH,
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Content-Length': Buffer.byteLength(body),
        },
        timeout: 180000, // 大图取回最长 180s
      };
      const upstream = https.request(options, ures => {
        res.writeHead(ures.statusCode || 200, {
          'Content-Type': 'application/json; charset=utf-8',
          'Cache-Control': 'no-store',
        });
        ures.on('data', d => res.write(d));
        ures.on('end', () => res.end());
      });
      upstream.on('timeout', () => { upstream.destroy(); if (!res.headersSent) { res.writeHead(504); res.end(JSON.stringify({ success: false, message: 'upstream timeout' })); } });
      upstream.on('error', err => {
        if (!res.headersSent) { res.writeHead(502); res.end(JSON.stringify({ success: false, message: 'proxy error: ' + err.message })); }
      });
      upstream.write(body);
      upstream.end();
    });
    return;
  }

  // ---- 静态文件 ----
  let urlPath = decodeURIComponent((req.url || '/').split('?')[0]);
  if (urlPath === '/') urlPath = '/index.html';
  // 防目录穿越
  const safePath = path.normalize(urlPath).replace(/^(\.\.(\/|\\|$))+/, '');
  let filePath = path.join(STATIC_DIR, safePath);
  if (!filePath.startsWith(STATIC_DIR)) { res.writeHead(403); res.end('Forbidden'); return; }

  fs.readFile(filePath, (err, data) => {
    if (err) {
      // SPA 回退：找不到的路径回 index.html（本项目单页，暂无路由需求）
      fs.readFile(path.join(STATIC_DIR, 'index.html'), (err2, idx) => {
        if (err2) { res.writeHead(404); res.end('Not Found'); return; }
        res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
        res.end(idx);
      });
      return;
    }
    const ext = path.extname(filePath).toLowerCase();
    res.writeHead(200, { 'Content-Type': MIME[ext] || 'application/octet-stream', 'Cache-Control': 'no-cache' });
    res.end(data);
  });
});

server.listen(PORT, '0.0.0.0', () => {
  console.log(`悦和园网页版已启动: http://0.0.0.0:${PORT} (代理 -> ${UPSTREAM}${UPSTREAM_PATH})`);
});
