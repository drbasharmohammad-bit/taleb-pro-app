/// عرض محتوى HTML القادم من بنك الأسئلة كنص آمن بلا حزم خارجية.
///
/// يدعم الوسوم الشائعة في المحتوى (p, br, b, strong, i, em, u, sup,
/// sub, span, div, li, a) ويتجاهل أي وسم آخر مع إبقاء نصّه، ويفك
/// كيانات HTML، وينظّف أوامر LaTeX الشائعة إلى رموز مقروءة
/// (‎\frac{a}{b}‎ تصبح ‎(a)/(b)‎، و‎x^{2}‎ تصبح x²، و‎\times‎ تصبح ×).
/// لا يُنفَّذ أي كود ولا تُفتح روابط: الناتج TextSpan فقط.
library;

import 'package:flutter/material.dart';

/// نص منسّق من HTML المحتوى، باتجاه تلقائي حسب أول حرف قوي.
class HtmlText extends StatelessWidget {
  const HtmlText({
    super.key,
    required this.html,
    this.style,
    this.maxLines,
    this.textAlign,
  });

  final String html;
  final TextStyle? style;
  final int? maxLines;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final baseStyle = style ?? DefaultTextStyle.of(context).style;
    final spans = _parseHtmlToSpans(html, baseStyle);
    return Text.rich(
      TextSpan(style: baseStyle, children: spans),
      textAlign: textAlign ?? TextAlign.start,
      textDirection: _detectDirection(html) ?? Directionality.of(context),
      maxLines: maxLines,
      overflow: maxLines == null ? TextOverflow.visible : TextOverflow.ellipsis,
    );
  }
}

/// نص نقي من HTML/LaTeX للبحث والمعاينة: بلا وسوم، مسافات مضغوطة.
String plainText(String html) {
  if (html.isEmpty) return '';
  var text = _stripUnsafeBlocks(html);
  text = _cleanMathSegments(text, escapeForHtml: false);
  text = text.replaceAll(
    RegExp(r'<\s*br\s*/?\s*>', caseSensitive: false),
    ' ',
  );
  text = text.replaceAll(
    RegExp(
      r'</\s*(p|div|li|tr|h[1-6]|blockquote|section|article)\s*>',
      caseSensitive: false,
    ),
    ' ',
  );
  text = text.replaceAll(RegExp(r'<[^>]*>'), '');
  text = _decodeEntities(text);
  if (_looksLikeLatex(text)) text = _cleanLatex(text);
  return text.replaceAll(RegExp(r'\s+'), ' ').trim();
}

// ---------------------------------------------------------------------------
// اتجاه النص
// ---------------------------------------------------------------------------

/// أول حرف قوي الاتجاه يحسم: عربي/عبري → RTL، لاتيني → LTR.
TextDirection? _detectDirection(String html) {
  final text = plainText(html);
  for (final rune in text.runes) {
    if ((rune >= 0x0590 && rune <= 0x08FF) || // عبري + عربي
        (rune >= 0xFB1D && rune <= 0xFDFF) ||
        (rune >= 0xFE70 && rune <= 0xFEFF)) {
      return TextDirection.rtl;
    }
    if ((rune >= 0x41 && rune <= 0x5A) || // A-Z
        (rune >= 0x61 && rune <= 0x7A) || // a-z
        (rune >= 0xC0 && rune <= 0x24F)) {
      // لاتيني ممتد
      return TextDirection.ltr;
    }
  }
  return null;
}

// ---------------------------------------------------------------------------
// تحليل HTML إلى TextSpan
// ---------------------------------------------------------------------------

final RegExp _tagPattern = RegExp(
  r'<(/?)([a-zA-Z][a-zA-Z0-9]*)((?:\s[^>]*)?)(/?)>',
);

