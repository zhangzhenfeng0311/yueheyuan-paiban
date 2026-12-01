/* ============================================================
 * 悦和园 · 物业派单工作台 —— 网页版核心逻辑
 * 与 App 共用同一套云端数据（paibanApi 云函数），数据天然互通。
 * 纯静态单页，手机浏览器可开；可"添加到主屏幕"当 App 用。
 * ============================================================ */

// 同源相对路径：由 Node 代理服务转发到 CloudBase（避免浏览器跨域 CORS 被拦）
// WorkBuddy 发布链接需带 sharecode 才能访问代理端点，这里自动从当前地址提取并带上
const SHARE_CODE = new URLSearchParams(location.search).get('sharecode') || '';
const API_BASE = '/api' + (SHARE_CODE ? ('?sharecode=' + encodeURIComponent(SHARE_CODE)) : '');

const LS = {
  user: 'yhy_web_user',          // 当前登录用户（存 id + 关键信息）
  data: 'yhy_web_data',          // 最近一次 pull 的快照（断网兜底）
};

// 模块定义（对齐 App 的 6 模块 + 权限 key）
const MODULES = [
  { key: 'patrol',   name: '巡视派单',     desc: '巡视发现问题 → 派单 → 执行 → 复查销项', color: '#D4302B', icon: '🔍' },
  { key: 'internal', name: '内部派单',     desc: '客服开派工单 → 接单 → 到场 → 完工 → 验收', color: '#3D8BF2', icon: '🔧' },
  { key: 'special',  name: '专项治理台账', desc: '违停/非机动车/堆物/群租/违建/装修', color: '#1FB573', icon: '📋' },
  { key: 'vehicle',  name: '车辆管理',     desc: '机动车 / 非机动车台账', color: '#3D8BF2', icon: '🚗' },
  { key: 'branch',   name: '分公司管理',   desc: '安全管理（消防履职+隐患）/ 环保管理', color: '#E85C5C', icon: '🔥' },
  { key: 'specialops', name: '特种作业审批', desc: '各项目申报 → 批复 → 施工 → 完工验收', color: '#8E44AD', icon: '🦺' },
];

// 分公司 6 项目
const BRANCH_PROJECTS = [
  { key: 'yueheyuan',   name: '悦和园' },
  { key: 'huijingyuan', name: '汇景苑' },
  { key: 'jingheyuan',  name: '景和园' },
  { key: 'yiqu',        name: '一区' },
  { key: 'q235',        name: '二三五区' },
  { key: 'xinheyuan',   name: '欣和园' },
];

// 车辆分类
const VEHICLE_CATS = ['月租车', '免费车', '临时车', '业主车', '访客车', '其他'];
const NONMOTOR_CATS = ['电动自行车', '三轮车', '自行车', '其他'];

// 内部派工单状态
const WO_STATUS = {
  wo_pending: '待接单', wo_accepted: '已接单', wo_arrived: '已到场',
  wo_done: '已完工待验收', wo_verified: '已验收', wo_rejected: '已退回',
};
// 巡视任务状态
const T_STATUS = {
  t_found: '待处理', t_acting: '处理中', t_review: '待复查', t_done: '已销项', t_rejected: '已退回',
};

/* ---------- API 客户端（同域调用，无跨域问题；断网走本地快照） ---------- */
async function api(action, payload) {
  const body = Object.assign({ action }, payload || {});
  try {
    const resp = await fetch(API_BASE, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    });
    if (!resp.ok) return null;
    const m = await resp.json();
    if (m.success !== true) return null;
    return m.data;
  } catch (e) {
    return null;
  }
}

/* ---------- 登录态 ---------- */
function saveUser(u) { localStorage.setItem(LS.user, JSON.stringify(u)); }
function loadUser() { try { return JSON.parse(localStorage.getItem(LS.user)); } catch { return null; } }
function clearUser() { localStorage.removeItem(LS.user); }
function isAdmin(u) { return u && u.role === 'admin'; }
function isApproved(u) { return !!(u && u.approved !== false && !u.deleted); }
// 权限判定（对齐 App canUse）：管理员全通；空=未配置仅本部；否则按 branchProjects
function canSeeProject(u, key) {
  if (!u) return false;
  if (isAdmin(u)) return true;
  const bp = u.branchProjects || [];
  if (bp.length === 0) return key === 'yueheyuan';
  return bp.includes(key);
}

