/**
 * paibanApi —— 悦和园社区物业日常巡查派单系统 · 云端数据接口
 *
 * 部署环境：yueheyuan-app-d5ghab1v885d5f838（独立新环境）
 * 说明：与画布环境(yueheyuanshuju)、接诉即办环境(zzfzzf180)彻底隔离，互不读写。
 *
 * 调用方式：App 通过 HTTP 网关地址 POST JSON；也可 Event 方式直接 invoke 调试。
 * action:
 *   ping    健康检查
 *   poll    轻量轮询摘要（前台提示音用）-> {tasks, orders, pendingUsers, pendingResets, pendingOps}
 *   pull    拉取全量数据 -> {users, tasks, orders}
 *   push    整表 upsert（按 id 覆盖，App 的 camelCase 自动转 PG snake_case）
 *   remove  软删除单条（kind + id）
 *   listDeleted / restoreDeleted  查询、恢复误删记录（kind + ids）
 *   uploadPhoto 上传一张水印照片(base64)到 PG 表 paiban_photos -> {fileID:'cimg://id', url}
 *   uploadPhotoChunk 分片上传一片（网关 body 上限约 100KB，大照片必须分片）
 *   finishPhotoUpload 合并所有分片为一张正式照片 -> {fileID, url}
 *   photoUrls 批量按 fileID 取照片 dataURL（本环境纯PG，云存储API不可用，改存PG表）
 *   deletePhoto 删除 PG 表照片记录
 *   govPush 把巡视工单推到画布综合治理看板（单向推送，需配置 GOV_SYNC_URL）
 */
const cloud = require('@cloudbase/node-sdk');
const { SCENES, buildScanPrompt } = require('./compliance_rules');

// AI 视觉分析可能需要 10~40 秒，SDK 超时给足（云函数自身超时 60 秒）
const app = cloud.init({ env: cloud.SYMBOL_CURRENT_ENV, timeout: 55000 });
const db = app.rdb();

const TABLE = {
  users: 'app_users', tasks: 'patrol_tasks', orders: 'work_orders',
  special: 'special_tickets', renoLedger: 'reno_ledger',
  vehicles: 'vehicles', nonmotorVehicles: 'nonmotor_ledger',
  fireChecklist: 'fire_checklist', fireHazards: 'fire_hazards',
  specialOps: 'special_ops', passwordResets: 'password_resets',
  // 分公司环保（新增表，建表脚本 20261125150000 之前调用会优雅跳过）
  envItems: 'env_items', envContracts: 'env_contracts',
  govTickets: 'gov_tickets', // 综合治理台账（v15.2 起 App 可录入，超管专属）
};

// App(camelCase) -> PG(snake_case)
const FIELD_MAP = {
  users: { permPatrol: 'perm_patrol', permInternal: 'perm_internal', perms: 'perms', branchProjects: 'branch_projects' },
  passwordResets: {
    userId: 'user_id', userName: 'user_name', newPassword: 'new_password',
    appliedAt: 'applied_at', reviewedBy: 'reviewed_by', reviewedAt: 'reviewed_at',
    reviewNote: 'review_note',
  },
  tasks: {
    foundDate: 'found_date', foundTime: 'found_time', assigneeId: 'assignee_id',
    reviewDate: 'review_date', creatorId: 'creator_id', photoCount: 'photo_count',
    photoPaths: 'photo_paths',
  },
  orders: {
    creatorId: 'creator_id', assigneeId: 'assignee_id', reportTime: 'report_time',
    acceptTime: 'accept_time', arriveTime: 'arrive_time', finishTime: 'finish_time',
    feeUpper: 'fee_upper', ownerSign: 'owner_sign', photoCount: 'photo_count',
    photoPaths: 'photo_paths', reportPhotoPaths: 'report_photo_paths',
    verifyTime: 'verify_time', verifyNote: 'verify_note',
  },
  special: {
    bizType: 'biz_type', foundDate: 'found_date', foundTime: 'found_time',
    photoPaths: 'photo_paths', assigneeId: 'assignee_id', assigneeName: 'assignee_name',
    creatorId: 'creator_id', resultPhotos: 'result_photos', closeTime: 'close_time',
    stagePhotos: 'stage_photos',
  },
  renoLedger: {
    roomNorm: 'room_norm', ownerName: 'owner_name', periodRaw: 'period_raw',
    workStart: 'work_start', workEnd: 'work_end', workYear: 'work_year',
    importedAt: 'imported_at',
  },
  vehicles: {
    plateNumber: 'plate_number', vehicleType: 'vehicle_type',
    ownerName: 'owner_name', registerDate: 'register_date', importedAt: 'imported_at',
  },
  nonmotorVehicles: {
    vehicleType: 'vehicle_type', plateNumber: 'plate_number', selfCode: 'self_code',
    ownerName: 'owner_name', importedAt: 'imported_at',
  },
  fireChecklist: {
    doneAt: 'done_at', hasIssue: 'has_issue', issueDesc: 'issue_desc',
    byId: 'by_id', byName: 'by_name', pdfs: 'pdfs', pdfNames: 'pdf_names',
  },
  fireHazards: {
    no: 'hazard_no', desc: 'hazard_desc',
    deadlineDays: 'deadline_days', assigneeId: 'assignee_id', assigneeName: 'assignee_name',
    foundAt: 'found_at', foundById: 'found_by_id', foundByName: 'found_by_name',
    sourceType: 'source_type', sourceCode: 'source_code', sourceLabel: 'source_label',
    rectifyPhotos: 'rectify_photos', rectifyNote: 'rectify_note', rectifyAt: 'rectify_at',
    rectifyById: 'rectify_by_id', rectifyByName: 'rectify_by_name',
    reviewNote: 'review_note', reviewAt: 'review_at', reviewById: 'review_by_id',
    reviewByName: 'review_by_name',
  },
  specialOps: {
    desc: 'op_desc', // desc 是 PG 保留字，落库用 op_desc
    permitNo: 'permit_no', opType: 'op_type', opLabel: 'op_label',
    contractor: 'contractor_name', contactPerson: 'contact_person', contactPhone: 'contact_phone',
    safetyOfficer: 'safety_officer', startDate: 'start_date', endDate: 'end_date',
    submittedBy: 'submitted_by', submittedAt: 'submitted_at',
    approvedBy: 'approved_by', approvedAt: 'approved_at', rejectReason: 'reject_reason', rejectDocs: 'reject_docs',
    startedBy: 'started_by', startedAt: 'started_at',
    completedBy: 'completed_by', completedAt: 'completed_at', completionNote: 'completion_note',
    completionPhotos: 'completion_photos', docPhotos: 'doc_photos',
  },
  govTickets: {
    ticketNo: 'ticket_no', assigneeName: 'assignee_name',
    importedAt: 'imported_at', photoUrls: 'photo_urls',
    // App 本地录入扩展字段
    bizFields: 'biz_fields', createdBy: 'created_by',
    createdAt: 'created_at', updatedAt: 'updated_at',
  },
};
// PG(snake_case) -> App(camelCase)
const REV_MAP = {};
for (const kind of Object.keys(FIELD_MAP)) {
  REV_MAP[kind] = {};
  for (const [c, s] of Object.entries(FIELD_MAP[kind])) REV_MAP[kind][s] = c;
}
const JSON_COLS = new Set(['photo_paths', 'report_photo_paths', 'feedback', 'review', 'fields', 'result_photos', 'stage_photos', 'photos', 'rectify_photos', 'history', 'pdfs', 'pdf_names', 'completion_photos', 'doc_photos', 'perms', 'branch_projects', 'reject_docs', 'raw', 'photo_urls', 'biz_fields']);

/** 环保表专用字段（表未创建时 pullTable 走单表分支才用到） */
const ENV_COLS = new Set(['photos', 'pdfs', 'pdf_names']);

function toRow(kind, obj) {
  const m = FIELD_MAP[kind] || {};
  const row = {};
  for (const k of Object.keys(obj || {})) {
    if (k === 'deleted' || k === 'updated_at' || k === 'updatedAt') continue;
    const col = m[k] || k;
    let v = obj[k];
    if (v === undefined) v = null;
    if (JSON_COLS.has(col) && v != null && typeof v !== 'string') {
      try { v = JSON.stringify(v); } catch (e) { v = null; }
    }
    row[col] = v;
  }
  // 关键：写入即恢复可见。upsert 复用旧 id 时不能保留历史 deleted 标记，
  // 否则「删单后同号新建」会被 pull 再当墓碑清掉（工单刷新后消失）。
  row.deleted = false;
  return row;
}

function fromRow(kind, row) {
  const m = REV_MAP[kind] || {};
  const out = {};
  for (const [k, v] of Object.entries(row || {})) {
    if (k === 'updated_at' || k === 'deleted') continue;
    let val = v;
    if (JSON_COLS.has(k) && typeof val === 'string') {
      try { val = JSON.parse(val); } catch (e) { val = []; }
    }
    out[m[k] || k] = val;
  }
  return out;
}

