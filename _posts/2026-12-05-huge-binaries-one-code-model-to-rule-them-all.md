---
layout: post
title: 'Huge binaries: one code-model to rule them all'
date: 2026-12-05 10:00 -0800
excerpt_separator: <!--more-->
---

I am such a Nix zealot that I have not written much recently about the ongoing work on huge binaries I am pursuing through my employment at Meta. Dear Nix fans, please excuse this digression. I am multi-faceted beyond my love for reproducible builds.

The day before my fourth child was born, I had just given a talk at the 2026 LLVM Developers' Meeting about [building massive binaries]({{ site.baseurl }}/talks#talk-building-massive-binaries), alongside [Arthur Eubanks](https://github.com/aeubanks). We've made significant progress in understanding and addressing the challenges posed by extremely large binaries that exceed the limits of traditional code-models.

Here is a brief overview of the problem and our proposed solution.

<!--more-->

> **Aside**
> For more posts on huge binaries or the challenges of large code-models, check out my previous writings:
> [what a relocation overflow is]({% post_url 2025-12-28-huge-binaries %}),
> [why linker thunks are appealing]({% post_url 2025-12-29-huge-binaries-i-thunk-therefore-i-am %}),
> [how much of the toolchain breaks past 2GiB]({% post_url 2026-03-27-does-anyone-actually-use-the-large-code-model %}), and
> [why thread-local storage is broken under the large code-model]({% post_url 2026-07-26-seriously-what-is-the-large-code-model-even-for %}).
{: .alert .alert-note }


We have designed a new code-model specifically for handling massive binaries, which we call the **progressive large code-model**.[^progressive]

[^progressive]: Progressive like a progressive tax: you only pay the higher rate on what crosses a threshold, not on everything below it.