List<TextSpan> _parseHtmlToSpans(String html, TextStyle baseStyle) {
  final source = _cleanMathSegments(_stripUnsafeBlocks(html), escapeForHtml: true);
  final spans = <TextSpan>[];
  var bold = 0;
  var italic = 0;
  var underline = 0;
  var sup = 0;
  var sub = 0;
  var pendingBreaks = 0;
  var pendingBullet = false;

  TextStyle currentStyle() {
    var style = baseStyle;
    if (bold > 0) style = style.copyWith(fontWeight: FontWeight.w700);
    if (italic > 0) style = style.copyWith(fontStyle: FontStyle.italic);
    if (underline > 0) {
      style = style.copyWith(decoration: TextDecoration.underline);
    }
    if (sup > 0 || sub > 0) {
      final size = (style.fontSize ?? 16) * 0.75;
      style = style.copyWith(fontSize: size);
    }
    return style;
  }

  void addText(String raw) {
    var text = _decodeEntities(raw);
    if (_looksLikeLatex(text)) text = _cleanLatex(text);
    text = text.replaceAll(RegExp(r'\s+'), ' ');
    if (text.trim().isEmpty) {
      // مسافة واحدة فاصلة بين عناصر inline لا تُفقد، لكن لا تبدأ النص.
      if (spans.isNotEmpty && text.isNotEmpty && pendingBreaks == 0) {
        spans.add(TextSpan(text: ' ', style: currentStyle()));
      }
      return;
    }
    if (spans.isEmpty) text = text.trimLeft();
    if (pendingBreaks > 0 && spans.isNotEmpty) {
      spans.add(TextSpan(text: '\n' * pendingBreaks, style: baseStyle));
      text = text.trimLeft();
    }
    pendingBreaks = 0;
    if (pendingBullet) {
      text = '• ${text.trimLeft()}';
      pendingBullet = false;
    }
    spans.add(TextSpan(text: text, style: currentStyle()));
  }

  var cursor = 0;
  for (final match in _tagPattern.allMatches(source)) {
    if (match.start > cursor) {
      addText(source.substring(cursor, match.start));
    }
    cursor = match.end;
    final closing = match.group(1) == '/';
    final tag = match.group(2)!.toLowerCase();
    final selfClosing = match.group(4) == '/';

    switch (tag) {
      case 'br':
        if (spans.isNotEmpty && pendingBreaks == 0) {
          spans.add(TextSpan(text: '\n', style: baseStyle));
        } else if (pendingBreaks < 1) {
          pendingBreaks = 1;
        }
      case 'p':
      case 'div':
      case 'blockquote':
      case 'section':
      case 'article':
      case 'h1':
      case 'h2':
      case 'h3':
      case 'h4':
      case 'h5':
      case 'h6':
      case 'tr':
        // حدّ فقرة: سطر فارغ بين الكتل، لا في البداية ولا مضاعفًا.
        if (pendingBreaks < 2) pendingBreaks = 2;
      case 'li':
        if (closing) {
          if (pendingBreaks < 1) pendingBreaks = 1;
        } else {
          if (pendingBreaks < 1) pendingBreaks = 1;
          pendingBullet = true;
        }
      case 'ul':
      case 'ol':
        if (pendingBreaks < 1) pendingBreaks = 1;
      case 'b':
      case 'strong':
        bold = closing ? (bold > 0 ? bold - 1 : 0) : bold + 1;
        if (selfClosing && bold > 0) bold--;
      case 'i':
      case 'em':
        italic = closing ? (italic > 0 ? italic - 1 : 0) : italic + 1;
        if (selfClosing && italic > 0) italic--;
      case 'u':
        underline =
            closing ? (underline > 0 ? underline - 1 : 0) : underline + 1;
        if (selfClosing && underline > 0) underline--;
      case 'sup':
        sup = closing ? (sup > 0 ? sup - 1 : 0) : sup + 1;
        if (selfClosing && sup > 0) sup--;
      case 'sub':
        sub = closing ? (sub > 0 ? sub - 1 : 0) : sub + 1;
        if (selfClosing && sub > 0) sub--;
      case 'a':
        // الروابط تُعرض نصًّا مسطّرًا فقط؛ لا فتح ولا تنفيذ.
        underline =
            closing ? (underline > 0 ? underline - 1 : 0) : underline + 1;
        if (selfClosing && underline > 0) underline--;
      default:
        // span/font/small/big وغيرها: شفافة، يبقى نصّها.
        break;
    }
  }
  if (cursor < source.length) addText(source.substring(cursor));

  // قصّ المسافات والأسطر من الطرفين.
  while (spans.isNotEmpty && (spans.first.text ?? '').trim().isEmpty) {
    spans.removeAt(0);
  }
  while (spans.isNotEmpty && (spans.last.text ?? '').trim().isEmpty) {
    spans.removeLast();
  }
  if (spans.isNotEmpty) {
    final first = spans.first;
    spans[0] = TextSpan(
      text: (first.text ?? '').trimLeft(),
      style: first.style,
    );
    final last = spans.last;
    spans[spans.length - 1] = TextSpan(
      text: (last.text ?? '').trimRight(),
      style: last.style,
    );
  }
  return spans;
}

