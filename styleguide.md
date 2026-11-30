---
layout: post
title: Style Guide
permalink: /styleguide/
sitemap: false
noindex: true
---

Every element the site knows how to render, on one page, so CSS changes can be
checked in one place. Nothing links here and it is excluded from the sitemap,
the feed and search engines.

# Heading level one

Posts use `#` for their top-level sections, so an `h1` inside an article is a
section heading rather than the page title. On a wide screen the `§` mark hangs
out in the left gutter.

## Heading level two

Body copy is Newsreader. This paragraph exists to show the measure, the leading
and the colour of ordinary text. It runs long enough to wrap several times so
the line length can be judged honestly — roughly seventy characters, which is
where a serif of this contrast stays comfortable.

### Heading level three

#### Heading level four

Levels four through six drop to the monospace face, because at that depth a
heading is closer to a label than to a title.

##### Heading level five

###### Heading level six

## Inline elements

Ordinary text with **bold**, _italic_, **_bold italic_**, `inline code`, a
[link to another post]({% post_url 2026-02-18-linker-pessimization %}), an
[external link](https://gingerbill.org), ~~struck-through text~~, a
footnote,[^styleguide] H<sub>2</sub>O with a subscript, x<sup>2</sup> with a
superscript, and <kbd>Ctrl</kbd> + <kbd>C</kbd> as keys.

A longer run of inline code inside a sentence, such as
`readelf --relocs --wide libfoo.so | grep R_X86_64_TLSGD`, shows how a chip
behaves when it has to wrap at the end of a line.

## Blockquote

> A good tool is and ought to be invisible — striving to make such tools is the
> goal of a toolmaker.

> A quote can run to several paragraphs.
>
> This is the second one, so the internal rhythm is visible too.

## Margin notes

{: .aside}
This is an author-written aside. Write it as any block followed by
`{: .aside}`, and place it just _before_ the block it belongs beside: the
aside is pinned level with the top of that block.

Footnotes become margin notes automatically.[^second] Each one is planted
after the paragraph that references it and pinned beside its reference, so
the sentence around the reference stays whole. A note that would run into the
one above it moves down instead.[^block] On a screen too narrow for a margin,
both kinds fold back into the text column as indented blocks.

The margin layout comes from
[Tufte CSS](https://edwardtufte.github.io/tufte-css/#sidenotes). The markup
differs: Tufte CSS writes a note inside the sentence it annotates, and
[Kana's critique of that](https://kyo.iroiro.party/en/posts/why-not-tufte-css/)
is why a note here is a block after its paragraph.

## Alerts

> **Note**
> Alerts are a blockquote whose first line is a bold label, followed by
> `{: .alert .alert-note}`. They deliberately stay in the main column rather
> than the margin, because they are usually part of the argument.
{: .alert .alert-note }

> **Tip**
> `readelf -d` is faster than `objdump -p` when you only want the dynamic
> section.
{: .alert .alert-tip }

> **Important**
> The addend is applied before the overflow check, not after.
{: .alert .alert-important }

> **Warning**
> Rewriting an instruction in place only works when the replacement is exactly
> the same length.
{: .alert .alert-warning }

> **Caution**
> This will silently corrupt the `.eh_frame` section.
{: .alert .alert-caution }

## Lists

Unordered, with a nested level:

- Position-independent code
- Thread-local storage
  - Initial exec
  - Local dynamic
- Global offset table

Ordered:

1. Compile each translation unit
2. Emit relocations for anything not yet resolved
3. Let the linker patch the addresses
4. Discover the addend did not fit

Definition list:

Relocation
: A note left for the linker saying "fill this in once you know the address".

COMDAT
: A section group that lets the linker keep exactly one copy of a symbol that
was legitimately emitted many times.

## Code

A shell session:

```bash
gcc -std=c++17 -g -O0 -c library.cpp -o library.o
ld.lld -o main main.o library.o
```

C, to check keyword, type, string and number colours:

```c
#include <stdio.h>

static const char *kName = "libfoo.so";

int main(int argc, char **argv) {
  for (int i = 0; i < argc; i++) {
    printf("%d: %s\n", i, argv[i]);
  }
  return 0xdeadbeef & 0xff;
}
```

Nix:

```nix
{pkgs ? import <nixpkgs> {}}:
pkgs.mkShell {
  buildInputs = [pkgs.jekyll pkgs.nodejs_22];
  shellHook = ''
    echo "ready"
  '';
}
```

A diff, for the inserted and deleted line colours:

```patch
--- a/src/linker.c
+++ b/src/linker.c
@@ -1,5 +1,6 @@
 static bool fits_in_32(int64_t v) {
-  return v >= INT32_MIN && v <= INT32_MAX;
+  /* the addend is applied first, so check the sum */
+  return v >= INT32_MIN && v <= INT32_MAX && !overflowed;
 }
```

An unlabelled block, for output that is not really a language:

```
readelf: Warning: Section '.rela.text' has an invalid sh_link value
```

A very long line, to check horizontal scrolling inside the block rather than on
the page:

```console
$ readelf --wide --relocs ./build/x86_64-linux-gnu/libmkl_intel_lp64.so.2 | awk '$3 ~ /R_X86_64_PC32/ { print $1, $2, $3, $4, $5 }' | head -20
```

### Marked lines

`{: data-mark="…"}` after a fence draws a band across the lines it names, a
comma-separated list of line numbers and ranges, and prints them in full ink,
output included, which the syntax theme otherwise mutes.

```console?comments=true
$ perf stat -e instructions:u,ex_ret_cond:u ./loop
     2,000,000,911      instructions:u
     1,000,000,000      ex_ret_cond:u

# a second run of the same program
$ perf stat -e instructions:u,ex_ret_cond:u ./loop
     2,000,000,958      instructions:u
     1,000,000,000      ex_ret_cond:u
```
{: data-mark="2,7"}

## Side by side

Two listings that say the same thing, such as a C loop and the assembly it
stands for, sit next to each other inside
`<div class="side-by-side" markdown="1">`. Both start flush and end level
whatever their lengths, and on a narrow screen they stack.

<div class="side-by-side" markdown="1">

```c
int main(void) {
  long i = 1000000000;
  do {
    i--;
  } while (i != 0);
  return 0;
}
```

```nasm
_start:
    mov  rcx, 1000000000
.loop:
    dec  rcx
    jnz  .loop
    mov  eax, 60    ; exit(0)
    xor  edi, edi
    syscall
```

</div>

## Collapsible sections

<details markdown="1">
<summary markdown="span">vm.nix</summary>

```nix
{
  virtualisation.memorySize = 4096;
  virtualisation.diskSize = 16384;
  boot.kernelParams = ["console=ttyS0"];
}
```

</details>

<details markdown="1" open>
<summary markdown="span">An open section, holding prose rather than code</summary>

Not everything inside a `<details>` is code. This one holds ordinary
paragraphs, so the spacing inside the box can be checked too.

- with a list
- of two items

</details>

## Table

| Term          | Meaning                              | Value          |
| ------------- | ------------------------------------ | -------------- |
| **S**(ymbol)  | Address of the symbol                | ~200 MB        |
| **A** (ddend) | Constant baked into the object file  | `0x44000000`   |
| **P**osition  | Address of the instruction patched   | ~1,200 MB      |
| Result        | `S + A - P`, which must fit in 32bit | −2,062 MB      |

## Image

![A photo of my dog Moose](/assets/images/avatar-164.png)

An image fills the column. This one is 2336px wide and is served down-scaled to
whatever the column is worth at the reader's pixel density.

![A Bazel action graph, wide and short](/assets/images/action_graph_bazel.png)

### Capping an image's width

A tall image at full width is a screenful the reader has to scroll past. One
image can cap itself with `--image-width`, the same shape of escape hatch a
Graphviz figure gets from `--graphviz-height`. It stays centred at any width.

```markdown
![alt text](/assets/images/thing.png){: style="--image-width: 20rem"}
```

![The same Bazel action graph, capped at 20rem](/assets/images/action_graph_bazel.png){: style="--image-width: 20rem"}

`rem` resolves against `--root-max`, so `20rem` is 390px here. `_plugins/images.rb`
reads the cap off the tag and sizes the whole `srcset` ladder from it, so a
capped image is served a file that matches how small it is drawn rather than
one built for the full column.

## Graphviz

A fenced block tagged `graphviz` is rendered by `_plugins/graphviz.rb` at build
time and lands in the page as inline SVG, so its ink and labels follow the
theme. It fits the column and is capped in height; one figure can raise or
lower the cap with `{: style="--graphviz-height: 20rem"}` after the fence. This
one is capped at `4rem`, since three boxes drawn at full column width would be
a wall of outline.

```graphviz
digraph styleguide {
  rankdir=LR;
  node [shape=box, style=rounded, fontname="Helvetica", fontsize=10];
  edge [arrowsize=0.6, fontname="Helvetica", fontsize=9];

  source [label="main.c"];
  object [label="main.o"];
  binary [label="main", style="rounded,bold"];

  source -> object [label="cc -c"];
  object -> binary [label="ld"];
}
```
{: style="--graphviz-height: 4rem"}

## Charts

A fenced block tagged `plotnine` binds `plot` to a ggplot object, and
`_plugins/plotnine.rb` renders it at build time as inline SVG. Axes, text and
grid follow the theme; the data colours are left as written. `{: title="…"}`
after the fence is the chart's text alternative.

```plotnine
import pandas as pd
from plotnine import *

df = pd.DataFrame({"n": [1, 2, 3, 4, 5], "seconds": [1.0, 1.9, 3.2, 4.1, 5.3]})
plot = (
    ggplot(df, aes("n", "seconds"))
    + geom_line(color="#b1201d", size=0.9)
    + geom_point(color="#b1201d", size=2)
    + labs(x="inputs", y="seconds")
)
plot.width, plot.height = 6.0, 2.6
```
{: title="A line rising roughly one second per input, from 1.0 to 5.3 seconds over five inputs"}

### Opening a figure on its own

Every inline SVG figure links to a standalone copy of itself: the diagram and
the chart above, and any `<svg>` written straight into a `<figure>` in a post.
`_plugins/figures.rb` adds the link at build time, so a post needs no markup
for it. The copy lands in `/assets/figures/`, fills the browser window
instead of the column, and carries the theme's colours and fonts, so it reads
the same in light and dark. A figure whose `<svg>` is already inside an `<a>`
keeps the link it has.

The feed gets the same copy as an `<img>` in place of the `<svg>`, because a
feed reader strips inline SVG. Its alt text is the figure's `title` or
`aria-label`, so every figure should carry one. Inside an `<img>` the web fonts
do not load, and labels fall back to the generic face.

A hand-written one, drawn in the theme's variables. Click it to open the copy:

<figure>
<svg viewBox="0 0 480 80" role="img" style="display:block;width:100%;height:auto;font-family:var(--mono)"
     aria-label="Three boxes in a row joined by arrows: main.c, cc -c, main.o. The middle box is drawn in the accent colour.">
  <rect x="8" y="18" width="120" height="44" rx="6" fill="none" stroke="var(--ink)" stroke-width="1.5"/>
  <text x="68" y="45" text-anchor="middle" font-size="14" fill="var(--ink)">main.c</text>
  <line x1="128" y1="40" x2="172" y2="40" stroke="var(--ink-muted)" stroke-width="1.5"/>
  <polygon points="172,35 182,40 172,45" fill="var(--ink-muted)"/>
  <rect x="182" y="18" width="116" height="44" rx="6" fill="none" stroke="var(--accent)" stroke-width="2"/>
  <text x="240" y="45" text-anchor="middle" font-size="14" fill="var(--accent)">cc -c</text>
  <line x1="298" y1="40" x2="342" y2="40" stroke="var(--ink-muted)" stroke-width="1.5"/>
  <polygon points="342,35 352,40 342,45" fill="var(--ink-muted)"/>
  <rect x="352" y="18" width="120" height="44" rx="6" fill="none" stroke="var(--ink)" stroke-width="1.5"/>
  <text x="412" y="45" text-anchor="middle" font-size="14" fill="var(--ink)">main.o</text>
</svg>
<figcaption>An &lt;svg&gt; written straight into the post, linked by the plugin.</figcaption>
</figure>

## Math

`$$…$$` inside a paragraph is inline math, and `$$…$$` as a paragraph of its
own is display math. `_plugins/mathml.rb` turns the TeX into MathML at build
time, so the browser draws it and the page loads no script. There are
$$\binom{6}{3} = 20$$ ways to place three of six steps, and the sum of the
first $$n$$ integers is

$$
\sum_{i=1}^{n} i = \frac{n(n+1)}{2}
$$

A literal dollar sign next to another one is written `\$`.

## Horizontal rule

---

That is everything.

[^styleguide]: A footnote is lifted into the margin at build time by `_plugins/typography.rb`.
[^second]: A second note, to check that two in a row stack correctly rather than overlapping.
[^block]: A note is a block of its own, so it can hold more than a sentence:

    ```sh
    readelf -d libfoo.so
    ```
