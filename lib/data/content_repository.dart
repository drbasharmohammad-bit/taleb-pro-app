import 'dart:convert';
import 'dart:io' show GZipCodec;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show FlutterError, compute, kIsWeb;
import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import '../core/models.dart';
import 'contracts.dart';

/// تنفيذ [ContentRepository] من أصول التطبيق المضغوطة.
///
/// يقرأ `assets/data/manifest.json` (إن وجد) ليعرف لكل فرع ملفه:
/// حقيقي `<branch>.json.gz` أو تجريبي `demo-<branch>.json.gz`.
/// عند غياب المانيفست أو غياب الملف الحقيقي (كما في المستودع العام)
/// يرجع تلقائيًا إلى الملف التجريبي بدل أن ينهار التطبيق.
///
/// سقف الذاكرة: فرع واحد نشط فقط في الكاش؛ تحميل فرع آخر يُخلي السابق
/// قبل فك ضغط الجديد حتى لا يجتمع فرعان كبيران بالذاكرة معًا.
class AssetContentRepository implements ContentRepository {
  AssetContentRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;

  BranchData? _cached;
  Future<BranchData>? _inFlight;
  Branch? _inFlightBranch;
  Future<Map<String, _ManifestEntry>>? _manifestFuture;

  @override
  Future<BranchData> loadBranch(Branch branch) async {
    final cached = _cached;
    if (cached != null && cached.branch == branch) return cached;

    final inFlight = _inFlight;
    if (inFlight != null && _inFlightBranch == branch) return inFlight;

    // إخلاء الفرع السابق قبل تحميل الجديد احترامًا لسقف الذاكرة.
    _cached = null;
    final future = _load(branch);
    _inFlight = future;
    _inFlightBranch = branch;
    try {
      final data = await future;
      _cached = data;
      return data;
    } finally {
      if (identical(_inFlight, future)) {
        _inFlight = null;
        _inFlightBranch = null;
      }
    }
  }

  @override
  Future<bool> hasRealData(Branch branch) async {
    final manifest = await _manifest();
    return manifest[branch.id]?.real ?? false;
  }

  Future<BranchData> _load(Branch branch) async {
    final manifest = await _manifest();
    final entry = manifest[branch.id];
    final demoFile = 'demo-${branch.id}.json.gz';
    final file = entry?.file ?? demoFile;
    final isReal = entry?.real ?? false;

    var bytes = await _tryLoadAsset(file);
    var isDemo = !isReal;
    if (bytes == null && file != demoFile) {
      // المانيفست يشير لملف حقيقي غير موجود في هذه الحزمة
      // (مستودع عام/CI): نرجع للتجريبي بدل الفشل.
      bytes = await _tryLoadAsset(demoFile);
      isDemo = true;
    }
    if (bytes == null) {
      throw FormatException(
        'تعذّر العثور على ملف بيانات فرع «${branch.title}» داخل التطبيق. '
        'أعد تثبيت التطبيق أو حدّثه.',
      );
    }

    return compute(
      _decodeAndParse,
      _ParseArgs(
        branchId: branch.id,
        bytes: bytes,
        isDemo: isDemo,
        assetBytes: bytes.length,
      ),
    );
  }

  Future<Uint8List?> _tryLoadAsset(String file) async {
    try {
      final data = await _bundle.load('assets/data/$file');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } on FlutterError {
      return null;
    }
  }

  Future<Map<String, _ManifestEntry>> _manifest() {
    return _manifestFuture ??= _readManifest();
  }

  Future<Map<String, _ManifestEntry>> _readManifest() async {
    try {
      final text = await _bundle.loadString('assets/data/manifest.json');
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) return const {};
      final branches = decoded['branches'];
      if (branches is! Map<String, dynamic>) return const {};
      final out = <String, _ManifestEntry>{};
      for (final entry in branches.entries) {
        final value = entry.value;
        if (value is Map<String, dynamic> && value['file'] is String) {
          out[entry.key] = _ManifestEntry(
            file: value['file'] as String,
            real: value['real'] as bool? ?? false,
          );
        }
      }
      return out;
    } on FlutterError {
      // لا مانيفست: كل الفروع تجريبية.
      return const {};
    } on FormatException {
      // مانيفست تالف: نتعامل كأنه غير موجود ونرجع للتجريبي.
      return const {};
    }
  }
}

