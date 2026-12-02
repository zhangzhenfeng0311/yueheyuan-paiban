/// 综合治理台账 · 详情页（超管只读快照）
/// 展示 7 类治理工单全字段 + 所有环节照片（before/after/photos/...）

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants.dart';
import '../models.dart';
import '../store.dart';
import 'gov_constants.dart';
import 'gov_edit_page.dart';

class GovDetailPage extends StatelessWidget {
  final GovTicket ticket;
  const GovDetailPage({super.key, required this.ticket});

  @override
  Widget build(BuildContext context) {
    final store = context.read<AppStore>();
    final t = ticket;
    final biz = govBizOf(t.biz);
    final closed = govIsClosed(t);
    final statusColor = govStatusColor(t);
    final statusLabel = govStatusLabel(t);
    final raw = t.raw;

    // 按业务取照片分组（beforePhotos/afterPhotos/photos/reviewPhotos/enforcementPhotos/pingAnBanPhotos）
    final groups = <String, List<String>>{
      'beforePhotos': t.photoUrls['beforePhotos'] ?? const [],
      'afterPhotos': t.photoUrls['afterPhotos'] ?? const [],
      'photos': t.photoUrls['photos'] ?? const [],
      'reviewPhotos': t.photoUrls['reviewPhotos'] ?? const [],
      'enforcementPhotos': t.photoUrls['enforcementPhotos'] ?? const [],
      'pingAnBanPhotos': t.photoUrls['pingAnBanPhotos'] ?? const [],
    };
    final labelOf = const {
      'beforePhotos': '① 现场照片',
      'afterPhotos': '② 整改照片',
      'photos': '工单照片',
      'reviewPhotos': '③ 复查照片',
      'enforcementPhotos': '④ 执法现场照片',
      'pingAnBanPhotos': '上报平安办照片',
    };
    final presentGroups = groups.entries.where((e) => e.value.isNotEmpty).toList();

    return Scaffold(
      backgroundColor: const Color(0xFF101218),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A1D24),
        elevation: 0,
        centerTitle: false,
        title: const Text('治理工单详情', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
        actions: [
          // v15.2：超管可编辑（含删除）；仅 App 录入的工单可改，网站镜像只读
          if (store.me.isSuperAdmin && t.origin == 'app')
            IconButton(
              tooltip: '编辑',
              icon: const Icon(Icons.edit_outlined, color: Color(0xFFF0AA2C)),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => GovEditPage(ticket: t))),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(child: _Header(t: t, biz: biz, closed: closed, statusColor: statusColor, statusLabel: statusLabel)),
        // 全字段快照（raw 展开）
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          child: _SectionCard(title: '全字段快照', icon: Icons.description_outlined, child: _rawFields(raw, t)),
        )),
        // 照片分组
        if (presentGroups.isNotEmpty)
          SliverToBoxAdapter(child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
            child: _SectionCard(title: '照片留痕', icon: Icons.photo_library_outlined, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final g in presentGroups) ...[
                const SizedBox(height: 10),
                Row(children: [
                  Icon(Icons.photo_outlined, size: 13, color: biz.color),
                  const SizedBox(width: 5),
                  Text('${labelOf[g.key]}（${g.value.length} 张）', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white70)),
                ]),
                const SizedBox(height: 8),
                _photoGrid(g.value),
              ],
            ])),
          )),
        // 源信息
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
          child: _SectionCard(title: '数据源', icon: Icons.cloud_outlined, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _row('数据来源', t.source == 'yueheyuanshuju' ? '画布数据中台（悦和园社区）' : (t.source == 'zzfzzf180' ? '工单台账（zzfzzf180）' : t.source)),
            _row('业务码', t.biz),
            if (t.importedAt.isNotEmpty) _row('导入时间', t.importedAt),
            _row('工单编号', t.ticketNo.isNotEmpty ? t.ticketNo : '（无编号）'),
          ])),
        )),
      ]),
    );
  }

  Widget _rawFields(Map<String, dynamic> raw, GovTicket t) {
    final keys = raw.keys.toList()..sort();
    if (keys.isEmpty) return const Text('（无源记录字段）', style: TextStyle(fontSize: 11.5, color: Color(0xFF707B8E)));
    // 过滤掉照片 URL / 内部标记字段
    final skip = const {'_id', '_govProcessed', 'beforePhotosUrl', 'afterPhotosUrl', 'photosUrl', 'reviewPhotosUrl', 'enforcementPhotosUrl', 'pingAnBanPhotosUrl'};
    final shown = keys.where((k) => !skip.contains(k)).toList();
    if (shown.isEmpty) return const Text('（无展示字段）', style: TextStyle(fontSize: 11.5, color: Color(0xFF707B8E)));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final k in shown) ...[
        _row(k, raw[k]?.toString() ?? '—'),
      ],
    ]);
  }

  Widget _row(String label, String value) {
    final v = value.isEmpty ? '—' : value;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 72, child: Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF707B8E)))),
        Expanded(child: Text(v, style: const TextStyle(fontSize: 12, color: Color(0xFFD5DBE5), height: 1.45))),
      ]),
    );
  }

  Widget _photoGrid(List<String> urls) {
    final list = urls;
    final rows = <Widget>[];
    for (var i = 0; i < list.length; i += 2) {
      final left = list[i];
      final right = i + 1 < list.length ? list[i + 1] : null;
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: AspectRatio(aspectRatio: 1.25, child: Image.network(
              left,
              fit: BoxFit.cover,
              errorBuilder: (context, e, s) => Container(color: const Color(0xFF2A2E38), child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.broken_image_outlined, size: 22, color: Color(0xFF707B8E)),
                const SizedBox(height: 4),
                Text('${list.indexOf(left) + 1}', style: const TextStyle(fontSize: 10, color: Color(0xFF707B8E))),
              ])))),
            ),
          ),
          const SizedBox(width: 8),
          if (right != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: AspectRatio(aspectRatio: 1.25, child: Image.network(
                right,
                fit: BoxFit.cover,
                errorBuilder: (context, e, s) => Container(color: const Color(0xFF2A2E38), child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.broken_image_outlined, size: 22, color: Color(0xFF707B8E)),
                  const SizedBox(height: 4),
                  Text('${list.indexOf(right) + 1}', style: const TextStyle(fontSize: 10, color: Color(0xFF707B8E))),
                ])))),
              ),
            )
          else
            const SizedBox.shrink(),
        ]),
      ));
    }
    return Column(children: rows);
  }
}