/* ---------- 数据加载 ---------- */
let DATA = null;     // 全量快照
let ME = null;       // 当前用户
let photoCache = {}; // cimg://id -> dataURL

function normUsers(u) {
  // 兼容：AppUser JSON 里 perms 可能是对象或 null
  (u || []).forEach(x => {
    if (!x.perms || typeof x.perms !== 'object') x.perms = x.perms || {};
  });
  return u || [];
}
function normList(rows) { return (rows || []).filter(x => x && !x.deleted); }

async function pullAll() {
  const d = await api('pull');
  if (d) {
    DATA = d;
    localStorage.setItem(LS.data, JSON.stringify(d));
  } else {
    DATA = JSON.parse(localStorage.getItem(LS.data) || 'null');
    if (!DATA) { toast('云端暂不可达，请检查网络', true); }
    else { toast('云端暂不可达，显示本地缓存数据', true); }
  }
  photoCache = {};
  if (DATA && DATA.photoUrls) photoCache = DATA.photoUrls;
  return !!DATA;
}

function getTable(name) { return DATA ? normList(DATA[name]) : []; }

async function loadPhoto(url) {
  if (!url) return '';
  if (url.startsWith('data:')) return url;
  if (photoCache[url]) return photoCache[url];
  const d = await api('photoUrls', { fileIDs: [url] });
  if (d && d[url]) { photoCache[url] = d[url]; return d[url]; }
  return '';
}