class _ManifestEntry {
  const _ManifestEntry({required this.file, required this.real});
  final String file;
  final bool real;
}

class _ParseArgs {
  const _ParseArgs({
    required this.branchId,
    required this.bytes,
    required this.isDemo,
    required this.assetBytes,
  });

  final String branchId;
  final Uint8List bytes;
  final bool isDemo;
  final int assetBytes;
}

/// يُنفَّذ في isolate عبر [compute]: فك gzip ثم UTF-8 ثم JSON وبناء النماذج،
/// حتى لا يتجمد خيط الواجهة أثناء تحميل فرع بعشرات آلاف الأسئلة.
BranchData _decodeAndParse(_ParseArgs args) {
  final branch = Branch.fromId(args.branchId);
  try {
    final bytes = args.bytes;
    final isGzip = bytes.length >= 2 && bytes[0] == 0x1f && bytes[1] == 0x8b;
    final List<int> raw;
    if (!isGzip) {
      raw = bytes;
    } else if (kIsWeb) {
      // dart:io GZipCodec غير متاح على الويب؛ مفكّك نقي للمعاينة.
      raw = _gunzipPure(bytes);
    } else {
      raw = GZipCodec().decode(bytes);
    }
    final text = utf8.decode(raw);
    return parseBranchData(
      text,
      branch: branch,
      isDemo: args.isDemo,
      assetBytes: args.assetBytes,
    );
  } on FormatException catch (e) {
    // رسائل parseBranchData عربية أصلًا؛ غيرها (gzip/UTF-8) نلفّه بعربية.
    if (e.message.startsWith('ملف بيانات')) rethrow;
    throw FormatException(
      'ملف بيانات فرع «${branch.title}» تالف أو غير مقروء (${e.message}).',
    );
  }
}

/// بناء [BranchData] من نص JSON بصيغة ملف الفرع — دالة نقية قابلة للاختبار.
///
/// الصيغة: `{branch, totalQuestions, subjects:[...], nodes:[{categoryId,
/// path, questions:[...]}], passages:[...]}` كما يولّدها tool/build_data.py.
/// مفتاح كل سؤال: `<branch>:<categoryId>:<questionId>` واسم مادته أول المسار.
BranchData parseBranchData(
  String jsonText, {
  required Branch branch,
  required bool isDemo,
  required int assetBytes,
}) {
  final Object? decoded;
  try {
    decoded = jsonDecode(jsonText);
  } on FormatException {
    throw const FormatException('ملف بيانات الفرع تالف: JSON غير صالح.');
  }
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('ملف بيانات الفرع تالف: البنية العليا ليست كائنًا.');
  }

  final fileBranch = decoded['branch'];
  if (fileBranch is String && fileBranch.isNotEmpty && fileBranch != branch.id) {
    throw FormatException(
      'ملف بيانات الفرع لا يطابق الفرع المطلوب «${branch.title}».',
    );
  }

  try {
    final subjects = ((decoded['subjects'] as List?) ?? const [])
        .map((e) => CategoryNode.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);

    final questionsByCategory = <int, List<QuestionItem>>{};
    var total = 0;
    for (final rawNode in (decoded['nodes'] as List?) ?? const []) {
      final node = rawNode as Map<String, dynamic>;
      final categoryId = (node['categoryId'] as num).toInt();
      final path = ((node['path'] as List?) ?? const [])
          .map((e) => '$e')
          .toList(growable: false);
      final subjectName = path.isEmpty ? '' : path.first;
      final questions = questionsByCategory.putIfAbsent(categoryId, () => []);
      for (final rawQuestion in (node['questions'] as List?) ?? const []) {
        final q = rawQuestion as Map<String, dynamic>;
        final questionId = (q['id'] as num).toInt();
        questions.add(
          QuestionItem(
            key: '${branch.id}:$categoryId:$questionId',
            questionId: questionId,
            branch: branch,
            categoryId: categoryId,
            subjectName: subjectName,
            path: path,
            titleHtml: q['title'] as String? ?? '',
            explanationHtml: q['exp'] as String? ?? '',
            style: styleFromString(q['style'] as String?),
            examSessions: ((q['sessions'] as List?) ?? const [])
                .map((e) => '$e')
                .toList(growable: false),
            passageId: (q['passageId'] as num?)?.toInt(),
            answers: ((q['answers'] as List?) ?? const [])
                .map((e) => AnswerItem.fromJson(e as Map<String, dynamic>))
                .toList(growable: false),
          ),
        );
        total++;
      }
    }

    final passages = <int, Passage>{};
    for (final rawPassage in (decoded['passages'] as List?) ?? const []) {
      final p = rawPassage as Map<String, dynamic>;
      final id = (p['id'] as num).toInt();
      final glossary = <String, String>{};
      final rawGlossary = p['glossary'];
      if (rawGlossary is Map) {
        for (final entry in rawGlossary.entries) {
          glossary['${entry.key}'] = '${entry.value}';
        }
      }
      passages[id] = Passage(
        id: id,
        title: p['title'] as String? ?? '',
        paragraphs: ((p['paragraphs'] as List?) ?? const [])
            .map((e) => '$e')
            .toList(growable: false),
        glossary: glossary,
      );
    }

    return BranchData(
      branch: branch,
      subjects: subjects,
      questionsByCategory: questionsByCategory,
      passages: passages,
      // العدد المحسوب من الأسئلة المقروءة فعلًا هو المرجع، لا رقم الملف.
      totalQuestions: total,
      isDemo: isDemo,
      assetBytes: assetBytes,
    );
  } on TypeError {
    throw const FormatException('ملف بيانات الفرع تالف: حقول ناقصة أو بأنواع خاطئة.');
  }
}