/// حذف التعليقات وكتل script/style بمحتواها قبل أي تحليل.
String _stripUnsafeBlocks(String html) {
  var text = html.replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');
  text = text.replaceAll(
    RegExp(r'<\s*(script|style)\b[^>]*>[\s\S]*?<\s*/\s*\1\s*>',
        caseSensitive: false),
    '',
  );
  return text;
}

// ---------------------------------------------------------------------------
// كيانات HTML
// ---------------------------------------------------------------------------

const Map<String, String> _namedEntities = {
  'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'",
  'nbsp': ' ', 'deg': '°', 'plusmn': '±', 'minus': '−', 'times': '×',
  'divide': '÷', 'middot': '·', 'hellip': '…', 'le': '≤', 'ge': '≥',
  'ne': '≠', 'asymp': '≈', 'infin': '∞', 'pi': 'π', 'theta': 'θ',
  'alpha': 'α', 'beta': 'β', 'gamma': 'γ', 'delta': 'δ', 'epsilon': 'ε',
  'zeta': 'ζ', 'eta': 'η', 'iota': 'ι', 'kappa': 'κ', 'lambda': 'λ',
  'mu': 'μ', 'nu': 'ν', 'xi': 'ξ', 'rho': 'ρ', 'sigma': 'σ', 'tau': 'τ',
  'upsilon': 'υ', 'phi': 'φ', 'chi': 'χ', 'psi': 'ψ', 'omega': 'ω',
  'Delta': 'Δ', 'Sigma': 'Σ', 'Omega': 'Ω', 'Phi': 'Φ', 'Theta': 'Θ',
  'Lambda': 'Λ', 'Pi': 'Π', 'micro': 'µ', 'sup2': '²', 'sup3': '³',
  'frac12': '½', 'frac14': '¼', 'frac34': '¾', 'rarr': '→', 'larr': '←',
  'harr': '↔', 'radic': '√', 'int': '∫', 'sum': 'Σ', 'prod': 'Π',
  'part': '∂', 'nabla': '∇', 'isin': '∈', 'notin': '∉', 'sub': '⊂',
  'sup': '⊃', 'cup': '∪', 'cap': '∩', 'empty': '∅', 'forall': '∀',
  'exist': '∃', 'perp': '⊥', 'ang': '∠', 'cong': '≅', 'equiv': '≡',
  'prop': '∝', 'sim': '∼', 'sdot': '⋅', 'prime': '′', 'Prime': '″',
  'laquo': '«', 'raquo': '»', 'ldquo': '“', 'rdquo': '”',
  'lsquo': '‘', 'rsquo': '’', 'ndash': '–', 'mdash': '—',
  'copy': '©', 'reg': '®', 'trade': '™', 'euro': '€', 'pound': '£',
};

