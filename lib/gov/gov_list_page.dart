/// 综合治理台账 · 列表页（超管专属）
/// 数据流：画布/工单台账 7 类台账镜像 → App 单向 govImport → 本列表

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../models.dart';
import '../store.dart';
import '../pull_refresh.dart';
import 'gov_constants.dart';
import 'gov_detail_page.dart';
import 'gov_edit_page.dart';

class GovListPage extends StatefulWidget {
  const GovListPage({super.key});
  @override
  State<GovListPage> createState() => _GovListPageState();
}

class _GovListPageState extends State<GovListPage> {
  String _bizFilter = '';   // '' = 全部
  String _statusFilter = ''; // '' = 全部 / open / closed
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _refresh();
    });
  }

  Future<void> _refresh() async {
    final store = context.read<AppStore>();
    try {
      await store.refreshGovTickets();
      if (!mounted) return;
      setState(() {}); // 强制重建，让 store.govTickets 反映最新
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('拉取失败：$e')));
    }
  }

  /// v15.3：补推本地尚未同步到云端的 App 录入工单（不再从小程序/网站导入）
  Future<void> _retryPending() async {
    if (_importing) return;
    final store = context.read<AppStore>();
    setState(() => _importing = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final r = await store.retryPendingGov();
      if (!mounted) return;
      setState(() => _importing = false);
      final ok = r['ok'] ?? 0, fail = r['fail'] ?? 0;
      messenger.showSnackBar(SnackBar(
        content: Text(ok == 0 && fail == 0
            ? '没有待补推的工单（全部已同步）'
            : '补推完成：成功 $ok 条${fail > 0 ? '，失败 $fail 条' : ''}'),
      ));
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      setState(() => _importing = false);
      messenger.showSnackBar(SnackBar(content: Text('补推异常：$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    final all = store.govTickets;

    // 业务分组统计
    final byBiz = <String, int>{};
    for (final t in all) {
      byBiz[t.biz] = (byBiz[t.biz] ?? 0) + 1;
    }

    // 筛选后列表
    final filtered = all.where((t) {
      if (_bizFilter.isNotEmpty && t.biz != _bizFilter) return false;
      if (_statusFilter == 'open' && govIsClosed(t)) return false;
      if (_statusFilter == 'closed' && !govIsClosed(t)) return false;
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFF101218),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A1D24),
        elevation: 0,
        centerTitle: false,
        title: const Text('综合治理台账', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        actions: [
          // v15.2：App 作为数据源，超管可新增
          IconButton(
            tooltip: '新增治理工单',
            icon: const Icon(Icons.add_circle_outline, color: Color(0xFF1FB573)),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GovEditPage())).then((_) => _refresh()),
          ),
          IconButton(
            tooltip: '补推未同步工单到云端（超管）',
            icon: _importing
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF3D8BF2)))
                : const Icon(Icons.cloud_upload_outlined, color: Color(0xFF3D8BF2)),
            onPressed: _importing ? null : _retryPending,
          ),
          const SizedBox(width: 2),
        ],
      ),
      body: Column(children: [
        // 业务分类统计 chips（点一下切筛选）
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(children: [
            _chip('', '全部', all.length, _bizFilter == '', () => _setBiz('')),
            for (final b in kGovBizList) ...[
              const SizedBox(width: 8),
              _chip(
                b.code,
                '${b.label} ${byBiz[b.code] ?? 0}',
                byBiz[b.code] ?? 0,
                _bizFilter == b.code,
                () => _setBiz(_bizFilter == b.code ? '' : b.code),
              ),
            ],
          ]),
        ),
        // 状态筛选
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Row(children: [
            const SizedBox(width: 8),
            Expanded(child: _statusSeg('', '全部', _statusFilter, () => _setStatus(''))),
            const SizedBox(width: 6),
            Expanded(child: _statusSeg('open', '进行中', _statusFilter, () => _setStatus('open'))),
            const SizedBox(width: 6),
            Expanded(child: _statusSeg('closed', '已闭环', _statusFilter, () => _setStatus('closed'))),
          ]),
        ),
        // 列表
        Expanded(
          child: filtered.isEmpty
              ? _empty()
              : PullRefresh(
                  message: '数据已刷新',
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      final t = filtered[i];
                      return _GovCard(
                        t: t,
                        onOpen: () => Navigator.push(context, MaterialPageRoute(builder: (_) => GovDetailPage(ticket: t))),
                      );
                    },
                  ),
                ),
        ),
      ]),
    );
  }

  void _setBiz(String code) => setState(() => _bizFilter = code);
  void _setStatus(String code) => setState(() => _statusFilter = code);

  Widget _empty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.category_outlined, size: 54, color: Color(0xFF707B8E)),
          const SizedBox(height: 14),
          const Text('暂无综合治理数据', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFFB5BCC9))),
          const SizedBox(height: 6),
          const Text('点右上角「↻ 重新导入」从画布+工单台账拉取', style: TextStyle(fontSize: 11.5, color: Color(0xFF707B8E))),
        ]),
      ),
    );
  }

  Widget _chip(String code, String label, int count, bool selected, VoidCallback onTap) {
    final c = code.isEmpty ? const Color(0xFFC9D2E0) : govBizOf(code).color;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? c.withOpacity(0.22) : const Color(0xFF1A1D24),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? c : const Color(0xFF2A2E38), width: selected ? 1.4 : 1.0),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (code.isNotEmpty) Icon(govBizOf(code).icon, size: 14, color: c),
          if (code.isNotEmpty) const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 11, fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? c : const Color(0xFFB5BCC9))),
        ]),
      ),
    );
  }

  Widget _statusSeg(String code, String label, String current, VoidCallback onTap) {
    final selected = current == code;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFD4302B) : const Color(0xFF1A1D24),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? const Color(0xFFD4302B) : const Color(0xFF2A2E38)),
        ),
        alignment: Alignment.center,
        child: Text(label, style: TextStyle(fontSize: 11, fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? Colors.white : const Color(0xFFB5BCC9))),
      ),
    );
  }
}