I designed it with my colleague [Grigory Pastukhov](https://github.com/grigorypas) at Meta and with Arthur at Google.

> **Aside**
> The design was done in the open on [public mailing lists](https://groups.google.com/g/x86-64-abi/c/iEwXPVq48i4) and in collaboration with the wider community via [a working group](https://discourse.llvm.org/t/rfc-forming-a-massive-binaries-working-group-in-lld/91031).
{: .alert .alert-note }

Personally, I like to call it the "Tolkien code-model".

[![One Ring meme. Frodo holds out the One Ring in his open palm. The caption reads "One code-model to rule them all, one GOT to find them, one thunk to bring them all and in the linker bind them".](/assets/images/code_model_one_ring_meme.png)](/assets/images/code_model_one_ring_meme.png)

Most developers never think about code-models, or know that they use the `small` code-model by default, until they hit a confusing relocation overflow. With this new code-model, the option to choose between `small`, `medium`, and `large` disappears.

## Why do code-models exist?

Even though x86-64 has 64-bit pointers, most instructions that reference a function or global variable (`call`, `lea`, `mov`) offer a variant that embeds a **signed 32-bit offset** relative to the instruction pointer (`%rip`), keeping machine code compact and fast.

The signed 32-bit offset variants are fast and allow the instruction to reach targets within ±2GiB of its own location, which is sufficient for most programs.

What happens when a target is more than 2GiB away from the instruction that references it? 💥

<figure>
<svg viewBox="0 0 680 190" role="img" style="display:block;margin-inline:auto;max-width:44rem;width:100%;height:auto;font-family:var(--mono)"
     aria-label="The bytes of a call instruction, drawn twice. A call is the opcode e8 followed by a four-byte signed displacement. First row: the largest forward displacement, bytes ff ff ff 7f, which is plus 2,147,483,647. Second row: one byte further, plus 2,147,483,648, which is bytes 00 00 00 80 and then a fifth byte 00 that the instruction has no room for. Cut to four bytes it reads as minus 2,147,483,648.">
  <text x="257" y="42" text-anchor="middle" font-size="9.5" fill="var(--ink-muted)">opcode</text>
  <line x1="290" y1="46" x2="470" y2="46" stroke="var(--ink-muted)" stroke-width="1"/>
  <line x1="290" y1="42" x2="290" y2="50" stroke="var(--ink-muted)" stroke-width="1"/>
  <line x1="470" y1="42" x2="470" y2="50" stroke="var(--ink-muted)" stroke-width="1"/>
  <text x="290" y="38" font-size="9.5" fill="var(--ink-muted)">rel32: four bytes, signed, little-endian</text>

  <!-- The furthest a call can reach -->
  <text x="20" y="68" font-size="10.5" font-weight="bold" fill="var(--ink)">the furthest forward</text>
  <text x="20" y="82" font-size="9.5" fill="var(--ink-muted)">a call can encode</text>
  <rect x="236" y="54" width="42" height="32" rx="3" fill="none" stroke="var(--ink)" stroke-width="1.4"/>
  <text x="257" y="75" text-anchor="middle" font-size="12" fill="var(--ink)">e8</text>
  <rect x="290" y="54" width="42" height="32" rx="3" fill="none" stroke="var(--ink)" stroke-width="1.4"/>
  <text x="311" y="75" text-anchor="middle" font-size="12" fill="var(--ink)">ff</text>
  <rect x="336" y="54" width="42" height="32" rx="3" fill="none" stroke="var(--ink)" stroke-width="1.4"/>
  <text x="357" y="75" text-anchor="middle" font-size="12" fill="var(--ink)">ff</text>
  <rect x="382" y="54" width="42" height="32" rx="3" fill="none" stroke="var(--ink)" stroke-width="1.4"/>
  <text x="403" y="75" text-anchor="middle" font-size="12" fill="var(--ink)">ff</text>
  <rect x="428" y="54" width="42" height="32" rx="3" fill="none" stroke="var(--ink)" stroke-width="1.4"/>
  <text x="449" y="75" text-anchor="middle" font-size="12" fill="var(--ink)">7f</text>
  <text x="536" y="75" font-size="11" fill="var(--ink)">+2,147,483,647</text>

  <!-- One byte past 2GiB -->
  <text x="20" y="136" font-size="10.5" font-weight="bold" fill="#E45756">one byte past 2GiB</text>
  <text x="20" y="150" font-size="9.5" fill="var(--ink-muted)">relocation overflow</text>
  <rect x="236" y="122" width="42" height="32" rx="3" fill="none" stroke="var(--ink)" stroke-width="1.4"/>
  <text x="257" y="143" text-anchor="middle" font-size="12" fill="var(--ink)">e8</text>
  <rect x="290" y="122" width="42" height="32" rx="3" fill="none" stroke="var(--ink)" stroke-width="1.4"/>
  <text x="311" y="143" text-anchor="middle" font-size="12" fill="var(--ink)">00</text>
  <rect x="336" y="122" width="42" height="32" rx="3" fill="none" stroke="var(--ink)" stroke-width="1.4"/>
  <text x="357" y="143" text-anchor="middle" font-size="12" fill="var(--ink)">00</text>
  <rect x="382" y="122" width="42" height="32" rx="3" fill="none" stroke="var(--ink)" stroke-width="1.4"/>
  <text x="403" y="143" text-anchor="middle" font-size="12" fill="var(--ink)">00</text>
  <rect x="428" y="122" width="42" height="32" rx="3" fill="none" stroke="var(--ink)" stroke-width="1.4"/>
  <text x="449" y="143" text-anchor="middle" font-size="12" fill="var(--ink)">80</text>
  <rect x="474" y="122" width="42" height="32" rx="3" fill="none" stroke="#E45756" stroke-width="1.4" stroke-dasharray="4 3"/>
  <text x="495" y="143" text-anchor="middle" font-size="12" fill="#E45756">00</text>
  <text x="536" y="143" font-size="11" fill="#E45756">+2,147,483,648</text>
  <text x="495" y="170" text-anchor="middle" font-size="9" fill="#E45756">no room</text>
</svg>
<figcaption>Anything beyond 2GiB requires more than a 32-bit offset.</figcaption>
</figure>

Who actually has >2GiB of code?


[Hyperscalers](https://en.wikipedia.org/wiki/Hyperscale_computing)! These companies all tend to use a large monorepo with extensive static linking, resulting in massive binaries that can easily exceed 2GiB of code (`.text`).

> **Tip**
> For scale, `clang` with assertions is ~90MB of `.text` from about 4 million lines of source, so 2GiB is roughly 90 million lines.
{: .alert .alert-tip }

<figure>
<svg viewBox="0 0 680 116" role="img" style="display:block;margin-inline:auto;max-width:44rem;width:100%;height:auto;font-family:var(--mono)"
     aria-label="Two horizontal bars drawn to scale. Top bar: a small rectangle representing Clang's .text section at 90MB, roughly 4 million lines of code. Bottom bar, about 23 times wider: 2GiB, roughly 90 million lines of code extrapolated.">
  <!-- Clang .text: 90MB (~4.5% of 2GiB -> 29px of 640px) -->
  <rect x="20" y="16" width="29" height="34" rx="3" fill="#4C78A8" fill-opacity="0.18" stroke="#4C78A8" stroke-width="1.5"/>
  <text x="61" y="37" font-size="11.5" fill="var(--ink)">Clang .text: 90MB / ~4M LOC</text>

  <!-- 2GiB bar: full 640px width -->
  <rect x="20" y="64" width="640" height="34" rx="3" fill="#E45756" fill-opacity="0.09" stroke="#E45756" stroke-width="1.5"/>
  <text x="340" y="85" text-anchor="middle" font-size="11.5" fill="var(--ink)">2GiB / ~90M LOC (extrapolated · ~23× Clang)</text>
</svg>
<figcaption>Drawn to scale: filling 2GiB of <code>.text</code> takes roughly 23 Clangs.</figcaption>
</figure>

The standard answer for handling large binaries in the x86-64 world is to change the **code-model**, which tells the compiler how to generate addresses and offsets for your program.

small
: Everything fits within 2GiB, so 32-bit `%rip`-relative offsets work everywhere. This is the default.

medium
: Code still fits within 2GiB, while large data objects move into separate large sections (`.ldata`, `.lbss`, `.lrodata`) addressed with 64-bit offsets.

large
: No size assumptions at all. Every reference to another symbol is built from a 64-bit address.


Google rolled out `medium` and it bought them some runway by pushing big data tables out of the way. That doesn't help when your `.text` itself is what's blowing past 2GiB.
{: .aside }

Great, problem solved? Why not just use `-mcmodel=large`? 🤔

## The trap of `-mcmodel=large`

The large code-model is not the panacea that it seems. It has some serious drawbacks and in practice we found it doesn't even work.

The most obvious drawback is the sheer complexity of the generated code.

```c
extern int counter;
extern void callee(void);
static int hits;

int read_global(void) { return counter; }
int read_static(void) { return hits; }
void call(void) { callee(); callee(); }
```

<div class="side-by-side" markdown="1">

```nasm
; -mcmodel=small -fpie
read_global:
  movq  counter@GOTPCREL(%rip), %rax
  movl  (%rax), %eax
  retq

read_static:
  movl  hits(%rip), %eax
  retq

call:
  pushq %rax
  callq callee@PLT
  popq  %rax
  jmp   callee@PLT
```

```nasm
; -mcmodel=large -fpie
read_global:
  leaq    -0x7(%rip), %rax
  movabsq $_GLOBAL_OFFSET_TABLE_, %rcx
  addq    %rax, %rcx
  movabsq $counter@GOT, %rax
  movq    (%rcx,%rax), %rax
  movl    (%rax), %eax
  retq

read_static:
  leaq    -0x7(%rip), %rax
  movabsq $_GLOBAL_OFFSET_TABLE_, %rcx
  addq    %rax, %rcx
  movabsq $hits@GOTOFF, %rax
  movl    (%rcx,%rax), %eax
  retq

call:
  pushq   %rbx
  leaq    -0x7(%rip), %rax
  movabsq $_GLOBAL_OFFSET_TABLE_, %rcx
  addq    %rax, %rcx
  movabsq $callee@GOT, %rax
  movq    (%rcx,%rax), %rbx
  callq   *%rbx
  movq    %rbx, %rax
  popq    %rbx
  jmpq    *%rax
```
{: data-mark="3-5,12-14,21-23"}

</div>

What was only a few instructions in the small code-model becomes a complex sequence of instructions in the large code-model. The highlighted lines are each function recomputing the address of the GOT before it can reference anything. Although CPUs handle it reasonably well when executing real workloads, we found microbenchmarks to suffer significantly (>20%) in performance.

```plotnine
import pandas as pd
from plotnine import *

# Bytes of instructions a function spends to make one reference, counting
# the load or call itself.
#
# "small" and "large (today)" are measured: clang 22.1.8, -O2 -fpie
# -fomit-frame-pointer, llvm-objdump on the three functions above. The large
# numbers include the 20 bytes that compute the GOT address, which a function
# pays once however many references it makes.
#
# "large (proposed)" is the encoding of the sequences in psABI merge request
# 70: `call foo` (5 bytes) and `movq sym@GOTPCREL(%rip), %reg` (7 bytes)
# followed by the 2-byte load.
INK = "#010203"
kinds = ["call a function", "read an extern global", "read a static global"]
models = ["small", "large (today)", "large (proposed)"]
bytes_ = {
    "small":            [5, 9, 6],
    "large (today)":    [36, 36, 33],
    "large (proposed)": [5, 9, 9],
}
df = pd.DataFrame([
    {"kind": k, "model": m, "bytes": bytes_[m][i]}
    for m in models for i, k in enumerate(kinds)
])
df["kind"] = pd.Categorical(df["kind"], categories=kinds, ordered=True)
df["model"] = pd.Categorical(df["model"], categories=models, ordered=True)

plot = (
    ggplot(df, aes("kind", "bytes", fill="model"))
    + geom_col(position=position_dodge(width=0.8), width=0.75)
    + geom_text(aes(label="bytes"), position=position_dodge(width=0.8),
                va="bottom", size=8, color=INK)
    + scale_fill_manual(values={"small": "#4C78A8", "large (today)": "#E45756",
                                "large (proposed)": "#54A24B"})
    + scale_y_continuous(limits=(0, 40))
    + labs(x="", y="bytes of instructions", fill="")
    + theme(figure_size=(6.8, 3.0), legend_position="top",
            panel_grid_major_x=element_blank(), panel_grid_minor=element_blank())
)
```
{: title="Grouped bars of instruction bytes per reference. Calling a function: small 5, large today 36, large proposed 5. Reading an extern global: small 9, large today 36, large proposed 9. Reading a static global: small 6, large today 33, large proposed 9."}

Looking past the performance regressions, the large code-model has fundamental limitations that make it impractical for real-world use, which was a big surprise to us.

Two issues were immediately apparent to us: thread-local storage has no 64-bit form ([deeper writeup]({% post_url 2026-07-26-seriously-what-is-the-large-code-model-even-for %})) and mixing code-models in real binaries is fraught with pitfalls (any real binary will inevitably link prebuilt small objects).

<figure>
<svg viewBox="0 0 680 235" role="img" style="display:block;margin-inline:auto;max-width:44rem;width:100%;height:auto;font-family:var(--mono)"
     aria-label="The section layout lld produces today for a binary mixing code-models, drawn as one bar. From left to right: .ltext and .lrodata, which are large sections; then the small sections .rodata, .eh_frame, .text, .got, .data and .bss, shaded; then the large sections .ldata and .lbss. Three red arrows mark references that overflow: a call from small .text back to .ltext with R_X86_64_PLT32, a lea from small .text forward to .ldata with R_X86_64_PC32, and a thread-local GOT load from .ltext to .got with R_X86_64_GOTTPOFF.">
  <defs>
    <marker id="lcm-f2-bad" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="#E45756"/></marker>
  </defs>

  <!-- Small sections: the cluster that must stay within 2GiB -->
  <rect x="300" y="110" width="248" height="38" fill="#4C78A8" opacity="0.13"/>

  <g fill="none" stroke="var(--ink)" stroke-width="1.3">
    <rect x="20" y="110" width="230" height="38"/>
    <rect x="250" y="110" width="50" height="38"/>
    <rect x="300" y="110" width="40" height="38"/>
    <rect x="340" y="110" width="52" height="38"/>
    <rect x="392" y="110" width="58" height="38"/>
    <rect x="450" y="110" width="30" height="38"/>
    <rect x="480" y="110" width="35" height="38"/>
    <rect x="515" y="110" width="33" height="38"/>
    <rect x="548" y="110" width="58" height="38"/>
    <rect x="606" y="110" width="54" height="38"/>
  </g>
  <g font-size="9.5" fill="var(--ink)" text-anchor="middle">
    <text x="135" y="133" font-weight="bold">.ltext</text>
    <text x="275" y="133" font-size="8.5">.lrodata</text>
    <text x="320" y="133">.rodata</text>
    <text x="366" y="133" font-size="8.5">.eh_frame</text>
    <text x="421" y="133" font-weight="bold">.text</text>
    <text x="465" y="133">.got</text>
    <text x="497" y="133">.data</text>
    <text x="531" y="133">.bss</text>
    <text x="577" y="133" font-weight="bold">.ldata</text>
    <text x="633" y="133">.lbss</text>
  </g>

  <!-- small .text -> .ltext: a call into large code -->
  <path d="M410,108 Q270,24 130,108" fill="none" stroke="#E45756" stroke-width="1.6" marker-end="url(#lcm-f2-bad)"/>
  <text x="270" y="50" text-anchor="middle" font-size="10" fill="#E45756">call into large code</text>
  <text x="270" y="63" text-anchor="middle" font-size="9" fill="var(--ink-muted)">R_X86_64_PLT32</text>

  <!-- small .text -> .ldata: a direct data reference -->
  <path d="M432,108 Q505,50 577,108" fill="none" stroke="#E45756" stroke-width="1.6" marker-end="url(#lcm-f2-bad)"/>
  <text x="560" y="50" text-anchor="middle" font-size="10" fill="#E45756">lea of a large global</text>
  <text x="560" y="63" text-anchor="middle" font-size="9" fill="var(--ink-muted)">R_X86_64_PC32</text>

  <!-- .ltext -> .got: TLS and anything else that needs a GOT slot -->
  <path d="M60,150 Q262,236 465,150" fill="none" stroke="#E45756" stroke-width="1.6" marker-end="url(#lcm-f2-bad)"/>
  <text x="262" y="212" text-anchor="middle" font-size="10" fill="#E45756">thread-local load through the GOT</text>
  <text x="262" y="225" text-anchor="middle" font-size="9" fill="var(--ink-muted)">R_X86_64_GOTTPOFF</text>
</svg>
<figcaption>The layout <code>lld</code> gives a mixed binary today. Once the binary grows past 2GiB, any reference that crosses between the shaded middle and a large section can overflow its 32-bit field.</figcaption>
</figure>


## Progressive large code-model

We set out to solve these problems either by improving the existing large code-model or by designing a new one from scratch.

The existing large code-model is so unused that we decided to throw it away and start fresh. We put forward a new design to the [psABI community](https://gitlab.com/x86-psABIs/x86-64-ABI/-/merge_requests/70), a very diffuse group that somehow dictates the rules for the ABI. The design fixes all of the shortcomings we identified with the current model.

[![Monty Python and the Holy Grail meme. King Arthur stands over two peasants digging in the mud. The caption reads "Who approves a psABI change? We're an anarcho-syndicalist commune".](/assets/images/code_model_psabi_commune_meme.png)](/assets/images/code_model_psabi_commune_meme.png)

The core idea is to stop making the compiler assume the worst up front. We want to have our cake and eat it too: generate efficient small-code style instructions for the common case without sacrificing the ability to handle large binaries when necessary.

The design comes down to three mechanisms: **multiple GOTs**, **linker thunks**, and **section demotion**.

### Multiple GOTs

One of the advantages of the small code-model is that it can use compact, `%rip`-relative addressing for most symbol references via the Global Offset Table (GOT). The linker often [relaxes]({% post_url 2026-01-30-crazy-shit-linkers-do-relaxation %}) these references when it can determine that the target is within reach, eliminating the need for a GOT slot entirely.


<div class="side-by-side" markdown="1">

```nasm
; far: a load from the GOT
movq counter@GOTPCREL(%rip), %rax
movl (%rax), %eax
```

```nasm
; near: relaxed by the linker
leaq counter(%rip), %rax
movl (%rax), %eax
```

</div>




This works well as long as all the code and data are within ±2GiB.


The challenge arises when binaries grow beyond this limit, which is where multiple GOTs come into play.

We can have the linker create **additional GOTs** as needed, partitioned by the code sections. As it lays out `.ltext`, roughly every **1.5GiB** it splits the section and drops in a fresh GOT (`.got.ltext.0`, `.got.ltext.1`, and so on).

Each chunk of code uses the GOT sitting right beside it, so a GOT is _always_ within 2GiB.

<figure>
<svg viewBox="0 0 680 210" role="img" style="display:block;margin-inline:auto;max-width:44rem;width:100%;height:auto;font-family:var(--mono)"
     aria-label="The proposed layout drawn as one bar. Large text is split into three pieces named .ltext, .ltext.1 and .ltext.2. Between them sit two narrow GOT sections named .got.ltext.0 and .got.ltext.1. The first two pieces are each at most 1.5GiB. After the large text come the small sections, shaded, and then .ldata and .lbss. Short arrows run from each piece of text to the GOT beside it; the last piece reaches back to .got.ltext.1.">
  <defs>
    <marker id="lcm-f3-ok" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="#4C78A8"/></marker>
  </defs>

  <!-- Dimension lines over the two full partitions -->
  <g stroke="var(--ink-muted)" stroke-width="1">
    <line x1="20" y1="34" x2="170" y2="34"/><line x1="20" y1="29" x2="20" y2="39"/><line x1="170" y1="29" x2="170" y2="39"/>
    <line x1="200" y1="34" x2="350" y2="34"/><line x1="200" y1="29" x2="200" y2="39"/><line x1="350" y1="29" x2="350" y2="39"/>
  </g>
  <text x="95" y="24" text-anchor="middle" font-size="9.5" fill="var(--ink-muted)">≤ 1.5GiB</text>
  <text x="275" y="24" text-anchor="middle" font-size="9.5" fill="var(--ink-muted)">≤ 1.5GiB</text>

  <!-- Small sections -->
  <rect x="480" y="100" width="112" height="38" fill="#4C78A8" opacity="0.13"/>

  <g fill="none" stroke="var(--ink)" stroke-width="1.3">
    <rect x="20" y="100" width="150" height="38"/>
    <rect x="200" y="100" width="150" height="38"/>
    <rect x="380" y="100" width="100" height="38"/>
    <rect x="480" y="100" width="112" height="38"/>
    <rect x="592" y="100" width="68" height="38"/>
  </g>
  <!-- The partition GOTs -->
  <g fill="#4C78A8" opacity="0.85">
    <rect x="170" y="100" width="30" height="38"/>
    <rect x="350" y="100" width="30" height="38"/>
  </g>

  <g font-size="10" fill="var(--ink)" text-anchor="middle">
    <text x="95" y="123" font-weight="bold">.ltext</text>
    <text x="275" y="123" font-weight="bold">.ltext.1</text>
    <text x="430" y="123" font-weight="bold">.ltext.2</text>
    <text x="536" y="118" font-size="9">.rodata .text</text>
    <text x="536" y="131" font-size="9">.got .data .bss</text>
    <text x="626" y="118" font-size="9">.ldata</text>
    <text x="626" y="131" font-size="9">.lbss</text>
  </g>

  <!-- GOT labels, below the bar -->
  <g stroke="#4C78A8" stroke-width="1">
    <line x1="185" y1="138" x2="185" y2="160"/><line x1="365" y1="138" x2="365" y2="160"/>
  </g>
  <g font-size="10" fill="#4C78A8" text-anchor="middle" font-weight="bold">
    <text x="185" y="174">.got.ltext.0</text>
    <text x="365" y="174">.got.ltext.1</text>
  </g>
  <g font-size="9" fill="var(--ink-muted)" text-anchor="middle">
    <text x="185" y="187">own PT_GNU_RELRO</text>
    <text x="365" y="187">own PT_GNU_RELRO</text>
  </g>

  <!-- Each partition reaches the GOT beside it -->
  <g fill="none" stroke="#4C78A8" stroke-width="1.6">
    <path d="M70,98 Q128,52 183,98" marker-end="url(#lcm-f3-ok)"/>
    <path d="M250,98 Q308,52 363,98" marker-end="url(#lcm-f3-ok)"/>
    <path d="M440,98 Q404,62 369,98" marker-end="url(#lcm-f3-ok)"/>
  </g>
</svg>
<figcaption>The proposed layout. Each chunk of <code>.ltext</code> loads addresses from the GOT beside it; a symbol referenced from two chunks simply gets a slot in both.</figcaption>
</figure>

This solves our threshold problem for GOT reachability and, with it, thread-local storage (TLS): an `R_X86_64_GOTTPOFF` load now always has a GOT within reach.[^tls-limit]

[^tls-limit]: A single thread-local block that is itself larger than 2GiB would still overflow `TPOFF32`, though nobody we've talked to has hit that.

> **Aside**
> Dynamic linkers set each GOT as read-only after startup, respecting the `PT_GNU_RELRO` segments.
> We have had to update dynamic linkers, such as [glibc](https://patchwork.sourceware.org/project/glibc/patch/20260706211039.3596240-1-jnrivera@google.com/), to handle multiple `PT_GNU_RELRO` segments correctly.
{: .alert .alert-note}

### Zero-register linker thunks

Other architectures have already faced the issue of limited branch reach and have implemented trampolines (_thunks_) to bridge distant calls. AArch64, for example, has a 128MiB branch reach limit and relies on thunks for calls beyond that range.

We've adopted a similar approach for x86-64, introducing zero-register linker thunks to handle calls that exceed the 2GiB reach limit.
The beauty of this approach is that it pairs well with the multi-GOT layout, ensuring that a nearby GOT slot is always available for the thunk to use.

```nasm
__X86_64Thunk_far_function:
  jmpq  *far_function@GOTPCREL(%rip)    # ff 25 <rel32>, 6 bytes
```

<figure>
<svg viewBox="0 0 680 270" role="img" style="display:block;margin-inline:auto;max-width:44rem;width:100%;height:auto;font-family:var(--mono)"
     aria-label="Two calls. Top row: a caller calls near_function, which is within 2GiB; the call goes straight to the function. Bottom row: a caller calls far_function, which is more than 2GiB away. Step 1, the call lands on a thunk named __X86_64Thunk_far_function placed nearby. The thunk holds one instruction, an indirect jump through a slot in .got.ltext.0. Step 2, that jump crosses the gap to far_function.">
  <defs>
    <marker id="lcm-f4-ink" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="var(--ink-muted)"/></marker>
    <marker id="lcm-f4-blue" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="#4C78A8"/></marker>
  </defs>

  <!-- Row 1: in range -->
  <text x="14" y="20" font-size="10.5" font-weight="bold" fill="var(--ink)">target within 2GiB: nothing changes</text>
  <rect x="14" y="34" width="162" height="44" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.3"/>
  <text x="95" y="52" text-anchor="middle" font-size="10" fill="var(--ink)">call near_function</text>
  <text x="95" y="67" text-anchor="middle" font-size="8.5" fill="var(--ink-muted)">e8 rel32 · 5 bytes</text>
  <line x1="176" y1="56" x2="314" y2="56" stroke="var(--ink-muted)" stroke-width="1.3" marker-end="url(#lcm-f4-ink)"/>
  <rect x="316" y="34" width="150" height="44" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.3"/>
  <text x="391" y="60" text-anchor="middle" font-size="10" fill="var(--ink)">near_function:</text>

  <line x1="14" y1="100" x2="666" y2="100" stroke="var(--rule)" stroke-width="1" stroke-dasharray="3 3"/>

  <!-- Row 2: out of range -->
  <text x="14" y="120" font-size="10.5" font-weight="bold" fill="#4C78A8">target beyond 2GiB: the linker inserts a thunk</text>
  <rect x="14" y="128" width="162" height="44" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.3"/>
  <text x="95" y="146" text-anchor="middle" font-size="10" fill="var(--ink)">call far_function</text>
  <text x="95" y="161" text-anchor="middle" font-size="8.5" fill="var(--ink-muted)">e8 rel32 · still 5 bytes</text>
  <line x1="176" y1="150" x2="204" y2="150" stroke="#4C78A8" stroke-width="1.6" marker-end="url(#lcm-f4-blue)"/>
  <text x="190" y="142" text-anchor="middle" font-size="9.5" font-weight="bold" fill="#4C78A8">1</text>

  <rect x="206" y="128" width="194" height="44" rx="4" fill="none" stroke="#4C78A8" stroke-width="2"/>
  <text x="303" y="146" text-anchor="middle" font-size="9.5" font-weight="bold" fill="#4C78A8">__X86_64Thunk_far_function</text>
  <text x="303" y="161" text-anchor="middle" font-size="8.5" fill="var(--ink-muted)">jmp *slot(%rip) · 6 bytes</text>

  <!-- The GOT slot the thunk reads -->
  <line x1="303" y1="172" x2="303" y2="206" stroke="#4C78A8" stroke-width="1.2" stroke-dasharray="4 3"/>
  <text x="311" y="193" font-size="8.5" fill="var(--ink-muted)">reads</text>
  <rect x="226" y="206" width="154" height="44" rx="4" fill="none" stroke="#4C78A8" stroke-width="1.4" stroke-dasharray="4 3"/>
  <text x="303" y="224" text-anchor="middle" font-size="9.5" fill="#4C78A8">.got.ltext.0</text>
  <text x="303" y="239" text-anchor="middle" font-size="8.5" fill="var(--ink-muted)">&amp;far_function · 8 bytes</text>

  <!-- The far jump -->
  <line x1="400" y1="150" x2="514" y2="150" stroke="#4C78A8" stroke-width="1.6" stroke-dasharray="2 4" marker-end="url(#lcm-f4-blue)"/>
  <text x="458" y="142" text-anchor="middle" font-size="9.5" font-weight="bold" fill="#4C78A8">2</text>
  <text x="458" y="166" text-anchor="middle" font-size="9" fill="var(--ink-muted)">more than 2GiB</text>

  <rect x="516" y="128" width="150" height="44" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.3"/>
  <text x="591" y="154" text-anchor="middle" font-size="10" fill="var(--ink)">far_function:</text>
</svg>
<figcaption>A call within 2GiB is untouched and only calls that actually cross 2GiB pay an indirect jump.</figcaption>
</figure>

The thunk touches **zero registers**. On x86-64, even clobbering "scratch registers" like `%r10` or `%r11` isn't safe everywhere (`%r10` carries the static chain for nested functions, and split functions under `-fbasic-block-sections` expect every register to survive a jump). Going through the GOT avoids that problem completely.

{: .aside}
Why not just compile with `-fno-plt` so every call goes through the GOT? Indirect calls are one byte longer than direct calls, leaving a wasted padding byte at every relaxed call site.

### Mixing code-models

In real binaries, prebuilt small objects still end up holding direct 32-bit references (`R_X86_64_PC32`) to symbols defined inside large sections. This happens constantly, whether from third-party libraries and hand-written assembly, ThinLTO marking declarations `dso_local`, or [COMDAT inline functions]({% post_url 2026-02-03-crazy-shit-linkers-do-common-data-comdat-sections %}) where the linker picks the large copy over the small one.

Grigory noticed that we could safely mix small and large code-models by demoting large sections that are referenced from small code. This way, the small code can continue using direct 32-bit references, and the large code can still reach the demoted sections through its GOT.[^RFC]

[^RFC]: [The RFC on mixing small and large code-models](https://discourse.llvm.org/t/rfc-lld-mixing-small-and-large-code-models-demote-large-sections-referenced-from-small-code/92553) is where the idea was first proposed and discussed in detail.

Effectively, whenever the linker sees a 32-bit relocation touching a large section, it **demotes** that section: it clears `SHF_X86_64_LARGE` and moves it into the small region (`.ltext` → `.text`, `.ldata` → `.data`), right next to the small code that needs it.

<figure>
<svg viewBox="0 0 680 250" role="img" style="display:block;margin-inline:auto;max-width:44rem;width:100%;height:auto;font-family:var(--mono)"
     aria-label="Two layouts, before and after demotion. Before: a caller in the small .text section has red arrows to a function called shared() inside .ltext and to a variable called table inside .ldata; both are out of range. After: shared() and table have moved into the small sections next to the caller, the arrows are short, and dashed outlines mark where they used to be.">
  <defs>
    <marker id="lcm-f5-bad" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="#E45756"/></marker>
    <marker id="lcm-f5-ok" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="#4C78A8"/></marker>
  </defs>

  <!-- Before -->
  <text x="20" y="18" font-size="10.5" font-weight="bold" fill="var(--ink)">before</text>
  <rect x="270" y="52" width="190" height="40" fill="#4C78A8" opacity="0.13"/>
  <g fill="none" stroke="var(--ink)" stroke-width="1.3">
    <rect x="20" y="52" width="250" height="40"/>
    <rect x="270" y="52" width="190" height="40"/>
    <rect x="460" y="52" width="200" height="40"/>
  </g>
  <g font-size="9.5" fill="var(--ink-muted)">
    <text x="26" y="106">.ltext</text>
    <text x="276" y="106">small sections</text>
    <text x="466" y="106">.ldata</text>
  </g>
  <rect x="140" y="58" width="74" height="28" rx="3" fill="none" stroke="#E45756" stroke-width="1.5"/>
  <text x="177" y="76" text-anchor="middle" font-size="9.5" fill="#E45756">shared()</text>
  <rect x="290" y="58" width="62" height="28" rx="3" fill="none" stroke="var(--ink)" stroke-width="1.5"/>
  <text x="321" y="76" text-anchor="middle" font-size="9.5" fill="var(--ink)">caller</text>
  <rect x="560" y="58" width="56" height="28" rx="3" fill="none" stroke="#E45756" stroke-width="1.5"/>
  <text x="588" y="76" text-anchor="middle" font-size="9.5" fill="#E45756">table</text>
  <path d="M312,56 Q245,18 180,56" fill="none" stroke="#E45756" stroke-width="1.6" marker-end="url(#lcm-f5-bad)"/>
  <path d="M332,56 Q460,6 586,56" fill="none" stroke="#E45756" stroke-width="1.6" marker-end="url(#lcm-f5-bad)"/>
  <text x="460" y="16" text-anchor="middle" font-size="9" fill="#E45756">32-bit relocations, out of range</text>

  <line x1="20" y1="128" x2="660" y2="128" stroke="var(--rule)" stroke-width="1" stroke-dasharray="3 3"/>

  <!-- After -->
  <text x="20" y="150" font-size="10.5" font-weight="bold" fill="#4C78A8">after demotion</text>
  <rect x="270" y="186" width="190" height="40" fill="#4C78A8" opacity="0.13"/>
  <g fill="none" stroke="var(--ink)" stroke-width="1.3">
    <rect x="20" y="186" width="250" height="40"/>
    <rect x="270" y="186" width="190" height="40"/>
    <rect x="460" y="186" width="200" height="40"/>
  </g>
  <g font-size="9.5" fill="var(--ink-muted)">
    <text x="26" y="240">.ltext</text>
    <text x="276" y="240">small sections</text>
    <text x="466" y="240">.ldata</text>
  </g>
  <!-- Where they used to be -->
  <g fill="none" stroke="var(--ink-muted)" stroke-width="1" stroke-dasharray="3 3" opacity="0.6">
    <rect x="140" y="192" width="74" height="28" rx="3"/>
    <rect x="560" y="192" width="56" height="28" rx="3"/>
  </g>
  <rect x="276" y="192" width="50" height="28" rx="3" fill="none" stroke="var(--ink)" stroke-width="1.5"/>
  <text x="301" y="210" text-anchor="middle" font-size="9.5" fill="var(--ink)">caller</text>
  <rect x="332" y="192" width="66" height="28" rx="3" fill="none" stroke="#4C78A8" stroke-width="2"/>
  <text x="365" y="210" text-anchor="middle" font-size="9.5" fill="#4C78A8">shared()</text>
  <rect x="404" y="192" width="50" height="28" rx="3" fill="none" stroke="#4C78A8" stroke-width="2"/>
  <text x="429" y="210" text-anchor="middle" font-size="9.5" fill="#4C78A8">table</text>
  <path d="M296,190 Q330,164 362,190" fill="none" stroke="#4C78A8" stroke-width="1.6" marker-end="url(#lcm-f5-ok)"/>
  <path d="M306,190 Q368,150 428,190" fill="none" stroke="#4C78A8" stroke-width="1.6" marker-end="url(#lcm-f5-ok)"/>
  <text x="560" y="162" text-anchor="middle" font-size="9" fill="var(--ink-muted)">SHF_X86_64_LARGE cleared</text>
  <text x="560" y="175" text-anchor="middle" font-size="9" fill="var(--ink-muted)">.ltext → .text, .ldata → .data</text>
</svg>
<figcaption>Demotion moves the referenced section into the small cluster and leaves the small object alone.</figcaption>
</figure>

In practice, we found that the amount of demoted code and data is tiny, so it doesn't threaten the 2GiB small budget.
This was incredibly helpful since it allowed us to adopt the new code-model much faster without having to recompile all of our existing third-party code.

## To infinity and beyond

This work is happening in the open. You can check out the current [prototype branch](https://github.com/aeubanks/llvm-project/tree/lcm).

There is a long tail, as with any large, ambitious project, in ironing out all the remaining edge cases: linker scripts and all the userland tooling that interacts with the new code-model. Much of that tooling expects there to be only one GOT, and disassemblers and debuggers have to learn to see through the thunks.

It's been very rewarding to see different stakeholders engage with the problem via the [LLVM Massive Binaries working group](https://discourse.llvm.org/t/rfc-forming-a-massive-binaries-working-group-in-lld/91031). What started as a discussion between two companies has grown into a broader community effort with people from Meta, Google, ByteDance, and Arm, and from the CHERI and OxCaml projects, among others.

I have thought about building the largest real-world binary we can with this new code-model and submitting it to Guinness World Records. Why not make it a challenge? I had enjoyed following the competition in [Gunnar Morling's One Billion Row Challenge](https://github.com/gunnarmorling/1brc), we can have a similar competition: who can link the largest binary that still runs?

We are removing the theoretical limit for linking large binaries, but we do not yet know how large we can push real-world binaries in practice before hitting other bottlenecks.

Engineering is always about removing one bottleneck and finding the next one.