final RegExp _entityPattern = RegExp(r'&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z][a-zA-Z0-9]+);');

String _decodeEntities(String text) {
  return text.replaceAllMapped(_entityPattern, (match) {
    final body = match.group(1)!;
    if (body.startsWith('#x') || body.startsWith('#X')) {
      final code = int.tryParse(body.substring(2), radix: 16);
      return code == null ? match.group(0)! : String.fromCharCode(code);
    }
    if (body.startsWith('#')) {
      final code = int.tryParse(body.substring(1));
      return code == null ? match.group(0)! : String.fromCharCode(code);
    }
    return _namedEntities[body] ?? match.group(0)!;
  });
}

// ---------------------------------------------------------------------------
// تنظيف LaTeX
// ---------------------------------------------------------------------------

bool _looksLikeLatex(String text) =>
    RegExp(r'\\[a-zA-Z]').hasMatch(text) || text.contains(r'$');

/// تنظيف مقاطع الرياضيات المحصورة ($..$ و$$..$$ و\(..\) و\[..\]) قبل
/// تحليل HTML حتى لا يبتلع محلل الوسوم علامات أصغر/أكبر داخلها.
/// عند [escapeForHtml] تُهرَّب < و> و& في الناتج لتفك لاحقًا ككيانات.
String _cleanMathSegments(String text, {required bool escapeForHtml}) {
  String render(String inner) {
    final cleaned = _cleanLatex(inner);
    if (!escapeForHtml) return cleaned;
    return cleaned
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
  }

  var out = text.replaceAllMapped(
    RegExp(r'\$\$([\s\S]*?)\$\$'),
    (m) => render(m.group(1)!),
  );
  out = out.replaceAllMapped(
    RegExp(r'\\\[([\s\S]*?)\\\]'),
    (m) => render(m.group(1)!),
  );
  out = out.replaceAllMapped(
    RegExp(r'\\\(([\s\S]*?)\\\)'),
    (m) => render(m.group(1)!),
  );
  out = out.replaceAllMapped(
    RegExp(r'\$([^$\n]+)\$'),
    (m) => render(m.group(1)!),
  );
  return out;
}

const Map<String, String> _latexSymbols = {
  'times': '×', 'div': '÷', 'pm': '±', 'mp': '∓', 'cdot': '·',
  'cdots': '⋯', 'ldots': '…', 'dots': '…', 'le': '≤', 'leq': '≤',
  'ge': '≥', 'geq': '≥', 'neq': '≠', 'ne': '≠', 'approx': '≈',
  'equiv': '≡', 'cong': '≅', 'sim': '∼', 'propto': '∝',
  'infty': '∞', 'pi': 'π', 'theta': 'θ', 'alpha': 'α', 'beta': 'β',
  'gamma': 'γ', 'delta': 'δ', 'epsilon': 'ε', 'varepsilon': 'ε',
  'lambda': 'λ', 'mu': 'μ', 'nu': 'ν', 'rho': 'ρ', 'sigma': 'σ',
  'tau': 'τ', 'phi': 'φ', 'varphi': 'φ', 'omega': 'ω', 'psi': 'ψ',
  'chi': 'χ', 'xi': 'ξ', 'zeta': 'ζ', 'eta': 'η', 'iota': 'ι',
  'kappa': 'κ', 'upsilon': 'υ', 'Delta': 'Δ', 'Sigma': 'Σ',
  'Omega': 'Ω', 'Phi': 'Φ', 'Theta': 'Θ', 'Lambda': 'Λ', 'Pi': 'Π',
  'Gamma': 'Γ', 'Psi': 'Ψ', 'Xi': 'Ξ', 'degree': '°', 'circ': '°',
  'angle': '∠', 'triangle': '△', 'perp': '⊥', 'parallel': '∥',
  'in': '∈', 'notin': '∉', 'subset': '⊂', 'supset': '⊃',
  'subseteq': '⊆', 'supseteq': '⊇', 'cup': '∪', 'cap': '∩',
  'emptyset': '∅', 'forall': '∀', 'exists': '∃', 'sum': 'Σ',
  'prod': 'Π', 'int': '∫', 'partial': '∂', 'nabla': '∇',
  'rightarrow': '→', 'leftarrow': '←', 'leftrightarrow': '↔',
  'Rightarrow': '⇒', 'Leftarrow': '⇐', 'Leftrightarrow': '⇔',
  'to': '→', 'gets': '←', 'mapsto': '↦', 'prime': '′',
  'sin': 'sin', 'cos': 'cos', 'tan': 'tan', 'cot': 'cot', 'sec': 'sec',
  'csc': 'csc', 'log': 'log', 'ln': 'ln', 'lim': 'lim', 'max': 'max',
  'min': 'min', 'exp': 'exp', 'det': 'det', 'gcd': 'gcd', 'mod': 'mod',
  'quad': ' ', 'qquad': '  ', 'space': ' ',
};

