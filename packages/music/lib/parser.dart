import 'package:glue/ast.dart';
import 'package:glue/either.dart';
import 'package:glue/error.dart';
import 'package:glue/parse.dart';
import 'package:petitparser/petitparser.dart';

/// Glue's integer parser consumes the numerator of 3/8. Recognize ratios
/// before integers, then quote musical symbols in expression positions.
final GlueParser musicParser = _MusicParser();

final _pitch = RegExp(r'^[A-G][#b]?(-1|[0-9])$');
final _ratio = RegExp(r'^[0-9]+/[0-9]+$');

Ast _literals(Ast node) {
  switch (node) {
    case SymbolAst(:final value)
        when _pitch.hasMatch(value) || _ratio.hasMatch(value):
      return ListAst([const SymbolAst('quote'), node]);
    case ListAst(:final elements):
      // Explicitly quoted lists already contain symbols, not expressions.
      if (elements.isNotEmpty && elements.first == const SymbolAst('quote')) {
        return node;
      }
      return ListAst(elements.map(_literals).toList());
    case ObjectAst(:final properties):
      return ObjectAst({
        for (final p in properties.entries) p.key: _literals(p.value),
      });
    default:
      return node;
  }
}

class _MusicParser implements GlueParser {
  @override
  late final Parser<Ast> parser;

  _MusicParser() {
    parser = _build();
  }

  Parser<Ast> _build() {
    final expression = undefined<Ast>();
    final ratio =
        (digit().plus() &
                char('/') &
                digit().plus() &
                (whitespace() | anyOf('()') | endOfInput()).and())
            .flatten();
    expression.set(
      (pQuote(expression) |
              pExprOrList(expression) |
              ratio.map(SymbolAst.new) |
              pIntegerToken().map((s) => IntegerAst(int.parse(s))) |
              pFloatToken().map((s) => FloatAst(double.parse(s))) |
              pStringToken().map(StringAst.new) |
              pSymbolToken().map(SymbolAst.new))
          .cast<Ast>(),
    );
    final comment = char(';') & any().starLazy(char('\n') | endOfInput());
    return expression.trim(whitespace() | comment).end().map(_literals);
  }

  @override
  Either<ParseError, Ast> parse(String input) {
    try {
      final result = parser.parse(input);
      if (result is Success<Ast>) return Right(result.value);
      return Left(SyntaxError(result.message));
    } on ParseError catch (error) {
      return Left(error);
    } on FormatException catch (error) {
      return Left(SyntaxError(error.message));
    }
  }
}
