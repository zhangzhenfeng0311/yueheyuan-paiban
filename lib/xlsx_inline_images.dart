/// XLSX 单元格内嵌图片工具
///
/// Flutter 的 excel 包不支持往单元格插图，这里在它生成的 xlsx 上直接补 OOXML
/// drawing 部件（xl/drawings/drawing1.xml + 关系 + xl/media + Content_Types）。
/// 经验证：WPS / Excel / openpyxl 都能识别为真正的单元格图片（不是超链接）。
///
/// v9.6 起：
/// - 台账页缩略图用 oneCellAnchor 固定尺寸 + 按原图比例 letterbox 居中，不再拉伸变形；
/// - 每张缩略图带超链接，点击跳到「照片大图」页对应行看大图；
/// - 「照片大图」页复用同一份 xl/media 字节（不重复存图），文件体积不翻倍。

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

const int _emuPerPx = 9525;

/// 台账页缩略图槽位（像素）：所有缩略图占同样大小的格子，整齐排列
const int _thumbSlotW = 76;
const int _thumbSlotH = 54;
/// 大图页图片最大区域（像素）
const int _bigSlotW = 640;
const int _bigSlotH = 450;
const String _bigSheetName = '照片大图';

class XlsxImage {
  /// 0-based 列
  final int col;
  /// 0-based 行
  final int row;
  /// 图片上沿相对本行顶部的像素偏移（第 i 张 = i * slotH）
  final int fromOffsetPx;
  final int toOffsetPx;
  final Uint8List bytes;
  /// png / jpg / jpeg / webp
  final String ext;
  /// 原图宽高（用于等比缩放，<=0 时按 4:3 兜底）
  final int srcW;
  final int srcH;

  XlsxImage({
    required this.col,
    required this.row,
    required this.fromOffsetPx,
    required this.toOffsetPx,
    required this.bytes,
    required this.ext,
    this.srcW = 0,
    this.srcH = 0,
  });
}

/// 按目标槽位等比缩放并返回居中偏移（letterbox，不变形）
({int w, int h, int offX, int offY}) _fit(int srcW, int srcH, int slotW, int slotH) {
  final w0 = srcW > 0 ? srcW : 4;
  final h0 = srcH > 0 ? srcH : 3;
  final s = (slotW / w0 < slotH / h0) ? slotW / w0 : slotH / h0;
  final w = (w0 * s).round().clamp(1, slotW);
  final h = (h0 * s).round().clamp(1, slotH);
  return (w: w, h: h, offX: (slotW - w) ~/ 2, offY: (slotH - h) ~/ 2);
}