function parseBody(event) {
  let b = (event && event.body) != null ? event.body : event;
  if (typeof b === 'string') { try { b = JSON.parse(b); } catch (e) { b = {}; } }
  if (!b || typeof b !== 'object') b = {};
  const qs = (event && event.queryStringParameters) || {};
  if (!b.action && qs.action) b.action = qs.action;
  return b;
}

function ok(data) { return { success: true, data: data === undefined ? null : data }; }
function fail(msg, code) { return { success: false, message: String(msg), code: code || 'ERROR' }; }

// ---- 照片：存 PG 表 paiban_photos（本环境为纯 PostgreSQL，云存储 uploadFile 不可用）----
// 约定：photoPaths 数组里的元素要么是本地路径(/data/...)，要么是云图 ID(cimg://...)
// 只有 cimg:// 开头的需要去 PG 表取 base64。
const CIMG = 'cimg://';
function isCloudImg(p) { return typeof p === 'string' && p.indexOf(CIMG) === 0; }
function imgId(p) { return p.slice(CIMG.length); }

/** 从一条记录里收集所有云图 ID（含反馈/复查里的照片） */
function collectImgIDs(obj, set) {
  if (!obj || typeof obj !== 'object') return;
  for (const k of Object.keys(obj)) {
    const v = obj[k];
    if ((k === 'photoPaths' || k === 'photo_paths' || k === 'reportPhotoPaths' || k === 'report_photo_paths' || k === 'photos' || k === 'rectifyPhotos' || k === 'rectify_photos' || k === 'pdfs' || k === 'completionPhotos' || k === 'completion_photos') && Array.isArray(v)) {
      for (const p of v) if (isCloudImg(p)) set.add(imgId(p));
    } else if ((k === 'stagePhotos' || k === 'stage_photos' || k === 'docPhotos' || k === 'doc_photos') && v && typeof v === 'object') {
      for (const key of Object.keys(v)) {
        const arr = v[key];
        if (Array.isArray(arr)) for (const p of arr) if (isCloudImg(p)) set.add(imgId(p));
      }
    } else if (v && typeof v === 'object') {
      collectImgIDs(v, set);
    }
  }
}

/** 批量按 ID 从 PG 取 base64；返回 {cimg://id: 'data:image/jpeg;base64,...'} */
async function resolveUrls(imgIDs) {
  const src = imgIDs instanceof Set ? Array.from(imgIDs) : (Array.isArray(imgIDs) ? imgIDs : []);
  const ids = Array.from(new Set(src.filter(x => typeof x === 'string' && x)));
  const map = {};
  for (let i = 0; i < ids.length; i += 40) {
    const chunk = ids.slice(i, i + 40);
    try {
      const { data, error } = await db.from('paiban_photos').select('id,b64,content_type').in('id', chunk);
      if (error) { console.error('[paibanApi] 读照片失败:', error.message || error); continue; }
      for (const row of (data || [])) {
        if (row && row.id && row.b64) map[CIMG + row.id] = `data:${row.content_type || 'image/jpeg'};base64,${row.b64}`;
      }
    } catch (e) {
      console.error('[paibanApi] 读照片异常:', e && e.message || e);
    }
  }
  return map;
}

/** 分页拉取整张表 */
async function fetchAll(kind) {
  const table = TABLE[kind];
  const out = [];
  const LIMIT = 500;
  let from = 0;
  for (let page = 0; page < 40; page++) {
    const { data, error } = await db.from(table).select('*').range(from, from + LIMIT - 1);
    if (error) throw new Error(kind + ' 读取失败: ' + (error.message || JSON.stringify(error)));
    const rows = data || [];
    out.push(...rows);
    if (rows.length < LIMIT) break;
    from += LIMIT;
  }
  return out;
}

// ---- 拍照合规扫描：调用 CloudBase AI 多模态模型，按物业标准库逐项核查 ----
// 多模态候选模型组：个人版不消耗套餐资源点，优先命中自定义免费视觉模型组
// 按顺序逐组逐模型探测，命中第一个真正支持图片输入的即可
const SCAN_MODEL_GROUPS = [
  { group: 'zhipu-vision', models: ['glm-4.6v-flash', 'glm-4v-flash'] },
  { group: 'hunyuan-exp', models: ['hy4-flash', 'hy4'] },
  { group: 'cloudbase', models: [
    'hy4-flash', 'glm-5.3-flash', 'deepseek-v4.1-flash', 'qwen4-max',
  ] },
];
const SCAN_DISCLAIMER = 'AI 辅助识别，须现场人工复核确认；不作为合规证明或免责依据';

async function callScanModel(messages) {
  const ai = app.ai();
  const errors = [];
  for (const g of SCAN_MODEL_GROUPS) {
    let model;
    try { model = ai.createModel(g.group); }
    catch (e) { errors.push(g.group + ': ' + (e && e.message || String(e))); continue; }
    for (const name of g.models) {
      try {
        const res = await model.generateText({ model: name, messages, temperature: 0.1 });
        const text = (res && res.text) || '';
        if (text) return { text, model: name, group: g.group };
        errors.push(g.group + '/' + name + ': 空返回');
      } catch (e) {
        const detail = (e && e.response && (e.response.data || e.response.statusText)) || (e && e.data) || (e && e.code) || '';
        errors.push(g.group + '/' + name + ': ' + ((e && e.message) || String(e)) + (detail ? ' [' + JSON.stringify(detail).slice(0, 300) + ']' : ''));
      }
    }
  }
  const err = new Error('视觉模型不可用: ' + errors.join(' | '));
  err.code = 'AI_UNAVAILABLE';
  err.raw = errors[0] || '';
  throw err;
}

function parseScanJson(text) {
  let s = String(text || '').trim();
  const fence = s.match(/```(?:json)?\s*([\s\S]*?)```/i);
  if (fence) s = fence[1].trim();
  const a = s.indexOf('{'), b = s.lastIndexOf('}');
  if (a < 0 || b <= a) throw new Error('模型未返回 JSON: ' + s.slice(0, 120));
  const obj = JSON.parse(s.slice(a, b + 1));
  const issues = (Array.isArray(obj.issues) ? obj.issues : []).map(x => ({
    item: String(x.item || '检查项'),
    observed: String(x.observed || ''),
    violation: String(x.violation || ''),
    basis: String(x.basis || '物业安全管理制度'),
    fix: String(x.fix || ''),
    dept: ['客服部', '工程部', '秩维部'].includes(x.dept) ? x.dept : '工程部',
    severity: ['high', 'mid', 'low'].includes(x.severity) ? x.severity : 'mid',
  }));
  return {
    sceneCode: String(obj.sceneCode || 'general'),
    sceneName: String(obj.sceneName || '通用物业安全检查'),
    summary: String(obj.summary || ''),
    issues,
    okItems: (Array.isArray(obj.okItems) ? obj.okItems : []).map(String),
    uncertain: (Array.isArray(obj.uncertain) ? obj.uncertain : []).map(String),
  };
}