// ---------------------------------------------------------------------------
// مفكّك gzip نقي بلغة Dart لمسار الويب فقط (المعاينة).
// على المنصات الأصلية يُستخدم dart:io GZipCodec. هذا المفكّك يطبّق
// DEFLATE (RFC 1951) بأنواع كتله الثلاثة ويتحقق منطقيًا من الترويسة.
// ---------------------------------------------------------------------------

const _clOrder = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15];
const _lenBase = [
  3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59,
  67, 83, 99, 115, 131, 163, 195, 227, 258,
];
const _lenExtra = [
  0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4,
  5, 5, 5, 5, 0,
];
const _distBase = [
  1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513,
  769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577,
];
const _distExtra = [
  0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10,
  11, 11, 12, 12, 13, 13,
];

class _BitReader {
  _BitReader(this.bytes);

  final List<int> bytes;
  int pos = 0;
  int _buf = 0;
  int _len = 0;

  int read(int bits) {
    while (_len < bits) {
      if (pos >= bytes.length) {
        throw const FormatException('gzip stream ended early');
      }
      _buf |= bytes[pos] << _len;
      pos++;
      _len += 8;
    }
    final value = bits == 0 ? 0 : _buf & ((1 << bits) - 1);
    _buf >>= bits;
    _len -= bits;
    return value;
  }

  void alignToByte() {
    final drop = _len % 8;
    _buf >>= drop;
    _len -= drop;
  }
}

class _Huffman {
  _Huffman(List<int> lengths) {
    var max = 0;
    for (final l in lengths) {
      if (l > max) max = l;
    }
    maxLength = max;
    final counts = List<int>.filled(max + 1, 0);
    for (final l in lengths) {
      if (l > 0) counts[l]++;
    }
    final nextCode = List<int>.filled(max + 1, 0);
    var code = 0;
    for (var bits = 1; bits <= max; bits++) {
      code = (code + counts[bits - 1]) << 1;
      nextCode[bits] = code;
    }
    for (var symbol = 0; symbol < lengths.length; symbol++) {
      final l = lengths[symbol];
      if (l > 0) {
        _table[(l << 16) | nextCode[l]] = symbol;
        nextCode[l]++;
      }
    }
  }

  final Map<int, int> _table = {};
  late final int maxLength;

  int decode(_BitReader reader) {
    var code = 0;
    for (var length = 1; length <= maxLength; length++) {
      code = (code << 1) | reader.read(1);
      final symbol = _table[(length << 16) | code];
      if (symbol != null) return symbol;
    }
    throw const FormatException('invalid huffman code');
  }
}