class _Header extends StatelessWidget {
  final GovTicket t;
  final GovBizMeta biz;
  final bool closed;
  final Color statusColor;
  final String statusLabel;
  const _Header({required this.t, required this.biz, required this.closed, required this.statusColor, required this.statusLabel});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF7D1A17), Color(0xFF8A1F1B)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
        borderRadius: const BorderRadius.only(bottomLeft: Radius.circular(20), bottomRight: Radius.circular(20)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 44, height: 44,
            decoration: BoxDecoration(color: biz.color.withOpacity(0.22), borderRadius: BorderRadius.circular(12)),
            child: Icon(biz.icon, color: biz.color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.title.isNotEmpty ? t.title : (t.ticketNo.isNotEmpty ? '工单 ${t.ticketNo}' : '综合治理工单'),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white),
                maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 6),
              Row(children: [
                Text(biz.label, style: TextStyle(fontSize: 11, color: biz.color, fontWeight: FontWeight.w600)),
                if (t.building.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Text('${t.building}${t.unit.isNotEmpty ? ' · ' + t.unit : ''}', style: const TextStyle(fontSize: 11, color: Colors.white70)),
                ],
              ]),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: closed ? const Color(0xFF1FB573).withOpacity(0.2) : statusColor.withOpacity(0.2), borderRadius: BorderRadius.circular(8)),
            child: Text(statusLabel, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: closed ? const Color(0xFF1FB573) : statusColor)),
          ),
          const Spacer(),
          if (t.owner.isNotEmpty)
            Text('责任人：${t.owner}', style: const TextStyle(fontSize: 11.5, color: Colors.white70)),
        ]),
      ]),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;
  const _SectionCard({required this.title, required this.icon, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1D24),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF2A2E38), width: 1.0),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 16, color: const Color(0xFFF0AA2C)),
          const SizedBox(width: 8),
          Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
        ]),
        const SizedBox(height: 10),
        child,
      ]),
    );
  }
}