/// أوامر تأخذ وسيطًا واحدًا ويبقى محتواه كما هو.
const Set<String> _latexWrapperCommands = {
  'text', 'mathrm', 'mathbf', 'mathit', 'mathbb', 'mathcal', 'operatorname',
  'overline', 'underline', 'hat', 'bar', 'vec', 'tilde', 'dot', 'ddot',
  'boxed', 'color',
};

const Map<String, String> _superscripts = {
  '0': '⁰', '1': '¹', '2': '²', '3': '³', '4': '⁴', '5': '⁵', '6': '⁶',
  '7': '⁷', '8': '⁸', '9': '⁹', '+': '⁺', '-': '⁻', '=': '⁼', '(': '⁽',
  ')': '⁾', 'n': 'ⁿ', 'i': 'ⁱ', 'x': 'ˣ', 'y': 'ʸ', 'a': 'ᵃ', 'b': 'ᵇ',
  'c': 'ᶜ', 'd': 'ᵈ', 'e': 'ᵉ', 'm': 'ᵐ', 't': 'ᵗ', '°': '°',
};

const Map<String, String> _subscripts = {
  '0': '₀', '1': '₁', '2': '₂', '3': '₃', '4': '₄', '5': '₅', '6': '₆',
  '7': '₇', '8': '₈', '9': '₉', '+': '₊', '-': '₋', '=': '₌', '(': '₍',
  ')': '₎', 'a': 'ₐ', 'e': 'ₑ', 'h': 'ₕ', 'i': 'ᵢ', 'j': 'ⱼ', 'k': 'ₖ',
  'l': 'ₗ', 'm': 'ₘ', 'n': 'ₙ', 'o': 'ₒ', 'p': 'ₚ', 'r': 'ᵣ', 's': 'ₛ',
  't': 'ₜ', 'u': 'ᵤ', 'v': 'ᵥ', 'x': 'ₓ',
};

/// تحويل تعبير LaTeX إلى نص مقروء. ماسح حرفي يفهم الأقواس المتداخلة،
/// لا تعبيرات نمطية هشة أمام \frac{\frac{a}{b}}{c}.
String _cleanLatex(String input) {
  final scanner = _LatexScanner(input);
  return scanner.run().replaceAll(RegExp(r'[ \t]+'), ' ').trim();
}

class _LatexScanner {
  _LatexScanner(this.source);

  final String source;
  int _pos = 0;

  String run() => _readUntil(null);