List<int> _gunzipPure(List<int> data) {
  final out = <int>[];
  var offset = 0;
  while (offset < data.length) {
    if (data.length - offset < 18 ||
        data[offset] != 0x1f ||
        data[offset + 1] != 0x8b ||
        data[offset + 2] != 8) {
      throw const FormatException('invalid gzip header');
    }
    final flags = data[offset + 3];
    var pos = offset + 10;
    if (flags & 0x04 != 0) {
      final xlen = data[pos] | (data[pos + 1] << 8);
      pos += 2 + xlen;
    }
    if (flags & 0x08 != 0) {
      while (data[pos] != 0) {
        pos++;
      }
      pos++;
    }
    if (flags & 0x10 != 0) {
      while (data[pos] != 0) {
        pos++;
      }
      pos++;
    }
    if (flags & 0x02 != 0) pos += 2;

    final reader = _BitReader(data)..pos = pos;
    _inflate(reader, out);
    // بعد آخر كتلة يقف القارئ عند بداية ذيل gzip (CRC32 + الحجم = 8 بايتات).
    offset = reader.pos + 8;
  }
  return out;
}

void _inflate(_BitReader reader, List<int> out) {
  while (true) {
    final isFinal = reader.read(1) == 1;
    final type = reader.read(2);
    if (type == 0) {
      reader.alignToByte();
      final length = reader.bytes[reader.pos] |
          (reader.bytes[reader.pos + 1] << 8);
      reader.pos += 4; // LEN + NLEN
      for (var i = 0; i < length; i++) {
        out.add(reader.bytes[reader.pos + i]);
      }
      reader.pos += length;
    } else if (type == 1 || type == 2) {
      final List<int> litLengths;
      final List<int> distLengths;
      if (type == 1) {
        litLengths = [
          ...List<int>.filled(144, 8),
          ...List<int>.filled(112, 9),
          ...List<int>.filled(24, 7),
          ...List<int>.filled(8, 8),
        ];
        distLengths = List<int>.filled(30, 5);
      } else {
        final hlit = reader.read(5) + 257;
        final hdist = reader.read(5) + 1;
        final hclen = reader.read(4) + 4;
        final clLengths = List<int>.filled(19, 0);
        for (var i = 0; i < hclen; i++) {
          clLengths[_clOrder[i]] = reader.read(3);
        }
        final clHuffman = _Huffman(clLengths);
        final lengths = <int>[];
        while (lengths.length < hlit + hdist) {
          final symbol = clHuffman.decode(reader);
          if (symbol < 16) {
            lengths.add(symbol);
          } else if (symbol == 16) {
            final previous = lengths.last;
            final repeat = 3 + reader.read(2);
            for (var i = 0; i < repeat; i++) {
              lengths.add(previous);
            }
          } else if (symbol == 17) {
            final repeat = 3 + reader.read(3);
            for (var i = 0; i < repeat; i++) {
              lengths.add(0);
            }
          } else {
            final repeat = 11 + reader.read(7);
            for (var i = 0; i < repeat; i++) {
              lengths.add(0);
            }
          }
        }
        litLengths = lengths.sublist(0, hlit);
        distLengths = lengths.sublist(hlit, hlit + hdist);
      }

      final litHuffman = _Huffman(litLengths);
      final distHuffman = _Huffman(distLengths);
      while (true) {
        final symbol = litHuffman.decode(reader);
        if (symbol < 256) {
          out.add(symbol);
        } else if (symbol == 256) {
          break;
        } else {
          final index = symbol - 257;
          final length = _lenBase[index] + reader.read(_lenExtra[index]);
          final distSymbol = distHuffman.decode(reader);
          final distance =
              _distBase[distSymbol] + reader.read(_distExtra[distSymbol]);
          var start = out.length - distance;
          if (start < 0) {
            throw const FormatException('invalid deflate distance');
          }
          for (var i = 0; i < length; i++) {
            out.add(out[start]);
            start++;
          }
        }
      }
    } else {
      throw const FormatException('invalid deflate block type');
    }
    if (isFinal) return;
  }
}