exports.main = async (event) => {
  const body = parseBody(event);
  const action = body.action || 'ping';
  console.log('[paibanApi] action =', action);
  try {
    if (action === 'ping') {
      return ok({ pong: Date.now(), env: process.env.SYMBOL_CURRENT_ENV || 'current' });
    }

    // 轻量轮询：只返回派单摘要（不拉照片/其他表），供 App 前台每 20 秒检查"有没有派给我的新单"
    // 关键：poll 也返回"已删除 id（墓碑）"，这样别的设备删单后，本机无需等全量 pull 就能立即移除本地工单。
    if (action === 'poll') {
      const [tr, or] = await Promise.all([
        db.from(TABLE.tasks).select('id,assignee_id,creator_id,title,status,deleted').range(0, 499),
        db.from(TABLE.orders).select('id,assignee_id,creator_id,room,content,status,deleted').range(0, 499),
      ]);
      if (tr.error) throw new Error('poll tasks: ' + (tr.error.message || JSON.stringify(tr.error)));
      if (or.error) throw new Error('poll orders: ' + (or.error.message || JSON.stringify(or.error)));
      const tasks = (tr.data || []).filter(r => !r.deleted).map(r => ({
        id: r.id, assigneeId: r.assignee_id || '', creatorId: r.creator_id || '',
        title: r.title || '', status: r.status || '',
      }));
      const orders = (or.data || []).filter(r => !r.deleted).map(r => ({
        id: r.id, assigneeId: r.assignee_id || '', creatorId: r.creator_id || '',
        title: r.content || ('派工单 ' + (r.room || '')), status: r.status || '',
      }));
      // 墓碑：本轮查到的已软删 id（含特种作业），供 App 立即清本地，解决"这边删了别人还在"
      const deleted = {
        tasks: (tr.data || []).filter(r => r.deleted).map(r => r.id),
        orders: (or.data || []).filter(r => r.deleted).map(r => r.id),
        specialOps: [],
      };
      // 待审核注册 + 待审批密码重置 + 待审批特种作业：给管理员端响铃/红条用
      let pendingUsers = [], pendingResets = [], pendingOps = [], specialOpStatus = [];
      try {
        const ur = await db.from(TABLE.users).select('id,name,dept,phone,approved,deleted,updated_at').range(0, 199);
        pendingUsers = (ur.data || []).filter(r => !r.deleted && r.approved === false).map(r => ({
          id: r.id, name: r.name || '', dept: r.dept || '', appliedAt: r.updated_at || '',
        }));
      } catch (e) {}
      try {
        const pr = await db.from(TABLE.passwordResets).select('id,user_name,status,deleted,applied_at').range(0, 199);
        pendingResets = (pr.data || []).filter(r => !r.deleted && r.status === 'pending').map(r => ({
          id: r.id, name: r.user_name || '', appliedAt: r.applied_at || '',
        }));
      } catch (e) {}
      try {
        const so = await db.from(TABLE.specialOps).select('id,permit_no,op_label,project,status,deleted,submitted_at,submitted_by').range(0, 199);
        pendingOps = (so.data || []).filter(r => !r.deleted && r.status === 'pending').map(r => ({
          id: r.id, title: r.permit_no || r.op_label || '', appliedAt: r.submitted_at || '',
        }));
        deleted.specialOps = (so.data || []).filter(r => r.deleted).map(r => r.id);
        // 全部未删特作的状态摘要：供提交方检测「审批通过/驳回」状态变化并即时同步
        specialOpStatus = (so.data || []).filter(r => !r.deleted).map(r => ({
          id: r.id, status: r.status || '', submittedBy: r.submitted_by || '',
          title: r.permit_no || r.op_label || '',
        }));
      } catch (e) {}
      return ok({ tasks, orders, pendingUsers, pendingResets, pendingOps, specialOpStatus, deleted, serverTime: Date.now() });
    }

    if (action === 'pull') {
      // 单表拉取（分公司环保 envItems / envContracts；表未创建时返回 {table:null}，App 保留本地数据）
      if (body.table === 'envItems' || body.table === 'envContracts') {
        try {
          const rows = await fetchAll(body.table);
          const out = rows.filter(r => !r.deleted).map(r => fromRow(body.table, r));
          for (const o of out) {
            for (const k of ENV_COLS) {
              if (typeof o[k] === 'string') { try { o[k] = JSON.parse(o[k]); } catch (e) { o[k] = []; } }
            }
          }
          return ok({ [body.table]: out });
        } catch (e) {
          console.warn('[paibanApi] 环保单表拉取失败（表可能未创建）:', e && e.message || e);
          return ok({ [body.table]: null });
        }
      }
      // 分批串行拉表：11 张表一次性全并发会在冷启动时撞数据库连接上限（偶发 connect timeout），
      // 每批 3 张并行、批间串行，既稳又快。
      const fetched = {};
      const kinds = ['users','tasks','orders','special','renoLedger','vehicles','nonmotorVehicles','fireChecklist','fireHazards','specialOps','passwordResets'];
      for (let i = 0; i < kinds.length; i += 3) {
        const batch = kinds.slice(i, i + 3);
        const rows = await Promise.all(batch.map(k => fetchAll(k)));
        batch.forEach((k, j) => { fetched[k] = rows[j]; });
      }
      const { users, tasks, orders, special, renoLedger, vehicles, nonmotorVehicles, fireChecklist, fireHazards, specialOps, passwordResets } = fetched;
      // 墓碑 id 单列出来，App 据此删除本地记录
      const deleted = {
        users: users.filter(r => r.deleted).map(r => r.id),
        tasks: tasks.filter(r => r.deleted).map(r => r.id),
        orders: orders.filter(r => r.deleted).map(r => r.id),
        special: special.filter(r => r.deleted).map(r => r.id),
        renoLedger: renoLedger.filter(r => r.deleted).map(r => r.id),
        vehicles: vehicles.filter(r => r.deleted).map(r => r.id),
        nonmotorVehicles: nonmotorVehicles.filter(r => r.deleted).map(r => r.id),
        fireChecklist: fireChecklist.filter(r => r.deleted).map(r => r.id),
        fireHazards: fireHazards.filter(r => r.deleted).map(r => r.id),
        specialOps: specialOps.filter(r => r.deleted).map(r => r.id),
        passwordResets: passwordResets.filter(r => r.deleted).map(r => r.id),
      };
      const outUsers = users.filter(r => !r.deleted).map(r => fromRow('users', r));
      const outTasks = tasks.filter(r => !r.deleted).map(r => fromRow('tasks', r));
      const outOrders = orders.filter(r => !r.deleted).map(r => fromRow('orders', r));
      const outSpecial = special.filter(r => !r.deleted).map(r => fromRow('special', r));
      const outReno = renoLedger.filter(r => !r.deleted).map(r => fromRow('renoLedger', r));
      const outVehicles = vehicles.filter(r => !r.deleted).map(r => fromRow('vehicles', r));
      const outNonmotor = nonmotorVehicles.filter(r => !r.deleted).map(r => fromRow('nonmotorVehicles', r));
      const outFireChecklist = fireChecklist.filter(r => !r.deleted).map(r => fromRow('fireChecklist', r));
      const outFireHazards = fireHazards.filter(r => !r.deleted).map(r => fromRow('fireHazards', r));
      const outSpecialOps = specialOps.filter(r => !r.deleted).map(r => fromRow('specialOps', r));
      const outPasswordResets = passwordResets.filter(r => !r.deleted).map(r => fromRow('passwordResets', r));
      // ⚠️ 不再把全量照片 base64 塞进 pull 响应：照片攒多后整体响应超过网关上限，
      // 直接导致 pull 504 Gateway Timeout —— 删除墓碑 / 状态 / 新申请全部同步失败
      // （表现：有提醒但看不到内容、删了别人还在、处理完仍显示待接单）。
      // 照片显示由 PhotoImage、PDF 预览、Excel 导出各自按需单张补拉（action=photoUrls），
      // 这里返回空对象保持字段兼容即可。
      const photoUrls = {};
      return ok({
        users: outUsers,
        tasks: outTasks,
        orders: outOrders,
        special: outSpecial,
        renoLedger: outReno,
        vehicles: outVehicles,
        nonmotorVehicles: outNonmotor,
        fireChecklist: outFireChecklist,
        fireHazards: outFireHazards,
        specialOps: outSpecialOps,
        passwordResets: outPasswordResets,
        deleted,
        photoUrls,
        serverTime: Date.now(),
      });
    }

    // 墓碑保护：查出该表已删除 id，旧设备本地残留的"幽灵单"不得把墓碑复活。
    // 这是「我删了、别人手机还在」的根因防线：toRow() 强制 deleted=false，
    // 若无此过滤，任何一台未同步删除的设备推整表就会把已删记录写回可见。
    async function tombstonedSet(kind, ids) {
      const table = TABLE[kind];
      if (!table || !ids || !ids.length) return new Set();
      const dead = new Set();
      // 逐表查一次 deleted=true 的 id（墓碑数量少，命中即跳过写入）
      try {
        const td = await db.from(table).select('id,deleted').eq('deleted', true).range(0, 4999);
        if (!td.error && Array.isArray(td.data)) {
          for (const r of td.data) dead.add(String(r.id));
        }
      } catch (e) {}
      return dead;
    }

    // 派工单状态只许前进不许倒退：旧设备拿过期本地副本整表推送时，
    // 会把云端的 wo_closed 覆盖回 wo_done（验收通过后又变回待验收）。
    // 秩：pending0 accepted1 arrived2 done3 closed4；唯一合法倒退是带 verifyTime 的验收打回。
    const ORDER_RANK = { wo_pending: 0, wo_accepted: 1, wo_arrived: 2, wo_done: 3, wo_closed: 4 };
    // 特种作业状态秩：pending0 → approved1 → in_progress2 → completed3；
    // rejected 是审批驳回（从 pending 回退），单独处理：只有云端=approved/in_progress/completed
    // 被旧设备改回 pending/rejected 才拦截；pending↔rejected 互转是合法审批/重提，放行。
    const SO_RANK = { pending: 0, approved: 1, in_progress: 2, completed: 3 };
    function statusRegressed(cloudRow, newRow, kind) {
      const cs = String(cloudRow.status || ''), ns = String(newRow.status || '');
      if (kind === 'specialOps') {
        // 云端已推进（approved/in_progress/completed），旧设备补推 pending/rejected → 拒绝
        if (SO_RANK[cs] != null && SO_RANK[cs] > 0 && (ns === 'pending' || ns === 'rejected')) return true;
        // 其余按秩：前进/持平放行，倒退拒绝
        const cr = SO_RANK[cs], nr = SO_RANK[ns];
        if (cr == null || nr == null || nr >= cr) return false;
        return true;
      }
      const cr = ORDER_RANK[cs], nr = ORDER_RANK[ns];
      if (cr == null || nr == null || nr >= cr) return false; // 前进/持平/未知状态：放行
      // 合法倒退：验收不通过打回 wo_done|wo_closed → wo_accepted，必须带验收时间
      if (ns === 'wo_accepted' && (cs === 'wo_done' || cs === 'wo_closed') && newRow.verify_time) return false;
      return true; // 其余倒退（尤其旧设备把 closed 改回 done）一律拒绝
    }

    // 查云端指定表 id 的当前状态（批量）
    async function cloudStatusMap(kind, ids) {
      const out = {};
      if (!ids || !ids.length) return out;
      try {
        const r = await db.from(TABLE[kind]).select('id,status').in('id', ids);
        if (!r.error && Array.isArray(r.data)) for (const row of r.data) out[String(row.id)] = row;
      } catch (e) {}
      return out;
    }

    if (action === 'push') {
      const result = {};
      for (const kind of ['users', 'tasks', 'orders', 'special', 'renoLedger', 'vehicles', 'nonmotorVehicles', 'fireChecklist', 'fireHazards', 'specialOps', 'passwordResets', 'envItems', 'envContracts']) {
        const list = (body.data && body.data[kind]) || [];
        const table = TABLE[kind];
        let n = 0;
        const dead = await tombstonedSet(kind, list);
        // 派工单 + 特种作业：查云端现有状态，挡掉状态倒退的旧副本
        const guardKind = (kind === 'orders' || kind === 'specialOps') ? kind : '';
        const statusMap = guardKind
          ? await cloudStatusMap(guardKind, list.filter(r => r && r.id && !dead.has(String(r.id))).map(r => r.id))
          : {};
        // 分批 50 条 upsert，避免单次请求过大
        for (let i = 0; i < list.length; i += 50) {
          const rows = list.slice(i, i + 50).map(o => toRow(kind, o))
            .filter(r => r.id && !dead.has(String(r.id)))
            .filter(r => {
              if (!guardKind) return true;
              const cloud = statusMap[String(r.id)];
              return !cloud || !statusRegressed(cloud, r, guardKind);
            });
          if (!rows.length) continue;
          const { error } = await db.from(table).upsert(rows, { onConflict: 'id' });
          if (error) throw new Error(kind + ' 写入失败: ' + (error.message || JSON.stringify(error)));
          n += rows.length;
        }
        result[kind] = n;
      }
      return ok(result);
    }

    // 单条 upsert（增量同步专用，避免多设备整表互覆盖）
    if (action === 'upsertOne') {
      const kind = body.kind, obj = body.row;
      if (!TABLE[kind] || !obj || !obj.id) return fail('参数错误：kind / row.id 必填', 'BAD_PARAM');
      const dead = await tombstonedSet(kind, [obj.id]);
      if (dead.has(String(obj.id))) {
        // 静默跳过：旧设备拿过期的本地副本补推，不能让它把删除状态抹掉
        return ok({ kind, id: obj.id, skipped: true });
      }
      if (kind === 'orders' || kind === 'specialOps') {
        const statusMap = await cloudStatusMap(kind, [obj.id]);
        const cloud = statusMap[String(obj.id)];
        const newRow = toRow(kind, obj);
        if (cloud && statusRegressed(cloud, newRow, kind)) {
          // 旧设备补推的过期状态（如已验收 closed 被改回 done / 已批准 approved 被改回 pending），拒绝倒退
          return ok({ kind, id: obj.id, skipped: true, reason: 'status_regressed' });
        }
      }
      const { error } = await db.from(TABLE[kind]).upsert(toRow(kind, obj), { onConflict: 'id' });
      if (error) throw new Error('写入失败: ' + (error.message || JSON.stringify(error)));
      return ok({ kind, id: obj.id });
    }

    if (action === 'remove') {
      const kind = body.kind, id = body.id;
      if (!TABLE[kind] || !id) return fail('参数错误：kind / id 必填', 'BAD_PARAM');
      // 工单/台账删除：服务端硬校验仅超级管理员（张振锋）可删。
      // 旧版本 App 即使绕过界面直接调本接口，普通管理员/执行人也会被拒绝，
      // 从云端杜绝「别人删单」和「删完又被旧设备补推复活」。
      const TICKET_KINDS = ['tasks', 'orders', 'special', 'specialOps', 'fireHazards', 'vehicles', 'nonmotorVehicles'];
      if (TICKET_KINDS.includes(kind)) {
        const callerId = String(body.callerId || '').trim();
        if (!callerId) return fail('缺少 callerId，删除被拒绝', 'NO_CALLER');
        let caller = null;
        try {
          const r = await db.from('app_users').select('id,role,deleted').eq('id', callerId).range(0, 1);
          caller = (r.data || [])[0] || null;
        } catch (e) { return fail('身份校验失败: ' + (e && e.message || e), 'AUTH_ERR'); }
        const isSuper = caller && !caller.deleted &&
          (callerId === 'manager' || String(caller.role || '') === 'superadmin');
        if (!isSuper) return fail('无权删除工单（仅超级管理员张振锋）', 'FORBIDDEN');
      }
      const { error } = await db.from(TABLE[kind]).update({ deleted: true, updated_at: new Date().toISOString() }).eq('id', id);
      if (error) throw new Error('删除失败: ' + (error.message || JSON.stringify(error)));
      return ok({ kind, id });
    }

    // ===== 员工工作轨迹 =====
    // 上报本人坐标：任何已登录员工都能报，主键 = userId（一人一条最新位置）。
    // 注意：这是内部工具，无登录 token 体系，userId 由客户端自报；真正的权限边界在
    // getLocations —— 只有超级管理员能读全部位置，普通员工即便伪造 userId 上报也看不到别人。
    if (action === 'reportLocation') {
      const userId = String(body.userId || '').trim();
      const userName = String(body.userName || '').trim();
      const lat = Number(body.lat), lng = Number(body.lng);
      if (!userId || !Number.isFinite(lat) || !Number.isFinite(lng) ||
          lat < -90 || lat > 90 || lng < -180 || lng > 180) {
        return fail('位置参数错误', 'BAD_LOC');
      }
      const row = {
        id: userId.replace(/[^A-Za-z0-9_-]/g, '').slice(0, 64) || userId.slice(0, 64),
        user_id: userId, user_name: userName.slice(0, 40),
        lat, lng, accuracy: Number(body.accuracy) || 0,
        reported_at: body.timestamp ? String(body.timestamp).slice(0, 40) : new Date().toISOString(),
        updated_at: new Date().toISOString(),
        deleted: false,
      };
      if (!row.id) return fail('缺少 userId', 'BAD_LOC');
      const { error } = await db.from('worker_locations').upsert(row, { onConflict: 'id' });
      if (error) return fail('位置上报失败: ' + (error.message || JSON.stringify(error)), 'LOC_FAIL');
      return ok({ userId, reportedAt: row.reported_at });
    }

    // 读取全部员工位置：云端强校验 callerId 必须是超级管理员（manager / role=superadmin）。
    // 普通员工和管理员一律拒绝 —— 从服务端杜绝偷看他人位置的可能，不只靠隐藏 UI。
    if (action === 'getLocations') {
      const callerId = String(body.callerId || '').trim();
      if (!callerId) return fail('缺少 callerId', 'NO_CALLER');
      let caller = null;
      try {
        const r = await db.from('app_users').select('id,role,deleted').eq('id', callerId).range(0, 1);
        caller = (r.data || [])[0] || null;
      } catch (e) { return fail('身份校验失败: ' + (e && e.message || e), 'AUTH_ERR'); }
      // 双重条件：内置 manager 账号，或云端 role 明确为 superadmin，且未被删除。
      const isSuper = caller && !caller.deleted &&
        (callerId === 'manager' || String(caller.role || '') === 'superadmin');
      if (!isSuper) return fail('无权查看员工位置（仅超级管理员）', 'FORBIDDEN');
      const { data, error } = await db.from('worker_locations')
        .select('user_id,user_name,lat,lng,accuracy,reported_at')
        .eq('deleted', false).range(0, 499);
      if (error) return fail('读取位置失败: ' + (error.message || JSON.stringify(error)), 'LOC_FAIL');
      const locations = (data || []).map(r => ({
        userId: r.user_id, userName: r.user_name,
        lat: Number(r.lat), lng: Number(r.lng), accuracy: Number(r.accuracy) || 0,
        reportedAt: r.reported_at,
      }));
      return ok({ locations, serverTime: Date.now() });
    }

    // 清除指定员工的位置记录（仅超管）：用于清理测试/离职人员的残留坐标。
    // 传 userId（可选，去掉非字母数字下划线）；不传则不做任何操作，防止误清。
    if (action === 'clearLocation') {
      const callerId = String(body.callerId || '').trim();
      if (!callerId) return fail('缺少 callerId', 'NO_CALLER');
      let caller = null;
      try {
        const r = await db.from('app_users').select('id,role,deleted').eq('id', callerId).range(0, 1);
        caller = (r.data || [])[0] || null;
      } catch (e) { return fail('身份校验失败: ' + (e && e.message || e), 'AUTH_ERR'); }
      const isSuper = caller && !caller.deleted &&
        (callerId === 'manager' || String(caller.role || '') === 'superadmin');
      if (!isSuper) return fail('无权清除位置（仅超级管理员）', 'FORBIDDEN');
      const targetId = String(body.userId || '').trim();
      if (!targetId) return fail('缺少 userId', 'NO_TARGET');
      const { error } = await db.from('worker_locations').delete().eq('user_id', targetId);
      if (error) return fail('清除失败: ' + (error.message || JSON.stringify(error)), 'CLR_FAIL');
      return ok({ cleared: targetId });
    }

    if (action === 'listDeleted') {
      const kind = body.kind, table = TABLE[kind];
      if (!table) return fail('参数错误：未知 kind', 'BAD_PARAM');
      const { data, error } = await db.from(table).select('*').eq('deleted', true);
      if (error) throw new Error('查询失败: ' + (error.message || JSON.stringify(error)));
      return ok({ rows: (data || []).map(r => fromRow(kind, r)) });
    }

    if (action === 'restoreDeleted') {
      const kind = body.kind, table = TABLE[kind];
      const ids = Array.isArray(body.ids) ? body.ids.filter(Boolean) : [];
      if (!table || !ids.length) return fail('参数错误：kind / ids 必填', 'BAD_PARAM');
      const { error } = await db.from(table).update({ deleted: false, updated_at: new Date().toISOString() }).in('id', ids);
      if (error) throw new Error('恢复失败: ' + (error.message || JSON.stringify(error)));
      return ok({ kind, restored: ids.length, ids });
    }

    // 上传一张照片到 PG 表：body = { base64, ext?, kind? } -> { fileID: 'cimg://id', url }
    if (action === 'uploadPhoto') {
      const b64 = body.base64;
      if (typeof b64 !== 'string' || b64.length < 32) return fail('缺少 base64 图片数据', 'BAD_PARAM');
      const raw = b64.indexOf(',') > 0 && b64.indexOf('data:') === 0 ? b64.slice(b64.indexOf(',') + 1) : b64;
      // 校验是合法 base64 图片
      let buf;
      try { buf = Buffer.from(raw, 'base64'); } catch (e) { return fail('base64 解码失败', 'BAD_B64'); }
      if (!buf.length || buf.length > 30 * 1024 * 1024) return fail('附件过大或为空(上限30MB)', 'BAD_SIZE');
      const ext = /^[a-zA-Z0-9]{3,4}$/.test(body.ext || '') ? body.ext.toLowerCase() : 'jpeg';
      const contentType = ext === 'png' ? 'image/png' : ext === 'pdf' ? 'application/pdf' : 'image/jpeg';
      const rnd = Date.now().toString(36) + Math.random().toString(36).slice(2, 8);
      const id = `p_${rnd}`;
      const { error } = await db.from('paiban_photos').insert({
        id, b64: raw, content_type: contentType, size_bytes: buf.length,
      });
      if (error) return fail('写库失败: ' + (error.message || JSON.stringify(error)), 'DB_FAIL');
      const fileID = CIMG + id;
      return ok({ fileID, url: `data:${contentType};base64,${raw}` });
    }

    // ---- 分片上传：网关 body 硬上限约 100KB，整张照片必被 413 拦掉。
    // App 端把一张照片切成多片 base64（每片 < 90KB）依次 POST，最后 finish 合并。
    // chunk id 规则：chunk_{uploadId}_{index}，元数据写在 content_type/size_bytes 里。
    if (action === 'uploadPhotoChunk') {
      const uploadId = String(body.uploadId || '').replace(/[^A-Za-z0-9_-]/g, '');
      const index = Number(body.index), total = Number(body.total);
      const raw = body.base64;
      if (!uploadId || uploadId.length < 6 || !Number.isInteger(index) || index < 0 ||
          !Number.isInteger(total) || total < 1 || total > 200 ||
          typeof raw !== 'string' || raw.length < 8 || raw.length > 96000) {
        return fail('分片参数错误', 'BAD_PARAM');
      }
      const id = `chunk_${uploadId}_${String(index).padStart(3, '0')}`;
      const { error } = await db.from('paiban_photos').upsert({
        id,
        b64: raw,
        content_type: `chunk/${total}`,
        size_bytes: raw.length,
      });
      if (error) return fail('写分片失败: ' + (error.message || JSON.stringify(error)), 'DB_FAIL');
      return ok({ uploadId, index, total, received: true });
    }

    if (action === 'finishPhotoUpload') {
      const uploadId = String(body.uploadId || '').replace(/[^A-Za-z0-9_-]/g, '');
      const total = Number(body.total);
      const ext = /^[a-zA-Z0-9]{3,4}$/.test(body.ext || '') ? body.ext.toLowerCase() : 'jpeg';
      if (!uploadId || uploadId.length < 6 || !Number.isInteger(total) || total < 1 || total > 200) {
        return fail('合并参数错误', 'BAD_PARAM');
      }
      const ids = [];
      for (let i = 0; i < total; i++) ids.push(`chunk_${uploadId}_${String(i).padStart(3, '0')}`);
      const { data, error } = await db.from('paiban_photos').select('id,b64,size_bytes').in('id', ids);
      if (error) return fail('读分片失败: ' + (error.message || JSON.stringify(error)), 'DB_FAIL');
      const byId = {};
      for (const r of (data || [])) byId[r.id] = r.b64 || '';
      let joined = '';
      for (const id of ids) {
        if (!byId[id]) return fail('分片缺失: ' + id, 'CHUNK_MISSING');
        joined += byId[id];
      }
      const contentType = ext === 'png' ? 'image/png' : ext === 'pdf' ? 'application/pdf' : 'image/jpeg';
      const rnd = Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
      const finalId = `p_${rnd}`;
      const { error: insErr } = await db.from('paiban_photos').insert({
        id: finalId, b64: joined, content_type: contentType, size_bytes: joined.length,
      });
      if (insErr) return fail('合并写库失败: ' + (insErr.message || JSON.stringify(insErr)), 'DB_FAIL');
      // 清分片（失败不影响主流程，残留分片不会被任何工单引用）
      try { await db.from('paiban_photos').delete().in('id', ids); } catch (e) {}
      return ok({ fileID: CIMG + finalId, url: `data:${contentType};base64,${joined}` });
    }

    // 批量取照片 base64：body = { fileIDs: ['cimg://...'] }
    if (action === 'photoUrls') {
      const ids = (Array.isArray(body.fileIDs) ? body.fileIDs : []).filter(isCloudImg).map(imgId);
      return ok({ photoUrls: await resolveUrls(ids) });
    }

    // 删除照片：body = { fileIDs: [...] }（PG 表软清理后可忽略，接口保留兼容）
    if (action === 'deletePhoto') {
      const ids = (Array.isArray(body.fileIDs) ? body.fileIDs : []).filter(isCloudImg).map(imgId);
      if (!ids.length) return ok({ deleted: 0 });
      for (let i = 0; i < ids.length; i += 40) {
        await db.from('paiban_photos').delete().in('id', ids.slice(i, i + 40));
      }
      return ok({ deleted: ids.length });
    }

    // 视觉模型可用性探针（不传照片，用于排查环境 AI+ 是否开通）
    if (action === 'complianceProbe') {
      // 用真实图片输入探测，避免纯文本模型误判为可用
      try {
        const r = await callScanModel([
          { role: 'user', content: [
            { type: 'text', text: '这张图片是什么颜色？只回复颜色名' },
            { type: 'image_url', image_url: { url: 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC' } },
          ] },
        ]);
        return ok({ ok: true, model: r.model, group: r.group, text: r.text.slice(0, 50) });
      } catch (e) {
        return fail(e.message || String(e), e.code || 'AI_UNAVAILABLE');
      }
    }

    // 拍照合规扫描：fileID 为已上传的 cimg://xxx，scene/note 可选
    if (action === 'complianceScan') {
      const fileID = String(body.fileID || '');
      if (!isCloudImg(fileID)) return fail('缺少有效照片 fileID(cimg://)', 'BAD_PARAM');
      const id = imgId(fileID);
      let row = null;
      try {
        const r = await db.from('paiban_photos').select('id,b64,content_type').eq('id', id).limit(1);
        row = (r.data && r.data[0]) || null;
      } catch (e) {
        return fail('读取照片失败: ' + (e.message || String(e)), 'DB_FAIL');
      }
      if (!row || !row.b64) return fail('照片不存在或尚未上传完成', 'PHOTO_MISSING');
      if (row.b64.length > 5 * 1024 * 1024) return fail('照片过大，请压缩后重拍（上限约 3.7MB）', 'PHOTO_TOO_LARGE');
      const dataUrl = `data:${row.content_type || 'image/jpeg'};base64,${row.b64}`;
      const prompt = buildScanPrompt(body.scene || '', body.note || '');
      try {
        const r = await callScanModel([
          {
            role: 'user',
            content: [
              { type: 'text', text: prompt },
              { type: 'image_url', image_url: { url: dataUrl } },
            ],
          },
        ]);
        const parsed = parseScanJson(r.text);
        return ok({
          ...parsed,
          model: r.model,
          fileID,
          disclaimer: SCAN_DISCLAIMER,
          scannedAt: new Date().toISOString(),
          sceneOptions: SCENES.map(s => ({ code: s.code, name: s.name, dept: s.dept })),
        });
      } catch (e) {
        console.error('[paibanApi] complianceScan 失败:', e && e.message || e);
        return fail(e.message || String(e), e.code || 'SCAN_FAIL');
      }
    }

    if (action === 'govPush') {
      // 单向推送巡视工单到画布综合治理看板（只推不拉，不碰任何老环境）
      const url = process.env.GOV_SYNC_URL || '';
      const token = process.env.GOV_SYNC_TOKEN || 'yhy-duiwu-sync-2026';
      if (!url) return fail('未配置 GOV_SYNC_URL', 'NOT_CONFIG');
      const docs = (body.docs || []).map(t => ({
        _id: t.id, type: '日常巡查综合治理', category: '日常巡查综合治理',
        title: t.title, status: t.status, building: t.building, unit: t.unit,
        detail: t.detail, dept: t.dept, assigneeId: t.assigneeId,
        foundDate: t.foundDate, deadline: t.deadline, created: t.created,
      }));
      const payload = JSON.stringify({ action: 'webSyncTickets', token, docs });
      const https = require('https');
      const urlObj = new URL(url);
      return await new Promise((resolve) => {
        const req = https.request(urlObj, { method: 'POST', headers: { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(payload) } }, (res) => {
          let buf = '';
          res.on('data', d => buf += d);
          res.on('end', () => resolve(ok({ httpStatus: res.statusCode, body: buf.slice(0, 500) })));
        });
        req.on('error', e => resolve(fail('推送失败: ' + e.message, 'PUSH_FAIL')));
        req.write(payload); req.end();
      });
    }

    // ================= 综合治理台账（数据源：小程序 cloud1 → 画布/工单台账镜像 → 本 App 环境）=================
    // 小程序不再维护后，这里把画布 yueheyuanshuju 和工单台账 zzfzzf180 的 gov_tickets
    // 单向搬入本环境 PG 表 gov_tickets（主键=源 _id，幂等可重跑）。
    // 照片：源记录里的 cloud:// 文件 ID 解析为临时 URL 存入 raw，App 直接展示。

    // 取源环境数据：两边都走 HTTP 网关直连（SDK callFunction 跨环境需对方环境凭证，App 环境没有；
    // 画布 specialops-api 和工单台账 gov_sync_recv 都是 HTTP 触发函数，网关实测可达）
    async function httpPostJson(url, data) {
      const https = require('https');
      const payload = JSON.stringify(data);
      return await new Promise((resolve) => {
        const req = https.request(
          url,
          { method: 'POST', headers: { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(payload) }, timeout: 30000 },
          (resp) => { let buf = ''; resp.on('data', d => buf += d); resp.on('end', () => resolve({ status: resp.statusCode, body: buf })); }
        );
        req.on('error', e => resolve({ status: 0, body: String(e.message) }));
        req.setTimeout(30000, () => req.destroy(new Error('timeout')));
        req.write(payload); req.end();
      });
    }
    // 画布：specialops-api 返回 { statusCode, body: JSON字符串 }，HTTP 函数响应就是 body
    async function fetchCanvasGov() {
      const res = await httpPostJson(
        'https://yueheyuanshuju-d4ghd5b0h25905d30-1456028104.ap-shanghai.app.tcloudbase.com/specialops-api',
        { action: 'govList', limit: 1000 }
      );
      if (res.status !== 200) { console.warn('[govImport] 画布 govList HTTP', res.status, res.body.slice(0, 200)); return { docs: [], ok: false }; }
      let m = null;
      try { m = JSON.parse(res.body); } catch (e) { return { docs: [], ok: false }; }
      if (!m || m.success !== true) { console.warn('[govImport] 画布 govList 返回失败:', res.body.slice(0, 200)); return { docs: [], ok: false }; }
      return { docs: (m.data && m.data.list) || [], ok: true };
    }
    // 工单台账：gov_sync_recv 对 govList 返回普通对象（不经 httpResp 包装），HTTP 响应即该 JSON
    async function fetchTaizhangGov() {
      const res = await httpPostJson(
        'https://zzfzzf180-d0g8hob0h6e91eb53-1456028104.ap-shanghai.app.tcloudbase.com/gov_sync_recv',
        { action: 'govList', limit: 1000 }
      );
      if (res.status !== 200) { console.warn('[govImport] 工单台账 govList HTTP', res.status, res.body.slice(0, 200)); return { docs: [], ok: false }; }
      let m = null;
      try { m = JSON.parse(res.body); } catch (e) { return { docs: [], ok: false }; }
      // 兼容三种包装：直接对象 / {success,data:{list}} / {data:{...}}
      const r = m || {};
      const list = (r.data && Array.isArray(r.data.list)) ? r.data.list
        : (Array.isArray(r.list)) ? r.list
        : (Array.isArray(r.data)) ? r.data : null;
      if (!list) { console.warn('[govImport] 工单台账 govList 无列表:', res.body.slice(0, 200)); return { docs: [], ok: false }; }
      return { docs: list, ok: true };
    }
    // 把源记录里的 cloud:// 文件 ID 解析为可显示 URL（就地补 xxxUrl 字段，解析失败保留原 ID）
    // 注意：画布/工单台账镜像时可能已带 xxxUrl（源侧解析），缺失的才走 govPhotoUrl 补解析
    const PHOTO_FIELDS = ['beforePhotos', 'afterPhotos', 'photos', 'reviewPhotos', 'enforcementPhotos', 'pingAnBanPhotos'];
    function collectCloudIds(docs) {
      const byFile = {};
      for (const d of docs) {
        for (const k of PHOTO_FIELDS) {
          const arr = d[k];
          if (!Array.isArray(arr)) continue;
          const hasResolved = Array.isArray(d[k + 'Url']);
          for (const x of arr) {
            if (typeof x !== 'string' || x.indexOf('cloud://') !== 0) continue;
            // 若 xxxUrl 里同位置已是 http(s) 可显示链接，则无需再解析该 ID
            if (hasResolved && d[k + 'Url'][arr.indexOf(x)] && String(d[k + 'Url'][arr.indexOf(x)]).indexOf('http') === 0) continue;
            byFile[x] = true;
          }
        }
      }
      return Object.keys(byFile);
    }
    async function resolveGovPhotos(docs, source) {
      if (!docs.length) return;
      const allIds = collectCloudIds(docs);
      // 源记录全量快照（供 App 直接展示；含 xxxUrl 字段，最终会按 PHOTO_FIELDS 清理）
      const fullSnapshot = docs.map(d => JSON.parse(JSON.stringify(d)));
      if (!allIds.length) {
        // 无需补解析：直接沿用源记录里的 xxxUrl
        docs.forEach((d, i) => {
          const raw = fullSnapshot[i];
          const outUrls = {};
          for (const k of PHOTO_FIELDS) {
            if (!Array.isArray(raw[k]) || !raw[k].length) continue;
            const resolved = raw[k + 'Url'];
            if (Array.isArray(resolved) && resolved.filter(u => String(u).indexOf('http') === 0).length) outUrls[k] = resolved.filter(u => String(u).indexOf('http') === 0);
          }
          if (Object.keys(outUrls).length) d.photoUrls = outUrls;
          for (const k of PHOTO_FIELDS) delete raw[k + 'Url'];
          raw._govProcessed = 'v2.1';
          d.raw = raw;
        });
        return;
      }
      let urls = {};
      try {
        if (source === 'yueheyuanshuju') {
          // 画布 specialops-api govPhotoUrl：HTTP 函数，响应 {success, urls:[...]}
          const res = await httpPostJson(
            'https://yueheyuanshuju-d4ghd5b0h25905d30-1456028104.ap-shanghai.app.tcloudbase.com/specialops-api',
            { action: 'govPhotoUrl', fileList: allIds }
          );
          if (res.status !== 200) console.warn('[govImport] govPhotoUrl HTTP', res.status, res.body.slice(0, 150));
          let m = null; try { m = JSON.parse(res.body); } catch (e) { console.warn('[govImport] govPhotoUrl 解析响应失败:', res.body.slice(0, 150)); }
          const arr = m && m.urls;
          if (Array.isArray(arr)) arr.forEach((u, i) => { urls[allIds[i]] = u || ''; });
        } else {
          // 工单台账 gov_sync_recv govPhotoUrl：响应 {urls:[...]}
          const res2 = await httpPostJson(
            'https://zzfzzf180-d0g8hob0h6e91eb53-1456028104.ap-shanghai.app.tcloudbase.com/gov_sync_recv',
            { action: 'govPhotoUrl', fileList: allIds }
          );
          if (res2.status !== 200) console.warn('[govImport] govPhotoUrl(HTTP) HTTP', res2.status, res2.body.slice(0, 150));
          let m2 = null; try { m2 = JSON.parse(res2.status === 200 ? res2.body : ''); } catch (e) {}
          const u2 = (m2 && m2.urls) || ((m2 && m2.data) && m2.data.urls) || [];
          if (Array.isArray(u2)) u2.forEach((u, i) => { urls[allIds[i]] = u || ''; });
        }
      } catch (e) { console.warn('[govImport] 照片URL解析失败:', e.message); }
      // 诊断日志：源数据已有可显示链接的条数、本次需补解析的 ID 数、实际解析成功数
      let preResolvedCount = 0, missingCount = 0;
      for (const d of docs) {
        for (const k of PHOTO_FIELDS) {
          const arr = d[k];
          if (!Array.isArray(arr) || !arr.length) continue;
          const resolved = Array.isArray(d[k + 'Url']) ? d[k + 'Url'] : [];
          const httpCount = resolved.filter((u) => String(u).indexOf('http') === 0).length;
          preResolvedCount += httpCount;
          missingCount += Math.max(arr.length - httpCount, 0);
        }
      }
      console.log(`[govImport] ${source} 照片诊断: 需补解析ID=${allIds.length} 实际解析成功=${Object.keys(urls).length} 源已解析=${preResolvedCount} 源缺失=${missingCount}`);
      for (const d of docs) {
        const raw = JSON.parse(JSON.stringify(d));
        const outUrls = {};
        // 仅处理照片字段：xxxUrl 缺失时用本次解析结果补齐；已解析的直接沿用
        for (const k of PHOTO_FIELDS) {
          const arr = raw[k];
          if (!Array.isArray(arr) || !arr.length) continue;
          let resolved = raw[k + 'Url'];
          if (!Array.isArray(resolved)) {
            resolved = arr.map((x, i) => {
              const fid = (typeof x === 'string' && x.indexOf('cloud://') === 0) ? x : '';
              return (fid && urls[fid]) ? urls[fid] : fid;
            }).filter(Boolean);
          }
          raw[k + 'Url'] = resolved;
          const usable = resolved.filter((u) => String(u).indexOf('http') === 0);
          if (usable.length) outUrls[k] = usable;
        }
        if (Object.keys(outUrls).length) d.photoUrls = outUrls;
        // 标记：本函数已处理（用于确认新代码生效）
        d._govProcessed = 'v2.1';
        for (const k of PHOTO_FIELDS) delete raw[k + 'Url'];
        d.raw = raw;
      }
    }

    // 超管校验（与 getLocations 同一套口径）
    async function isSuperAdmin(callerId) {
      if (!callerId) return false;
      try {
        const r = await db.from('app_users').select('id,role,deleted').eq('id', callerId).range(0, 1);
        const c = (r.data || [])[0];
        return !!c && !c.deleted && (callerId === 'manager' || String(c.role || '') === 'superadmin');
      } catch (e) { return false; }
    }

    if (action === 'govImport') {
      const callerId = String(body.callerId || '').trim();
      if (!(await isSuperAdmin(callerId))) return fail('无权导入综合治理数据（仅超级管理员）', 'FORBIDDEN');
      const out = [];
      const jobs = [
        { source: 'yueheyuanshuju', fetch: fetchCanvasGov },
        { source: 'zzfzzf180', fetch: fetchTaizhangGov },
      ];
      for (const job of jobs) {
        let docs = []; let srcOk = false;
        try { const r = await job.fetch(); docs = r.docs || []; srcOk = r.ok; } catch (e) { console.warn('[govImport] ' + job.source + ' 拉取失败:', e.message); }
        // 幂等：只导入新 _id（源侧已做删除对账，本地按 _id 去重即可）
        const { data: existing } = await db.from('gov_tickets').select('id').eq('deleted', false).range(0, 5000);
        const have = new Set((existing || []).map(r => r.id));
        const fresh = docs.filter(d => d && d._id && !have.has(d._id));
        let imported = 0;
        if (fresh.length) {
          await resolveGovPhotos(fresh, job.source);
          for (let i = 0; i < fresh.length; i += 200) {
            const slice = fresh.slice(i, i + 200);
            const payload = slice.map(d => ({
              id: d._id,
              source: job.source,
              biz: d._biz || d.businessType || d.biz || 'legacy',
              status: d.status || d.state || d.ticketStatus || '',
              ticket_no: d.ticketNo || d.no || '',
              title: d.title || d.content || '',
              building: d.building || d.buildingNo || d.doud || '',
              unit: d.unit || d.unitNo || '',
              owner: d.ownerName || d.owner || d.yezhu || '',
              detail: d.detail || d.desc || d.problem || '',
              deadline: d.deadline || d.rectifyDeadline || d.dueDate || '',
              assignee_name: d.assigneeName || d.handler || '',
              // 带出照片解析结果（resolveGovPhotos 在插入前已就地写入 photoUrls 字段）
              photo_urls: (d.photoUrls && Object.keys(d.photoUrls).length) ? JSON.stringify(d.photoUrls) : null,
              raw: JSON.stringify(d),
            }));
            const ins = await db.from('gov_tickets').insert(payload);
            if (ins.error) { console.error('[govImport] insert 失败:', ins.error.message || JSON.stringify(ins.error)); }
            else imported += payload.length;
          }
        }
        out.push({ source: job.source, sourceOk: srcOk, fetched: docs.length, imported, totalInSource: docs.length });
      }
      // 诊断：返回代码版本标记 + 抽样照片解析情况，便于确认新代码是否生效
      const sampleRaw = (out && out.length) ? {} : null;
      try {
        const probe = await db.from('gov_tickets').select('id,raw,photo_urls').range(0, 1);
        const p = (probe.data || [])[0] || {};
        const praw = (typeof p.raw === 'string') ? JSON.parse(p.raw || '{}') : (p.raw || {});
        sampleRaw = {
          id: p.id,
          govVersion: praw._govProcessed || '',
          rawKeys: Object.keys(praw).length,
          photoUrlsKeys: p.photo_urls ? Object.keys((typeof p.photo_urls === 'string' ? JSON.parse(p.photo_urls || '{}') : p.photo_urls) || {}).length : 0,
        };
      } catch (e) {}
      return ok({ imported: out, govVersion: 'v2.1', sample: sampleRaw, serverTime: Date.now() });
    }

    if (action === 'govList') {
      const callerId = String(body.callerId || '').trim();
      if (!(await isSuperAdmin(callerId))) return fail('无权查看综合治理台账（仅超级管理员）', 'FORBIDDEN');
      const { data, error } = await db.from('gov_tickets')
        .select('id,source,biz,status,ticket_no,title,building,unit,owner,detail,deadline,assignee_name,photo_urls,raw,imported_at,origin,biz_fields,created_by,created_at,updated_at')
        .eq('deleted', false).range(0, 2000);
      if (error) return fail('读取综合治理数据失败: ' + (error.message || JSON.stringify(error)), 'GOV_LIST_FAIL');
      // 兼容两种存量数据：新记录 photo_urls 存 {field: [urls]}；旧记录只有 raw 内的 xxxUrl 字段
      const normPhoto = (r) => {
        let p = r.photo_urls;
        if (typeof p === 'string') { try { p = JSON.parse(p); } catch (e) { p = {}; } }
        if (p && typeof p === 'object' && Object.keys(p).length) return p;
        // 回退：从 raw 的 xxxUrl 字段还原
        const raw = r.raw && typeof r.raw === 'object' ? r.raw : {};
        const out = {};
        for (const k of Object.keys(raw)) {
          if (k.endsWith('Url') && Array.isArray(raw[k]) && raw[k].length) out[k.replace(/Url$/, '')] = raw[k];
        }
        return out;
      };
      const list = (data || []).map(r => ({
        id: r.id, source: r.source, biz: r.biz, status: r.status,
        ticketNo: r.ticket_no, title: r.title, building: r.building, unit: r.unit,
        owner: r.owner, detail: r.detail, deadline: r.deadline, assigneeName: r.assignee_name,
        photoUrls: normPhoto(r),
        importedAt: r.imported_at,
        origin: r.origin || '',
        bizFields: (() => { const v = r.biz_fields; return (v && typeof v === 'object') ? v : ((typeof v === 'string' && v && v !== 'null') ? (() => { try { const p = JSON.parse(v); return p && typeof p === 'object' ? p : {}; } catch (e) { return {}; } })() : {}); })(),
        createdBy: r.created_by || '', createdAt: r.created_at || '', updatedAt: r.updated_at || '',
        raw: (() => { const rv = r.raw; return (rv && typeof rv === 'object') ? rv : ((typeof rv === 'string' && rv && rv !== 'null') ? (() => { try { const p = JSON.parse(rv); return p && typeof p === 'object' ? p : {}; } catch (e) { return {}; } })() : {}); })(),
      }));
      const stats = { total: list.length, byBiz: {}, byStatus: {} };
      for (const t of list) {
        stats.byBiz[t.biz] = (stats.byBiz[t.biz] || 0) + 1;
        const st = t.status || '未知';
        stats.byStatus[st] = (stats.byStatus[st] || 0) + 1;
      }
      return ok({ list, stats, serverTime: Date.now() });
    }

    if (action === 'govClear') {
      const callerId = String(body.callerId || '').trim();
      if (!(await isSuperAdmin(callerId))) return fail('无权清除（仅超级管理员）', 'FORBIDDEN');
      const { error } = await db.from('gov_tickets').delete().eq('deleted', false);
      if (error) return fail('清除失败: ' + (error.message || JSON.stringify(error)), 'GOV_CLR_FAIL');
      return ok({ cleared: true });
    }

    // ===== v15.2：App 作为数据源，超管可增改删治理工单 =====
    // govUpsert：新增/编辑一条（主键 id，App 生成；origin='app' 标记为 App 录入）
    if (action === 'govUpsert') {
      const callerId = String(body.callerId || '').trim();
      if (!(await isSuperAdmin(callerId))) return fail('无权录入（仅超级管理员）', 'FORBIDDEN');
      const obj = body.row;
      if (!obj || !obj.id) return fail('缺少记录 id', 'BAD_PARAM');
      // 强制标记 App 来源 + 修改时间，防止前端伪造外部镜像来源
      const rowObj = Object.assign({}, obj, {
        source: 'app', origin: 'app',
        updatedAt: new Date().toISOString(),
        createdBy: String(obj.createdBy || callerId),
        createdAt: obj.createdAt || new Date().toISOString(),
      });
      // 修复(2026-12-02)：imported_at 是 TIMESTAMPTZ，App 录入时默认空串 "" 会被 PG 拒绝。
      // 空/非法值直接移除该键，让 PG 走 DEFAULT now()。
      if (!rowObj.importedAt || !Date.parse(String(rowObj.importedAt))) delete rowObj.importedAt;
      const { error } = await db.from('gov_tickets').upsert(toRow('govTickets', rowObj), { onConflict: 'id' });
      if (error) return fail('保存治理工单失败: ' + (error.message || JSON.stringify(error)), 'GOV_UPSERT_FAIL');
      return ok({ id: obj.id });
    }

    // govDelete：软删除一条（超管专属）
    if (action === 'govDelete') {
      const callerId = String(body.callerId || '').trim();
      if (!(await isSuperAdmin(callerId))) return fail('无权删除（仅超级管理员）', 'FORBIDDEN');
      const id = String(body.id || '').trim();
      if (!id) return fail('缺少记录 id', 'BAD_PARAM');
      const { error } = await db.from('gov_tickets').update({ deleted: true, updated_at: new Date().toISOString() }).eq('id', id);
      if (error) return fail('删除治理工单失败: ' + (error.message || JSON.stringify(error)), 'GOV_DEL_FAIL');
      return ok({ id, deleted: true });
    }

    // ===== govSyncExport：App 作为唯一数据源，供两网站（画布/工单台账）每12h 主动拉取 =====
    // 数据源：PG special_tickets（专项治理台账，7 类定制表单实际使用的表）。
    // 2026-12-07 补齐：此前该 action 从未实现，导致两网站拉取一律「未知 action」，
    // 综合治理模块看不到 App 端录入的工单（日常堆物 22 条等）。
    // 只做只读导出，不写任何数据；token 校验，与两网站拉取函数约定一致。
    if (action === 'govSyncExport') {
      const token = String(body.token || '').trim();
      if (token !== 'yhy-app-gov-export-2026') return fail('导出令牌无效', 'BAD_TOKEN');

      // App status -> 网站中文状态（与小程序 STATUS_LABEL 对齐）
      const STATUS_LABEL = {
        acting: '待处置', submitted: '已处置', closed: '已闭环', rejected: '整改中',
      };
      // App bizType -> 网站 biz（两侧 GOV_PULL_BIZ 使用同一套键）
      const BIZ_KEYS = ['dongwu', 'fz', 'qunzufang', 'weiting', 'weijian', 'renovation', 'riwp'];

      const rows = await fetchAll('special');
      const all = rows.filter(r => !r.deleted).map(r => fromRow('special', r));
      // 只导出网站认识的 7 类，按创建时间倒序（稳定分页）
      const scoped = all
        .filter(t => BIZ_KEYS.indexOf(t.bizType) >= 0)
        .sort((a, b) => String(b.created || '').localeCompare(String(a.created || '')));

      // 每条工单转成网站期待的记录 + 收集需要解析的 cimg id
      const imgSet = new Set();
      const list = scoped.map(t => {
        const fields = (t.fields && typeof t.fields === 'object') ? t.fields : {};
        const stage = (t.stagePhotos && typeof t.stagePhotos === 'object') ? t.stagePhotos : {};
        const photoUrls = {};
        const addGroup = (key, arr) => {
          if (!Array.isArray(arr) || !arr.length) return;
          const urls = arr.map(u => {
            if (typeof u !== 'string') return (u && u.url) || '';
            if (u.indexOf(CIMG) === 0) imgSet.add(imgId(u));
            return u;
          }).filter(Boolean);
          if (urls.length) photoUrls[key] = urls;
        };
        addGroup('beforePhotos', t.photoPaths || stage.before);
        addGroup('afterPhotos', stage.after || t.resultPhotos);
        addGroup('reviewPhotos', stage.review);
        addGroup('enforcementPhotos', stage.enforce);
        addGroup('pingAnBanPhotos', stage.pinganban || []);

        const loc = t.location || fields.location || '';
        return {
          id: t.id,
          biz: t.bizType,
          status: STATUS_LABEL[t.status] || t.status || '',
          ticketNo: t.ticketNo || t.id,
          title: t.title || '',
          building: fields.building || '',
          unit: fields.unit || '',
          owner: fields.ownerName || fields.owner || '',
          detail: fields.pileDesc || fields.description || fields.situation || fields.violation || fields.vehicleDesc || '',
          deadline: t.deadline || fields.deadline || '',
          assigneeName: t.assigneeName || fields.actor || '',
          importedAt: t.created || '',
          createdAt: t.created || '',
          bizFields: fields,
          photoUrls: photoUrls,
        };
      });

      // 解析照片 dataURL（cimg -> data:image/jpeg;base64）
      let photoMap = {};
      try { photoMap = await resolveUrls(imgSet); } catch (e) { console.warn('[govSyncExport] 照片解析失败:', e && e.message || e); }

      // 按字节分页：每页 payload ≤3.5MB，避免网关 6MB 上限。
      // 单页过大时优先缩减照片映射（跳过 >3MB 的巨型 dataURL），保证工单文本不丢。
      const MAX_BYTES = 3.5 * 1024 * 1024;
      const byteLen = (s) => Buffer.byteLength(s, 'utf8');
      const pageOf = (items, map) => JSON.stringify({ list: items, photoMap: map });

      // 先尝试整包一页
      const full = pageOf(list, photoMap);
      if (byteLen(full) <= MAX_BYTES) {
        return ok({ list, photoMap, page: 0, pageCount: 1, total: list.length });
      }

      // 超限时：先剔除巨型 dataURL 的映射项（工单仍带 cimg 引用，网站端 photoMap 查不到会显示空，但正文完整）
      const slimMap = {};
      for (const k of Object.keys(photoMap)) {
        if (byteLen(photoMap[k]) <= 3 * 1024 * 1024) slimMap[k] = photoMap[k];
      }
      const slim = pageOf(list, slimMap);
      if (byteLen(slim) <= MAX_BYTES) {
        return ok({ list, photoMap: slimMap, page: 0, pageCount: 1, total: list.length });
      }

      // 仍超限：按工单分批，每页携带该页工单用到的照片映射
      const pages = [];
      let buf = [], bufMap = {}, bufBytes = 0;
      for (const item of list) {
        const usedIds = new Set();
        Object.keys(item.photoUrls || {}).forEach(k => (item.photoUrls[k] || []).forEach(u => { if (typeof u === 'string' && u.indexOf(CIMG) === 0) usedIds.add(u); }));
        const localMap = {};
        for (const u of usedIds) if (slimMap[u]) localMap[u] = slimMap[u];
        const piece = pageOf([item], localMap);
        const pieceBytes = byteLen(piece);
        if (buf.length && bufBytes + pieceBytes > MAX_BYTES) {
          pages.push({ list: buf, photoMap: bufMap });
          buf = []; bufMap = {}; bufBytes = 0;
        }
        buf.push(item); Object.assign(bufMap, localMap); bufBytes += pieceBytes;
      }
      if (buf.length) pages.push({ list: buf, photoMap: bufMap });
      const page = Math.max(0, Math.min(Number(body.page) || 0, pages.length - 1));
      const p = pages[page] || { list: [], photoMap: {} };
      return ok({ list: p.list, photoMap: p.photoMap, page, pageCount: pages.length, total: list.length });
    }

    return fail('未知 action: ' + action, 'BAD_ACTION');
  } catch (e) {
    console.error('[paibanApi] 失败:', e && e.stack || e);
    return fail((e && e.message) || '接口异常', 'API_ERROR');
  }
};
