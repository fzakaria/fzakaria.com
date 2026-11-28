---
layout: post
title: 'Software purpose built for Nix'
date: 2026-12-04 12:00 -0800
excerpt_separator: <!--more-->
---

Most software presumes that everything around it can change. This is an idea I'm radically challenging with some of my work such as in [reducing the startup overhead for dynamically linked binaries]({% post_url 2026-12-03-stop-linking-by-symbol %}).

<!--more-->

Nix is <u>beautiful</u> and immutable. Once built, nothing changes. Any small change you make cascades up through the dependency graph, triggering rebuilds of everything that depends on it, like some fractal pattern unfolding through the store.

<video autoplay loop muted playsinline width="1280" height="720">
  <source src="/assets/images/for_nix_rebuild_cascade.mp4" type="video/mp4">
  <a href="/assets/images/for_nix_rebuild_cascade.mp4">Animation: the closure of ansible-core drawn as a tree. The camera starts on libunistring-1.4.2, the one store path that changed, and pulls back one reference at a time through glibc, zlib, sqlite and python3. At each step the parent's other references bloom out of it, coloured orange where they must be rebuilt. It ends on ansible-core, with 107 of its 112 store paths rebuilt at 64,114 places in the tree.</a>
</video>

Despite this lovely property, most software is not designed to take advantage of it.