class XlsxEmbedder {
  /// 把 [images] 嵌进 excel.encode() 生成的 xlsx，返回可直接写文件的新字节
  static List<int> embed(List<int> xlsxBytes, List<XlsxImage> images) {
    if (images.isEmpty) return xlsxBytes;

    final src = ZipDecoder().decodeBytes(xlsxBytes);

    // ---------- 台账页 drawing1：缩略图 + 点击跳转 ----------
    final drawing = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..writeln('<xdr:wsDr '
          'xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" '
          'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">');
    final drawingRels = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..writeln('<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">');

    final extSet = <String>{};
    for (int i = 0; i < images.length; i++) {
      final im = images[i];
      final rid = i + 1;               // 图片 media 关系
      final hrid = 'H${i + 1}';        // 超链接关系 id
      final ext = _normExt(im.ext);
      extSet.add(ext);
      final f = _fit(im.srcW, im.srcH, _thumbSlotW, _thumbSlotH);
      final fromX = im.col;
      final fromY = im.row;
      final colOff = f.offX * _emuPerPx;
      final rowOff = (im.fromOffsetPx + f.offY) * _emuPerPx;
      drawing
        ..writeln('<xdr:oneCellAnchor>'
            '<xdr:from><xdr:col>$fromX</xdr:col><xdr:colOff>$colOff</xdr:colOff>'
            '<xdr:row>$fromY</xdr:row><xdr:rowOff>$rowOff</xdr:rowOff></xdr:from>'
            '<xdr:ext cx="${f.w * _emuPerPx}" cy="${f.h * _emuPerPx}"/>'
            '<xdr:pic>'
            '<xdr:nvPicPr><xdr:cNvPr id="${i + 2}" name="照片${i + 1}">'
            '<a:hlinkClick r:id="rId$hrid" location="\'$_bigSheetName\'!A${i + 2}" tooltip="点击查看大图"/>'
            '</xdr:cNvPr><xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr>'
            '<xdr:blipFill><a:blip r:embed="rId$rid"/>'
            '<a:stretch><a:fillRect/></a:stretch></xdr:blipFill>'
            '<xdr:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/></a:xfrm>'
            '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr>'
            '</xdr:pic><xdr:clientData/></xdr:oneCellAnchor>');
      drawingRels.writeln('<Relationship Id="rId$rid" '
          'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" '
          'Target="../media/image${i + 1}.$ext"/>');
      // 内部跳转：关系指向同一工作簿的大图 sheet，具体落点写在 hlinkClick 的 location 上。
      // 不能用 Target="#'照片大图'!A2" + TargetMode="External"，WPS 会当成外部文件打开并报「无法打开指定的文件」。
      drawingRels.writeln('<Relationship Id="rId$hrid" '
          'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink" '
          'Target="../worksheets/sheet2.xml"/>');
    }
    drawing.writeln('</xdr:wsDr>');
    drawingRels.writeln('</Relationships>');

    const sheetRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" '
        'Target="../drawings/drawing1.xml"/></Relationships>';

    // ---------- 大图页 drawing2：复用同一份 media ----------
    final bigDrawing = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..writeln('<xdr:wsDr '
          'xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" '
          'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">');
    final bigRels = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..writeln('<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">');
    for (int i = 0; i < images.length; i++) {
      final im = images[i];
      final ext = _normExt(im.ext);
      final f = _fit(im.srcW, im.srcH, _bigSlotW, _bigSlotH);
      final row = i + 1; // 0-based：第 i 张在第 i+1 行（Excel 第 i+2 行）
      bigDrawing
        ..writeln('<xdr:oneCellAnchor>'
            '<xdr:from><xdr:col>1</xdr:col><xdr:colOff>${f.offX * _emuPerPx}</xdr:colOff>'
            '<xdr:row>$row</xdr:row><xdr:rowOff>${f.offY * _emuPerPx}</xdr:rowOff></xdr:from>'
            '<xdr:ext cx="${f.w * _emuPerPx}" cy="${f.h * _emuPerPx}"/>'
            '<xdr:pic><xdr:nvPicPr><xdr:cNvPr id="${i + 2}" name="大图${i + 1}"/>'
            '<xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr>'
            '<xdr:blipFill><a:blip r:embed="rId${i + 1}"/>'
            '<a:stretch><a:fillRect/></a:stretch></xdr:blipFill>'
            '<xdr:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/></a:xfrm>'
            '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic>'
            '<xdr:clientData/></xdr:oneCellAnchor>');
      bigRels.writeln('<Relationship Id="rId${i + 1}" '
          'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" '
          'Target="../media/image${i + 1}.$ext"/>');
    }
    bigDrawing.writeln('</xdr:wsDr>');
    bigRels.writeln('</Relationships>');

    // 大图页 sheetData：A 列序号、B 列留空（图浮在上面），每行撑高
    final bigSheetRows = StringBuffer()
      ..writeln('<row r="1"><c r="A1" t="inlineStr"><is><t>照片大图（点台账缩略图可跳到对应行）</t></is></c></row>');
    for (int i = 0; i < images.length; i++) {
      final r = i + 2;
      bigSheetRows.writeln('<row r="$r" ht="345" customHeight="1">'
          '<c r="A$r" t="inlineStr"><is><t>照片${i + 1}</t></is></c></row>');
    }
    final bigSheetXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<cols><col min="1" max="1" width="12" customWidth="1"/>'
        '<col min="2" max="2" width="86" customWidth="1"/></cols>'
        '<sheetData>${bigSheetRows.toString()}</sheetData>'
        '<drawing r:id="rId1"/></worksheet>';
    const bigSheetRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" '
        'Target="../drawings/drawing2.xml"/></Relationships>';

    final drawingBytes = utf8.encode(drawing.toString());
    final drawingRelsBytes = utf8.encode(drawingRels.toString());
    final sheetRelsBytes = utf8.encode(sheetRels);
    final bigDrawingBytes = utf8.encode(bigDrawing.toString());
    final bigRelsBytes = utf8.encode(bigRels.toString());
    final bigSheetBytes = utf8.encode(bigSheetXml);
    final bigSheetRelsBytes = utf8.encode(bigSheetRels);

    // 找 workbook 里最大 sheetId 与最大 rId，生成新的大图 sheet 条目
    int maxSheetId = 1;
    int maxRid = 5;
    final wbRaw = src.files.firstWhere((f) => f.name == 'xl/workbook.xml',
        orElse: () => ArchiveFile('', 0, []));
    if (wbRaw.content is List<int>) {
      final wb = utf8.decode(wbRaw.content as List<int>);
      for (final m in RegExp(r'sheetId="(\d+)"').allMatches(wb)) {
        maxSheetId = int.tryParse(m.group(1) ?? '') ?? maxSheetId;
      }
      for (final m in RegExp(r'Id="rId(\d+)"').allMatches(wb)) {
        final v = int.tryParse(m.group(1) ?? '');
        if (v != null && v > maxRid) maxRid = v;
      }
    }
    final newSheetId = maxSheetId + 1;
    final newRid = 'rId${maxRid + 1}';

    final out = Archive();
    for (final f in src.files) {
      List<int> content = f.content as List<int>;
      switch (f.name) {
        case 'xl/drawings/drawing1.xml':
          content = drawingBytes;
          break;
        case 'xl/worksheets/_rels/sheet1.xml.rels':
          content = sheetRelsBytes;
          break;
        case 'xl/worksheets/sheet1.xml':
          var xml = utf8.decode(content);
          if (!xml.contains('<drawing ')) {
            xml = xml.replaceFirst('</worksheet>', '<drawing r:id="rId1"/></worksheet>');
            content = utf8.encode(xml);
          }
          break;
        case 'xl/workbook.xml':
          var xml = utf8.decode(content);
          if (!xml.contains('name="$_bigSheetName"')) {
            xml = xml.replaceFirst('</sheets>',
                '<sheet state="visible" name="$_bigSheetName" sheetId="$newSheetId" r:id="$newRid"/></sheets>');
            content = utf8.encode(xml);
          }
          break;
        case 'xl/_rels/workbook.xml.rels':
          var xml = utf8.decode(content);
          if (!xml.contains('worksheets/sheet2.xml')) {
            xml = xml.replaceFirst('</Relationships>',
                '<Relationship Id="$newRid" '
                'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" '
                'Target="worksheets/sheet2.xml"/></Relationships>');
            content = utf8.encode(xml);
          }
          break;
        case '[Content_Types].xml':
          var ct = utf8.decode(content);
          if (!ct.contains('PartName="/xl/worksheets/sheet2.xml"')) {
            ct = ct.replaceFirst('</Types>',
                '<Override ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml" '
                'PartName="/xl/worksheets/sheet2.xml"/></Types>');
          }
          if (!ct.contains('PartName="/xl/drawings/drawing2.xml"')) {
            ct = ct.replaceFirst('</Types>',
                '<Override ContentType="application/vnd.openxmlformats-officedocument.drawing+xml" '
                'PartName="/xl/drawings/drawing2.xml"/></Types>');
          }
          for (final ext in extSet) {
            if (!ct.contains('Extension="$ext"')) {
              final mime = _mimeOf(ext);
              ct = ct.replaceFirst('</Types>',
                  '<Default Extension="$ext" ContentType="$mime"/></Types>');
            }
          }
          content = utf8.encode(ct);
          break;
      }
      out.addFile(ArchiveFile(f.name, content.length, content));
    }
    // 补 drawing1 的关系文件（excel 包通常不带）
    out.addFile(ArchiveFile('xl/drawings/_rels/drawing1.xml.rels',
        drawingRelsBytes.length, drawingRelsBytes));
    // 大图页部件
    out.addFile(ArchiveFile('xl/drawings/drawing2.xml', bigDrawingBytes.length, bigDrawingBytes));
    out.addFile(ArchiveFile('xl/drawings/_rels/drawing2.xml.rels', bigRelsBytes.length, bigRelsBytes));
    out.addFile(ArchiveFile('xl/worksheets/sheet2.xml', bigSheetBytes.length, bigSheetBytes));
    out.addFile(ArchiveFile('xl/worksheets/_rels/sheet2.xml.rels', bigSheetRelsBytes.length, bigSheetRelsBytes));
    // media 只存一份，台账与大图页共用
    for (int i = 0; i < images.length; i++) {
      final im = images[i];
      final name = 'xl/media/image${i + 1}.${_normExt(im.ext)}';
      out.addFile(ArchiveFile(name, im.bytes.length, im.bytes));
    }
    final encoded = ZipEncoder().encode(out);
    return encoded ?? xlsxBytes;
  }

  static String _normExt(String ext) {
    final e = ext.replaceAll('.', '').toLowerCase();
    if (e == 'jpeg') return 'jpg';
    if (e == 'png' || e == 'jpg' || e == 'webp') return e;
    return 'png';
  }

  static String _mimeOf(String ext) {
    switch (ext) {
      case 'jpg': return 'image/jpeg';
      case 'webp': return 'image/webp';
      default: return 'image/png';
    }
  }
}
