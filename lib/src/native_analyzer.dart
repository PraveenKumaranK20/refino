/// Bounded brace-balanced structural analyzer for Android (Kotlin/Java) and
/// iOS (Swift/Objective-C) Flutter plugin and platform-channel sources.
///
/// This is NOT a native Kotlin/Java/Swift/Obj-C compiler; comments and string
/// literals are stripped and method bodies are matched structurally.
library;

class NativeFinding {
  final String rule, path, evidence, recommendation;
  const NativeFinding(this.rule, this.path, this.evidence, this.recommendation);
}

String stripNativeCommentsAndStrings(String text) {
  final out = StringBuffer();
  var i = 0;
  while (i < text.length) {
    final c = text[i];
    final next = i + 1 < text.length ? text[i + 1] : '';
    if (c == '/' && next == '/') {
      i += 2;
      while (i < text.length && text[i] != '\n') i++;
      continue;
    }
    if (c == '/' && next == '*') {
      i += 2;
      while (i + 1 < text.length && !(text[i] == '*' && text[i + 1] == '/')) {
        i++;
      }
      i = i + 2 <= text.length ? i + 2 : text.length;
      continue;
    }
    if (c == '"' || c == "'") {
      final quote = c;
      out.write(quote);
      i++;
      while (i < text.length && text[i] != quote) {
        if (text[i] == '\\' && i + 1 < text.length) {
          i += 2;
          continue;
        }
        if (text[i] == '\n') break;
        i++;
      }
      if (i < text.length && text[i] == quote) {
        out.write(quote);
        i++;
      }
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

String? _extractBraceBlock(String src, int openBraceIndex) {
  if (openBraceIndex < 0 ||
      openBraceIndex >= src.length ||
      src[openBraceIndex] != '{') {
    return null;
  }
  var depth = 0;
  for (var i = openBraceIndex; i < src.length; i++) {
    if (src[i] == '{') {
      depth++;
    } else if (src[i] == '}') {
      depth--;
      if (depth == 0) return src.substring(openBraceIndex + 1, i);
    }
  }
  return null;
}

/// Analyze a single native plugin source file for bounded E06-02 (lifecycle
/// detach gap) and E07-02 (native method-channel result completion gap).
List<NativeFinding> analyzeNativeSource(
  String path,
  String rawSource, {
  required bool checkDetach,
  required bool checkResultCompletion,
}) {
  final findings = <NativeFinding>[];
  final src = stripNativeCommentsAndStrings(rawSource);
  final isAndroid = path.endsWith('.kt') || path.endsWith('.java');
  final isIos = path.endsWith('.swift') || path.endsWith('.m');

  if (checkDetach) {
    if (isAndroid) {
      final hasAttach = RegExp(r'\bonAttachedToEngine\b').hasMatch(src);
      final setsHandler = RegExp(r'\.setMethodCallHandler\s*\(\s*(?!null\b)')
          .hasMatch(src);
      final hasDetach = RegExp(r'\bonDetachedFromEngine\b').hasMatch(src);
      final clearsHandler = RegExp(r'\.setMethodCallHandler\s*\(\s*null\s*\)')
          .hasMatch(src);
      if (hasAttach && setsHandler && (!hasDetach || !clearsHandler)) {
        findings.add(
          NativeFinding(
            'E06-02',
            path,
            !hasDetach
                ? 'Android plugin registers MethodCallHandler in onAttachedToEngine with no onDetachedFromEngine override in this file.'
                : 'Android plugin registers MethodCallHandler without clearing setMethodCallHandler(null) during detach; delegated cleanup not established.',
            'Override onDetachedFromEngine and release channel handlers (setMethodCallHandler(null)) and native listeners.',
          ),
        );
      }
    } else if (isIos) {
      final registers = RegExp(
        r'\b(?:addMethodCallDelegate|setMethodCallHandler)\b',
      ).hasMatch(src);
      final detaches = RegExp(r'\b(?:detachFromEngine|deinit|dealloc)\b')
          .hasMatch(src);
      if (registers && !detaches) {
        findings.add(
          NativeFinding(
            'E06-02',
            path,
            'iOS plugin registers a method-call delegate/handler with no visible detachFromEngine/deinit cleanup in this file.',
            'Implement detachFromEngine(for:) or deinit cleanup if the plugin holds retained channels, observers, or native resources.',
          ),
        );
      }
    }
  }

  if (checkResultCompletion) {
    final handlerPattern = isAndroid
        ? RegExp(r'\bonMethodCall\s*\([^)]*\)\s*(?::\s*\w+\s*)?\{')
        : RegExp(r'\bhandle\s*\([^)]*result[^)]*\)\s*\{');
    final resultCall = isAndroid
        ? RegExp(r'\bresult\s*\.\s*(?:success|error|notImplemented)\s*\(')
        : RegExp(r'\bresult\s*\(');

    for (final match in handlerPattern.allMatches(src)) {
      final body = _extractBraceBlock(src, match.end - 1);
      if (body == null || !resultCall.hasMatch(body)) continue;

      final hasEmptyElseOrDefault = RegExp(
        r'\b(?:else|default)\s*(?::|\{)\s*(?:return\s*;?)?\s*\}',
      ).hasMatch(body);
      final hasEarlyReturnWithoutResult = RegExp(r'\{[^{}]*\breturn\s*;?\s*\}')
          .allMatches(body)
          .any((m) => !resultCall.hasMatch(m.group(0)!));
      final hasWhenOrSwitchWithoutDefault =
          (RegExp(r'\bwhen\s*\(').hasMatch(body) &&
              !RegExp(r'\belse\s*->').hasMatch(body)) ||
          (RegExp(r'\bswitch\b').hasMatch(body) &&
              !RegExp(r'\bdefault\s*:').hasMatch(body));

      if (hasEmptyElseOrDefault ||
          hasEarlyReturnWithoutResult ||
          hasWhenOrSwitchWithoutDefault) {
        findings.add(
          NativeFinding(
            'E07-02',
            path,
            'Native method-channel handler contains a branch (empty else/default, early return without result, or non-exhaustive switch/when) that may fail to invoke the Flutter result callback.',
            'Ensure every dispatch path completes the Flutter result callback exactly once (success, error, or notImplemented) and verify with native integration tests.',
          ),
        );
      }
    }
  }

  return findings;
}
