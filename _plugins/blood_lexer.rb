# frozen_string_literal: true

# A Rouge lexer for Blood (https://blood-lang.org), so a ```blood fence gets
# highlighted.
#
# Rouge 4.7 has no Blood lexer. Defining a RegexLexer subclass with a `tag`
# registers it with Rouge::Lexer.find, which is how kramdown resolves a
# fence's language, and Jekyll loads every file under _plugins before it
# renders a page.
#
# The rules are a port of the TextMate grammar that ships with the compiler:
# editors/textmate/blood.tmLanguage.json in https://github.com/anomalyco/blood
# (MIT, Copyright (c) 2026 Anomaly). The keyword lists and the literal syntax
# below follow that file. Blood changes often, so compare against that grammar
# when a fence starts to look wrong.
require "rouge"
require "set"

module Rouge
  module Lexers
    class Blood < RegexLexer
      title "Blood"
      desc "The Blood programming language (https://blood-lang.org)"
      tag "blood"
      filenames "*.blood"
      mimetypes "text/x-blood"

      # An identifier.
      IDENT = /[A-Za-z_][A-Za-z0-9_]*/

      # A backslash escape inside a string or a character literal.
      ESCAPE = /\\(?:["'\\nrt0]|x[0-9a-fA-F]{2}|u\{\+?[0-9a-fA-F]+\})/

      # A run of decimal digits. `_` may separate digits and cannot end the run.
      DIGITS = /[0-9](?:[0-9_]*[0-9])?/

      # The width suffixes a number literal may carry.
      INT_SUFFIX = /(?:u8|u16|u32|u64|i8|i16|i32|i64)/
      FLOAT_SUFFIX = /(?:f32|f64)/

      # The exponent of a float literal.
      EXPONENT = /[eE][+-]?#{DIGITS}/

      # Words that open a definition.
      DECLARATIONS = Set.new(%w[
        fn struct enum trait impl service layer bundle type test prop namespace
      ]).freeze

      # Modifiers, control flow, and the remaining reserved words. `needs`,
      # `fails` and `provide` are the effect system's words.
      KEYWORDS = Set.new(%w[
        pub priv mut move view linear shareable extern default dyn
        if else match loop while for in continue return break
        try catch defer errdefer provide
        let const requires ensures needs fails where from is assert fail quote
      ]).freeze

      CONSTANTS = Set.new(%w[true false]).freeze

      # Builtin scalar types.
      SCALAR_TYPES = Set.new(%w[
        bool str u8 u16 u32 u64 i8 i16 i32 i64 f16 f32 f64
      ]).freeze

      SELF_WORDS = Set.new(%w[self Self]).freeze

      # Where a bare word sits: directly before `(`, or anywhere else.
      CALL_POSITION = :call
      BARE_POSITION = :bare

      # The token for a word that is not behind a dot. Reserved words win over
      # position, so `if (x)` stays a keyword and is not read as a call.
      def word_token(word, position)
        return Keyword::Declaration if DECLARATIONS.include?(word)
        return Keyword if KEYWORDS.include?(word)
        return Keyword::Constant if CONSTANTS.include?(word)
        return Keyword::Type if SCALAR_TYPES.include?(word)
        return Name::Builtin::Pseudo if SELF_WORDS.include?(word)
        return Name::Class if word.match?(/\A[A-Z]/)
        return Name::Function if position == CALL_POSITION

        Name
      end

      state :root do
        # Whitespace, then `///` doc comments ahead of `//` line comments.
        rule %r/\s+/, Text
        rule %r{///.*}, Comment::Doc
        rule %r{//.*}, Comment::Single

        # Attributes keep their dotted path in one token: @derive, @std.Json.
        rule %r/@#?#{IDENT}(?:\.#{IDENT})*/, Name::Attribute

        # Raw strings take no escapes and close on a quote followed by as many
        # `#` as opened them. Raw identifiers (r#type) share the `r` prefix.
        rule %r/\br(#*)".*?"\1/m, Str::Double
        rule %r/\br##{IDENT}/, Name

        # Block strings, byte and C strings, then ordinary strings. The
        # string states own the escapes and the interpolation.
        rule %r/"""/, Str::Double, :block_string
        rule %r/\b[bc]"/, Str::Double, :string
        rule %r/"/, Str::Double, :string

        # Character literals.
        rule %r/'(?:#{ESCAPE}|[^\\'\n\r])'/, Str::Char

        # `$name` and `$(name)` holes inside `quote` blocks.
        rule %r/\$\(#{IDENT}\)|\$#{IDENT}/, Name::Variable

        # Numbers. Each prefixed base comes before the decimal rules, and
        # floats come before integers so `2.5f32` stays one token.
        rule %r/\b0[xX][0-9a-fA-F](?:[0-9a-fA-F_]*[0-9a-fA-F])?#{INT_SUFFIX}?\b/, Num::Hex
        rule %r/\b0[oO][0-7](?:[0-7_]*[0-7])?#{INT_SUFFIX}?\b/, Num::Oct
        rule %r/\b0[bB][01](?:[01_]*[01])?#{INT_SUFFIX}?\b/, Num::Bin
        rule %r/\b#{DIGITS}\.#{DIGITS}(?:#{EXPONENT})?_?#{FLOAT_SUFFIX}?\b/, Num::Float
        rule %r/\b#{DIGITS}(?:#{EXPONENT})?_?#{FLOAT_SUFFIX}\b/, Num::Float
        rule %r/\b#{DIGITS}#{EXPONENT}\b/, Num::Float
        rule %r/\b#{DIGITS}#{INT_SUFFIX}?\b/, Num::Integer

        # Range operators come before the member rules, so `0..n` does not
        # read `.n` as a member.
        rule %r/\.\.=|\.\.\.|\.\./, Operator

        # What follows a dot: `.Variant` is an enum member, a word before `(`
        # is a method call, and any other word is a plain member. A scalar
        # type's name used as a path segment (`std.str.from_utf8`) lands here
        # and so is not coloured as a type.
        rule %r/\.[A-Z][A-Za-z0-9_]*/, Name::Constant
        rule %r/(\.)(#{IDENT})(?=\s*\()/ do
          groups Punctuation, Name::Function
        end
        rule %r/(\.)(#{IDENT})/ do
          groups Punctuation, Name
        end

        # `fn name` and `fn std.sys.name` define a function.
        rule %r/(fn)(\s+)((?:#{IDENT}\.)*#{IDENT})/ do
          groups Keyword::Declaration, Text, Name::Function
        end

        # Concurrency words are keywords only in front of their block or
        # argument list; elsewhere they are ordinary names.
        rule %r/(?:fork|all|race_ok|race)\b(?=\s*\{)/, Keyword
        rule %r/scope\b(?=\s*(?:\{|\(\s*max_concurrency\s*=))/, Keyword
        rule %r/with_timeout\b(?=\s*\()/, Keyword

        # Bare words, first the ones directly before `(`.
        rule %r/#{IDENT}(?=\s*\()/ do |m|
          token word_token(m[0], CALL_POSITION)
        end
        rule IDENT do |m|
          token word_token(m[0], BARE_POSITION)
        end

        # Operators, longest first, then single-character punctuation.
        rule %r{->|=>|==|!=|<=|>=|<<=|>>=|<<|>>|&&|\|\||\?\?|[+\-*/%&|^]=|[+\-*/%&|^!~=<>?]}, Operator
        rule %r/[{}()\[\],;:.]/, Punctuation
      end

      # Escapes and interpolation, shared by ordinary and block strings.
      state :string_body do
        rule ESCAPE, Str::Escape
        rule %r/\$\$/, Str::Escape
        rule %r/\$\{/, Str::Interpol, :interpolation
        rule %r/\$#{IDENT}/, Str::Interpol
      end

      # An ordinary string, which may span lines and ends at the next quote.
      state :string do
        rule %r/"/, Str::Double, :pop!
        mixin :string_body
        rule %r/[^"\\$]+/, Str::Double
        rule %r/[\\$]/, Str::Double
      end

      # A block string ends only at `"""`, so a lone quote is content.
      state :block_string do
        rule %r/"""/, Str::Double, :pop!
        mixin :string_body
        rule %r/[^"\\$]+/, Str::Double
        rule %r/["\\$]/, Str::Double
      end

      # The expression inside `${ }`. A string inside the expression is lexed
      # by the string state again, so its quotes cannot end the outer string.
      state :interpolation do
        rule %r/\}/, Str::Interpol, :pop!
        rule %r/\{/, Punctuation, :nested_braces
        mixin :root
      end

      # Braces opened inside `${ }`, counted so the matching `}` does not
      # close the interpolation early.
      state :nested_braces do
        rule %r/\}/, Punctuation, :pop!
        rule %r/\{/, Punctuation, :nested_braces
        mixin :root
      end
    end
  end
end
