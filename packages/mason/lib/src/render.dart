import 'dart:convert';

import 'package:mason/mason.dart';
import 'package:mustache_template/mustache_template.dart';

/// Sentinel used to protect newlines and non-ASCII characters in the template
/// from the mustache renderer (which would otherwise strip newlines around
/// standalone section tags). It is prepended to those characters before
/// rendering and removed afterwards.
///
/// A NUL character is used rather than a backslash because it never appears in
/// text templates. A backslash can legitimately appear in a substituted
/// variable value (e.g. a Windows path such as `C:\Users\Émile`), and using it
/// as the marker caused `_sanitizeOutput` to strip a value's own backslash
/// whenever it preceded a newline or non-ASCII character.
const _escape = '\u0000';

final _newlineInRegExp = RegExp('($_escape\r\n|$_escape\r|$_escape\n)');
final _newlineOutRegExp = RegExp(r'(\r\n|\r|\n)');
final _unicodeInRegExp = RegExp('$_escape[^\x00-\x7F]');
final _unicodeOutRegExp = RegExp(r'[^\x00-\x7F]');

String _sanitizeInput(String input) {
  return input.replaceAllMapped(
    RegExp('${_newlineOutRegExp.pattern}|${_unicodeOutRegExp.pattern}'),
    (match) =>
        match.group(0) != null ? '$_escape${match.group(0)}' : match.input,
  );
}

String _sanitizeOutput(String output) {
  return output.replaceAllMapped(
    RegExp('${_newlineInRegExp.pattern}|${_unicodeInRegExp.pattern}'),
    (match) => match.group(0)?.substring(1) ?? match.input,
  );
}

/// [Map] of all the built-in lambda functions.
final _builtInLambdas = <String, LambdaFunction>{
  /// camelCase
  'camelCase': (ctx) => ctx.renderString().camelCase,

  /// CONSTANT_CASE
  'constantCase': (ctx) => ctx.renderString().constantCase,

  /// dot.case
  'dotCase': (ctx) => ctx.renderString().dotCase,

  /// Header-Case
  'headerCase': (ctx) => ctx.renderString().headerCase,

  /// lower case
  'lowerCase': (ctx) => ctx.renderString().lowerCase,

  /// {{ mustache case }}
  'mustacheCase': (ctx) => ctx.renderString().mustacheCase,

  /// PascalCase
  'pascalCase': (ctx) => ctx.renderString().pascalCase,

  /// Pascal.Dot.Case
  'pascalDotCase': (ctx) => ctx.renderString().pascalDotCase,

  /// param-case
  'paramCase': (ctx) => ctx.renderString().paramCase,

  /// path/case
  'pathCase': (ctx) => ctx.renderString().pathCase,

  /// Sentence case
  'sentenceCase': (ctx) => ctx.renderString().sentenceCase,

  /// snake_case
  'snakeCase': (ctx) => ctx.renderString().snakeCase,

  /// Title Case
  'titleCase': (ctx) => ctx.renderString().titleCase,

  /// UPPER CASE
  'upperCase': (ctx) => ctx.renderString().upperCase,
};

/// [Map] of all the built-in variables.
const _builtInVars = <String, dynamic>{
  '__LEFT_CURLY_BRACKET__': '{',
  '__RIGHT_CURLY_BRACKET__': '}',
};

/// {@template render_template}
/// Given a `String` with mustache templates, and a [Map] of String key /
/// value pairs, substitute all instances of `{{key}}` for `value`.
///
/// ```text
/// Hello {{name}}!
/// ```
///
/// and
///
/// ```text
/// {'name': 'Bob'}
/// ```
///
/// becomes:
///
/// ```text
/// Hello Bob!
/// ```
/// {@endtemplate}
extension RenderTemplate on String {
  /// {@macro render_template}
  String render(
    Map<String, dynamic> vars, [
    Map<String, List<int>>? partials = const {},
  ]) {
    final template = Template(
      _sanitizeInput(transpiled()),
      lenient: true,
      partialResolver: (name) => partials?.resolve(name),
    );

    return _sanitizeOutput(
      template.renderString(<String, dynamic>{
        ...vars,
        ..._builtInLambdas,
        ..._builtInVars,
      }),
    );
  }
}

extension on String {
  String transpiled() {
    final builtInLambdaNamesEscaped =
        _builtInLambdas.keys.map(RegExp.escape).join('|');
    final lambdaPattern =
        RegExp('{?{{ *([^{}]*)\\.($builtInLambdaNamesEscaped)\\(\\) *}}}?');

    var currentIteration = this;

    // Continue substituting until no match is found to account for chained
    // lambdas
    while (lambdaPattern.hasMatch(currentIteration)) {
      currentIteration =
          currentIteration.replaceAllMapped(lambdaPattern, (match) {
        final expression = match.group(0)!;
        final variable = match.group(1)!;
        final lambda = match.group(2)!;

        final startsWithTriple = expression.startsWith('{{{');
        final endsWithTriple = expression.endsWith('}}}');
        final isTriple = startsWithTriple && endsWithTriple;

        final output = isTriple ? '{{{$variable}}}' : '{{$variable}}';

        if (startsWithTriple && !isTriple) {
          return '{{__LEFT_CURLY_BRACKET__}}{{#$lambda}}$output{{/$lambda}}';
        }

        if (endsWithTriple && !isTriple) {
          return '{{#$lambda}}$output{{/$lambda}}{{__RIGHT_CURLY_BRACKET__}}';
        }

        return '{{#$lambda}}$output{{/$lambda}}';
      });
    }

    return currentIteration;
  }
}

/// {@template resolve_partial}
/// A resolver function which given a partial name.
/// attempts to return a new [Template].
/// {@endtemplate}
extension ResolvePartial on Map<String, List<int>> {
  /// {@macro resolve_partial}
  Template? resolve(String name) {
    final content = this['{{~ $name }}'];
    if (content == null) return null;
    final decoded = utf8.decode(content);
    final sanitized = _sanitizeInput(decoded.transpiled());
    return Template(sanitized, name: name, lenient: true);
  }
}
