---
layout: post
title: Minifying Nix builds with partial evaluation
date: 2026-12-21 16:00 -0800
excerpt_separator: <!--more-->
---

Part of the appeal of Nix versus a build system like Bazel or Buck2 is the BYOB approach: Bring Your Own Build. Nix lets you wrap any existing build process in a reproducible derivation, without having to rewrite it for a specific build system.

<!--more-->

The downside to such an approach however is that package maintainers rarely understand the intricacies of the build process they are wrapping.
Nixpkgs has done a phenomenal job giving maintainers a vast collection of pre-defined build processes and abstractions, but they often trigger the full build process even when much of it could be avoided.

Can we avoid running the full build process when much of it could be determined ahead of time?

I recently presented the work on [genrulify](https://github.com/fzakaria/genrulify) at a [BUILD meetup](https://luma.com/yf6xpu2r) where I discussed how to [compile Nix packages to Bazel and Buck2]({% post_url 2026-11-18-build-systems-a-la-trace %}). One of the benefits I highlighted was that since we worked back from the final build artifacts, we could avoid running unnecessary parts of the build process making the BUILD files generated much smaller and more efficient.

Someone had the question about whether we can apply the same principle to Nix itself.[^attribution]
Can Nix eat its own tail and avoid running unnecessary parts of the build process?

[^attribution]: I'm sorry but I don't remember who asked the question. Reach out to me if it was you and you'd like to get attributed.

<figure style="max-width: 12rem; margin: 1rem auto 1.5rem">
  <svg
    viewBox="180 0 260 260"
    role="img"
    style="display: block; width: 100%"
    aria-label="A blue snake swallows its tail around the Nix snowflake."
  >
    <defs>
      <!-- One arm of the Nix snowflake, adapted from NixOS/nixos-artwork. -->
      <path id="nix-arm" d="M-97.6 5.4 24.6 217.1l-56.2.5-32.6-56.9-32.8 56.6h-28l-14.3-24.7 46.8-80.5-33.2-57.8Z"/>
      <g id="nix-scale">
        <path d="M-13 -102 0 -112 13 -102 0 -93Z" fill="#244474"/>
        <path d="M-6 -102 0 -107 6 -102 0 -98Z" fill="#a9ddf9"/>
        <path d="M14 -108 18 -104 22 -108 18 -112Z" fill="#a9ddf9"/>
      </g>
      <g id="nix-scales">
        <use href="#nix-scale"/>
        <use href="#nix-scale" transform="rotate(20)"/>
        <use href="#nix-scale" transform="rotate(40)"/>
      </g>
    </defs>

    <g transform="translate(310 133)">
      <g transform="scale(.24)">
        <g fill="#5277c3">
          <use href="#nix-arm"/>
          <use href="#nix-arm" transform="rotate(120)"/>
          <use href="#nix-arm" transform="rotate(240)"/>
        </g>
        <g fill="#7ebae4">
          <use href="#nix-arm" transform="rotate(60)"/>
          <use href="#nix-arm" transform="rotate(180)"/>
          <use href="#nix-arm" transform="rotate(300)"/>
        </g>
      </g>

      <!-- The belly follows the inside of the coil and narrows into the bite. -->
      <g stroke="#182f51" stroke-width="4" stroke-linejoin="round" stroke-linecap="round">
        <path fill="#5481c6" d="M-30 -114A118 118 0 1 0 118 0Q112 -93 6 -99L9 -86Q80 -71 80 0A80 80 0 1 1 -27 -75Z"/>
        <path fill="#9ad4ee" stroke-width="2.5" d="M-30 -83A89 89 0 1 0 89 0Q86 -74 13 -90L9 -86Q80 -71 80 0A80 80 0 1 1 -27 -75Z"/>
        <path fill="none" stroke="#91c9f3" stroke-width="3" d="M-48 -103A114 114 0 1 0 114 0"/>
        <path fill="#5481c6" d="M-49 -107Q-27 -117 -19 -122Q-8 -129 4 -122L31 -114Q44 -111 42 -100L39 -94Q16 -99 -5 -96Q15 -83 36 -85Q34 -74 19 -73L-31 -74Q-41 -71 -47 -65" />
        <path fill="#9ad4ee" stroke-width="2.5" d="M-29 -96Q-4 -78 35 -82Q32 -73 15 -73L-30 -74Q-38 -71 -47 -65"/>
        <path fill="#fff6db" stroke-width="2.5" d="M19 -97 31 -96Q29 -87 21 -84Z"/>
        <path fill="none" stroke-width="3" d="M-29 -96Q-16 -92 -5 -96"/>
        <circle cx="-7" cy="-109" r="10" fill="#ffca62" stroke-width="3"/>
        <ellipse cx="-4" cy="-109" rx="3" ry="7" fill="#182f51" stroke="none"/>
        <circle cx="31" cy="-105" r="2.8" fill="#182f51" stroke="none"/>
        <path d="M-38 -108l9 -3m-10 12 8 -3" stroke="#a9ddf9" stroke-width="3"/>
      </g>
      <use href="#nix-scales" transform="rotate(101)"/>
      <use href="#nix-scales" transform="rotate(161)"/>
      <use href="#nix-scales" transform="rotate(221)"/>
      <use href="#nix-scales" transform="rotate(281)"/>
      <use href="#nix-scale" transform="rotate(81) scale(.86) translate(0 -14)"/>
    </g>
  </svg>
</figure>

Turns out we can indeed apply partial evaluation to Nix builds and significantly reduce unnecessary work.
I was able to achieve ~5x to ~7x speedups on `which` and `ninja` while producing bit-identical outputs.

## Partial evaluation

What does it mean to feed Nix itself? Why are there so many redundant steps in the build process?

Let us consider the [`which`](https://github.com/NixOS/nixpkgs/blob/b4fd65b198c599cbe814fcb9f42d25d021595ec9/pkgs/by-name/wh/which/package.nix) package, which has five C files to compile. Turns out that it compiles `conftest.c` fifty times during the build process.

```console
$ grep -cx cc1 graphs/original/which.exec
59

$ sort graphs/original/which.cc1 | uniq -c | sort -rn | head -3
     50 conftest.c
      2 dummy.c
      2 conftest2.c
```
{: data-mark="2,5"}

`conftest.c` is used by `./configure` to determine the availability of various functions and features on the system like `getopt_long` which it records ultimately in a `config.h` file.

If we know the results of these probes ahead of time, we can skip compiling `conftest.c` repeatedly. 💡

This is [partial evaluation](https://en.wikipedia.org/wiki/Partial_evaluation). For a given release, if I fix the platform and toolchain $$p$$, I can do some of the work of `build` now and give you a smaller program to run on the source $$s$$.

$$
\mathrm{build}(p, s) = \mathrm{build}_{p}(s)
$$

We keep the sources outside the partial evaluation. The idea is to precompute as much as possible given the platform and toolchain, but without touching the actual source files so that we can iterate on them freely during development.[^caveat]

[^caveat]: Yes the caveat is that the code changes must not require any new probes or configuration checks that were not already captured during the partial evaluation. If so, we just regenerate the partial evaluation again.

This is actually useful beyond iterative development as well as it lets you _shrinkwrap a release_.

When you tag a release, you can generate the partial evaluation and ship it alongside the source tarball. This allows anyone building that release from source to benefit from the precomputed configuration checks, skipping redundant steps and speeding up the build process.

## How do I minify a package?

How does this all work? How can we prove that the partial evaluation correctly captures all the necessary configuration checks without missing any important details?

As a quick refresher on [`genrulify`]({% post_url 2026-11-18-build-systems-a-la-trace %}): we record the build with [Rewind](https://rewindvm.dev) and _lower_ the recording to a dialect of [MLIR](https://mlir.llvm.org/) called `splice`. Each command takes the files it read as arguments and returns the files it wrote.

Here's a simplified example from `which`. I've named the values after the files they represent.

```mlir
%config.h = splice.exec "./configure"(…)
%which.o  = splice.exec "gcc"(%which.c, %config.h)
```

One of cool things about MLIR is we can also _raise_ it back to a higher-level representation, making it easier to analyze and optimize the build process.

We get certain passes for free from the MLIR infrastructure, such as dead code elimination, constant propagation, and common subexpression elimination that remove many redundant computations and intermediate files from the build graph.

For the bigger build simplifications we apply custom MLIR passes that understand the semantics of specific build systems, such as Autoconf, CMake, and Make. These passes can identify which files are truly necessary for the final build artifacts and eliminate redundant steps accordingly.

> **Tip**
> Creating custom MLIR passes for specific build systems is the pragmatic approach that Nixpkgs takes with `stdenv`. This is pragmatic and effective
> because the Pareto principle often applies: a small number of build system patterns account for the majority of the work, so targeting those patterns yields significant simplifications.
{: .alert .alert-tip }

In the case of Autoconf, we can write a pass that saves the generated `config.h` and avoids running `./configure` altogether on subsequent builds.

Similar to the [Bazel flow]({% post_url 2026-11-20-genrules-all-the-way-down %}), we can _raise_ the individual compiler invocations into a call to a Nix function.

```nix
pkgs.callPackage ./build-program.nix {
  package = pkgs.which;
  sources = [
    "getopt.c"
    "getopt1.c"
    "bash.c"
    "which.c"
    "tilde.c"
  ];
  flags = [
    "-DHAVE_CONFIG_H"
    "-I."
  ];
  configHeader = ./which-config.h;
  infoPage = "which.info";
  manPage = "which.1";
}
```

The Nix expression calls `stdenv.mkDerivation` with the original source and patches. We set `dontConfigure = true`, copy in `config.h` and invoke `$CC` once. We leave it to `stdenv` to strip the binary, compress the man page and split the outputs.

We are free to do much more elaborate transformations on the build process, such as replacing entire bootstrap phases with precomputed artifacts or swapping out heavy build tools for lightweight alternatives.

For instance, [Ninja](https://github.com/NixOS/nixpkgs/blob/b4fd65b198c599cbe814fcb9f42d25d021595ec9/pkgs/by-name/ni/ninja/package.nix) requires bootstrapping with a pre-existing Ninja binary to build itself.

Nixpkgs runs `python configure.py --bootstrap` to build a copy of Ninja so that it can run `./ninja` to build Ninja. 

If we can replace the bootstrap with a smaller tool[^samurai] that understands `build.ninja`, we can avoid building the full Ninja binary just to run it once.

[^samurai]: [Samurai](https://github.com/michaelforney/samurai) is a Ninja-compatible build tool written in C.

```graphviz
digraph {
  graph [ranksep=0.25 nodesep=0.16]
  node [shape=box style="rounded,filled" fontname="Helvetica" fontsize=14 height=0.35 margin="0.14,0.07"]
  edge [arrowsize=0.65]
  bootstrap [label="Bootstrap\n35 compilations" fillcolor="#f7c99d"]
  plan [label="build.ninja" fillcolor="#a8d7f4"]
  ninja [label="./ninja" fillcolor="#f7c99d"]
  samu [label="Samurai (samu)" fillcolor="#bce5c9"]
  choice [label="or" shape=plaintext style="" width=0 height=0]
  {rank=same; ninja -> choice -> samu [style=invis]}
  result [label="33 compilations + link\n$out/bin/ninja" style=rounded]
  bootstrap -> ninja
  plan -> ninja
  plan -> samu
  ninja -> result
  samu -> result
}
```
{: style="--graphviz-height: 11rem"}

This is an example of writing a partial evaluation rule for a specific package.

Once you have the build graph encoded, you can start looking for opportunities to bypass the build system entirely.

There's some pretty low-hanging fruit in Nixpkgs: [Adwaita Fonts](https://github.com/NixOS/nixpkgs/blob/b4fd65b198c599cbe814fcb9f42d25d021595ec9/pkgs/by-name/ad/adwaita-fonts/package.nix) uses Meson and Ninja to install six fonts.

By comparing the digests of the files in the source tarball with those in the final output, we can determine that all six fonts were copied verbatim.

We can replace the entire build process with a single command!

```bash
install -Dm644 -t "$out/share/fonts/Adwaita" mono/*.ttf sans/*.ttf
```

This might not reduce the number of `exec`s significantly, but it can prune unnecessary build inputs and simplify the build process.

An evaluation over a small sample of packages shows the impact of these optimizations. It's not rocket science that bypassing unnecessary build steps can lead to significant speedups.

```plotnine
import pandas as pd
from plotnine import *

# Compare the same core counts within each pair of source builds.
runs = pd.read_csv("_data/minify-times.csv")
cores = {"ninja": 32, "which": 1, "adwaita-fonts": 1, "patchelf": 1, "tree": 1}
runs = runs[runs.cores == runs.package.map(cores)]
df = runs.pivot_table(index="package", columns="variant", values="wall_s", aggfunc="median")
df["speedup"] = df.original / df.raised
df["times"] = df.original.map("{:.2f}".format) + " → " + df.raised.map("{:.2f}".format)
df = df.rename(index={"ninja": "Ninja", "adwaita-fonts": "Adwaita"}).sort_values("speedup")
df["row"] = range(1, len(df) + 1)
df["name"] = df.index

header = len(df) + 1
left, right = -3.4, 15.7
label = dict(color=INK, family="JetBrains Mono", size=12)
heading = dict(label, size=10.5)
plot = (
    ggplot(df, aes("row", "speedup"))
    + geom_col(fill="#b1201d", width=0.5)
    + geom_text(aes(label="name"), y=left, ha="left", **label)
    + geom_text(aes(label="speedup"), format_string="{:.2f}×", nudge_y=0.28, ha="left", **label)
    + geom_text(aes(label="times"), y=right, ha="right", **label)
    + annotate("text", x=header, y=left, label="Package", ha="left", **heading)
    + annotate("text", x=header, y=0, label="Speedup", ha="left", **heading)
    + annotate("text", x=header, y=right, label="Wall time (s)", ha="right", **heading)
    + scale_y_continuous(limits=(left, right), expand=(0, 0))
    + scale_x_continuous(expand=(0, 0.5))
    + coord_flip()
    + theme_void()
)
plot.width, plot.height = 6.0, 2.25
```
{: style="max-width: 31rem; margin-inline: auto" title="Median source build times in seconds, original → minified. Bars show the speedup for each package."}

## Recursive self-improvement

It's remarkable how different representations can lead to vastly different optimization opportunities. Encoding the build in MLIR allows us to reason about the build process at a completely different level of abstraction.

Once we've encoded a build in MLIR, why limit ourselves to optimizing individual packages? I'd be curious to see how much redundant work we could eliminate across the entirety of Nixpkgs: creating multi-package optimization that span multiple packages.

With all the talk these days about recursive self-improvement and the impending AI singularity, I figured I'd get in on the action.

I fed the generated Nix expressions back through `genrulify` to see if I could squeeze out any further optimizations.

Unfortunately, my Nix code generator had reached a fixed point.

The singularity will have to wait.
