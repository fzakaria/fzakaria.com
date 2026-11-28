---
layout: post
title: 'Stop linking by symbol: from O(symbols) to O(store paths)'
date: 2026-12-03 14:55 -0800
excerpt_separator: <!--more-->
---

I spent years thinking about process startup and how to make it faster. I defended [my PhD thesis]({{ site.baseurl }}/talks/#pub-dissertation) in 2025[^defense] for research on store-based systems and dynamic linking optimizations. I was continuously nagged by the idea that software systems, especially store-based ones such as [Nix](https://nixos.org/), are incredibly static and do not take advantage of the fact that most of the time, nothing changes.
<!--more-->

[^defense]: My defense is also recorded [on YouTube](https://www.youtube.com/watch?v=ZAN2Z4_PG1E) in all its glory.

The thesis generalizes the terms a little bit beyond store-based systems by introducing the notion of _epoch-based computation_ or _Stability_, where the system's state is divided into long periods of stability punctuated by discrete management events. In Nix you can think of each immutable store path as having its own epoch: once it is created, it never changes until it is explicitly removed or replaced.

To take advantage of that stability, I built tools that chip away specifically at the dynamic linking overhead:

1. **[Shrinkwrap]({% post_url 2022-03-14-shrinkwrap-taming-dynamic-shared-objects %})** froze _library search_. Instead of letting `ld.so` walk the `RUNPATH` directories one by one, causing a `stat` storm, Shrinkwrap baked exact library paths into the binary.[^shrinkwrap]

2. **[MatR](https://arxiv.org/abs/2501.06716)** froze _symbol resolution_. Rather than letting `ld.so` search for each undefined symbol across every loaded library, MatR [pre-computed which library satisfies each relocation]({% post_url 2024-05-03-speeding-up-elf-relocations-for-store-based-systems %}) once per epoch, making dynamic linking significantly faster.

[^shrinkwrap]: Published in [Mapping Out the HPC Dependency Chaos](https://arxiv.org/abs/2211.05118).

Even this optimization was not enough to eliminate the overhead of dynamic linking entirely. 

I eliminated the need for `ld.so` to search for symbols but the overhead of iterating over all relocations and patching GOT slots remained.

> **Aside**
> Although MatR reduces symbol resolution to $$O(r)$$, the number of undefined symbols can still be very large in real-world binaries, and patching the Global Offset Table (GOT) touches copy-on-write memory pages which incur kernel page faults and can be expensive in terms of performance.
{: .alert .alert-note }

We can shrink dynamic linking down from $$O(R + L \cdot r \cdot m)$$[^DT_GNU_HASH] to $$O(R + r)$$ with MatR, where $$R$$ is the number of relative relocations, $$L$$ is the number of loaded shared libraries, $$r$$ is the number of undefined named symbols, and $$m$$ is the symbol name length.

[^DT_GNU_HASH]: This bound assumes `DT_GNU_HASH`, the GNU/ELF hash-table extension supported by glibc and musl; classic SysV ELF symbol lookup is slower.

Can we go even faster? What if we swap $$r$$ for $$L$$, the number of libraries?

How much smaller is $$L$$ compared to $$r$$ in real-world binaries? You probably expect it to be significantly smaller, since many symbols are resolved by the same store path.


```plotnine
import pandas as pd
from plotnine import *

# docs/measurements/relocations.csv in fzakaria/storeld, measured on a NixOS
# laptop on 2026-12-01 by tools/measure-linkage.py: `readelf --relocs`
# over each program and everything `ldd` lists for it.

# The blog's ink: its plotnine plugin turns this colour into the page's
# text colour, so labels read in the light and the dark theme alike.
INK = "#010203"
programs = ["git", "sshd", "curl", "python3", "firefox (libxul)", "nix", "clang",
            "qemu-system-riscv64"]
named = [509, 906, 4603, 5296, 31071, 39823, 48075, 56111]
paths = [6, 7, 16, 3, 56, 59, 10, 124]
df = pd.DataFrame({
    "program": programs * 2,
    "what": ["ELF relocations — O(symbols)"] * 8 + ["store paths — O(store paths)"] * 8,
    "count": named + paths,
})
df["program"] = pd.Categorical(df["program"], categories=programs, ordered=True)
gaps = pd.DataFrame({"program": programs, "few": paths, "many": named})
gaps["program"] = pd.Categorical(gaps["program"], categories=programs, ordered=True)
gaps["label"] = [f"{n:,} vs {p} ({round(n/p):,}x)" for n, p in zip(named, paths)]

plot = (
    ggplot(df, aes("count", "program"))
    + geom_segment(gaps, aes(x="few", xend="many", y="program", yend="program"),
                   color="#BBBBBB", size=1.2)
    + geom_point(aes(color="what"), size=3.5)
    + geom_text(gaps, aes(x="many", y="program", label="label"),
                ha="left", nudge_x=0.12, size=7.5, color=INK)
    + scale_x_log10(limits=(2, 5000000), breaks=[10, 100, 1000, 10000, 100000],
                    labels=["10", "100", "1,000", "10,000", "100,000"])
    + scale_color_manual(values={"ELF relocations — O(symbols)": "#E45756",
                                 "store paths — O(store paths)": "#4C78A8"})
    + labs(x="count (log scale)", y="", color="")
    + theme(figure_size=(6.8, 3.5), legend_position="top",
            panel_grid_minor=element_blank())
)
```
{: title="For eight NixOS programs, ELF named relocations against the number of store paths in the process. git: 509 vs 6 (85x). sshd: 906 vs 7 (129x). curl: 4,603 vs 16 (288x). python3: 5,296 vs 3 (1,765x). Firefox's libxul: 31,071 vs 56 (555x). nix: 39,823 vs 59 (675x). clang: 48,075 vs 10 (4,808x). qemu-system-riscv64: 56,111 vs 124 (453x)."}

MatR made the mistake of still linking by symbol, rather than by store path.

MatR had the right insight: in a stable system, the byte offset of every function never changes within a library. The only thing that moves from each process invocation (because of ASLR) is the base address of the library.

We only need 1 pointer per library (store path), not 1 pointer per symbol.

That insight is what [storeld](https://github.com/fzakaria/storeld) builds on: replacing `ld.so` with a loader that only needs to handle one pointer per store path, rather than one per symbol. Doing so has a dramatic effect on speedup keeping the cost of symbol resolution effectively flat irrespective of the number of symbols.

Curious?

Come along as we explore why linking by store path, rather than by symbol, changes the game entirely.

## Dynamic linking in an attempted nutshell

What actually happens when a process starts and needs to resolve symbols from shared libraries is a bit of a mystery to most.
To appreciate the insight behind linking by store path, rather than by symbol, it's helpful to first understand what dynamic linking actually does under the hood.

Let's look at a minimal example: a program `farm` which calls a single function `moo()` in a shared library `libcow.so`.

```console
$ llvm-readelf --dynamic --relocs farm
Dynamic section contains 15 entries:
  (RUNPATH)   Library runpath: [/nix/store/lv3h60…-cow-elf-x86_64/lib]
  (NEEDED)    Shared library:  [libcow.so]
  (GNU_HASH)  0x230
  (SYMTAB)    0x200
  (STRTAB)    0x264
  (JMPREL)    0x2b8
  (PLTGOT)    0x3410

Relocation section '.rela.plt' at offset 0x2b8 contains 1 entries:
  Offset            Type                 Symbol's Name + Addend
  0000000000003428  R_X86_64_JUMP_SLOT   moo + 0
```
{: data-mark="3,4,5,6,7,8,9,13"}

<u>Every time</u> Linux runs `farm`, the kernel loads the dynamic linker `ld-linux-x86-64.so.2`, whose role is to resolve all dynamic symbols and patch the program's memory accordingly before `main()` starts:

1. **Find the libraries.** The dynamic linker first reads the `RUNPATH` and `NEEDED` entries to determine which shared libraries are required and where to look for them. _Shrinkwrap eliminated this step._
2. **Look up every symbol by name.** For every relocation, the dynamic linker hashes the symbol name and searches (`strcmp`) each loaded library in order until it finds a match. _MatR eliminated this step._
3. **Apply the relocations.** The dynamic linker then writes the resolved addresses into the appropriate locations in the Global Offset Table (GOT), ensuring that all function calls and global variable accesses point to the correct memory addresses.


Each tool has peeled the startup process one phase at a time, reducing the work done by the dynamic linker before `main()` is reached.
The last layer left is the applying of relocations.


<figure>
<svg viewBox="0 0 680 310" role="img" style="display:block;margin-inline:auto;max-width:44rem;width:100%;height:auto;font-family:var(--mono)"
     aria-label="Animated comparison of four startup pipelines. 1. Standard ELF + ld.so executes library search, symbol lookups, and per-symbol GOT writes before reaching main. 2. Shrinkwrap removes library search. 3. MatR removes symbol lookups, still leaving ld.so and per-symbol GOT writes into private CoW pages. 4. storeld deletes ld.so and collapses binding to one base write per store path.">
  <defs>
    <path id="st-p1" d="M 118,52 L 615,52"/>
    <path id="st-p2" d="M 118,122 L 615,122"/>
    <path id="st-p3" d="M 118,192 L 615,192"/>
    <path id="st-p4" d="M 118,262 L 320,262"/>
  </defs>

  <!-- Row 1: ELF + ld.so -->
  <text x="12" y="48" font-size="11.5" font-weight="bold" fill="var(--ink)">ELF + ld.so</text>
  <text x="12" y="63" font-size="9.5" fill="var(--ink-muted)">O(libs × syms)</text>
  <rect x="122" y="34" width="110" height="36" rx="4" fill="none" stroke="#E45756" stroke-width="1.5"/>
  <text x="177" y="50" text-anchor="middle" font-size="10" fill="#E45756">1. stat storm</text>
  <text x="177" y="63" text-anchor="middle" font-size="9" fill="var(--ink-muted)">RUNPATH + NEEDED</text>
  <rect x="242" y="34" width="145" height="36" rx="4" fill="none" stroke="#E45756" stroke-width="1.5"/>
  <text x="314" y="50" text-anchor="middle" font-size="10" fill="#E45756">2. symbol lookup</text>
  <text x="314" y="63" text-anchor="middle" font-size="9" fill="var(--ink-muted)">GNU_HASH + strcmp</text>
  <rect x="397" y="34" width="155" height="36" rx="4" fill="none" stroke="#E45756" stroke-width="1.5"/>
  <text x="474" y="50" text-anchor="middle" font-size="10" fill="#E45756">3. patch N GOT slots</text>
  <text x="474" y="63" text-anchor="middle" font-size="9" fill="var(--ink-muted)">CoW dirty pages</text>
  <rect x="564" y="34" width="64" height="36" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.5"/>
  <text x="596" y="56" text-anchor="middle" font-size="10.5" font-weight="bold" fill="var(--ink)">main()</text>

  <!-- Row 2: Shrinkwrap -->
  <text x="12" y="118" font-size="11.5" font-weight="bold" fill="var(--ink)">+ Shrinkwrap</text>
  <text x="12" y="133" font-size="9.5" fill="var(--ink-muted)">exact paths</text>
  <rect x="122" y="104" width="110" height="36" rx="4" fill="none" stroke="var(--ink-muted)" stroke-width="1" stroke-dasharray="4 3" opacity="0.45"/>
  <text x="177" y="126" text-anchor="middle" font-size="9.5" fill="var(--ink-muted)" opacity="0.6">skipped</text>
  <rect x="242" y="104" width="145" height="36" rx="4" fill="none" stroke="#E45756" stroke-width="1.5"/>
  <text x="314" y="120" text-anchor="middle" font-size="10" fill="#E45756">2. symbol lookup</text>
  <text x="314" y="133" text-anchor="middle" font-size="9" fill="var(--ink-muted)">GNU_HASH + strcmp</text>
  <rect x="397" y="104" width="155" height="36" rx="4" fill="none" stroke="#E45756" stroke-width="1.5"/>
  <text x="474" y="120" text-anchor="middle" font-size="10" fill="#E45756">3. patch N GOT slots</text>
  <text x="474" y="133" text-anchor="middle" font-size="9" fill="var(--ink-muted)">CoW dirty pages</text>
  <rect x="564" y="104" width="64" height="36" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.5"/>
  <text x="596" y="126" text-anchor="middle" font-size="10.5" font-weight="bold" fill="var(--ink)">main()</text>

  <!-- Row 3: MatR -->
  <text x="12" y="188" font-size="11.5" font-weight="bold" fill="var(--ink)">+ MatR</text>
  <text x="12" y="203" font-size="9.5" fill="var(--ink-muted)">O(symbols)</text>
  <rect x="122" y="174" width="110" height="36" rx="4" fill="none" stroke="var(--ink-muted)" stroke-width="1" stroke-dasharray="4 3" opacity="0.45"/>
  <text x="177" y="196" text-anchor="middle" font-size="9.5" fill="var(--ink-muted)" opacity="0.6">skipped</text>
  <rect x="242" y="174" width="145" height="36" rx="4" fill="none" stroke="var(--ink-muted)" stroke-width="1" stroke-dasharray="4 3" opacity="0.45"/>
  <text x="314" y="196" text-anchor="middle" font-size="9.5" fill="var(--ink-muted)" opacity="0.6">skipped (2.19x)</text>
  <rect x="397" y="174" width="155" height="36" rx="4" fill="none" stroke="#E45756" stroke-width="1.5"/>
  <text x="474" y="190" text-anchor="middle" font-size="10" fill="#E45756">3. patch N GOT slots</text>
  <text x="474" y="203" text-anchor="middle" font-size="9" fill="var(--ink-muted)">still ld.so + CoW</text>
  <rect x="564" y="174" width="64" height="36" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.5"/>
  <text x="596" y="196" text-anchor="middle" font-size="10.5" font-weight="bold" fill="var(--ink)">main()</text>

  <!-- Row 4: storeld -->
  <text x="12" y="258" font-size="11.5" font-weight="bold" fill="var(--accent)">storeld</text>
  <text x="12" y="273" font-size="9.5" fill="var(--accent)">O(store paths)</text>
  <rect x="122" y="244" width="148" height="36" rx="4" fill="none" stroke="var(--accent)" stroke-width="2"/>
  <text x="196" y="260" text-anchor="middle" font-size="10" font-weight="bold" fill="var(--accent)">write M base addrs</text>
  <text x="196" y="273" text-anchor="middle" font-size="9" fill="var(--ink-muted)">1 page · PROT_READ</text>
  <rect x="282" y="244" width="64" height="36" rx="4" fill="none" stroke="var(--accent)" stroke-width="2"/>
  <text x="314" y="266" text-anchor="middle" font-size="10.5" font-weight="bold" fill="var(--accent)">main()</text>

  <!-- Animated pulses -->
  <circle r="5" fill="#E45756">
    <animateMotion dur="6s" repeatCount="indefinite" keyPoints="0;1;1" keyTimes="0;0.92;1" calcMode="linear"><mpath href="#st-p1"/></animateMotion>
  </circle>
  <circle r="5" fill="#E45756">
    <animateMotion dur="6s" repeatCount="indefinite" keyPoints="0;0.24;1;1" keyTimes="0;0.05;0.74;1" calcMode="linear"><mpath href="#st-p2"/></animateMotion>
  </circle>
  <circle r="5" fill="#E45756">
    <animateMotion dur="6s" repeatCount="indefinite" keyPoints="0;0.56;1;1" keyTimes="0;0.08;0.48;1" calcMode="linear"><mpath href="#st-p3"/></animateMotion>
  </circle>
  <circle r="5.5" fill="var(--accent)">
    <animateMotion dur="6s" repeatCount="indefinite" keyPoints="0;1;1" keyTimes="0;0.22;1" calcMode="linear"><mpath href="#st-p4"/></animateMotion>
  </circle>

  <text x="340" y="302" text-anchor="middle" font-size="10.5" fill="var(--ink-muted)">Shrinkwrap and MatR skip phases 1 and 2; storeld replaces phase 3 and deletes ld.so.</text>
</svg>
<figcaption>Four generations of startup linking on an immutable store. Even with symbol lookup eliminated, ELF still binds O(symbols) GOT slots per launch. Linking by store path drops that to O(store paths).</figcaption>
</figure>

This cost is real. It is _one of_ the reasons hyperscalers like Meta and Google prefer to statically link their binaries.

The cost is so high that [glibc](https://www.gnu.org/software/libc/) even includes the capability to lazily resolve symbols at runtime, meaning that the actual address of a function is only looked up the first time it is called via the Procedure Linkage Table (PLT) rather than at program startup. Lazily binding symbols however has fallen out of favor due to its potential for exploits and unpredictable performance overhead.[^hardening]

[^hardening]: [Fedora/RHEL](https://fedoraproject.org/wiki/Changes/Harden_All_Packages), Ubuntu, Debian, and NixOS all enable `-Wl,-z,relro,-z,now` by default, and [musl](https://wiki.musl-libc.org/functional-differences-from-glibc.html) never implemented lazy binding.

## storeld: a PLT that shares a single base pointer

Understanding the PLT is key to seeing how storeld achieves this reduction in dynamic linking overhead.

The traditional PLT in ELF creates a separate GOT slot **for each symbol**, which the dynamic linker must populate at runtime.
Code jumps to a stub in the PLT, which then reads the final address of the symbol from the corresponding GOT slot.

```nasm
; ELF today: one GOT slot PER SYMBOL
0000000000001310 <moo@plt>:
    jmp   qword ptr [rip + 0x2112]  ; read final address of moo from GOT[moo]
```

The PLT stub does not know the actual address of the symbol it is calling; it only knows which GOT slot to read. This indirection is what necessitates a separate GOT entry for each symbol.

If `farm` calls 500 functions in `libcow.so`, it will need 500 separate GOT entries, one for each symbol, all of which the dynamic linker must resolve at load time.

`storeld` flips this on its head: it uses a single base pointer per library and computes the final address of each symbol by adding a build-time constant offset, eliminating the need for per-symbol GOT entries.

```nasm
; storeld: one slot PER STORE PATH, constant offset baked into read-only code
0000000000000130 <moo>:
    mov   r11, qword ptr [rip + 0xec9]  ; read BASE of libcow from slot[0]
    add   r11, 0x150                    ; add build-time constant offset of moo
    jmp   r11                           ; tail jump (args & stack untouched)
```
{: data-mark="3,4,5"}

Crucially, this is compiled from the exact same `farm.c` and `cow.c`: zero C source changes are needed.

This is _eerily_ similar to a traditional PLT stub, except that instead of reading a per-symbol GOT entry, it reads a single base pointer and adds a constant offset.


<figure>
<svg viewBox="0 0 680 300" role="img" style="display:block;margin-inline:auto;max-width:44rem;width:100%;height:auto;font-family:var(--mono)"
     aria-label="Animated comparison showing the arithmetic PLT trick across 500 calls into one library. Left: ELF has 500 PLT stubs that each read a different writable GOT[i] slot holding the final address of fn_i (500 startup writes). Right: storeld has 500 read-only stubs that each read the exact same 8-byte slot[0] holding the base address of libmod0, add a build-time constant offset (+0x2740, +0x2750, +0x4670), and jump (1 startup write).">
  <defs>
    <path id="call-e0" d="M 118,68 L 276,68"/>
    <path id="call-e1" d="M 118,132 L 276,132"/>
    <path id="call-e2" d="M 118,206 L 276,206"/>
    <path id="call-s0" d="M 466,68 L 492,122 L 584,122 L 614,68"/>
    <path id="call-s1" d="M 466,132 L 492,132 L 584,132 L 614,132"/>
    <path id="call-s2" d="M 466,206 L 492,142 L 584,142 L 614,206"/>
  </defs>

  <!-- Left: ELF -->
  <text x="165" y="20" text-anchor="middle" font-size="12" font-weight="bold" fill="var(--ink)">ELF: jmp [GOT[i]]</text>
  <text x="165" y="35" text-anchor="middle" font-size="9.5" fill="var(--ink-muted)">500 GOT writes at startup</text>

  <rect x="14" y="48" width="104" height="40" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.3"/>
  <text x="66" y="64" text-anchor="middle" font-size="9.5" font-weight="bold" fill="var(--ink)">fn_0@plt</text>
  <text x="66" y="79" text-anchor="middle" font-size="8.5" fill="var(--ink-muted)">jmp [GOT[0]]</text>

  <rect x="14" y="112" width="104" height="40" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.3"/>
  <text x="66" y="128" text-anchor="middle" font-size="9.5" font-weight="bold" fill="var(--ink)">fn_1@plt</text>
  <text x="66" y="143" text-anchor="middle" font-size="8.5" fill="var(--ink-muted)">jmp [GOT[1]]</text>

  <text x="66" y="174" text-anchor="middle" font-size="12" fill="var(--ink-muted)">⋮</text>

  <rect x="14" y="186" width="104" height="40" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.3"/>
  <text x="66" y="202" text-anchor="middle" font-size="9.5" font-weight="bold" fill="var(--ink)">fn_499@plt</text>
  <text x="66" y="217" text-anchor="middle" font-size="8.5" fill="var(--ink-muted)">jmp [GOT[499]]</text>

  <rect x="148" y="48" width="106" height="40" rx="4" fill="none" stroke="#E45756" stroke-width="1.4" stroke-dasharray="4 3"/>
  <text x="201" y="64" text-anchor="middle" font-size="9.5" fill="#E45756">GOT[0]</text>
  <text x="201" y="79" text-anchor="middle" font-size="8.5" fill="var(--ink-muted)">base + 0x2740</text>

  <rect x="148" y="112" width="106" height="40" rx="4" fill="none" stroke="#E45756" stroke-width="1.4" stroke-dasharray="4 3"/>
  <text x="201" y="128" text-anchor="middle" font-size="9.5" fill="#E45756">GOT[1]</text>
  <text x="201" y="143" text-anchor="middle" font-size="8.5" fill="var(--ink-muted)">base + 0x2750</text>

  <text x="201" y="174" text-anchor="middle" font-size="9" fill="#E45756">500 CoW slots</text>

  <rect x="148" y="186" width="106" height="40" rx="4" fill="none" stroke="#E45756" stroke-width="1.4" stroke-dasharray="4 3"/>
  <text x="201" y="202" text-anchor="middle" font-size="9.5" fill="#E45756">GOT[499]</text>
  <text x="201" y="217" text-anchor="middle" font-size="8.5" fill="var(--ink-muted)">base + 0x4670</text>

  <rect x="276" y="44" width="46" height="186" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.3"/>
  <text x="299" y="71" text-anchor="middle" font-size="9" fill="var(--ink)">fn_0</text>
  <text x="299" y="135" text-anchor="middle" font-size="9" fill="var(--ink)">fn_1</text>
  <text x="299" y="209" text-anchor="middle" font-size="9" fill="var(--ink)">fn_499</text>

  <g stroke="var(--ink-muted)" stroke-width="1.2">
    <line x1="118" y1="68" x2="148" y2="68"/><line x1="254" y1="68" x2="276" y2="68"/>
    <line x1="118" y1="132" x2="148" y2="132"/><line x1="254" y1="132" x2="276" y2="132"/>
    <line x1="118" y1="206" x2="148" y2="206"/><line x1="254" y1="206" x2="276" y2="206"/>
  </g>
  <text x="165" y="256" text-anchor="middle" font-size="9.5" fill="var(--ink-muted)">ld.so computes base + offset</text>
  <text x="165" y="270" text-anchor="middle" font-size="9.5" fill="var(--ink-muted)">500 times at startup</text>

  <!-- Divider -->
  <line x1="340" y1="20" x2="340" y2="280" stroke="var(--rule)" stroke-width="1" stroke-dasharray="3 3"/>

  <!-- Right: storeld -->
  <text x="515" y="20" text-anchor="middle" font-size="12" font-weight="bold" fill="var(--accent)">storeld: jmp ([slot[0]] + const)</text>
  <text x="515" y="35" text-anchor="middle" font-size="9.5" fill="var(--accent)">1 slot write at startup</text>

  <rect x="356" y="48" width="110" height="40" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.3"/>
  <text x="411" y="64" text-anchor="middle" font-size="9.5" font-weight="bold" fill="var(--ink)">fn_0 stub</text>
  <text x="411" y="79" text-anchor="middle" font-size="8.5" fill="var(--accent)">[slot[0]] + 0x2740</text>

  <rect x="356" y="112" width="110" height="40" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.3"/>
  <text x="411" y="128" text-anchor="middle" font-size="9.5" font-weight="bold" fill="var(--ink)">fn_1 stub</text>
  <text x="411" y="143" text-anchor="middle" font-size="8.5" fill="var(--accent)">[slot[0]] + 0x2750</text>

  <text x="411" y="174" text-anchor="middle" font-size="12" fill="var(--ink-muted)">⋮</text>

  <rect x="356" y="186" width="110" height="40" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.3"/>
  <text x="411" y="202" text-anchor="middle" font-size="9.5" font-weight="bold" fill="var(--ink)">fn_499 stub</text>
  <text x="411" y="217" text-anchor="middle" font-size="8.5" fill="var(--accent)">[slot[0]] + 0x4670</text>

  <rect x="492" y="106" width="92" height="52" rx="4" fill="none" stroke="var(--accent)" stroke-width="2"/>
  <text x="538" y="124" text-anchor="middle" font-size="10" font-weight="bold" fill="var(--accent)">slot[0]</text>
  <text x="538" y="138" text-anchor="middle" font-size="8.5" fill="var(--ink)">base addr</text>
  <text x="538" y="151" text-anchor="middle" font-size="8" fill="var(--ink-muted)">8B · PROT_READ</text>

  <rect x="614" y="44" width="48" height="186" rx="4" fill="none" stroke="var(--ink)" stroke-width="1.3"/>
  <text x="638" y="71" text-anchor="middle" font-size="9" fill="var(--ink)">fn_0</text>
  <text x="638" y="135" text-anchor="middle" font-size="9" fill="var(--ink)">fn_1</text>
  <text x="638" y="209" text-anchor="middle" font-size="9" fill="var(--ink)">fn_499</text>

  <g stroke="var(--accent)" stroke-width="1.3" opacity="0.75">
    <line x1="466" y1="68" x2="492" y2="122"/><line x1="584" y1="122" x2="614" y2="68"/>
    <line x1="466" y1="132" x2="492" y2="132"/><line x1="584" y1="132" x2="614" y2="132"/>
    <line x1="466" y1="206" x2="492" y2="142"/><line x1="584" y1="142" x2="614" y2="206"/>
  </g>
  <text x="515" y="256" text-anchor="middle" font-size="9.5" fill="var(--ink-muted)">offset baked into read-only code;</text>
  <text x="515" y="270" text-anchor="middle" font-size="9.5" fill="var(--ink-muted)">all 500 stubs share one 8B base pointer</text>

  <!-- Animated call pulses -->
  <circle r="4" fill="#E45756">
    <animateMotion dur="3.6s" repeatCount="indefinite" begin="0s"><mpath href="#call-e0"/></animateMotion>
  </circle>
  <circle r="4" fill="#E45756">
    <animateMotion dur="3.6s" repeatCount="indefinite" begin="1.2s"><mpath href="#call-e1"/></animateMotion>
  </circle>
  <circle r="4" fill="#E45756">
    <animateMotion dur="3.6s" repeatCount="indefinite" begin="2.4s"><mpath href="#call-e2"/></animateMotion>
  </circle>

  <circle r="4.2" fill="var(--accent)">
    <animateMotion dur="3.6s" repeatCount="indefinite" begin="0s"><mpath href="#call-s0"/></animateMotion>
  </circle>
  <circle r="4.2" fill="var(--accent)">
    <animateMotion dur="3.6s" repeatCount="indefinite" begin="1.2s"><mpath href="#call-s1"/></animateMotion>
  </circle>
  <circle r="4.2" fill="var(--accent)">
    <animateMotion dur="3.6s" repeatCount="indefinite" begin="2.4s"><mpath href="#call-s2"/></animateMotion>
  </circle>
</svg>
<figcaption>The core insight: ELF's PLT reads a pre-added final address from a separate GOT slot per symbol. storeld's stub reads one shared library base pointer from slot[0] and adds the constant offset in a single instruction.</figcaption>
</figure>

A natural question is *who generates those stubs, and where do they live?* 

You might assume you have to hack `clang` or fork `ld.lld` to emit them, especially given my fondness for hacking on [LLVM](https://llvm.org/) but you don't. 

`storeld` generates the stubs at build time as a tiny assembly file and hands it to a stock linker (i.e. `ld.lld`) to produce a standard Linux ELF64 binary, replacing `ld.so` with `storeld-run`. The metadata is stored in a read-only `.storeld` ELF section.

Integrating it into a [Nixpkgs](https://github.com/NixOS/nixpkgs) `stdenv.mkDerivation` is straightforward: just add `storeldHook` to `nativeBuildInputs` and the rest is handled automatically.[^README]

[^README]: The [README](https://github.com/fzakaria/storeld) has more details on how to integrate `storeld` into your build process.


```nix
farm = pkgs.stdenv.mkDerivation {
  name = "farm-1.0";
  src = ./demo/farm;
  nativeBuildInputs = [ storeldHook ];
  buildInputs = [ cow ];
  buildPhase = "$CC -o farm farm.c -lcow";
  installPhase = "install -D -m755 farm $out/bin/farm";
};
```
{: data-mark="4"}

How fast is process startup for `storeld` compared to those traditionally dynamically linked?

Well it obviously depends on the number of symbols. I gave some concrete numbers for the number of relocations you might expect for some sample binaries earlier but let's see how the performance scales as the number of symbols grows from 1,000 to 200,000.

```plotnine
import pandas as pd
from plotnine import *

INK = "#010203"
startup = [
    (1000, "ELF + ld.so (BIND_NOW)", 2.84),
    (10000, "ELF + ld.so (BIND_NOW)", 4.30),
    (50000, "ELF + ld.so (BIND_NOW)", 12.25),
    (200000, "ELF + ld.so (BIND_NOW)", 43.38),
    (1000, "storeld (PT_INTERP = storeld-run)", 0.94),
    (10000, "storeld (PT_INTERP = storeld-run)", 0.79),
    (50000, "storeld (PT_INTERP = storeld-run)", 0.84),
    (200000, "storeld (PT_INTERP = storeld-run)", 0.88),
]
ram = [
    (1000, "ELF + ld.so (BIND_NOW)", 312),
    (10000, "ELF + ld.so (BIND_NOW)", 376),
    (50000, "ELF + ld.so (BIND_NOW)", 696),
    (200000, "ELF + ld.so (BIND_NOW)", 1868),
    (1000, "storeld (PT_INTERP = storeld-run)", 56),
    (10000, "storeld (PT_INTERP = storeld-run)", 60),
    (50000, "storeld (PT_INTERP = storeld-run)", 60),
    (200000, "storeld (PT_INTERP = storeld-run)", 60),
]
df = pd.DataFrame(
    [(s, r, v, "Startup latency (ms)") for s, r, v in startup]
    + [(s, r, v, "Private Anon RAM (KB)") for s, r, v in ram],
    columns=["symbols", "runtime", "value", "metric"],
)
df["metric"] = pd.Categorical(
    df["metric"], categories=["Startup latency (ms)", "Private Anon RAM (KB)"], ordered=True
)
df["syms_k"] = df["symbols"] / 1000.0

plot = (
    ggplot(df, aes("syms_k", "value", color="runtime"))
    + geom_line(size=1.4)
    + geom_point(size=3.0)
    + facet_wrap("~metric", scales="free_y")
    + scale_color_manual(values={
        "ELF + ld.so (BIND_NOW)": "#E45756",
        "storeld (PT_INTERP = storeld-run)": "#4C78A8",
    })
    + labs(x="cross-library symbols (thousands, across 40 libraries)", y="", color="")
    + theme(
        figure_size=(7.0, 3.1),
        legend_position="top",
        panel_grid_minor=element_blank(),
    )
)
```
{: title="Scaling from 1,000 to 200,000 symbols across 40 libraries on Linux x86_64. ELF + ld.so (BIND_NOW) climbs from 2.84 ms to 43.38 ms and from 312 KB to 1,868 KB of private anonymous RAM. storeld stays completely flat at 0.79 to 0.94 ms and 56 to 60 KB."}

Through this scaling experiment, we can observe the dramatic difference in performance between `storeld` and traditional ELF linking as the number of symbols increases. Both the startup latency and private anonymous RAM usage remain nearly constant for `storeld`, while they grow significantly for `ld.so`.

The top-end performance difference is 43.38 ms vs 0.88 ms. To appreciate the speed improvement, here is a fun visual comparison in real time (slowed 100x):

<figure>
<svg viewBox="0 0 660 134" role="img" style="display:block;margin-inline:auto;max-width:44rem;width:100%;height:auto;font-family:var(--mono)"
     aria-label="To-scale animated race at 200,000 symbols across 40 libraries (100x slow motion). storeld finishes in 0.88 ms (2.0% of the bar), while ELF BIND_NOW finishes in 43.38 ms (100% of the bar).">
  <text x="12" y="34" font-size="11" font-weight="bold" fill="#E45756">ELF BIND_NOW</text>
  <rect x="132" y="20" width="440" height="22" rx="3" fill="none" stroke="var(--rule)" stroke-width="1"/>
  <rect x="132" y="20" width="0" height="22" rx="3" fill="#E45756" opacity="0.85">
    <animate attributeName="width" values="0;440;440" keyTimes="0;0.80;1" dur="5.5s" repeatCount="indefinite"/>
  </rect>
  <text x="582" y="35" font-size="10.5" fill="#E45756">43.38 ms</text>

  <text x="12" y="76" font-size="11" font-weight="bold" fill="var(--accent)">storeld</text>
  <rect x="132" y="62" width="440" height="22" rx="3" fill="none" stroke="var(--rule)" stroke-width="1"/>
  <rect x="132" y="62" width="0" height="22" rx="3" fill="var(--accent)">
    <animate attributeName="width" values="0;8.9;8.9" keyTimes="0;0.016;1" dur="5.5s" repeatCount="indefinite"/>
  </rect>
  <text x="582" y="77" font-size="10.5" font-weight="bold" fill="var(--accent)">0.88 ms</text>

  <text x="330" y="114" text-anchor="middle" font-size="10.5" fill="var(--ink-muted)">200,000 symbols across 40 libraries (to scale, 100x slow motion): storeld finishes 49.1x sooner.</text>
</svg>
</figure>

## Stability matters

Nix ushered in a new way of building software but we are still reliant on traditional solutions and tooling.
We have yet to fully rethink how to leverage the Stability guarantees provided by Nix; dynamic linking is only one piece of the puzzle.

Although many systems offer _epoch-based computation_, they do not make it so easy to [patch the world](https://ghuntley.com/patch/) to modify our software to make better use of these epochs. Changing the dynamic linker and rebuilding every package is _table stakes_ for Nix.

Performance is not the only reason to pursue these advancements. Removing `ld.so` from the equation also improves security (no IFUNC, no writable GOT) and makes the dependency graph explicit, reducing the attack surface and making it easier to reason about software behavior.

There is likely a cornucopia of opportunities to be had from leveraging the additional metadata stored in the `.storeld` ELF section, such as improved dependency tracking, more efficient rebuilds, and enhanced security auditing.

The majority of software today presumes complete mutability of everything despite the growing stability guarantees provided by modern package managers and build systems. We need to rethink this assumption and design our software to take full advantage of the immutability and stability offered by these systems.

Static linking throws away sharing. Dynamic linking throws away immutability. On an immutable store, you shouldn't have to pick.