/* ---------- 工具 ---------- */
function esc(s) { return (s == null ? '' : String(s)).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c])); }
function plateKey(s) { return (s || '').replace(/[\s·•\-\u2014_（）()]/g, '').toUpperCase(); }
function toast(msg, isError) {
  const t = document.getElementById('toast');
  t.textContent = msg;
  t.className = 'toast show' + (isError ? ' err' : '');
  clearTimeout(t._h); t._h = setTimeout(() => { t.className = 'toast'; }, 2600);
}
function nowStr() {
  const d = new Date();
  const p = n => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${p(d.getMonth()+1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}`;
}

/* ---------- 初始化入口 ---------- */
document.addEventListener('DOMContentLoaded', async () => {
  // PWA 主屏幕 meta
  bindPWA();
  const u = loadUser();
  if (u) {
    ME = u;
    await pullAll();
    showMain();
  } else {
    showLogin();
    // 后台先拉一次数据（登录时要拉用户列表比密码）
    await pullAll();
    // 拉完刷新登录页状态提示（原来写死"云端不可达"不再更新，误导用户）
    const syncEl = document.getElementById('li-sync');
    if (syncEl) syncEl.textContent = DATA ? '账号已同步 · 可登录' : '云端不可达，请检查网络';
  }
});

function bindPWA() {
  // 生成一个 dataURL 图标（简单占位，让"添加到主屏幕"有图标）
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 96 96"><rect width="96" height="96" rx="22" fill="#B32620"/><text x="48" y="58" font-size="44" text-anchor="middle" fill="#fff" font-family="sans-serif">Y</text></svg>`;
  const link = document.createElement('link');
  link.rel = 'apple-touch-icon';
  // 用 encodeURIComponent，避免 btoa() 遇到非 Latin1 字符抛错导致整页白屏
  link.href = 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(svg);
  document.head.appendChild(link);
}

/* ============================================================
 * 登录页渲染
 * ============================================================ */
function showLogin() {
  const root = document.getElementById('root');
  root.innerHTML = `
    <div class="login-wrap">
      <div class="login-hero">
        <div class="login-logo">悦</div>
        <h1>悦和园 · 物业派单工作台</h1>
        <p>网页版 · 请用管理员审核过的账号登录，数据与 App 实时互通</p>
      </div>
      <div class="login-card">
        <label class="fld"><span>用户名</span><input id="li-name" type="text" autocomplete="username" placeholder="姓名，如 张振锋"></label>
        <label class="fld"><span>密码</span><input id="li-pwd" type="password" autocomplete="current-password" placeholder="密码"></label>
        <div id="li-err" class="err-box"></div>
        <button class="btn btn-red" id="li-go">登 录</button>
        <div class="login-foot">
          <span id="li-sync">正在同步账号…</span>
          <span>数据云端同步 · 与 App 同一套账号</span>
        </div>
      </div>
    </div>`;
  document.getElementById('li-sync').textContent = DATA ? '账号已同步 · 可登录' : '正在同步账号…';
  document.getElementById('li-go').onclick = doLogin;
  document.getElementById('li-pwd').onkeydown = e => { if (e.key === 'Enter') doLogin(); };
}

async function doLogin() {
  const name = document.getElementById('li-name').value.trim();
  const pwd = document.getElementById('li-pwd').value;
  const errBox = document.getElementById('li-err');
  if (!name) { errBox.textContent = '请输入用户名'; errBox.classList.add('show'); return; }
  if (!pwd) { errBox.textContent = '请输入密码'; errBox.classList.add('show'); return; }
  // 数据还没拉回来时，先等云端同步完成（避免账号列表为空误报"账号不存在"）
  if (!DATA) {
    errBox.textContent = ''; errBox.classList.remove('show');
    const goBtn = document.getElementById('li-go');
    if (goBtn) { goBtn.disabled = true; goBtn.textContent = '正在同步账号，请稍候…'; }
    await pullAll();
    if (goBtn) { goBtn.disabled = false; goBtn.textContent = '登 录'; }
    const syncEl = document.getElementById('li-sync');
    if (syncEl) syncEl.textContent = DATA ? '账号已同步 · 可登录' : '云端不可达，请检查网络';
  }
  // 用户列表来自云端 pull（normUsers）
  const users = normUsers(getTableRaw('users'));
  const matched = users.filter(u => u.name === name);
  if (matched.length === 0) { errBox.textContent = '账号不存在，请先在 App 或找管理员注册'; errBox.classList.add('show'); return; }
  const u = matched[0];
  if (u.password !== pwd) { errBox.textContent = '密码错误，请重新输入'; errBox.classList.add('show'); return; }
  if (u.deleted || u.approved === false) { errBox.textContent = '该账号已被停用或待审核，请联系管理员'; errBox.classList.add('show'); return; }
  errBox.classList.remove('show');
  ME = u;
  saveUser(ME);
  toast('登录成功：' + u.name);
  showMain();
}

// 用户表带 deleted 标记，列表页要保留，登录校验单独用
function getTableRaw(name) { return DATA ? (DATA[name] || []) : []; }

/* ============================================================
 * 主界面：顶部栏 + 模块入口网格 + 刷新
 * ============================================================ */
function visibleProjects() {
  if (isAdmin(ME)) return BRANCH_PROJECTS.map(p => p.key);
  const bp = ME.branchProjects || [];
  if (bp.length === 0) return ['yueheyuan'];
  return bp;
}

function showMain() {
  const root = document.getElementById('root');
  const canUseMods = MODULES.filter(m => moduleAllowed(m.key));
  const projKeys = visibleProjects();
  const projOpts = BRANCH_PROJECTS.filter(p => projKeys.includes(p.key));
  root.innerHTML = `
    <div class="topbar">
      <div class="topbar-l">
        <span class="topbar-logo">悦</span>
        <div class="topbar-txt"><b>悦和园·物业工作台</b><small>${esc(ME.name)} · ${isAdmin(ME) ? '管理员' : '执行人'}</small></div>
      </div>
      <div class="topbar-r">
        <button class="btn btn-ghost" id="top-refresh" title="刷新数据">⟳ 刷新</button>
        <button class="btn btn-ghost" id="top-logout">退出</button>
      </div>
    </div>
    <div class="proj-bar">
      <span class="proj-label">当前项目</span>
      <div id="proj-chips" class="chips">${projOpts.map(p => `<span class="chip" data-p="${p.key}">${esc(p.name)}</span>`).join('')}</div>
    </div>
    <div class="mod-grid" id="mod-grid">
      ${canUseMods.map(m => `
        <div class="mod-card" data-m="${m.key}" style="--mc:${m.color}">
          <div class="mod-ic">${m.icon}</div>
          <div class="mod-body">
            <b>${esc(m.name)}</b>
            <small>${esc(m.desc)}</small>
          </div>
        </div>`).join('') || '<div class="empty">暂无已授权模块</div>'}
    </div>
    <div class="page" id="page"></div>
    <div class="tabbar">
      <button class="tab on" data-tab="home">工作台</button>
      <button class="tab" data-tab="vehicle">车辆</button>
      <button class="tab" data-tab="special">台账</button>
      <button class="tab" data-tab="orders">工单</button>
      <button class="tab" data-tab="ops">特种</button>
    </div>`;
  document.getElementById('top-refresh').onclick = async () => { toast('正在刷新…'); await pullAll(); toast('已刷新'); renderHome(); };
  document.getElementById('top-logout').onclick = () => { clearUser(); ME = null; showLogin(); };
  document.querySelectorAll('.mod-card').forEach(c => c.onclick = () => openModule(c.dataset.m));
  // 项目 chip：仅展示层（数据层按项目隔离在后续模块页实现，先做单项目切换记忆）
  const firstP = projKeys[0];
  const chipEl = document.querySelector(`.chip[data-p="${firstP}"]`);
  if (chipEl) chipEl.classList.add('on');
  document.querySelectorAll('.chip').forEach(ch => ch.onclick = () => {
    document.querySelectorAll('.chip').forEach(x => x.classList.remove('on'));
    ch.classList.add('on'); CUR_PROJECT = ch.dataset.p;
    const pg = document.getElementById('page'); if (pg) pg.innerHTML = '';
  });
  // tabbar
  document.querySelectorAll('.tab').forEach(t => t.onclick = () => {
    document.querySelectorAll('.tab').forEach(x => x.classList.remove('on')); t.classList.add('on');
    const tab = t.dataset.tab;
    if (tab === 'home') { CUR_TAB = 'home'; openModule('patrol'); }
    else if (tab === 'vehicle') { CUR_TAB = 'vehicle'; openModule('vehicle'); }
    else if (tab === 'special') { CUR_TAB = 'special'; openModule('special'); }
    else if (tab === 'orders') { CUR_TAB = 'orders'; openModule('internal'); }
    else if (tab === 'ops') { CUR_TAB = 'ops'; openModule('specialops'); }
  });
  renderHome();
}
let CUR_PROJECT = 'yueheyuan';
let CUR_TAB = 'home';
function moduleAllowed(key) {
  if (isAdmin(ME)) return true;
  const perms = ME.perms || {};
  if (perms[key] != null) return !!perms[key];
  // 回退到旧权限位
  if (key === 'internal') return ME.permInternal !== false;
  return ME.permPatrol !== false;
}
function renderHome() {
  const pg = document.getElementById('page');
  if (!pg) return;
  // 工作台首页：显示"我待办的工单"
  const myOrders = getTable('orders').filter(o => o.assigneeId === ME.id && o.status !== 'wo_verified');
  const myTasks = getTable('tasks').filter(t => t.assigneeId === ME.id && t.status !== 't_done');
  pg.innerHTML = `
    <div class="home-sec">
      <h3>📥 我待处理</h3>
      <div class="stat-cards">
        <div class="stat-card"><b>${myOrders.length}</b><small>内部派工单</small></div>
        <div class="stat-card"><b>${myTasks.length}</b><small>巡视任务</small></div>
      </div>
      ${renderList('巡视任务（我）', myTasks, 'task')}
      ${renderList('内部派工单（我）', myOrders, 'order')}
      ${myOrders.length === 0 && myTasks.length === 0 ? '<div class="empty">暂无待处理工单 🎉</div>' : ''}
    </div>`;
}

/* ---------- 模块入口路由 ---------- */
function openModule(key) {
  const pg = document.getElementById('page');
  if (!pg) return;
  if (key === 'patrol') return renderPatrol();
  if (key === 'internal') return renderOrders();
  if (key === 'vehicle') return renderVehicle();
  if (key === 'special') return renderSpecial();
  if (key === 'branch') return renderBranch();
  if (key === 'specialops') return renderSpecialOps();
  pg.innerHTML = '<div class="empty">模块未实现</div>';
}

function renderList(title, rows, kind) {
  if (!rows || rows.length === 0) return '';
  return `<div class="list-block">
    <div class="list-title">${esc(title)} <span class="cnt">${rows.length}</span></div>
    ${rows.slice(0, 30).map(r => `<div class="list-item">${listItemLine(r, kind)}</div>`).join('')}
  </div>`;
}
function listItemLine(r, kind) {
  if (kind === 'task') {
    const st = T_STATUS[r.status] || r.status || '—';
    return `<span class="li-title">${esc(r.title)}</span><span class="li-meta">${esc(r.building||'')}${esc(r.unit||'')} · ${esc(st)}</span>`;
  }
  const st = WO_STATUS[r.status] || r.status || '—';
  return `<span class="li-title">${esc(r.content)}</span><span class="li-meta">${esc(r.room||'')} · ${esc(st)}</span>`;
}

/* ============================================================
 * 巡视派单列表
 * ============================================================ */
function renderPatrol() {
  const pg = document.getElementById('page');
  const tasks = getTable('tasks');
  const byStatus = s => tasks.filter(t => t.status === s);
  const open = tasks.filter(t => t.status !== 't_done');
  pg.innerHTML = `
    <div class="mod-head" style="--mc:#D4302B"><b>🔍 巡视派单</b><small>共 ${tasks.length} 单 · 未销项 ${open.length} 单</small></div>
    <div class="filter-bar" id="p-filter">
      ${['t_found','t_acting','t_review','t_done'].map(s => `<button class="fbtn ${s==='t_found'?'on':''}" data-s="${s}">${T_STATUS[s]}</button>`).join('')}
    </div>
    <div id="p-list">${patrolList(byStatus('t_found'))}</div>`;
  let curF = 't_found';
  pg.querySelectorAll('#p-filter .fbtn').forEach(b => b.onclick = () => {
    pg.querySelectorAll('#p-filter .fbtn').forEach(x => x.classList.remove('on'));
    b.classList.add('on'); curF = b.dataset.s;
    document.getElementById('p-list').innerHTML = patrolList(byStatus(curF));
  });
  if (isAdmin(ME)) {
    pg.innerHTML += `<div class="mod-actions"><button class="btn btn-red" id="p-new">+ 新建巡视任务</button></div>`;
    document.getElementById('p-new').onclick = newTaskModal;
  }
}
function patrolList(rows) {
  if (!rows.length) return '<div class="empty">没有该类任务</div>';
  return rows.map(t => {
    const assignee = (getTableRaw('users').find(u => u.id === t.assigneeId) || {}).name || '未指派';
    return `<div class="task-card">
      <div class="task-top"><b>${esc(t.title)}</b><span class="tag" style="--c:${tagColor(t.status)}">${T_STATUS[t.status]||t.status}</span></div>
      <div class="task-meta">位置：${esc(t.building||'')}${esc(t.unit||'')} · 发现：${esc(t.foundDate||'')} · 指派给 ${esc(assignee)}</div>
      ${t.deadline ? `<div class="task-dl">截止 ${esc(t.deadline)}</div>` : ''}
    </div>`;
  }).join('');
}
function newTaskModal() {
  const pg = document.getElementById('page');
  pg.innerHTML = `
    <div class="mod-head"><b>＋ 新建巡视任务</b><small>填写后保存即上云</small></div>
    <div class="form-card">
      <label class="fld"><span>问题描述 *</span><input id="tk-title"></label>
      <label class="fld"><span>楼栋</span><input id="tk-building" placeholder="如 7 栋"></label>
      <label class="fld"><span>单元</span><input id="tk-unit" placeholder="如 2 单元"></label>
      <label class="fld"><span>指派人</span><select id="tk-assignee">${userOptions('')}</select></label>
      <label class="fld"><span>截止时间</span><input id="tk-deadline" type="date"></label>
      <div class="form-btns">
        <button class="btn btn-ghost" id="tk-cancel">取消</button>
        <button class="btn btn-red" id="tk-save">保存</button>
      </div>
    </div>`;
  document.getElementById('tk-cancel').onclick = () => { CUR_TAB = 'home'; openModule('patrol'); };
  document.getElementById('tk-save').onclick = async () => {
    const title = document.getElementById('tk-title').value.trim();
    if (!title) { toast('请填写问题描述', true); return; }
    const id = 'tk_' + Date.now();
    const t = { id, title, building: document.getElementById('tk-building').value.trim(), unit: document.getElementById('tk-unit').value.trim(),
      status: 't_found', assigneeId: document.getElementById('tk-assignee').value, creatorId: ME.id, created: nowStr(),
      deadline: document.getElementById('tk-deadline').value, photoCount: 0, photoPaths: [] };
    await api('upsertOne', { kind: 'tasks', row: t });
    toast('已保存巡视任务');
    await pullAll(); CUR_TAB = 'home'; openModule('patrol');
  };
}

/* ============================================================
 * 内部派工单
 * ============================================================ */
function renderOrders() {
  const pg = document.getElementById('page');
  const orders = getTable('orders');
  const open = orders.filter(o => o.status !== 'wo_verified');
  pg.innerHTML = `
    <div class="mod-head" style="--mc:#3D8BF2"><b>🔧 内部派工单</b><small>共 ${orders.length} 单 · 处理中 ${open.length} 单</small></div>
    <div id="o-list">${orderList(orders)}</div>`;
}
function orderList(rows) {
  if (!rows.length) return '<div class="empty">没有工单</div>';
  return rows.slice(0, 80).map(o => {
    const creator = (getTableRaw('users').find(u => u.id === o.creatorId) || {}).name || '';
    const assignee = (getTableRaw('users').find(u => u.id === o.assigneeId) || {}).name || '未指派';
    const mine = o.assigneeId === ME.id;
    return `<div class="order-card ${mine ? 'mine' : ''}">
      <div class="order-top"><b>${esc(o.content)}</b><span class="tag" style="--c:${tagColor(o.status)}">${WO_STATUS[o.status]||o.status}</span></div>
      <div class="task-meta">单号 ${esc(o.serial||o.id)} · 房号 ${esc(o.room||'')} · 开单 ${esc(creator)} → ${esc(assignee)}${mine ? ' <b class="mine-tag">（我）</b>' : ''}</div>
      ${o.status === 'wo_done' ? `<div class="task-dl">费用 ${esc(o.fee||'')} 元 · 满意度 ${esc(o.satisfaction||'—')}</div>` : ''}
    </div>`;
  }).join('');
}

/* ============================================================
 * 车辆管理（机动车 / 非机动车）
 * ============================================================ */
function renderVehicle() {
  const pg = document.getElementById('page');
  pg.innerHTML = `
    <div class="mod-head" style="--mc:#3D8BF2"><b>🚗 车辆管理</b><small>机动车 / 非机动车台账</small></div>
    <div class="filter-bar">
      <button class="fbtn on" data-v="motor">机动车</button>
      <button class="fbtn" data-v="nonmotor">非机动车</button>
    </div>
    <div id="v-list"></div>`;
  const refreshV = () => {
    const on = document.querySelector('[data-v].on');
    document.getElementById('v-list').innerHTML = (on && on.dataset.v === 'nonmotor') ? nonmotorList() : motorList();
    bindVehicleEdit();
  };
  pg.querySelectorAll('[data-v]').forEach(b => b.onclick = () => {
    pg.querySelectorAll('[data-v]').forEach(x => x.classList.remove('on')); b.classList.add('on'); refreshV();
  });
  refreshV();
}
function vehicleDupCheck(rows, plate, ignorePk) {
  const pk = plateKey(plate);
  if (!pk) return false;
  return rows.some(v => plateKey(v.plateNumber || '') === pk && (v.id || plateKey(v.plateNumber||'')) !== ignorePk);
}
function motorList() {
  const rows = getTable('vehicles');
  if (!rows.length) return '<div class="empty">暂无机动车台账</div>';
  let html = rows.map(v => `<div class="v-card">
    <div class="v-plate">${esc(v.plateNumber)}</div>
    <div class="v-meta">${esc(v.vehicleType||'')} · ${esc(v.ownerName||'')} ${esc(v.phone||'')}</div>
    <div class="v-meta">${esc(v.room||'')}</div>
    ${isAdmin(ME) ? `<button class="btn btn-ghost v-edit" data-vid="${esc(v.id||plateKey(v.plateNumber))}">✎ 编辑</button>` : ''}
  </div>`).join('');
  return `<div class="v-grid">${html}</div>`;
}
function nonmotorList() {
  const rows = getTable('nonmotorVehicles');
  if (!rows.length) return '<div class="empty">暂无非机动车台账</div>';
  let html = rows.map(v => `<div class="v-card">
    <div class="v-plate">${esc(v.plateNumber || v.selfCode || '未登记')}</div>
    <div class="v-meta">${esc(v.vehicleType||'电动自行车')} ${v.selfCode ? '· 自编 '+esc(v.selfCode) : ''}</div>
    <div class="v-meta">${esc(v.ownerName||'')} ${esc(v.phone||'')}</div>
    ${isAdmin(ME) ? `<button class="btn btn-ghost v-edit" data-vid="${esc(v.id)}" data-nm="1">✎ 编辑</button>` : ''}
  </div>`).join('');
  return `<div class="v-grid">${html}</div>`;
}

/* ---------- 车辆编辑弹窗（含车牌去重） ---------- */
function bindVehicleEdit() {
  document.querySelectorAll('.v-edit').forEach(b => b.onclick = () => vehicleEdit(b.dataset.vid, b.dataset.nm === '1'));
}
function vehicleEdit(id, isNm) {
  const pg = document.getElementById('page');
  const rows = isNm ? getTable('nonmotorVehicles') : getTable('vehicles');
  const v = rows.find(x => (x.id || plateKey(x.plateNumber||'')) === id);
  if (!v) { toast('记录不存在', true); return; }
  const cats = isNm ? NONMOTOR_CATS : VEHICLE_CATS;
  const selfField = isNm ? `<label class="fld"><span>自编编号</span><input id="v-self" value="${esc(v.selfCode||'')}"></label>` : '';
  const plateLabel = isNm ? '车牌号码' : '车牌号';
  pg.innerHTML = `
    <div class="mod-head" style="--mc:${isNm?'#1FB573':'#3D8BF2'}"><b>✎ 编辑${isNm?'非机动车':'机动车'}</b><small>车牌号可改，重复会被拦</small></div>
    <div class="form-card">
      <label class="fld"><span>车辆类型</span><select id="v-type">${cats.map(c => `<option ${c===(v.vehicleType||cats[0])?'selected':''}>${c}</option>`).join('')}</select></label>
      <label class="fld"><span>${plateLabel} *</span><input id="v-plate" value="${esc(v.plateNumber||'')}"></label>
      ${selfField}
      <label class="fld"><span>车主姓名</span><input id="v-owner" value="${esc(v.ownerName||'')}"></label>
      <label class="fld"><span>联系电话</span><input id="v-phone" value="${esc(v.phone||'')}"></label>
      <label class="fld"><span>地址/房号</span><input id="v-room" value="${esc(v.room||'')}"></label>
      <div class="form-btns">
        <button class="btn btn-ghost" id="v-cancel">取消</button>
        <button class="btn btn-red" id="v-save">保存</button>
      </div>
    </div>`;
  document.getElementById('v-cancel').onclick = () => openModule('vehicle');
  document.getElementById('v-save').onclick = async () => {
    const newPlate = document.getElementById('v-plate').value.trim();
    const newSelf = isNm ? document.getElementById('v-self').value.trim() : '';
    const owner = document.getElementById('v-owner').value.trim();
    const phone = document.getElementById('v-phone').value.trim();
    const room = document.getElementById('v-room').value.trim();
    const type = document.getElementById('v-type').value;
    if (!isNm && !newPlate) { toast('车牌号不能为空', true); return; }
    if (isNm && !newPlate && !newSelf) { toast('车牌号与自编编号至少填一项', true); return; }
    // 去重校验
    if (!isNm && vehicleDupCheck(getTable('vehicles'), newPlate, v.id)) { toast('车牌已存在，请检查', true); return; }
    if (isNm) {
      const p = plateKey(newPlate), s = plateKey(newSelf);
      const dup = (p && getTable('nonmotorVehicles').some(x => (x.id===p||plateKey(x.plateNumber||'')===p) && x.id!==v.id))
        || (s && getTable('nonmotorVehicles').some(x => x.id === ('SELF-'+s) && x.id!==v.id));
      if (dup) { toast('车牌已存在，请检查', true); return; }
    }
    const kind = isNm ? 'nonmotorVehicles' : 'vehicles';
    const newPk = isNm ? (newPlate ? plateKey(newPlate) : (newSelf ? 'SELF-'+plateKey(newSelf) : v.id)) : plateKey(newPlate);
    // 若 pk 变了先删旧
    if (newPk !== v.id && v.id) { await api('remove', { kind, id: v.id }); }
    const row = { id: newPk || v.id, vehicleType: type, plateNumber: newPlate, ownerName: owner, phone, room };
    if (isNm) { row.selfCode = newSelf; row.importedAt = v.importedAt || nowStr(); }
    if (!isNm) { row.registerDate = v.registerDate || nowStr(); row.importedAt = v.importedAt || nowStr(); }
    await api('upsertOne', { kind, row });
    toast(isNm ? '已更新' : '已更新，车牌改为 ' + newPlate);
    await pullAll(); openModule('vehicle');
  };
}

/* ============================================================
 * 专项治理台账（6 类）
 * ============================================================ */
const SPECIAL_TYPES = ['违停车辆','非机动车乱停','堆物占道','群租房','违建','装修'];
function renderSpecial() {
  const pg = document.getElementById('page');
  const sp = getTable('special');
  pg.innerHTML = `
    <div class="mod-head" style="--mc:#1FB573"><b>📋 专项治理台账</b><small>共 ${sp.length} 条</small></div>
    <div class="filter-bar" id="s-filter">
      ${['全部'].concat(SPECIAL_TYPES).map((t,i) => `<button class="fbtn ${i===0?'on':''}" data-t="${esc(t)}">${t}</button>`).join('')}
    </div>
    <div id="s-list">${specialList(sp, '全部')}</div>`;
  pg.querySelectorAll('#s-filter .fbtn').forEach(b => b.onclick = () => {
    pg.querySelectorAll('#s-filter .fbtn').forEach(x => x.classList.remove('on')); b.classList.add('on');
    const t = b.dataset.t;
    document.getElementById('s-list').innerHTML = specialList(sp, t);
  });
}
function specialList(rows, filter) {
  let rs = filter === '全部' ? rows : rows.filter(r => (r.bizType||r.title||'').includes(filter));
  if (!rs.length) return '<div class="empty">暂无该类记录</div>';
  return rs.slice(0, 60).map(r => `<div class="task-card">
    <div class="task-top"><b>${esc(r.bizType||r.title||'专项')}</b><span class="tag">${esc(r.status||'—')}</span></div>
    <div class="task-meta">${esc(r.location||'')} · ${esc(r.foundDate||'')}</div>
  </div>`).join('');
}

/* ============================================================
 * 分公司管理（安全 + 环保）
 * ============================================================ */
function renderBranch() {
  const pg = document.getElementById('page');
  if (!canSeeProject(ME, CUR_PROJECT)) { pg.innerHTML = '<div class="empty">当前账号未授权该分公司项目</div>'; return; }
  const fc = getTable('fireChecklist').filter(r => r.project === CUR_PROJECT);
  const fh = getTable('fireHazards').filter(r => r.project === CUR_PROJECT);
  const ei = getTable('envItems').filter(r => r.project === CUR_PROJECT);
  const ec = getTable('envContracts').filter(r => r.project === CUR_PROJECT);
  const pname = (BRANCH_PROJECTS.find(p => p.key === CUR_PROJECT)||{}).name || CUR_PROJECT;
  pg.innerHTML = `
    <div class="mod-head" style="--mc:#E85C5C"><b>🔥 分公司管理 · ${esc(pname)}</b><small>安全履职 + 隐患闭环 + 环保</small></div>
    <div class="home-sec">
      <div class="stat-cards">
        <div class="stat-card"><b>${fc.length}</b><small>消防履职</small></div>
        <div class="stat-card"><b>${fh.length}</b><small>隐患</small></div>
        <div class="stat-card"><b>${ei.length}</b><small>环保项目</small></div>
        <div class="stat-card"><b>${ec.length}</b><small>环保合同</small></div>
      </div>
      ${renderList('消防履职记录', fc, 'task')}
      ${renderList('安全隐患', fh, 'task')}
      ${renderList('环保工程项目', ei, 'task')}
      ${renderList('环保合同', ec, 'task')}
      ${fc.length+fh.length+ei.length+ec.length===0 ? '<div class="empty">该项目暂无数据</div>' : ''}
    </div>`;
}

/* ============================================================
 * 特种作业审批
 * ============================================================ */
function renderSpecialOps() {
  const pg = document.getElementById('page');
  const ops = getTable('specialOps');
  const byP = ops.filter(o => o.project === CUR_PROJECT);
  pg.innerHTML = `
    <div class="mod-head" style="--mc:#8E44AD"><b>🦺 特种作业审批</b><small>共 ${byP.length} 单（当前项目）</small></div>
    <div>${byP.slice(0,60).map(o => {
      const st = { pending:'待批复', approved:'已批复', rejected:'已驳回', building:'施工中', done:'已验收' };
      return `<div class="task-card"><div class="task-top"><b>${esc(o.permitNo||o.opLabel||o.id)}</b><span class="tag">${st[o.status]||o.status}</span></div>
      <div class="task-meta">项目 ${esc(o.project||'')} · ${esc(o.submittedBy||'')} · ${esc(o.submittedAt||'')}</div></div>`;
    }).join('') || '<div class="empty">该项目暂无特种作业</div>'}</div>`;
}

/* ---------- 通用辅助 ---------- */
function tagColor(status) {
  if (status === 'wo_verified' || status === 't_done' || status === 'done') return '#1FB573';
  if (status === 'wo_rejected' || status === 't_rejected' || status === 'rejected') return '#D4302B';
  if (status === 'wo_done' || status === 't_review' || status === 'approved' || status === 'building') return '#E8912C';
  return '#3D8BF2';
}
function userOptions(sel) {
  const users = getTableRaw('users').filter(u => !u.deleted);
  return users.map(u => `<option value="${esc(u.id)}" ${u.id===sel?'selected':''}>${esc(u.name)}</option>`).join('');
}