Nixpkgs is [Wine](https://www.winehq.org/) for [FHS](https://refspecs.linuxfoundation.org/FHS_3.0/fhs/index.html) software.

Despite the largess of packages in [Nixpkgs](https://github.com/NixOS/nixpkgs), most of them still rely on the compatibility layer to function correctly within the store-model. They are written for a filesystem with `/usr/lib` and `/etc`, where files get replaced underneath you, and we run them on Nix through a compatibility layer.

We need to stop writing software **WITH** Nix but rather **FOR** Nix.

[![Change my mind meme. A man sits at a table on a campus lawn behind a sign that reads "nixpkgs is Wine for FHS software. Change my mind".](/assets/images/for_nix_change_my_mind_meme.png)](/assets/images/for_nix_change_my_mind_meme.png)
{: style="--image-width: 22rem"}


What is the Wine compatibility layer for FHS software? It is the `substituteInPlace`, `wrapProgram`, `patchShebangs`, and `patchelf` tools that adapt software expecting a mutable filesystem to the immutable Nix store.

We ported the software _with_ Nix. Nobody ported it _for_ Nix.

Why am I making such a distinction? The difference between "with" and "for" Nix can be profound.

Software written _for_ Nix can assume immutability, predictable paths, and a fully known dependency graph. It can skip the compatibility layer entirely, leading to faster startup times, simpler code, and fewer runtime surprises.


Let's look at one real program first: `ansible` from nixpkgs.

```console
$ nix build nixpkgs#ansible

$ file result/bin/ansible
result/bin/ansible: a /nix/store/8favl12d…-bash-5.3p9/bin/bash -e script, ASCII text executable

$ wc -l < result/bin/ansible
111
```

In order to run `ansible`, Nixpkgs builds a wrapper script that sets up the environment correctly. It prepends 18 directories to `PATH` and performs other necessary environment adjustments before invoking the real entry point.

That "entry point" is the upstream Python script with one line injected by [`wrap-python.nix`](https://github.com/NixOS/nixpkgs/blob/master/pkgs/development/interpreters/python/wrap-python.nix):

```python
#!/nix/store/9qkpw966…-python3-3.13.18/bin/python3.13
# -*- coding: utf-8 -*-
import sys;import site;import functools;sys.argv[0] = '/nix/store/1y48rvcj…-python3.13-ansible-core-2.21.1/bin/ansible';functools.reduce(lambda k, p: site.addsitedir(p, k), ['/nix/store/1y48rvcj…-python3.13-ansible-core-2.21.1/lib/python3.13/site-packages','/nix/store/yqrymwyh…-python3.13-ansible-13.7.0/lib/python3.13/site-packages','/nix/store/j0diqhis…-python3.13-passlib-1.9.3/lib/python3.13/site-packages', … 75 more … ], site._init_pathinfo())
```
{: data-mark="3"}


Nixpkgs adds 78 `site-packages` directories to `sys.path` in that single line. Python will then search each of those directories for the modules it needs, one by one. 🐌

This is despite us knowing exactly where every module lives at build time. 🤦

_We will see shortly how Nix can leverage that knowledge to avoid all this redundant searching._

Nothing is unique to Python here. Every language has some equivalent to `sys.path` or `PATH` that it searches for modules, libraries, or binaries at runtime.

I ran `strace` over the `--version` flag of fifteen programs from nixpkgs and counted the file lookups that came back `ENOENT`. 
This is a measure of the redundant work each program does while trying to locate its dependencies.

```plotnine
import pandas as pd
from plotnine import *

# strace -f -e trace=%file over `<program> --version`, run under `env -i` with
# a one-entry PATH on NixOS, 2026-12-04. `missed` is the number of calls that
# returned ENOENT; `total` is every file syscall.
INK = "#010203"
rows = [
    ("jekyll", "Ruby", 20796, 8167),
    ("cloc", "Perl", 4132, 3923),
    ("eslint", "Node", 2043, 982),
    ("exiftool", "Perl", 894, 817),
    ("nix", "ELF", 773, 642),
    ("ansible", "Python", 5395, 563),
    ("aws", "Python", 8002, 560),
    ("asciidoctor", "Ruby", 4879, 518),
    ("poetry", "Python", 7364, 514),
    ("tsc", "Node", 485, 410),
    ("prettier", "Node", 508, 407),
    ("yt-dlp", "Python", 4580, 388),
    ("http (httpie)", "Python", 3226, 229),
    ("curl", "ELF", 225, 189),
    ("git", "ELF", 46, 34),
]
df = pd.DataFrame(rows, columns=["program", "runtime", "total", "missed"])
df["program"] = pd.Categorical(df["program"], categories=df["program"][::-1], ordered=True)
df["label"] = [f"{m:,} of {t:,}" for m, t in zip(df["missed"], df["total"])]

plot = (
    ggplot(df, aes("program", "missed", fill="runtime"))
    + geom_col(width=0.7)
    + geom_text(aes(label="label"), ha="left", nudge_y=0.05, size=7.5, color=INK)
    + coord_flip()
    + scale_y_log10(limits=(10, 400000), breaks=[10, 100, 1000, 10000],
                    labels=["10", "100", "1,000", "10,000"])
    + scale_fill_manual(values={
        "Ruby": "#E45756", "Perl": "#F58518", "Node": "#54A24B",
        "Python": "#4C78A8", "ELF": "#B279A2",
    })
    + labs(x="", y="failed file lookups before exit (log scale)", fill="")
    + theme(figure_size=(6.8, 4.4), legend_position="top",
            panel_grid_minor=element_blank())
)
```
{: title="Failed file lookups while printing a version number, for fifteen nixpkgs programs. jekyll: 8,167 of 20,796 file syscalls. cloc: 3,923 of 4,132. eslint: 982 of 2,043. exiftool: 817 of 894. nix: 642 of 773. ansible: 563 of 5,395. aws: 560 of 8,002. asciidoctor: 518 of 4,879. poetry: 514 of 7,364. tsc: 410 of 485. prettier: 407 of 508. yt-dlp: 388 of 4,580. httpie: 229 of 3,226. curl: 189 of 225. git: 34 of 46."}

We are doomed to repeat needless work. `jekyll` asks the filesystem for a file that is not there 8,167 times before it prints its version, and `cloc` fails 95% of its lookups. The waste grows with every dependency, and on a slow or networked filesystem each of those misses is a round trip.

The problem goes beyond just redundant lookups. It is compounded by the fact that many programs do not trust their own caches and repeatedly re-validate files that are guaranteed not to change, leading to unnecessary computation and I/O overhead.

A classic example is Python's handling of compiled bytecode. Even though the source files are in the immutable `/nix/store`, Python still opens and reads them to verify that the cached `.pyc` files are up to date, resulting in unnecessary I/O.

`aws --version` for instance re-reads and hashes 869 source files, only to confirm that the `.pyc` files it already has are still valid.

> **Aside**
> Python already has the fix: [PEP 552](https://peps.python.org/pep-0552/) defines an _unchecked_ hash mode for sources that cannot change. Nixpkgs does not use it, because `SOURCE_DATE_EPOCH` makes `compileall` default to the _checked_ mode.
{: .alert .alert-note }

The idea of doing needless work is not hard to grasp. Nothing here is incredibly novel and most already have solutions in place for their respective ecosystems.

| Runtime | Searches | Somebody's fix |
| --- | --- | --- |
| ELF | `RUNPATH` × `NEEDED` | [Shrinkwrap]({% post_url 2022-03-14-shrinkwrap-taming-dynamic-shared-objects %}), Guix's [per-package loader cache](https://guix.gnu.org/en/blog/2021/taming-the-stat-storm-with-a-loader-cache/) |
| JVM | `CLASSPATH` | [JarIndex]({% post_url 2024-11-08-jvm-boot-optimization-via-javaindex %}), AppCDS |
| Python | `sys.path` | `sys.meta_path` finders, PEP 552 |
| Node | `node_modules`, walking up to `/` | [Yarn Plug'n'Play](https://yarnpkg.com/features/pnp) |
| Ruby | `$LOAD_PATH` × gems | [bootsnap](https://github.com/Shopify/bootsnap) |
| Shell | `PATH` | [resholve](https://github.com/abathur/resholve) |

The twist with Nix is that these tables can be precomputed and guaranteed to be correct, because the inputs are immutable. There is no need for invalidation logic or runtime checks. They reside in the `/nix/store` and are inputs like any other.

Nix changed how we build software. It has barely changed the software we build.

We need to think beyond using Nix purely for its reproducibility guarantees and start designing software that is purpose-built for the immutability and precomputed knowledge that the Nix store provides.

Those who cannot remember the past are condemned to repeat it. Our programs cannot remember their own build, so they repeat it on every start.

We need software purpose-built for Nix. 🩷