/// 车辆模块入口：分「机动车查询」「非机动车查询」两个独立台账模块
/// 每个模块各自导入导出 Excel，互不混淆（对齐小程序两个独立集合 vehicles / nonmotor_vehicles）
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../store.dart';
import 'vehicle_query_page.dart';

const _blue = Color(0xFF3D8BF2);
const _green = Color(0xFF1FB573);
const _card = Color(0xFF1A1D24);

class VehicleHomePage extends StatelessWidget {
  const VehicleHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppStore>();
    return Scaffold(
      appBar: AppBar(title: const Text('车辆管理')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 16),
          child: Text('请选择要查询的台账类型，两个台账分开管理、各自导入导出。',
              style: TextStyle(fontSize: 12.5, color: Colors.white54, height: 1.5)),
        ),
        _entryCard(
          context,
          icon: Icons.directions_car,
          color: _blue,
          title: '机动车查询',
          desc: '业主车 / 月租车 / 临时车台账\n车牌号 · 车辆分类 · 车主 · 电话 · 房号',
          count: store.vehicles.length,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VehicleQueryPage())),
        ),
        const SizedBox(height: 14),
        _entryCard(
          context,
          icon: Icons.two_wheeler,
          color: _green,
          title: '非机动车查询',
          desc: '电动自行车 / 三轮车台账\n车辆类型 · 车牌号码 · 自编编号 · 车主 · 电话 · 房号',
          count: store.nonmotorVehicles.length,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NonmotorQueryPage())),
        ),
        const SizedBox(height: 24),
        const Center(child: Text('悦和园社区物业 · 车辆台账', style: TextStyle(fontSize: 10, color: Colors.white30))),
      ]),
    );
  }

  Widget _entryCard(BuildContext context, {
    required IconData icon, required Color color, required String title,
    required String desc, required int count, required VoidCallback onTap,
  }) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Row(children: [
        Container(width: 54, height: 54,
          decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(14)),
          child: Icon(icon, color: color, size: 30)),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: color)),
          const SizedBox(height: 6),
          Text(desc, style: const TextStyle(fontSize: 11.5, color: Colors.white54, height: 1.5)),
        ])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(8)),
            child: Text('$count 条', style: TextStyle(fontSize: 11, color: color))),
          const SizedBox(height: 10),
          Icon(Icons.chevron_right, color: color.withOpacity(0.7)),
        ]),
      ]),
    ),
  );
}
