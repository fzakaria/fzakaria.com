---
layout: post
title: 'Keep it SSA, stupid'
date: 2026-11-28 14:00 -0800
excerpt_separator: <!--more-->
---

Ever since I have been coding agentically the last few months, looking less and less at the actual code,
I have been looking to better understand my relationship with code itself.

I seem to still "prefer" language implementations because I steer the agents through them,
using the language as a scaffold for reasoning and communication.

<!--more-->

Does it even matter? I know it's an overused analogy but I don't care about which instructions
the compilers emit, as long as the meaning is preserved and performance is acceptable.

I tried taking this to an extreme: I wanted to see if I could work entirely with the low-level representation,
bypassing human-readable languages altogether.

In my [last post]({% post_url 2026-11-27-programming-languages-are-for-humans %})
I built [borrIR](https://github.com/fzakaria/borrir), a borrow checker and
toolchain for raw LLVM IR. 

Most of the motivation was pure commitment to agentic programming: if our dutiful clankers are writing all the code anyway,
why keep a human-facing front-end?

Beyond the sensationalized motivation, I had a deeper _gut feeling_ that there could be a benefit to working directly with a lower-level representation of code.

Have you tried to code in OCaml or Haskell? It's wonderful but it definitely requires more cognitive effort to keep track of all the types and abstractions in your head.

Could the same be true for our clankers?

Are all tokens of equal density in the context?

In 2013 a team at Google published [word2vec](https://arxiv.org/abs/1301.3781).
It turns every word into a vector, a list of numbers learned from the company
the word keeps. By treating words as vectors, we can perform arithmetic on their meanings
and discover relationships between them: $$\text{king} - \text{man} + \text{woman} = \text{queen}$$


<figure>
<svg viewBox="0 0 640 196" role="img" style="display:block;margin-inline:auto;max-width:40rem;width:100%;height:auto;font-family:var(--mono)"
     aria-label="Two panels of word vectors. On the left, man, woman, king and queen sit at the corners of a parallelogram: the arrow from man to woman is the same as the arrow from king to queen. On the right, the word bank sits between a cluster of river words and a cluster of money words, with a dashed line to each.">
  <defs>
    <marker id="ssa-arrow-accent" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="6" markerHeight="6" orient="auto">
      <path d="M0,0 L10,5 L0,10 z" fill="var(--accent)"/>
    </marker>
    <marker id="ssa-arrow-muted" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="6" markerHeight="6" orient="auto">
      <path d="M0,0 L10,5 L0,10 z" fill="var(--ink-muted)"/>
    </marker>
  </defs>
  <g font-size="11.5" fill="var(--ink)">
    <text x="155" y="18" text-anchor="middle" font-weight="bold">One word, one meaning</text>
    <rect x="16" y="28" width="278" height="160" rx="7" fill="none" stroke="var(--ink-muted)" stroke-width="1.2"/>
    <line x1="74.6" y1="133.4" x2="114.3" y2="76.2" stroke="var(--ink-muted)" stroke-width="1.2" marker-end="url(#ssa-arrow-muted)"/>
    <line x1="154.6" y1="111.4" x2="194.3" y2="54.2" stroke="var(--ink-muted)" stroke-width="1.2" marker-end="url(#ssa-arrow-muted)"/>
    <line x1="77.7" y1="137.9" x2="140.4" y2="120.7" stroke="var(--accent)" stroke-width="1.8" marker-end="url(#ssa-arrow-accent)"/>
    <line x1="127.7" y1="65.9" x2="190.4" y2="48.7" stroke="var(--accent)" stroke-width="1.8" marker-end="url(#ssa-arrow-accent)"/>
    <circle cx="70" cy="140" r="3.5"/>
    <circle cx="150" cy="118" r="3.5"/>
    <circle cx="120" cy="68" r="3.5"/>
    <circle cx="200" cy="46" r="3.5"/>
    <text x="70" y="158" text-anchor="middle">man</text>
    <text x="160" y="124">woman</text>
    <text x="111" y="66" text-anchor="end">king</text>
    <text x="209" y="46">queen</text>
    <text x="155" y="179" text-anchor="middle" font-size="10" fill="var(--ink-muted)">king - man + woman = queen</text>

    <text x="485" y="18" text-anchor="middle" font-weight="bold" fill="var(--accent)">One word, two meanings</text>
    <rect x="346" y="28" width="278" height="160" rx="7" fill="none" stroke="var(--accent)" stroke-width="1.6"/>
    <line x1="478" y1="105" x2="425" y2="81" stroke="var(--ink-muted)" stroke-width="1.2" stroke-dasharray="4 3"/>
    <line x1="492" y1="112" x2="545" y2="138" stroke="var(--ink-muted)" stroke-width="1.2" stroke-dasharray="4 3"/>
    <g fill="var(--ink-muted)">
      <circle cx="390" cy="66" r="3"/>
      <circle cx="432" cy="50" r="3"/>
      <circle cx="378" cy="96" r="3"/>
      <text x="397" y="70">river</text>
      <text x="439" y="54">shore</text>
      <text x="385" y="100">water</text>
      <circle cx="560" cy="144" r="3"/>
      <circle cx="575" cy="116" r="3"/>
      <circle cx="510" cy="160" r="3"/>
      <text x="567" y="148">money</text>
      <text x="582" y="120">loan</text>
      <text x="517" y="164">vault</text>
    </g>
    <circle cx="485" cy="108" r="4" fill="var(--accent)"/>
    <text x="494" y="102" fill="var(--accent)" font-weight="bold">bank</text>
    <text x="485" y="181" text-anchor="middle" font-size="10" fill="var(--ink-muted)">one vector has to cover both</text>
  </g>
</svg>
</figure>

This continues to be my _basic_ understanding of how LLMs work. An LLM still starts this way.
Every token is looked up in a table and comes out as one vector.

In our embeddings not all vectors are equally informative. Some words have dense, specific representations, while others are more diffuse and context-dependent. Take *queen* for example: its vector is highly specific and informative whereas *bank* is more ambiguous and context-dependent. One vector has to cover multiple senses, so the model relies on the surrounding context to disambiguate it.

The same is true for mutable variables.

<figure>
<svg viewBox="0 0 640 165" role="img" style="display:block;margin-inline:auto;max-width:40rem;width:100%;height:auto;font-family:var(--mono)"
     aria-label="Mutable Rust on the left reuses the variable name acc across an outer binding, a shadowed inner scope, and a dead branch. SSA LLVM IR on the right gives every value its own unique immutable name so %acc0 can never be overwritten.">
  <g font-size="11.5" fill="var(--ink)">
    <text x="155" y="18" text-anchor="middle" font-weight="bold">Ordinary Rust (reused names)</text>
    <rect x="16" y="28" width="278" height="124" rx="7" fill="none" stroke="var(--ink-muted)" stroke-width="1.2"/>
    <text x="30" y="50">let mut acc = step(seed);</text>
    <text x="30" y="72" fill="var(--ink-muted)">{ let mut acc = acc ^ 999; }</text>
    <text x="30" y="94" fill="var(--ink-muted)">if (acc &amp; 1) == 2 { acc += 77; }</text>
    <text x="30" y="116" fill="var(--accent)" font-weight="bold">acc = acc.wrapping_add(13);</text>
    <text x="30" y="138" font-size="10" fill="var(--ink-muted)">which `acc` is live here?</text>

    <text x="485" y="18" text-anchor="middle" font-weight="bold" fill="var(--accent)">IR (one name, once)</text>
    <rect x="346" y="28" width="278" height="124" rx="7" fill="none" stroke="var(--accent)" stroke-width="1.6"/>
    <text x="360" y="50">%acc0 = call i64 @step(i64 %seed)</text>
    <text x="360" y="72" fill="var(--ink-muted)">%shadow = xor i64 %acc0, 999</text>
    <text x="360" y="94" fill="var(--ink-muted)">%dead = add i64 %acc0, 77</text>
    <text x="360" y="116" fill="var(--accent)" font-weight="bold">%acc1 = add i64 %acc0, 13</text>
    <text x="360" y="138" font-size="10" fill="var(--ink-muted)">%acc0 can never change</text>
  </g>
</svg>
</figure>

When variable names are reused for different values, the model has to rely on context to disambiguate them, just like it does with polysemous words in natural language.

Compilers face a similar challenge when reasoning about programs with mutable variables, and by and large, gave up. 
GCC, LLVM, Go, V8 and HotSpot all lower your program into [static single assignment](https://en.wikipedia.org/wiki/Static_single-assignment_form) before they try to reason about it.

> **Tip**
> In SSA every value gets one name, once. Nothing is mutated in place and
> nothing shadows an outer variable. A name means the same thing everywhere it
> appears.
{: .alert .alert-tip}

If mutable assignments are hard for compilers to reason about,
they are likely hard for LLMs to reason about as well.

This is my hypothesis: LLMs will find SSA-style code easier to reason about than code with mutable variables.

<video autoplay loop muted playsinline width="606" height="436" style="display:block;margin-inline:auto;max-width:28rem;width:100%;height:auto;border-radius:6px">
  <source src="/assets/images/kiss-ssa-all-nite.mp4" type="video/mp4">
  <a href="/assets/images/kiss-ssa-all-nite.mp4">Looping clip of KISS on stage, two members singing into one microphone in front of the lit KISS sign, with the caption "I WANNA SSA ALL NITE AND PHI NODE EVERY DAY" appearing word by word.</a>
</video>

## Does an LLM read IR better than Rust?

The evaluation setup was designed to test whether LLMs find SSA-style code easier to reason about than code with mutable variables.
In order to make a fair comparison, each program was written in three different notations:

1. **Mutable Rust**: ordinary Rust with `let mut` and reassignment.
2. **Single-assignment Rust**: the same Rust, with a fresh name for every new
   value.
3. **LLVM IR**: the compiled SSA form of the mutable Rust.


I generated 40 different small programs. Each one threads three variables through eight
steps of branches and helper calls, and each one exists in three notations
that return the same value:[^lowering]


[^lowering]: Compiled with `rustc -C opt-level=0` followed by `opt -passes=sroa,mem2reg,instnamer`.


Each variant was given to Claude Haiku with every tool turned off and asked
the same question: what integer does `target(seed)` return?

The program was then made intentionally more complex with clutter
that does not affect the final result: inner blocks that shadow variables,
dead branches, and decoy functions.

```plotnine
import pandas as pd
from plotnine import *

# Claude Haiku 5.5, tools off, 40 programs x 5 clutter levels, 2026-11-28.
# Correct / trials: mutable Rust 151/200, single-assignment Rust 172/200,
# LLVM IR 187/200. Bars are Wilson 95% intervals.
df = pd.DataFrame({
    "notation": ["Mutable Rust", "Single-assignment Rust", "LLVM IR (SSA)"],
    "accuracy": [75.5, 86.0, 93.5],
    "lo": [69.1, 80.5, 89.2],
    "hi": [80.9, 90.1, 96.2],
})
df["notation"] = pd.Categorical(df["notation"], categories=df["notation"], ordered=True)
df["label"] = [f"{a:.0f}%" for a in df["accuracy"]]

plot = (
    ggplot(df, aes("notation", "accuracy", fill="notation"))
    + geom_col(width=0.6)
    + geom_errorbar(aes(ymin="lo", ymax="hi"), width=0.15, size=0.6)
    + geom_text(aes(y=4, label="label"), ha="left", size=9, color="white")
    + coord_flip()
    + scale_y_continuous(limits=(0, 100), expand=(0, 0))
    + scale_fill_manual(values={
        "Mutable Rust": "#6E8898",
        "Single-assignment Rust": "#4F6BED",
        "LLVM IR (SSA)": "#E45756",
    })
    + labs(x="", y="correct answers (%), 200 trials each")
    + theme(figure_size=(6.5, 2.2), legend_position="none",
            panel_grid_minor=element_blank())
)
```
{: title="Bar chart of exact-match accuracy over 200 trials per notation. Mutable Rust 75.5%, single-assignment Rust 86%, LLVM IR 93.5%, with 95% confidence intervals that do not overlap between mutable Rust and LLVM IR."}

The smaller model struggled more with the mutable Rust notation, making more mistakes and showing a clearer benefit from the SSA form in single-assignment Rust or LLVM IR.

Turns out that the clutter made no difference for the model's performance on mutable Rust. The accuracy remained around 80% regardless of the amount of clutter and the failure was on account of the similarity between consecutive steps, which made it easy to confuse the current value of a variable with its previous value. 

That is the whole raison d'être of single-assignment Rust and SSA: each value gets a fresh name, so there is no ambiguity.

Here are two consecutive steps from one of the programs:

```rust
if acc > aux {
    acc = helper_1(acc, aux);
    tag = tag.wrapping_add(1);
} else {
    aux = aux.wrapping_sub(18);
    acc = (acc.wrapping_add(aux ^ 14)) & 2047;
}
if acc > aux {
    acc = helper_1(acc, aux);
    tag = tag.wrapping_add(8);
} else {
    aux = aux.wrapping_sub(14);
    acc = (acc.wrapping_add(aux ^ 2)) & 2047;
}
```

The density of assignments to `acc` is high, which increases the likelihood of confusion between consecutive steps along with the
complexity of the expressions on the right-hand side, which makes it easy to lose track of which value belongs to which step.

`acc = (acc.wrapping_add(aux ^ 14)) & 2047;` is an add, an xor, a mask and a write. IR puts one operation on each line. 
This needs _a lot more_ lines to represent the same computation but it makes each step unambiguous and easier for the model to track.

At the scale of my evaluation, a larger model does handle the ambiguity better but a larger benchmark
would likely reveal the limits of even larger models, especially as the programs grow in 
complexity and the density of assignments increases.

The main downside of raw IR is verbosity, but this verbosity is exactly what helps the model avoid confusion between consecutive steps.

The disparity between the two implementations in token output seems to diminish over time. Confused? So was I.

I gave both Claude Haiku and Claude Sonnet the same tiny starter program in
Rust and in `borrIR` (raw zero-libc LLVM IR), then asked for 10 cumulative
features in a row.[^perfect]

[^perfect]: Both Haiku and Sonnet achieved a perfect score of 10/10 on the first try with zero regressions in raw LLVM IR.


```plotnine
import pandas as pd
from plotnine import *

# Cumulative tokens across 10 sequential feature turns (Sonnet & Haiku, 2026-11-28)
# Every single run passed 10/10 on the first try with 0 regressions.
turns = list(range(1, 11))
df = pd.DataFrame({
    "turn": turns * 4,
    "model": ["Sonnet"] * 20 + ["Haiku"] * 20,
    "toolchain": (["Rust (cargo)"] * 10 + ["borrIR (LLVM IR)"] * 10) * 2,
    "tok_k": [
        7.1, 16.3, 28.8, 44.4, 64.3, 88.7, 118.9, 155.6, 203.0, 253.5,
        9.0, 20.8, 36.2, 55.9, 80.3, 109.4, 143.6, 184.7, 234.9, 291.4,
        6.5, 14.2, 25.2, 36.3, 49.0, 63.9, 81.5, 102.6, 154.5, 181.8,
        9.1, 20.5, 36.2, 55.6, 78.1, 104.9, 136.9, 176.3, 221.1, 271.5,
    ],
})

plot = (
    ggplot(df, aes("turn", "tok_k", color="toolchain", group="toolchain"))
    + geom_line(size=1.1)
    + geom_point(size=2.2)
    + facet_wrap("~model", ncol=2)
    + scale_x_continuous(breaks=[1, 3, 5, 7, 10])
    + scale_color_manual(values={"borrIR (LLVM IR)": "#E45756", "Rust (cargo)": "#6E8898"})
    + labs(x="turn (all 10/10 on the first try, 0 regressions)", y="cumulative tokens (k)", color="")
    + theme(figure_size=(6.5, 2.5), legend_position="top",
            panel_grid_minor=element_blank())
)
```
{: title="Two-panel line chart comparing cumulative tokens over 10 sequential feature turns on Sonnet and Haiku. On Sonnet, borrIR ended at 291k vs Rust's 254k (1.15x); on Haiku, 271k vs 182k (1.49x)."}

In a standalone file, raw LLVM IR is 3–5× more verbose than Rust.
After multiple sequential feature turns, however, the overhead diminishes:
1.15× on Sonnet and 1.49× on Haiku. 

Haiku finished the LLVM IR session 30 seconds faster than the
Rust one (`174s` vs. `205s`) as the cherry on top.

Maybe the downside is not as significant as it initially appears, _at least for writing code_.

There is something here that I will continue to ponder. Just because LLMs are approaching super-intelligence does not preclude them
from benefiting from simpler representations like SSA.  The [Dunning-Kruger effect](https://en.wikipedia.org/wiki/Dunning%E2%80%93Kruger_effect) is strong for me, so I am usually emboldened to question basic principles and assumptions that others might take for granted.

Another analogy I draw from is how CPUs are able to do incredibly complex computations efficiently by breaking them down into simpler, well-defined micro-operations. We can think of SSA as providing a similar kind of simplification for LLMs when reasoning about code.

My goal is to author the next project purely in LLVM IR and see where it takes me.

In the meantime, be nice to our clankers. Keep it SSA, stupid.