  /// قراءة حتى قوس الإغلاق المطابق (عند الدخول داخل مجموعة) أو النهاية.
  String _readUntil(String? stopAt) {
    final out = StringBuffer();
    while (_pos < source.length) {
      final ch = source[_pos];
      if (stopAt != null && ch == stopAt) {
        _pos++;
        break;
      }
      if (ch == r'\') {
        out.write(_readCommand());
      } else if (ch == '^' || ch == '_') {
        _pos++;
        final arg = _readArgument();
        out.write(_script(ch, arg));
      } else if (ch == '{' || ch == '}') {
        _pos++; // أقواس تجميع فقط
      } else if (ch == r'$') {
        _pos++; // محددات رياضيات متبقية
      } else {
        out.write(ch);
        _pos++;
      }
    }
    return out.toString();
  }

  /// وسيط أمر: مجموعة {..} أو أمر واحد أو حرف واحد.
  String _readArgument() {
    _skipSpaces();
    if (_pos >= source.length) return '';
    final ch = source[_pos];
    if (ch == '{') {
      _pos++;
      return _readUntil('}');
    }
    if (ch == r'\') return _readCommand();
    _pos++;
    return ch;
  }

  void _skipSpaces() {
    while (_pos < source.length && source[_pos] == ' ') {
      _pos++;
    }
  }

  String _readCommand() {
    _pos++; // تخطي \
    if (_pos >= source.length) return '';
    final first = source[_pos];
    if (!RegExp(r'[a-zA-Z]').hasMatch(first)) {
      // أوامر حرف واحد: \, \; \{ \% \\ إلخ
      _pos++;
      switch (first) {
        case ',':
        case ';':
        case ':':
        case ' ':
          return ' ';
        case r'\':
          return ' ';
        case '{':
          return '{';
        case '}':
          return '}';
        case '%':
          return '%';
        case r'$':
          return r'$';
        case '&':
          return '&';
        case '#':
          return '#';
        case '_':
          return '_';
        case '!':
          return '';
        default:
          return first;
      }
    }
    final start = _pos;
    while (_pos < source.length &&
        RegExp(r'[a-zA-Z]').hasMatch(source[_pos])) {
      _pos++;
    }
    final name = source.substring(start, _pos);

    switch (name) {
      case 'frac':
      case 'dfrac':
      case 'tfrac':
      case 'cfrac':
        final numerator = _readArgument().trim();
        final denominator = _readArgument().trim();
        return '($numerator)/($denominator)';
      case 'sqrt':
        _skipSpaces();
        String? index;
        if (_pos < source.length && source[_pos] == '[') {
          _pos++;
          index = _readUntil(']').trim();
        }
        final radicand = _readArgument().trim();
        if (index == null || index.isEmpty || index == '2') {
          return '√($radicand)';
        }
        return '${_script('^', index)}√($radicand)';
      case 'left':
      case 'right':
      case 'big':
      case 'Big':
      case 'bigg':
      case 'Bigg':
        // محددات حجم: يبقى القوس الذي بعدها ويختفي الأمر.
        _skipSpaces();
        if (_pos < source.length && source[_pos] == '.') _pos++;
        return '';
      default:
        if (_latexWrapperCommands.contains(name)) {
          if (name == 'color') {
            _readArgument(); // اسم اللون يُرمى، ويبقى النص التالي
            return '';
          }
          return _readArgument();
        }
        final symbol = _latexSymbols[name];
        if (symbol != null) return symbol;
        // أمر مجهول: يبقى اسمه مقروءًا بلا شرطة مائلة.
        return name;
    }
  }

  /// أس/دليل: رموز علوية/سفلية إن أمكن كليًا، وإلا ^(..) / _(..).
  String _script(String kind, String arg) {
    final trimmed = arg.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed == '°') return '°';
    final map = kind == '^' ? _superscripts : _subscripts;
    final buffer = StringBuffer();
    for (final rune in trimmed.runes) {
      final ch = String.fromCharCode(rune);
      final mapped = map[ch];
      if (mapped == null) return '$kind($trimmed)';
      buffer.write(mapped);
    }
    return buffer.toString();
  }
}
