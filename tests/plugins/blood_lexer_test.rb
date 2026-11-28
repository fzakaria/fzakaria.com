# frozen_string_literal: true

# Tests for _plugins/blood_lexer.rb, the Rouge lexer behind ```blood fences.
#
# Each test lexes a short Blood snippet and checks the token type Rouge assigns
# to one piece of it, since the token type picks the colour in
# _sass/syntax.scss.
#
# Run from the checkout root inside `nix develop`:
#   ruby tests/plugins/blood_lexer_test.rb

require "minitest/autorun"
require "rouge"
require_relative "../../_plugins/blood_lexer"

class BloodLexerTest < Minitest::Test
  # Every token of `source` as a [type, text] pair.
  def tokens_of(source)
    Rouge::Lexer.find("blood").new.lex(source).to_a
  end

  # The token type of the first token whose text is exactly `value`.
  def token_for(source, value)
    found = tokens_of(source).find { |_token, text| text == value }
    refute_nil found, "no token #{value.inspect} in #{source.inspect}"
    found.first
  end

  # The ```blood fence tag has to resolve to the lexer, or Rouge falls back to
  # plain text.
  def test_tag_is_registered
    assert_equal Rouge::Lexers::Blood, Rouge::Lexer.find("blood")
  end

  # Lexing must not drop or invent characters, and nothing in an ordinary
  # declaration may fall through to the Error token.
  def test_round_trips_without_errors
    source = "pub fn drink() -> str needs { Store } fails { NotInStore } {\n" \
             "    Store.read_text(\"/nix/store/abc-victim/blood.txt\")?\n" \
             "}\n"
    tokens = tokens_of(source)
    assert_equal source, tokens.map(&:last).join
    refute_includes tokens.map(&:first), Rouge::Token::Tokens::Error
  end

  # The words that open a definition are declaration keywords, and the name
  # after `fn` is the function being defined.
  def test_declarations
    source = "pub service Store { fn read_text(path: str) -> str; }"
    assert_equal Rouge::Token::Tokens::Keyword::Declaration, token_for(source, "service")
    assert_equal Rouge::Token::Tokens::Keyword::Declaration, token_for(source, "fn")
    assert_equal Rouge::Token::Tokens::Name::Function, token_for(source, "read_text")
    assert_equal Rouge::Token::Tokens::Keyword, token_for(source, "pub")
  end

  # The effect row is the point of the language, so `needs`, `fails` and
  # `provide` have to stand out as keywords.
  def test_effect_keywords
    source = "fn f() needs { Fs } fails { IoError } { provide { Fs.Mem } { g() } }"
    assert_equal Rouge::Token::Tokens::Keyword, token_for(source, "needs")
    assert_equal Rouge::Token::Tokens::Keyword, token_for(source, "fails")
    assert_equal Rouge::Token::Tokens::Keyword, token_for(source, "provide")
  end

  # Scalar types are type keywords, and a capitalised word is a type name.
  def test_types
    source = "fn page(rows: u64) -> Option<str>"
    assert_equal Rouge::Token::Tokens::Keyword::Type, token_for(source, "u64")
    assert_equal Rouge::Token::Tokens::Keyword::Type, token_for(source, "str")
    assert_equal Rouge::Token::Tokens::Name::Class, token_for(source, "Option")
  end

  # A scalar type name used as a path segment, as in `std.str.from_utf8`, is a
  # plain name and not a type keyword.
  def test_scalar_name_after_dot_is_not_a_type
    source = "std.str.from_utf8(bytes)"
    refute_equal Rouge::Token::Tokens::Keyword::Type, token_for(source, "str")
  end

  # A lower-case word directly before `(` is a call.
  def test_calls_are_functions
    source = "let text = path.starts_with(prefix)"
    assert_equal Rouge::Token::Tokens::Name::Function, token_for(source, "starts_with")
    assert_equal Rouge::Token::Tokens::Keyword, token_for(source, "let")
  end

  # `.Variant` after a dot is an enum member.
  def test_enum_variants
    source = "match msg { .Toggle(i) => s.done[i] = true }"
    assert_equal Rouge::Token::Tokens::Name::Constant, token_for(source, ".Toggle")
    assert_equal Rouge::Token::Tokens::Keyword, token_for(source, "match")
    assert_equal Rouge::Token::Tokens::Keyword::Constant, token_for(source, "true")
  end

  # An attribute keeps its dotted path in one token.
  def test_attributes
    source = "@derive(std.Json, Show)\n@http.get(path: \"/users/{id}\")"
    assert_equal Rouge::Token::Tokens::Name::Attribute, token_for(source, "@derive")
    assert_equal Rouge::Token::Tokens::Name::Attribute, token_for(source, "@http.get")
  end

  # Doc comments and line comments are different tokens.
  def test_comments
    source = "/// Reads the store.\n// Sketch.\nfn f() {}"
    assert_equal Rouge::Token::Tokens::Comment::Doc, token_for(source, "/// Reads the store.")
    assert_equal Rouge::Token::Tokens::Comment::Single, token_for(source, "// Sketch.")
  end

  # Escapes and `${...}` interpolation are their own tokens inside a string,
  # and the text around them stays a string. Rouge merges adjacent tokens of
  # the same type, so the opening quote and the text after it are one token.
  def test_string_escapes_and_interpolation
    source = "let s = \"total: ${price(qty)} USD\\n\""
    assert_equal Rouge::Token::Tokens::Literal::String::Double, token_for(source, "\"total: ")
    assert_equal Rouge::Token::Tokens::Literal::String::Interpol, token_for(source, "${")
    assert_equal Rouge::Token::Tokens::Name::Function, token_for(source, "price")
    assert_equal Rouge::Token::Tokens::Literal::String::Escape, token_for(source, "\\n")
  end

  # A byte string keeps its `b` prefix inside the string token. Rouge merges
  # the prefix, the body and the closing quote into one token.
  def test_byte_strings
    source = "save_note(\"a.txt\", b\"hi\")"
    assert_equal Rouge::Token::Tokens::Literal::String::Double, token_for(source, "b\"hi\"")
  end

  # Number literals carry their width suffix, and each base has its own token.
  def test_numbers
    source = "let a = 1u8 << 0xFF; let b = 2.5f32; let c = 1_000"
    assert_equal Rouge::Token::Tokens::Num::Integer, token_for(source, "1u8")
    assert_equal Rouge::Token::Tokens::Num::Hex, token_for(source, "0xFF")
    assert_equal Rouge::Token::Tokens::Num::Float, token_for(source, "2.5f32")
    assert_equal Rouge::Token::Tokens::Num::Integer, token_for(source, "1_000")
  end

  # `race` and `fork` are keywords only when a block follows, so a variable
  # called `race` stays a name.
  def test_concurrency_words_are_contextual
    assert_equal Rouge::Token::Tokens::Keyword, token_for("let hit = race { a(), b() }", "race")
    assert_equal Rouge::Token::Tokens::Name, token_for("let race = 1", "race")
  end
end