class _GovCard extends StatelessWidget {
  final GovTicket t;
  final VoidCallback onOpen;
  const _GovCard({required this.t, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final biz = govBizOf(t.biz);
    final closed = govIsClosed(t);
    final color = govStatusColor(t);
    final label = govStatusLabel(t);
    final photos = t.primaryPhotoUrls;
    return GestureDetector(
      onTap: onOpen,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1D24),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF2A2E38), width: 1.0),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 38, height: 38,
              decoration: BoxDecoration(color: biz.color.withOpacity(0.16), borderRadius: BorderRadius.circular(10)),
              child: Icon(biz.icon, color: biz.color, size: 19),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.title.isNotEmpty ? t.title : (t.ticketNo.isNotEmpty ? '工单 ${t.ticketNo}' : '综合治理工单'),
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Row(children: [
                  Text(biz.label, style: TextStyle(fontSize: 10.5, color: biz.color)),
                  if (t.building.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Text('${t.building}${t.unit.isNotEmpty ? ' · ' + t.unit : ''}', style: const TextStyle(fontSize: 10.5, color: Color(0xFFB5BCC9))),
                  ],
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: closed ? const Color(0xFF1FB573).withOpacity(0.16) : color.withOpacity(0.16), borderRadius: BorderRadius.circular(6)),
                    child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: closed ? const Color(0xFF1FB573) : color)),
                  ),
                ]),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          if (photos.isNotEmpty)
            Row(children: [
              for (final p in photos.take(3)) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(p, width: 52, height: 52, fit: BoxFit.cover,
                    errorBuilder: (context, e, s) => Container(width: 52, height: 52, color: const Color(0xFF2A2E38), child: const Icon(Icons.broken_image_outlined, size: 16, color: Color(0xFF707B8E)))),
                ),
                const SizedBox(width: 6),
              ],
              const Spacer(),
              Text('📷 ${photos.length} 张', style: const TextStyle(fontSize: 10.5, color: Color(0xFFB5BCC9))),
            ])
          else
            const Text('（无照片）', style: TextStyle(fontSize: 10.5, color: Color(0xFF707B8E))),
          if (t.owner.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(children: [
              const Icon(Icons.person_outline, size: 12, color: Color(0xFF707B8E)),
              const SizedBox(width: 5),
              Expanded(child: Text('责任人：${t.owner}', style: const TextStyle(fontSize: 10.5, color: Color(0xFFB5BCC9)), maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
          ],
          if (t.deadline.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(children: [
              const Icon(Icons.event_outlined, size: 12, color: Color(0xFF707B8E)),
              const SizedBox(width: 5),
              Expanded(child: Text('截止：${t.deadline}', style: const TextStyle(fontSize: 10.5, color: Color(0xFFB5BCC9)), maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
          ],
          if (t.importedAt.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(children: [
              const Icon(Icons.schedule, size: 12, color: Color(0xFF707B8E)),
              const SizedBox(width: 5),
              Expanded(child: Text('导入：${t.importedAt}', style: const TextStyle(fontSize: 10, color: Color(0xFF707B8E)), maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
          ],
        ]),
      ),
    );
  }
}
